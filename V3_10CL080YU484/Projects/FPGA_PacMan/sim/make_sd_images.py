#!/usr/bin/env python3
"""Images de carte SD de test pour tb_menu.sv (Linux : dosfstools, mtools, sfdisk).

  sd_fat32.img : table de partitions MBR + FAT32 (comme une vraie carte SDHC)
  sd_fat16.img : FAT16 sans table de partitions
Contenu : PACMAN/pacman.rom (49 952 octets pseudo-aleatoires), un nom long, un
sous-dossier, des fichiers a ignorer. Ecrit aussi expected.hex (contenu de pacman.rom).
"""
import os
import random
import subprocess

here = os.path.dirname(os.path.abspath(__file__))
tmp = os.path.join(here, "sdtmp")
os.makedirs(tmp, exist_ok=True)
rng = random.Random(1234)
rom = bytes(rng.randrange(256) for _ in range(0xC320))
files = {
    "pacman.rom": rom,
    "Puck Man (Namco) version japonaise.rom": bytes(1000),
    "notes.txt": b"pas une rom",
    "._pacman.rom": b"fichier cache macOS",
}
for n, d in files.items():
    open(os.path.join(tmp, n), "wb").write(d)
with open(os.path.join(here, "expected.hex"), "w") as f:
    for b in rom:
        f.write(f"{b:02x}\n")


def run(*a, **k):
    subprocess.run(a, check=True, **k)


def fill(img, off):
    o = f"{img}@@{off}"
    run("mmd", "-i", o, "::PACMAN")
    run("mmd", "-i", o, "::PACMAN/Hacks")
    run("mmd", "-i", o, "::Autre dossier")
    for n in files:
        run("mcopy", "-i", o, os.path.join(tmp, n), "::PACMAN/" + n)
    run("mcopy", "-i", o, os.path.join(tmp, "pacman.rom"), "::PACMAN/Hacks/Speedup.rom")
    for i in range(30):                                  # assez d'entrees pour defiler
        run("mcopy", "-i", o, os.path.join(tmp, "notes.txt"), f"::PACMAN/jeu{i:02d}.rom")


# FAT32 dans une partition qui commence au secteur 2048
img = os.path.join(here, "sd_fat32.img")
size_mb = 64
with open(img, "wb") as f:
    f.truncate(size_mb * 1024 * 1024)
run("sfdisk", "-q", img, input=b"2048,,c\n")
part_bytes = (size_mb * 1024 * 1024) - 2048 * 512
run("mkfs.fat", "-F", "32", "-s", "1", "-n", "TESTSD", "--offset", "2048", img, str(part_bytes // 1024),
    stdout=subprocess.DEVNULL)
fill(img, 2048 * 512)

# FAT16 sans partition
img16 = os.path.join(here, "sd_fat16.img")
with open(img16, "wb") as f:
    f.truncate(16 * 1024 * 1024)
run("mkfs.fat", "-F", "16", "-n", "TEST16", img16, stdout=subprocess.DEVNULL)
fill(img16, 0)
print("images ecrites")
