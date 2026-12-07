// Menu de chargement des ROM depuis la carte SD (FPGA_PacMan)
//
// Ecran 40 x 30. Manette : haut/bas = choisir, gauche/droite = page, croix ou START =
// ouvrir / charger, rond = dossier parent, L1 = fermer / rouvrir le menu (si un jeu tourne).
// Bouton KEY1 de la carte : appui court = suivant, appui long (1 s) = ouvrir / charger.
#include "hw.h"
#include "sd.h"
#include "fat.h"

// ------------------------------------------------------------------ reglages du coeur
#define CORE_NAME     "Pac-Man"
#define START_DIR     "PACMAN"        // dossier ouvert au demarrage s'il existe
#define ROM_EXT       ".rom"
#define BOOT_FILE     "boot.rom"      // charge tout seul au demarrage s'il existe
#define ROM_MAX_SIZE  0x10000u        // bus dn_addr du coeur Pac-Man : 16 bits

// ------------------------------------------------------------------ temps
static uint32_t ms_now, ms_last_cyc, ms_frac, cyc_per_ms;
uint32_t millis(void)
{
    uint32_t c = cycles();
    ms_frac += c - ms_last_cyc;
    ms_last_cyc = c;
    while (ms_frac >= cyc_per_ms) { ms_frac -= cyc_per_ms; ms_now++; }
    return ms_now;
}
void delay_ms(uint32_t ms) { uint32_t t = millis(); while (millis() - t < ms) ; }

void *memset(void *d, int c, unsigned n) { uint8_t *p = d; while (n--) *p++ = (uint8_t)c; return d; }
void *memcpy(void *d, const void *s, unsigned n)
{
    if ((((uintptr_t)d | (uintptr_t)s | n) & 3) == 0) {         // copie par mots si alignee
        uint32_t *p = d; const uint32_t *q = s;
        for (n >>= 2; n; n--) *p++ = *q++;
        return d;
    }
    uint8_t *p = d; const uint8_t *q = s;
    while (n--) *p++ = *q++;
    return d;
}

// ------------------------------------------------------------------ ecran
#define COLS 40
#define ROWS 30
#define C_WHITE  0x000
#define C_YELLOW 0x100
#define C_CYAN   0x200
#define C_GRAY   0x300
#define INV      0x400

static void put(int r, int c, uint8_t ch, uint32_t attr)
{
    if (r >= 0 && r < ROWS && c >= 0 && c < COLS) OSD_BASE[r * 64 + c] = attr | ch;
}
static void fill_row(int r, uint32_t attr) { for (int c = 0; c < COLS; c++) put(r, c, ' ', attr); }
static void cls(void) { for (int r = 0; r < ROWS; r++) fill_row(r, C_WHITE); }

// texte UTF-8 (sources) ou Latin-1 (noms de fichiers) -> police Latin-1 ; rend la colonne suivante
static int print(int r, int c, const char *s, uint32_t attr, int utf8)
{
    const uint8_t *p = (const uint8_t *)s;
    while (*p && c < COLS) {
        uint32_t ch = *p++;
        if (utf8 && ch >= 0xC0) {
            uint32_t u;
            if ((ch & 0xE0) == 0xC0) { u = (ch & 0x1F) << 6 | (*p++ & 0x3F); }
            else if ((ch & 0xF0) == 0xE0) { u = (ch & 0x0F) << 12 | (p[0] & 0x3F) << 6 | (p[1] & 0x3F); p += 2; }
            else { u = '?'; while ((*p & 0xC0) == 0x80) p++; }
            ch = u == 0x2588 ? 0x88 : u < 256 ? u : '?';     // U+2588 = bloc plein
        }
        put(r, c++, (uint8_t)ch, attr);
    }
    return c;
}
#define say(r, c, s, a) print(r, c, s, a, 1)

