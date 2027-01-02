"""End-to-end regression: real LML link order, not a glob of the cache."""
import json
from pathlib import Path
import platform
import subprocess as sp
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(sys.platform == 'linux' and platform.machine() == 'x86_64',
                     'executes Linux x64 binaries')
class Unwind(unittest.TestCase):
    def test_link(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / 'lml.json').write_text(json.dumps({
                'name': 'probe', 'version': '0.0.1', 'platforms': ['linux'],
                'sources': ['a.ll', 'b.ll'],
                'targets': {'linux': {'entry': '_start', 'out': 'probe'}}}))
            (root / 'a.ll').write_text('''declare i64 @answer()
define void @_start() nounwind alignstack(16) {
  %r = call i64 @answer()
  call void asm sideeffect "syscall", "{rax},{rdi},~{rcx},~{r11},~{memory}"(i64 60, i64 %r)
  unreachable
}
''')
            (root / 'b.ll').write_text('''define i64 @answer() noinline uwtable(sync) {
  call void asm sideeffect "", ""()
  ret i64 0
}
''')
            exe = root / 'build/control'
            command = [ROOT / 'build/lml', 'build', '--opt', 'O3', '-o', 'build/control', '--lto']
            sp.run([*command, 'full'], cwd=root, check=True)
            stamp = root / 'build/control.link.stamp'
            original = exe.read_bytes(), stamp.read_bytes()
            tool = [sys.executable, ROOT / 'tools/unwind.py', exe]
            sp.run(tool, cwd=root, check=True)
            self.assertEqual(original, (exe.read_bytes(), stamp.read_bytes()))
            diag = root / 'build/unwind/control'
            sp.run([diag], check=True, timeout=5)
            self.assertIn('.eh_frame', sp.check_output(['llvm-readelf', '-S', diag], text=True))
            symbols = sp.check_output(['llvm-nm', diag], text=True)
            self.assertIn('_start', symbols)
            self.assertIn('answer', symbols)
            self.assertGreaterEqual(sp.check_output(['llvm-dwarfdump', '--eh-frame', diag],
                                                    text=True).count(' FDE '), 2)
            sp.run([*command, 'thin'], cwd=root, check=True)
            self.assertNotEqual(sp.run(tool, cwd=root).returncode, 0)
            long_name = 'a' * 220
            long_exe = root / 'build' / long_name
            sp.run([ROOT / 'build/lml', 'build', '--opt', 'O3', '-o', f'build/{long_name}',
                    '--lto', 'full'], cwd=root, check=True)
            self.assertFalse(long_exe.with_name(long_name + '.link.stamp').exists())
            sp.run([sys.executable, ROOT / 'tools/unwind.py', long_exe], cwd=root, check=True)
            sp.run([root / 'build/unwind' / long_name], check=True, timeout=5)


if __name__ == '__main__':
    unittest.main()
