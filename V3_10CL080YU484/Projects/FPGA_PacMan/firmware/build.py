#!/usr/bin/env python3
"""Compile le firmware du menu et fabrique firmware/fw0.hex ... fw3.hex.

Necessite clang et ld.lld (LLVM, gratuit : https://github.com/llvm/llvm-project/releases,
ou "winget install LLVM.LLVM" sous Windows). Aucun autre outil RISC-V n'est utile.

    python firmware/build.py

Les 4 fichiers .hex (un par octet des mots de 32 bits) initialisent la RAM du processeur
dans rtl/menu/menu_system.sv. Ils sont deja fournis : ne recompilez que si vous modifiez
le C. Ensuite, dans Quartus : Processing > Update Memory Initialization File, puis
Start Assembler (ou une compilation complete).
"""
import os
import shutil
import subprocess
import sys

here = os.path.dirname(os.path.abspath(__file__))
src = os.path.join(here, "src")
out = os.path.join(here, "build")
RAM_BYTES = 32 * 1024


def tool(names):
    for n in names:
        p = shutil.which(n)
        if p:
            return p
    sys.exit(f"Introuvable : {names[0]} (installez LLVM)")


def main():
    os.makedirs(out, exist_ok=True)
    clang = tool(["clang"])
    objcopy = tool(["llvm-objcopy", "llvm-objcopy-18", "llvm-objcopy-17", "llvm-objcopy-19"])
    elf = os.path.join(out, "firmware.elf")
    binf = os.path.join(out, "firmware.bin")
    sources = [os.path.join(src, f) for f in ("start.S", "main.c", "sd.c", "fat.c")]
    cmd = [clang, "--target=riscv32-unknown-elf", "-march=rv32imc", "-mabi=ilp32",
           "-Os", "-ffreestanding", "-fno-builtin", "-nostdlib", "-fuse-ld=lld",
           "-mno-relax", "-Wall", "-Wextra", "-Wno-unused-parameter",
           "-T", os.path.join(src, "link.ld"), "-Wl,--gc-sections",
           "-ffunction-sections", "-fdata-sections", "-o", elf] + sources
    subprocess.run(cmd, check=True)
    subprocess.run([objcopy, "-O", "binary", elf, binf], check=True)
    data = open(binf, "rb").read()
    if len(data) > RAM_BYTES:
        sys.exit("Firmware trop gros")
    data = data + bytes(RAM_BYTES - len(data))
    for lane in range(4):
        with open(os.path.join(here, f"fw{lane}.hex"), "w", newline="\n") as f:
            for i in range(lane, RAM_BYTES, 4):
                f.write(f"{data[i]:02x}\n")
    print(f"Firmware : {os.path.getsize(binf)} octets sur {RAM_BYTES} (+ variables et pile)")


if __name__ == "__main__":
    main()