static void center(int r, const char *s, uint32_t attr)
{
    int n = 0;
    for (const uint8_t *p = (const uint8_t *)s; *p; p++) if ((*p & 0xC0) != 0x80) n++;
    say(r, (COLS - n) / 2, s, attr);
}

static char *utoa(uint32_t v, char *end)       // ecrit a rebours, rend le debut
{
    *end = 0;
    do { *--end = '0' + v % 10; v /= 10; } while (v);
    return end;
}

#define LIST_TOP  3
#define LIST_ROWS 23
#define ROW_HELP1 27
#define ROW_HELP2 28
#define ROW_STAT  29

static void status(const char *s, uint32_t attr)
{
    fill_row(ROW_STAT, C_WHITE);
    say(ROW_STAT, 1, s, attr);
}

// ------------------------------------------------------------------ dossier courant
#define MAX_ENTRIES 200
static fat_entry ent_store[MAX_ENTRIES];
static uint8_t order[MAX_ENTRIES];                 // indices des entrees, dans l'ordre affiche
#define E(i) (ent_store[order[i]])
static int n_entries, truncated;
static char path[80];
static int depth;
static uint32_t cur_dir;             // cluster du dossier affiche (0 = racine)

static char low(char c) { return (c >= 'A' && c <= 'Z') ? c + 32 : c; }
static int ends_with(const char *s, const char *ext)
{
    int n = 0, m = 0;
    while (s[n]) n++;
    while (ext[m]) m++;
    if (n < m) return 0;
    for (int i = 0; i < m; i++) if (low(s[n - m + i]) != low(ext[i])) return 0;
    return 1;
}
static int same_name(const char *a, const char *b)
{
    while (*a && *b) if (low(*a++) != low(*b++)) return 0;
    return *a == *b;
}
static int cmp(const fat_entry *a, const fat_entry *b)
{
    int pa = (a->name[0] == '.') ? 0 : a->is_dir ? 1 : 2;
    int pb = (b->name[0] == '.') ? 0 : b->is_dir ? 1 : 2;
    if (pa != pb) return pa - pb;
    const char *x = a->name, *y = b->name;
    while (*x && low(*x) == low(*y)) { x++; y++; }
    return (uint8_t)low(*x) - (uint8_t)low(*y);
}

static int keep(const fat_entry *e, void *ctx)
{
    (void)ctx;
    if (e->name[0] == '.' && !(e->name[1] == '.' && e->name[2] == 0)) return 0;  // ".", fichiers caches macOS
    if (e->name[0] == '.' && depth == 0) return 0;
    if (!e->is_dir && !ends_with(e->name, ROM_EXT)) return 0;
    if (n_entries >= MAX_ENTRIES) { truncated = 1; return 0; }
    // rangement, puis insertion triee de son indice
    int k = n_entries++;
    ent_store[k] = *e;
    int i = k;
    while (i > 0 && cmp(e, &ent_store[order[i - 1]]) < 0) { order[i] = order[i - 1]; i--; }
    order[i] = (uint8_t)k;
    return 1;
}

static int load_dir(uint32_t cluster)
{
    cur_dir = cluster;
    n_entries = 0;
    truncated = 0;
    int r = fat_list(cluster, keep, 0);
    return r < 0 ? r : 0;
}

static void path_push(const char *name)
{
    int n = 0;
    while (path[n]) n++;
    if (n > 1 || path[0] != '/') path[n++] = '/';
    for (int i = 0; name[i] && n < (int)sizeof(path) - 1; i++) path[n++] = name[i];
    path[n] = 0;
}
static void path_pop(void)
{
    int n = 0;
    while (path[n]) n++;
    while (n > 1 && path[n - 1] != '/') n--;
    if (n > 1) n--;
    path[n] = 0;
}

// ------------------------------------------------------------------ affichage du menu
static int sel, top;
static int game_loaded;

