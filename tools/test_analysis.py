"""Black-box tests for native cross-module analysis and shared declarations."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

LML = Path(__file__).resolve().parents[1] / 'build' / ('lml.exe' if os.name == 'nt' else 'lml')
BEGIN = b'; lml:begin shared\n'
END = b'; lml:end shared\n'


class Analysis(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.app = self.root / 'app.ll'
        pkg = self.root / 'pkg'
        pkg.mkdir()
        self.dep = pkg / 'lib.ll'
        self.dep.write_text('define i32 @make(ptr captures(none) %p, i32 %mode) { ret i32 %mode }\n')
        self.app.write_text('declare i32 @make(ptr, i32)\n')
        self.manifest = {'name': 'fixture', 'version': '0.0.1',
                         'platforms': ['linux', 'windows', 'macos'], 'sources': ['app.ll'],
                         'dependencies': {'fixture/lib': 'path:pkg'}}
        (pkg / 'lml-pkg.json').write_text(json.dumps({**self.manifest, 'name': 'fixture/lib',
                                                      'sources': ['lib.ll'], 'dependencies': {}}))
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))

    def cli(self, *args, status=0):
        result = subprocess.run([LML, *args], cwd=self.root, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, timeout=20)
        self.assertEqual(result.returncode, status, result.stdout)
        return result.stdout

    def test_signatures(self):
        self.cli('lint', '--abi')
        for signature in ('i32 @make(ptr)', 'i32 @make(ptr, i64)', 'i64 @make(ptr, i32)',
                          'fastcc i32 @make(ptr, i32)', 'i32 @make(ptr, i32, ...)',
                          'i32 @make(ptr, i32 signext)'):
            with self.subTest(signature=signature):
                self.app.write_text(f'declare {signature}\n')
                result = self.cli('lint', '--abi', status=1)
                self.assertIn('@make', result)
                self.assertIn('app.ll', result)
                self.assertIn('lib.ll', result)
        self.assertIn('@make', self.cli('decls'))  # old dep-only output still works
        self.cli('lint', '--abi', '-o', 'bad.ll', status=1)
        self.assertFalse((self.root / 'bad.ll').exists())

    def test_layout_and_alias(self):
        self.dep.write_text('%Pair = type { i32, i64 }\ndefine void @use(%Pair %x) { ret void }\n')
        self.app.write_text('%Alias = type { i32, i64 }\ndeclare void @use(%Alias)\n')
        self.cli('lint', '--abi')
        self.app.write_text('%Pair = type { i32, i32 }\n')
        self.assertIn('%Pair', self.cli('lint', '--abi', status=1))

    def test_target_filter(self):
        (self.root / 'windows.ll').write_text('declare i32 @make(ptr)\n')
        self.manifest['targets'] = {'windows': {'sources': ['windows.ll']}}
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))
        self.cli('lint', '--abi', '--target', 'linux-x64')
        self.assertIn('windows.ll', self.cli('lint', '--abi', '--target', 'windows-arm64', status=1))

    def test_duplicate_labels(self):
        self.app.write_text('''define internal i32 @a(i32 %x) {
entry:
  br label %yes
yes:
  %v = add i32 %x, 1
  ret i32 %v
}
define private i32 @b(i32 %y) {
start:
  br label %ok ; comment
ok:
  %r = add i32 %y, 1
  ret i32 %r
}
define internal i32 @c(i32 %x) {
entry:
  br label %yes
yes:
  %v = add i32 %x, 2
  ret i32 %v
}
''')
        output = self.cli('lint', '--duplicates')
        self.assertIn('@a', output)
        self.assertIn('@b', output)
        self.assertNotIn('@c', output)
        self.assertNotIn('duplicate body', self.cli('lint'))

    def test_distinct_types(self):
        self.app.write_text("""%A = type { i32 }
%B = type { i64 }
define void @f(ptr %p) { store %A zeroinitializer, ptr %p ret void }
define void @g(ptr %p) { store %B zeroinitializer, ptr %p ret void }
""")
        self.assertNotIn('duplicate body', self.cli('lint', '--duplicates'))

    def test_sync(self):
        canonical = b'%Pair = type { i32, i64 }'
        (self.root / 'lml.shared.ll').write_bytes(canonical)
        prefix = b'; keep\r\n' + BEGIN
        suffix = END + b'; no trailing newline'
        stale = prefix + b'; old\n' + suffix
        self.app.write_bytes(stale)
        self.cli('decls', '--check', status=1)
        self.assertEqual(stale, self.app.read_bytes())
        self.cli('decls', '--sync', 'app.ll')
        self.assertEqual(prefix + canonical + b'\n' + suffix, self.app.read_bytes())
        before = self.app.stat().st_mtime_ns
        self.cli('decls', '--sync')
        self.cli('decls', '--check')
        self.assertEqual(before, self.app.stat().st_mtime_ns)

    def test_marker_preflight(self):
        (self.root / 'lml.shared.ll').write_bytes(b'%T = type { i32 }\n')
        self.app.write_bytes(BEGIN + END)
        for malformed in (END, BEGIN, BEGIN + BEGIN + END, (BEGIN + END) * 2, b'\x00'):
            with self.subTest(malformed=malformed):
                self.dep.write_bytes(malformed)
                self.cli('decls', '--sync', status=1)
                self.assertEqual(BEGIN + END, self.app.read_bytes())
                self.assertEqual(malformed, self.dep.read_bytes())


if __name__ == '__main__':
    unittest.main()
