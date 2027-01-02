#!/usr/bin/env python3
"""Relink a fresh local Linux x64 LML Full LTO build for perf DWARF."""
import argparse
from pathlib import Path
import re
import shlex
import subprocess as sp
import tempfile


def cli_hash64(data: bytes) -> int:
    h = 0xcbf29ce484222325
    mask = 0xffffffffffffffff
    for b in data:
        h = ((h ^ b) * 0x100000001b3) & mask
    h = ((h ^ (h >> 30)) * 0xbf58476d1ce4e5b9) & mask
    h = ((h ^ (h >> 27)) * 0x94d049bb133111eb) & mask
    return (h ^ (h >> 31)) & mask


def stamp_path(exe: Path) -> Path:
    suffix = '.link.stamp'
    leaf = exe.name + suffix
    raw = leaf.encode()
    if len(raw) > 224:
        leaf = f'.lml-{cli_hash64(raw):016X}{suffix}'
    return exe.with_name(leaf)


def inputs(exe):
    # Only consume the ordered objects of this link. A cache glob would also
    # pick up unrelated tests, dependencies, architectures and older builds.
    data = stamp_path(exe).read_bytes()
    header, _, rest = data[16:].partition(b'bcs:\n')
    objects, _, digest = rest.partition(b'libs:\n')
    fields = header.split(b'\0')
    if (not exe.is_file() or not header.startswith(b'lml-link-v2\n') or
            len(fields) != 11 or fields[2:4] != [b'x86_64-unknown-linux-gnu', b'x86_64'] or
            not re.fullmatch(rb'1\n4\n0\n0\n0\n0\n(native|x86-64-v3)?', fields[4]) or
            fields[5] or fields[7:9] != [b'', b''] or fields[9] != bytes(exe) or
            not re.fullmatch(rb'[a-zA-Z_][a-zA-Z0-9_]*', fields[6]) or
            not re.fullmatch(rb'[0-9A-F]{16}', digest) or not objects.endswith(b'\0')):
        raise SystemExit('Expected a local unprofiled Linux x64 LML v2 O3 Full LTO link without libraries')
    paths = [Path(p.decode()) for p in objects[:-1].split(b'\0')]
    if not all(p.is_absolute() and p.suffix == '.bc' and p.is_file() for p in paths):
        raise SystemExit('Missing or invalid bitcode inputs; rebuild first')
    return paths, fields[4].split(b'\n')[-1].decode(), fields[6].decode()


def relink(exe):
    paths, cpu, entry = inputs(exe)
    dest = exe.parent / 'unwind' / exe.name
    dest.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        work = Path(tmp)
        flags = shlex.split(sp.check_output(['llvm-config', '--cxxflags', '--ldflags', '--libs',
                                             'bitreader', 'bitwriter', 'core', '--system-libs'], text=True))
        helper = work / 'rewrite'
        sp.run(['clang++', Path(__file__).with_suffix('.cpp'), '-o', helper, *flags], check=True)
        sp.run([helper, *paths], cwd=work, check=True)
        target = work / 'program'
        sp.run(['ld.lld', '--fatal-warnings', '-static', '--gc-sections', '--icf=safe',
                '-z', 'separate-code', '--build-id=none', '--lto-O3',
                *([f'-plugin-opt=mcpu={cpu}'] if cpu else []),
                '-e', entry, '-o', target, *(work / f'{n+1}.bc' for n in range(len(paths)))], check=True)
        elf = sp.check_output(['llvm-readelf', '-SWd', target], text=True)
        if 'NEEDED' in elf or '.symtab ' not in elf or '.eh_frame ' not in elf:
            raise SystemExit('Expected Zero-CRT ELF with symbols and unwind tables')
        target.replace(dest)
    return dest


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('executable', type=Path, help='fresh lml build output, not a copy')
    print(relink(parser.parse_args().executable.resolve()))
