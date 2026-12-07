# FPGA_PacMan : Pac-Man arcade sur QMTECH Cyclone 10 Starter Kit V3

Projet Quartus Prime **Lite 25.1** pour la carte QMTECH Cyclone 10 Starter Kit V3
(FPGA 10CL080YU484C8G, horloge 50 MHz). Il fait tourner la borne d'arcade Pac-Man
(1980) et l'affiche en HDMI, avec le son.

- **Cœur du jeu** : le cœur Pac-Man de MiSTer (modèle matériel de MikeJ, Z80 T80),
  copié sans modification dans `pacman_core/` (origine et licences : `pacman_core/PROVENANCE.txt`).
- **Vidéo et son** : sortie HDMI 640x480 à 60 Hz du projet `HDMI_Start`
  (cœur hdl-util/hdmi, même PLL 25,2/126 MHz, même brochage).
- **ROM** : **non fournies** (droit d'auteur). Vous les convertissez vous-même en fichiers `.rom`,
  posés sur une carte microSD ; un menu en surimpression les liste et charge celle choisie.

## 1. Préparer la carte microSD

Le jeu n'est plus figé dans le FPGA : au démarrage, un **menu** s'affiche en surimpression
sur l'HDMI, liste les fichiers `.rom` de la carte microSD (support J3 de la carte) et charge
celui que vous choisissez. Les ROM ne sont **pas fournies** (droit d'auteur).

1. **Formatez la carte en FAT32** (FAT16 marche aussi). Une carte de 32 Go ou moins l'est
   normalement déjà ; une carte de 64 Go ou plus est en exFAT, que le menu ne lit pas :
   reformatez-la en FAT32 (par exemple avec l'outil gratuit « guiformat » sous Windows).
2. Créez un dossier **`PACMAN`** à la racine. Le menu l'ouvre directement s'il existe.
3. Fabriquez les `.rom` à partir de vos fichiers MAME (`pacman.zip` Midway, `puckman.zip` Namco,
   que vous possédez légalement). Avec Python 3, dans le dossier `FPGA_PacMan`, la carte SD
   étant par exemple le lecteur `E:` :

   ```
   python tools\make_rom.py E:\PACMAN C:\chemin\vers\pacman.zip C:\chemin\vers\puckman.zip
   ```

   Le script reconnaît les fichiers par leur CRC32 et écrit un fichier par jeu complet trouvé :
   `pacman.rom` et/ou `puckman.rom` (49 952 octets chacun). Si votre `pacman.zip` est « split »
   (sans les PROM), donnez aussi `puckman.zip`.

Règles du menu :

- seuls les fichiers `.rom` et les dossiers sont affichés (les noms longs sont gérés) ;
  vous pouvez ranger des variantes dans des sous-dossiers ;
- un fichier nommé **`boot.rom`** dans le dossier `PACMAN` est chargé tout seul à l'allumage ;
- un `.rom` est le flux d'octets envoyé au cœur à partir de l'adresse 0, dans la disposition du
  fichier `.mra` de MiSTer (voir l'en-tête de `tools/make_rom.py`).

Ne partagez ni les `.rom`, ni la carte SD qui les contient.

## 2. Compiler

1. Ouvrir `FPGA_PacMan.qpf` dans Quartus Prime **Lite** 25.1.
2. *Processing > Start Compilation*.
3. Résultat : `output_files\FPGA_PacMan.sof`.

Si le Fitter refuse le 10CL080 (« license does not support »), Quartus Lite utilise encore
la licence de Quartus Pro : vider *Tools > License Setup* et les variables d'environnement
`LM_LICENSE_FILE` / `QUARTUS_LICENSE_FILE`, puis relancer Quartus.

Le `.sof` ne contient plus aucune ROM : changer de jeu ne demande pas de recompiler.

## 3. Programmer la carte

- **En RAM (test)** : USB-Blaster sur le connecteur JTAG, *Tools > Programmer*,
  *Hardware Setup* = USB-Blaster, mode JTAG, *Add File* `output_files\FPGA_PacMan.sof`, *Start*.
  Le menu apparaît aussitôt.
- **En flash (permanent)** : *File > Convert Programming Files*, type `.jic`, périphérique
  EPCQ128, Flash Loader 10CL080Y, ajouter le `.sof` dans *SOF Data*, *Generate*, puis programmer
  le `.jic`. **Refaites le `.jic` après chaque compilation** : il ne se met pas à jour tout seul.
  Pendant l'écriture de la flash, Quartus charge dans le FPGA une petite image de programmation
  (« Factory default enhanced SFL image ») : écran noir et afficheur éteint sont normaux ensuite,
  jusqu'à ce que vous coupiez puis remettiez l'alimentation.

## 4. Le menu de la carte SD

| Commande | Action |
|---|---|
| Croix directionnelle haut / bas | choisir (appui maintenu = défilement rapide) |
| Gauche / droite | page précédente / suivante |
| CROIX ou START | ouvrir le dossier ou charger la ROM |
| ROND | dossier parent |
| **L1** | pendant le jeu : ouvrir le menu (le jeu se met en pause) ; dans le menu : revenir au jeu |
| KEY1 (bouton de la carte), appui court | ligne suivante |
| KEY1, appui long (1 s) | ouvrir / charger |

Le menu relit la carte à chaque ouverture : on peut changer de carte pendant que le jeu tourne.
Messages possibles : « Insérez une carte SD » (aucune réponse de la carte), « Carte en exFAT »,
« Pas de partition FAT16/FAT32 ». Le menu réessaie toutes les secondes.

La barre de progression du chargement s'affiche en bas ; Pac-Man se charge en 0,15 seconde
environ. Pendant le menu, le jeu ne reçoit aucune commande. Le bouton RESET (P4) redémarre
le jeu chargé sans repasser par le menu.

## 5. Jouer

### Manettes PS2 (Sipeed PMOD-2xDS2 sur J11)

| Manette | Action |
|---|---|
| Croix directionnelle ou stick gauche (mode analogique) | déplacer Pac-Man |
| SELECT | insérer une pièce |
| START | partie 1 joueur |
| R1 | partie 2 joueurs (il faut 2 crédits) |

Les deux manettes sont équivalentes, quelle que soit la rangée de J11 utilisée : Pac-Man
se joue à tour de rôle et, comme sur MiSTer, chaque manette pilote le joueur en cours.
Une manette se branche ou se débranche à chaud. La liaison tourne à 125 kHz, vitesse que
supportent aussi les manettes compatibles et sans fil.

Brochage de J11 (schéma QMTECH V03), une rangée par manette, dans l'ordre
CS, MOSI, MISO, SCLK, GND, 3V3 :

| J11 | Broche FPGA | Signal | | J11 | Broche FPGA | Signal |
|---|---|---|---|---|---|---|
| 1 | R2 | manette 1 CS (ATT) | | 7 | R1 | manette 2 CS |
| 2 | P2 | manette 1 MOSI (CMD) | | 8 | P1 | manette 2 MOSI |
| 3 | N2 | manette 1 MISO (DAT) | | 9 | N1 | manette 2 MISO |
| 4 | M2 | manette 1 SCLK (CLK) | | 10 | M1 | manette 2 SCLK |
| 5 | – | GND | | 11 | – | GND |
| 6 | – | 3V3 | | 12 | – | 3V3 |

### Diagnostic des manettes sur l'afficheur 7 segments

| Affichage | Sens |
|---|---|
| chiffres 1 et 2 | identifiant renvoyé par la manette de la rangée du haut (J11-1 à 4) |
| point du chiffre 1 | allumé tant qu'on appuie sur un bouton de cette manette |
| chiffre 3 | ce que reçoit le jeu : segment du haut = haut, du bas = bas, en haut à gauche = gauche, en haut à droite = droite |
| milieu du chiffre 3 | une manette répond sur la rangée du bas |
| point du chiffre 3 | pièce ou départ envoyé au jeu |

Valeurs : `41` = manette en mode numérique, `73` = mode analogique (bouton ANALOG),
`F3` = mode configuration ; ces trois cas fonctionnent.
`FF` = aucune réponse : manette absente, module mal enfiché ou ordre des signaux différent.
`00` = la ligne DAT reste à 0.

Si la manette affiche `FF` :
1. vérifiez que le module est enfiché à fond, composants du bon côté, broches 5 et 11
   (GND) et 6 et 12 (3V3) bien en face ;
2. essayez l'autre prise du module (l'affichage dira laquelle répond) ;
3. si rien ne répond, la ligne DAT manque peut-être de tirage vers le haut : ajoutez une
   résistance de 4,7 kΩ entre J11-3 (manette 1) ou J11-9 (manette 2) et le 3V3.

### Boutons de la carte (secours)

| Bouton | Action |
|---|---|
| KEY1 (P3), appui court | insérer une pièce |
| KEY1, appui long (1 s) | partie 1 joueur |
| RESET (P4) | redémarrer le jeu |

La carte n'a que ces deux boutons. Pour jouer sans manette, on peut câbler 4 boutons
poussoirs sur **J10**, chacun entre la broche et GND (J10-5 ou J10-11), puis passer le
paramètre `USE_J10_BUTTONS` de `rtl/pacman_top.sv` à `1'b1` (désactivés par défaut) :
J10-1 (J1) = haut, J10-2 (H1) = bas, J10-7 (J2) = gauche, J10-8 (H2) = droite.
Les entrées ont un tirage interne vers le 3,3 V : sans bouton, rien ne se passe.

### LED (Y4)

Clignotement rapide (~3 Hz) : au moins une manette PS2 répond. Clignotement lent : aucune.

### Réglages du jeu (DIP switches)

Le paramètre `DIPSW1` de `rtl/pacman_top.sv` vaut `8'hC9` par défaut :

| Bits | Rôle | Valeurs |
|---|---|---|
| 1-0 | pièces | 00 partie gratuite, 01 1 pièce/1 crédit, 10 1 pièce/2 crédits, 11 2 pièces/1 crédit |
| 3-2 | vies | 00 = 1, 01 = 2, 10 = 3, 11 = 5 |
| 5-4 | vie bonus | 00 = 10 000, 01 = 15 000, 10 = 20 000, 11 = aucune |
| 6 | difficulté | 1 normale, 0 difficile |
| 7 | noms des fantômes | 1 normaux, 0 autres |

Par exemple `8'hC8` = partie gratuite, `8'hCD` = 5 vies.

## 6. Comment c'est fait

| Fichier | Rôle |
|---|---|
| `rtl/pacman_top.sv` | top : PLL, resets, manettes, cœur, vidéo, audio, HDMI |
| `rtl/pll_game.v` | PLL 50 → 24,615 MHz pour le jeu (pixel arcade 6,15 MHz, +0,16 % de l'original) |
| `rtl/pll_hdmi.v` | PLL 50 → 25,2 / 126 MHz (repris de HDMI_Start) |
| `rtl/menu/menu_system.sv` | menu : processeur PicoRV32, RAM 32 Ko, SPI, bus de chargement `dn_*` |
| `rtl/menu/sd_spi.sv` | liaison SPI avec la carte SD (384 kHz à l'initialisation, puis 12 MHz) |
| `rtl/menu/osd_text.sv` | menu en surimpression : texte 40x30, police 8x8 agrandie x2 |
| `rtl/menu/picorv32.v` | processeur RISC-V PicoRV32 (YosysHQ), non modifié |
| `firmware/` | programme du menu en C (carte SD, FAT16/32, écran) ; `fw0..3.hex` = version compilée |
| `tools/make_rom.py` | fabrique les `.rom` à partir de vos zip MAME |
| `rtl/video_rotate_scale.sv` | tampon d'image : rotation et agrandissement en 640x480 |
| `rtl/ps2_pad.sv` | lecture d'une manette DualShock 2 (trame 01 42, 125 kHz, 60 lectures/s) |
| `rtl/board_buttons.sv` | KEY1 : appui court = pièce, appui long = départ |
| `rtl/seg7_diag.sv` | afficheur 7 segments : identifiants des manettes |
| `pacman_core/` | cœur MiSTer non modifié |
| `hdl-util_hdmi/` | cœur HDMI non modifié |
| `sim/` | bancs de test Icarus Verilog |
| `ancien/` | ancien chargement par `.mif` (plus utilisé) |

**Image.** Le jeu sort 224 lignes de 288 pixels pour un écran tourné de 90° dans la borne.
Chaque pixel est écrit dans une mémoire double port (64 Ko, en blocs M9K) déjà remise à la
verticale (224 de large sur 288 de haut), dans le même sens que MiSTer. L'HDMI relit cette
mémoire avec un facteur 5/3 : 288 lignes deviennent 480 (toute la hauteur) et 224 colonnes
deviennent 373, centrées, avec des bandes noires de chaque côté. Le jeu tourne à 60,6 Hz et
l'écran à 60 Hz, d'où une légère déchirure possible de temps en temps.

**Son.** Le son 10 bits du cœur passe dans le domaine HDMI, puis il est envoyé en 48 kHz,
16 bits, sur les deux voies.

**Simulation** (Icarus Verilog), dans `sim/` :

```
iverilog -g2012 -o tb tb_video.sv ../rtl/video_rotate_scale.sv && vvp tb
iverilog -g2012 -o tb tb_ps2.sv ../rtl/ps2_pad.sv && vvp tb
iverilog -g2012 -o tb tb_buttons.sv ../rtl/board_buttons.sv && vvp tb
```

Le menu se simule en entier (processeur, vrai firmware, modèle de carte SD lisant une image
FAT32 ou FAT16, affichage), depuis le dossier `FPGA_PacMan` (Linux : dosfstools, mtools) :

```
python3 sim/make_sd_images.py
iverilog -g2012 -o sim/tb_menu sim/tb_menu.sv sim/sd_card_model.sv rtl/menu/*.sv rtl/menu/picorv32.v
vvp sim/tb_menu +img=sim/sd_fat32.img
vvp sim/tb_menu +img=sim/sd_fat16.img +scen=1
```

Résultats : image 640x480 entière comparée pixel par pixel (0 erreur), trame manette correcte
et manette absente bien détectée, appuis court et long reconnus ; menu : carte SDHC
initialisée, FAT32 avec table de partitions et FAT16 sans table lus, liste triée avec noms
longs et défilement, sous-dossier et retour, ROM de 49 952 octets reçue par le cœur sans
aucune différence, menu rouvert et refermé avec L1 (le jeu en pause entre-temps). Le jeu
complet n'est pas simulé (il faudrait les ROM).

**Modifier le menu.** Le C est dans `firmware/src/`. Il se compile avec LLVM (clang + lld,
gratuit, `winget install LLVM.LLVM`) : `python firmware\build.py` réécrit `firmware/fw*.hex`,
puis Quartus : *Processing > Update Memory Initialization File* et *Start Assembler*.

**Pour un autre cœur (CPS1...).** `menu_system` envoie la ROM par le bus `dn_addr/dn_data/dn_wr`
de MiSTer, avec une adresse sur 27 bits (128 Mo) et une entrée `dn_wait` pour attendre une
SDRAM. Les réglages propres au jeu (dossier, extension, taille maximale) sont en tête de
`firmware/src/main.c`.

## Licences

- `pacman_core/` : MikeJ, Daniel Wallner (T80), Sorgelig, Arnim Laeuger, contributeurs MiSTer.
  Licences de type BSD dans l'en-tête des fichiers : voir `pacman_core/PROVENANCE.txt`.
- `hdl-util_hdmi/` : © 2019 Sameer Puri, MIT ou Apache-2.0.
- `rtl/menu/picorv32.v` : © Claire Xenia Wolf, licence ISC ; police 8x8 de Daniel Hepper,
  domaine public (voir `rtl/menu/PROVENANCE.txt`).
- `rtl/`, `firmware/`, `tools/`, `sim/` : écrits pour ce projet, librement réutilisables.
- Les ROM Pac-Man appartiennent à Bandai Namco : ne diffusez pas les `.rom`.
