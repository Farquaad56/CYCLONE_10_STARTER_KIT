#!/usr/bin/env python3
"""
Fabrique roms/pacman_rom.mif a partir de VOS fichiers ROM Pac-Man (non fournis).

Utilisation (dans le dossier FPGA_PacMan) :
    python tools/make_rom_mif.py  chemin\\vers\\pacman.zip  [puckman.zip ...]
    python tools/make_rom_mif.py  chemin\\vers\\dossier_des_roms

Les fichiers sont reconnus par leur CRC32 (le nom importe peu), dans les zip et les
dossiers donnes. Jeux acceptes (format MAME) :
  - Pac-Man (Midway)   : pacman.zip  (si le zip est "split", donnez aussi puckman.zip)
  - Puck Man (Namco)   : puckman.zip

Le .mif fait 32 Ko et suit la disposition attendue par rtl/rom_loader.sv :
  0000-3FFF programme 16 Ko | 4000-4FFF tuiles 5E | 5000-5FFF sprites 5F
  6000 PROM 1M | 6100 PROM 4A | 6200 PROM 3M | 6300 PROM 7F (32 octets)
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
    "Pac-Man (Midway)": {
        "prog": [(4096, 0xC1E6AB10), (4096, 0x1A6FB2D4), (4096, 0xBCDD1BEB), (4096, 0x817D94E3)],  # 6E 6F 6H 6J
        "5e":   [(4096, 0x0C944964)],
        "5f":   [(4096, 0x958FEDF9)],
    },
    "Puck Man (Namco)": {
        "prog": [(2048, 0xF36E88AB), (2048, 0x618BD9B3), (2048, 0x7D177853), (2048, 0xD3E8914C),
                 (2048, 0x6BF4F625), (2048, 0xA948CE83), (2048, 0xB6289B26), (2048, 0x17A88C13)],
        "5e":   [(2048, 0x2066A0B7), (2048, 0x3591B89D)],
        "5f":   [(2048, 0x9E39323A), (2048, 0x1B1D9096)],
    },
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


def build(found):
    image = bytearray(0x8000)
    missing_proms = [r for r, (_, crc) in PROMS.items() if crc not in found]
    report = []
    for name, parts in SETS.items():
        needed = parts["prog"] + parts["5e"] + parts["5f"]
        if any(crc not in found for _, crc in needed) or missing_proms:
            report.append((name, [f"{c:08X}" for _, c in needed if c not in found] +
                           [f"PROM {r}" for r in missing_proms]))
            continue
        blob = lambda lst: b"".join(found[c][0] for _, c in lst)
        image[0x0000:0x4000] = blob(parts["prog"])
        image[0x4000:0x5000] = blob(parts["5e"])
        image[0x5000:0x6000] = blob(parts["5f"])
        for base, role in ((0x6000, "1m"), (0x6100, "4a"), (0x6200, "3m"), (0x6300, "7f")):
            size, crc = PROMS[role]
            image[base:base + size] = found[crc][0]
        return name, image
    msg = ["Jeu de ROM incomplet ou non reconnu. Fichiers manquants (CRC32) :"]
    for name, miss in report:
        msg.append(f"  {name} : {', '.join(miss)}")
    sys.exit("\n".join(msg))


def write_mif(path, image):
    with open(path, "w", newline="\n") as f:
        f.write("-- Pac-Man : ROM generees par tools/make_rom_mif.py (ne pas distribuer)\n")
        f.write(f"DEPTH = {len(image)};\nWIDTH = 8;\nADDRESS_RADIX = HEX;\nDATA_RADIX = HEX;\n")
        f.write("CONTENT BEGIN\n")
        for a in range(0, len(image), 16):
            f.write(f"  {a:04X} : " + " ".join(f"{b:02X}" for b in image[a:a + 16]) + ";\n")
        f.write("END;\n")


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "roms", "pacman_rom.mif")
    name, image = build(collect(sys.argv[1:]))
    write_mif(out, image)
    print(f"{name} reconnu. Fichier ecrit : {os.path.normpath(out)}")
    print("Recompilez le projet dans Quartus (ou Processing > Update Memory Initialization File,")
    print("puis relancez seulement l'Assembler).")


if __name__ == "__main__":
    main()
