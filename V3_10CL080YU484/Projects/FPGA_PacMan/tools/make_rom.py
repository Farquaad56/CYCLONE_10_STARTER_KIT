#!/usr/bin/env python3
"""
Fabrique les fichiers .rom du menu SD a partir de VOS fichiers ROM Pac-Man (non fournis).

Utilisation (dans le dossier FPGA_PacMan) :
    python tools/make_rom.py  E:\\PACMAN  chemin\\vers\\pacman.zip  [puckman.zip ...]

Le premier argument est le dossier de sortie (par exemple le dossier PACMAN de la carte SD).
Les fichiers suivants sont vos zip MAME ou des dossiers : les ROM y sont reconnues par leur
CRC32 (le nom importe peu). Un fichier .rom est ecrit pour chaque jeu complet trouve :
  - pacman.rom   : Pac-Man (Midway)  (pacman.zip ; s'il est "split", donnez aussi puckman.zip)
  - puckman.rom  : Puck Man (Namco)  (puckman.zip)

Un .rom fait 49 952 octets (0xC320) : c'est le flux que le menu envoie au coeur, octet par
octet, a partir de l'adresse 0, dans la disposition du fichier .mra de MiSTer :
  0000-3FFF programme 16 Ko | 4000-7FFF copie du programme | 8000 tuiles 5E | 9000 sprites 5F
  A000-BFFF inutilise (zeros) | C000 PROM 1M | C100 PROM 4A | C200 PROM 3M | C300 PROM 7F
"""
import os
import sys
import zipfile
import zlib

# role -> (taille, CRC32) ; CRC repris des fichiers .mra de MiSTer
PROMS = {
    "1m": (256, 0xA9CC86BF),
    "4a": (256, 0x3EB3A8E4),
    "3m": (256, 0x77245B66),
    "7f": (32,  0x2FC650BD),
}
SETS = {
    "pacman.rom": ("Pac-Man (Midway)", {
        "prog": [(4096, 0xC1E6AB10), (4096, 0x1A6FB2D4), (4096, 0xBCDD1BEB), (4096, 0x817D94E3)],  # 6E 6F 6H 6J
        "5e":   [(4096, 0x0C944964)],
        "5f":   [(4096, 0x958FEDF9)],
    }),
    "puckman.rom": ("Puck Man (Namco)", {
        "prog": [(2048, 0xF36E88AB), (2048, 0x618BD9B3), (2048, 0x7D177853), (2048, 0xD3E8914C),
                 (2048, 0x6BF4F625), (2048, 0xA948CE83), (2048, 0xB6289B26), (2048, 0x17A88C13)],
        "5e":   [(2048, 0x2066A0B7), (2048, 0x3591B89D)],
        "5f":   [(2048, 0x9E39323A), (2048, 0x1B1D9096)],
    }),
}


def collect(paths):
    """Retourne {crc: (donnees, origine)} pour tous les fichiers trouves."""
    found = {}

    def add(data, origin):
        found.setdefault(zlib.crc32(data) & 0xFFFFFFFF, (data, origin))

    for p in paths:
        if os.path.isdir(p):
            for root, _, files in os.walk(p):
                for f in files:
                    full = os.path.join(root, f)
                    if f.lower().endswith(".zip"):
                        collect_zip(full, add)
                    elif os.path.getsize(full) <= 65536:
                        with open(full, "rb") as fh:
                            add(fh.read(), full)
        elif p.lower().endswith(".zip"):
            collect_zip(p, add)
        elif os.path.isfile(p):
            with open(p, "rb") as fh:
                add(fh.read(), p)
        else:
            sys.exit(f"Introuvable : {p}")
    return found


def collect_zip(path, add):
    with zipfile.ZipFile(path) as z:
        for info in z.infolist():
            if not info.is_dir() and info.file_size <= 65536:
                add(z.read(info), f"{os.path.basename(path)}:{info.filename}")


def build(parts, found):
    blob = lambda lst: b"".join(found[c][0] for _, c in lst)
    image = bytearray(0xC320)
    image[0x0000:0x4000] = blob(parts["prog"])
    image[0x4000:0x8000] = blob(parts["prog"])
    image[0x8000:0x9000] = blob(parts["5e"])
    image[0x9000:0xA000] = blob(parts["5f"])
    for base, role in ((0xC000, "1m"), (0xC100, "4a"), (0xC200, "3m"), (0xC300, "7f")):
        size, crc = PROMS[role]
        image[base:base + size] = found[crc][0]
    return image


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    out_dir = sys.argv[1]
    if not os.path.isdir(out_dir):
        sys.exit(f"Le dossier de sortie n'existe pas : {out_dir}")
    found = collect(sys.argv[2:])
    missing_proms = [r for r, (_, crc) in PROMS.items() if crc not in found]
    written, report = 0, []
    for fname, (name, parts) in SETS.items():
        needed = parts["prog"] + parts["5e"] + parts["5f"]
        miss = [f"{c:08X}" for _, c in needed if c not in found] + [f"PROM {r}" for r in missing_proms]
        if miss:
            report.append(f"  {name} : {', '.join(miss)}")
            continue
        path = os.path.join(out_dir, fname)
        with open(path, "wb") as f:
            f.write(build(parts, found))
        print(f"{name} reconnu : {path}")
        written += 1
    if not written:
        sys.exit("Aucun jeu complet. Fichiers manquants (CRC32) :\n" + "\n".join(report))
    print("Copiez ces fichiers dans le dossier PACMAN de la carte SD (FAT32). Ne les partagez pas.")


if __name__ == "__main__":
    main()
