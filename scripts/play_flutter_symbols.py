"""Build a Play Console symbols ZIP for the exact Flutter engine in an AAB.

Requires pyelftools. Accepts original Flutter SDK symbols.zip files as inputs.
No uploads. Only matching ELF files are included.
"""
import argparse
import io
import os
from pathlib import Path
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED

from elftools.elf.elffile import ELFFile


def identity(data, *, debug=False):
    elf = ELFFile(io.BytesIO(data))
    ids = {note["n_desc"] for section in elf.iter_sections()
           if section["sh_type"] == "SHT_NOTE" for note in section.iter_notes()
           if note["n_type"] == "NT_GNU_BUILD_ID"}
    if len(ids) != 1 or not all(ids):
        raise ValueError("O identificador da biblioteca está ausente ou é ambíguo.")
    if debug and not (elf.has_section(".symtab") and elf.has_section(".debug_info")):
        raise ValueError("Símbolos de depuração ausentes.")
    return elf["e_machine"], ids.pop()


def make_symbols(bundle, cache, target):
    archives = {"arm64-v8a": ("arm64.zip", "EM_AARCH64"),
                "x86_64": ("x64.zip", "EM_X86_64")}
    if target.exists():
        raise FileExistsError(target)
    with ZipFile(bundle) as aab, tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        abis = {p.split("/")[2] for p in aab.namelist()
                if p.startswith("base/lib/") and p.endswith("/libflutter.so")}
        if abis != set(archives):
            raise ValueError(f"Confira as arquiteturas do AAB {abis}")
        package = Path(tmp) / "symbols.zip"
        with ZipFile(package, "x", compression=ZIP_DEFLATED, compresslevel=4) as out:
            for abi, (source, machine) in archives.items():
                name = f"{abi}/libflutter.so"
                expected = identity(aab.read("base/lib/" + name))
                with ZipFile(cache / source) as original:
                    data = original.read("libflutter.so")
                if expected[0] != machine or identity(data, debug=True) != expected:
                    raise ValueError(f"Símbolos incompatíveis com o AAB em {abi}")
                print(name, expected[1])
                out.writestr(name, data)
                del data
        with ZipFile(package) as check:
            if check.testzip() is not None:
                raise ValueError("ZIP danificado.")
        os.rename(package, target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("aab", type=Path)
    parser.add_argument("cache", type=Path, help="Diretório com arm64.zip e x64.zip do motor")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    make_symbols(args.aab, args.cache, args.output)