static void draw_frame(void)
{
    cls();
    fill_row(0, C_CYAN | INV);
    say(0, 1, "FPGA " CORE_NAME " - carte SD", C_CYAN | INV);
    for (int c = 0; c < COLS; c++) { put(2, c, 0x80 + 1, C_GRAY); put(ROW_HELP1 - 1, c, 0x80 + 1, C_GRAY); }
    say(ROW_HELP1, 1, "Croix/START: charger  Rond: retour", C_GRAY);
    say(ROW_HELP2, 1, game_loaded ? "L1: revenir au jeu" : "KEY1: suivant (long: charger)", C_GRAY);
}

static void draw_list(void)
{
    fill_row(1, C_WHITE);
    print(1, 1, path, C_YELLOW, 0);
    if (sel < top) top = sel;
    if (sel >= top + LIST_ROWS) top = sel - LIST_ROWS + 1;
    for (int i = 0; i < LIST_ROWS; i++) {
        int r = LIST_TOP + i, k = top + i;
        fill_row(r, C_WHITE);
        if (k >= n_entries) continue;
        const fat_entry *e = &E(k);
        uint32_t a = e->is_dir ? C_CYAN : C_WHITE;
        if (k == sel) { a = C_YELLOW | INV; fill_row(r, a); }
        int c = 1;
        if (e->is_dir) c = print(r, c, "[", a, 0);
        c = print(r, c, e->name, a, 0);
        if (e->is_dir) print(r, c, "]", a, 0);
        if (c >= COLS) put(r, COLS - 1, '>', a);
    }
    if (n_entries == 0) center(LIST_TOP + 2, "(aucun fichier " ROM_EXT " ici)", C_GRAY);
    // indicateurs de defilement
    if (top > 0) put(LIST_TOP, COLS - 1, '^', C_GRAY);
    if (top + LIST_ROWS < n_entries) put(LIST_TOP + LIST_ROWS - 1, COLS - 1, 'v', C_GRAY);
}

static void show_count(void)
{
    char b[12];
    fill_row(ROW_STAT, C_WHITE);
    int c = print(ROW_STAT, 1, utoa(n_entries, b + 11), C_GRAY, 0);
    c = say(ROW_STAT, c, n_entries > 1 ? " entrées" : " entrée", C_GRAY);
    if (truncated) say(ROW_STAT, c, " (liste tronquée)", C_YELLOW);
    const char *t = sd_hc ? "  SDHC" : "  SD";
    c = print(ROW_STAT, COLS - 12, t, C_GRAY, 0);
    print(ROW_STAT, c, fat_type == 32 ? " FAT32" : " FAT16", C_GRAY, 0);
}

// ------------------------------------------------------------------ chargement
typedef struct { uint32_t done, total, last_pct; } load_ctx;

static void progress(uint32_t done, uint32_t total)
{
    int w = COLS - 2;
    int n = (int)(done / (total / w + 1));
    for (int c = 0; c < w; c++) put(ROW_STAT - 1, 1 + c, c < n ? 0x88 : 0x80 + 1, c < n ? C_YELLOW : C_GRAY);
}

static int sink(const uint8_t *d, uint32_t n, void *v)
{
    load_ctx *x = v;
    for (uint32_t i = 0; i < n; i++) DN_DATA = d[i];
    x->done += n;
    uint32_t pct = x->done / (x->total / 100 + 1);   // pas de division 64 bits
    if (pct != x->last_pct) { x->last_pct = pct; progress(x->done, x->total); }
    return 0;
}

static const char *load_err;
static int load_rom(const fat_entry *e)
{
    if (e->size == 0 || e->size > ROM_MAX_SIZE) {
        load_err = "Fichier vide ou trop gros pour ce coeur";
        return -1;
    }
    SYS_CTRL = SYS_CORE_RESET | SYS_OSD_VISIBLE;
    fill_row(ROW_STAT, C_WHITE);
    int c = say(ROW_STAT, 1, "Chargement : ", C_WHITE);
    print(ROW_STAT, c, e->name, C_YELLOW, 0);
    load_ctx x = {0, e->size, 101};
    DN_ADDR = 0;
    if (fat_read(e, sink, &x)) {
        game_loaded = 0;
        load_err = "Erreur de lecture de la carte SD";
        return -1;
    }
    game_loaded = 1;
    SYS_CTRL = 0;                    // coeur demarre, menu cache
    return 0;
}

