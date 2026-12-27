"""Inspect Full LTO code without executing any target instructions."""
import os
from pathlib import Path
import re
import subprocess as sp
import tempfile
import unittest


class PackedMath(unittest.TestCase):
    def test_full_lto(self):
        root = Path(__file__).resolve().parents[1]
        std = Path(os.environ.get('LML_STD_DIR', root.parent / 'lml-std'))
        with tempfile.TemporaryDirectory() as tmp:
            for suffix, width in [('f', 'ps'), ('', 'pd')]:
                for op in ('exp', 'log'):
                    name = f'lml_{op}4{suffix}'
                    with self.subTest(symbol=name):
                        target = Path(tmp) / name
                        sp.run(['clang', '-target', 'x86_64-unknown-linux-gnu',
                                '-march=x86-64-v3', '-Wno-override-module', '-O3',
                                '-flto=full', '-fuse-ld=lld', '-nostdlib', '-static',
                                f'-Wl,-e,{name},--gc-sections,--lto-O3',
                                *sorted((std / 'math').glob('*.ll')), '-o', target], check=True)
                        asm = sp.check_output(['llvm-objdump', '-d', '--no-show-raw-insn',
                                               f'--disassemble-symbols={name}', target], text=True)
                        self.assertIn(f'<{name}>:', asm)
                        self.assertNotRegex(asm, r'\bcallq?\b')
                        self.assertRegex(asm, rf'\bv(?:mul|add|fmadd\d+){width}\b')
                        if not suffix:
                            self.assertGreaterEqual(len(re.findall(r'\bvfmadd\d+pd\b.*%ymm', asm)), 8)
                        deps = sp.check_output(['llvm-readelf', '-d', target], text=True)
                        self.assertNotIn('NEEDED', deps)


if __name__ == '__main__':
    unittest.main()