// ------------------------------------------------------------------ entrees
static uint32_t btn_prev, rep_mask, rep_time;
static uint32_t key_t0;
static int key_down, key_long_done;
#define K_NEXT 0x10000u               // evenements du bouton KEY1
#define K_OK   0x20000u

// rend les boutons nouvellement appuyes (avec repetition auto sur haut/bas/gauche/droite)
static uint32_t poll(void)
{
    uint32_t now = millis();
    uint32_t b = INPUT;
    uint32_t ev = b & ~btn_prev;
    uint32_t dirs = b & (BTN_UP | BTN_DOWN | BTN_LEFT | BTN_RIGHT);
    if (ev & dirs) { rep_mask = dirs; rep_time = now + 400; }
    else if (dirs && dirs == rep_mask && (int32_t)(now - rep_time) >= 0) { ev |= dirs; rep_time = now + 70; }
    if (!dirs) rep_mask = 0;
    btn_prev = b;

    // KEY1 : anti-rebond de 20 ms, court = suivant, long = ouvrir
    static uint32_t key_stable_t; static int key_raw;
    int k = (b & BTN_KEY1) != 0;
    if (k != key_raw) { key_raw = k; key_stable_t = now; }
    if ((now - key_stable_t) >= 20 && k != key_down) {
        key_down = k;
        if (k) { key_t0 = now; key_long_done = 0; }
        else if (!key_long_done) ev |= K_NEXT;
    }
    if (key_down && !key_long_done && now - key_t0 >= 1000) { key_long_done = 1; ev |= K_OK; }
    return ev;
}

// ------------------------------------------------------------------ carte
static int mount_and_open(int first)
{
    int r = sd_init();
    if (r == SD_NO_CARD) return -1;
    if (r != SD_OK) return -2;
    r = fat_mount();
    if (r == FAT_EXFAT) return -3;
    if (r != FAT_OK) return -4;
    depth = 0;
    path[0] = '/'; path[1] = 0;
    sel = top = 0;
    if (load_dir(0)) return -4;
    for (int i = 0; i < n_entries; i++)
        if (E(i).is_dir && same_name(E(i).name, START_DIR)) {
            depth++;
            path_push(E(i).name);
            if (load_dir(E(i).cluster)) return -4;
            break;
        }
    if (first)
        for (int i = 0; i < n_entries; i++)
            if (!E(i).is_dir && same_name(E(i).name, BOOT_FILE)) { sel = i; return 1; }
    return 0;
}

// attend une carte lisible ; rend 1 si l'utilisateur prefere revenir au jeu (L1)
static int wait_for_card(int can_exit)
{
    static const char *msg[] = {"Insérez une carte SD", "Carte SD illisible",
                                "Carte en exFAT : formatez-la en FAT32", "Pas de partition FAT16/FAT32"};
    for (;;) {
        int r = mount_and_open(0);
        if (r >= 0) return 0;
        draw_frame();
        center(12, msg[-r - 1], C_YELLOW);
        center(14, "(nouvel essai chaque seconde)", C_GRAY);
        uint32_t t = millis();
        while (millis() - t < 1000)
            if ((poll() & BTN_L1) && can_exit) return 1;
    }
}

// ------------------------------------------------------------------ programme principal
int main(void)
{
    cyc_per_ms = CLK_HZ / 1000;
    ms_last_cyc = cycles();
    SYS_CTRL = SYS_CORE_RESET;       // coeur arrete, ecran pas encore efface
    cls();
    SYS_CTRL = SYS_CORE_RESET | SYS_OSD_VISIBLE;
    LEDS = 1;

    int menu = 1;
    int r = mount_and_open(1);
    if (r == 1 && load_rom(&E(sel)) == 0) menu = 0;     // boot.rom
    else if (r < 0) wait_for_card(0);
    if (menu) { draw_frame(); draw_list(); show_count(); }

    for (;;) {
        uint32_t ev = poll();
        LEDS = (millis() >> (menu ? 8 : 9)) & 1;

        if (!menu) {                                           // jeu en cours
            if (ev & BTN_L1) {
                SYS_CTRL = SYS_CORE_PAUSE | SYS_OSD_VISIBLE;
                menu = 1;
                draw_frame();
                status("Lecture de la carte...", C_GRAY);
                // on relit la carte : elle a pu etre changee
                char saved[80];
                memcpy(saved, path, sizeof(saved));
                int s = sel, d = depth;
                uint32_t dir = cur_dir, serial = fat_serial;
                if (mount_and_open(0) < 0 && wait_for_card(game_loaded)) {
                    SYS_CTRL = 0;                              // pas de carte : retour au jeu
                    menu = 0;
                    continue;
                }
                // meme carte : on revient dans le dossier ou l'on etait
                if (fat_serial == serial && dir != cur_dir && load_dir(dir) == 0) {
                    memcpy(path, saved, sizeof(path));
                    depth = d;
                }
                if (same_name(saved, path)) sel = s < n_entries ? s : 0;
                draw_frame(); draw_list(); show_count();
            }
            continue;
        }

        if ((ev & BTN_L1) && game_loaded) {                   // retour au jeu
            SYS_CTRL = 0;
            menu = 0;
            continue;
        }
        int moved = 0;
        if (n_entries) {
            if (ev & BTN_UP)    { sel = sel > 0 ? sel - 1 : n_entries - 1; moved = 1; }
            if (ev & BTN_DOWN)  { sel = sel < n_entries - 1 ? sel + 1 : 0; moved = 1; }
            if (ev & K_NEXT)    { sel = sel < n_entries - 1 ? sel + 1 : 0; moved = 1; }
            if (ev & BTN_LEFT)  { sel = sel > LIST_ROWS ? sel - LIST_ROWS : 0; moved = 1; }
            if (ev & BTN_RIGHT) { sel = sel + LIST_ROWS < n_entries ? sel + LIST_ROWS : n_entries - 1; moved = 1; }
        }
        int open = (ev & (BTN_CROSS | BTN_START | K_OK)) && n_entries;
        int back = (ev & BTN_CIRCLE) && depth > 0;
        if (open && E(sel).is_dir) {
            fat_entry e = E(sel);
            if (e.name[0] == '.') back = 1;
            else {
                depth++;
                path_push(e.name);
                if (load_dir(e.cluster)) { status("Erreur de lecture du dossier", C_YELLOW); }
                sel = top = 0;
                draw_list(); show_count();
                continue;
            }
            open = 0;
        }
        if (back) {
            // le dossier parent est donne par l'entree ".." du dossier courant
            uint32_t parent = 0;
            for (int i = 0; i < n_entries; i++)
                if (E(i).is_dir && E(i).name[0] == '.') parent = E(i).cluster;
            char child[NAME_MAX_LEN + 1];
            int n = 0, p = 0;
            while (path[n]) n++;
            p = n; while (p > 0 && path[p - 1] != '/') p--;
            for (int i = 0; p + i <= n; i++) child[i] = path[p + i];
            depth--;
            path_pop();
            if (load_dir(parent)) status("Erreur de lecture du dossier", C_YELLOW);
            sel = top = 0;
            for (int i = 0; i < n_entries; i++) if (same_name(E(i).name, child)) sel = i;
            draw_list(); show_count();
            continue;
        }
        if (open) {
            if (load_rom(&E(sel)) == 0) { menu = 0; continue; }
            draw_frame(); draw_list();
            status(load_err, C_YELLOW);
            continue;
        }
        if (moved) draw_list();
    }
}
