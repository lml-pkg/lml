"""Exercise LLVM-generated calls, not explicit references to C memory functions."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
LML = ROOT / 'build' / ('lml.exe' if os.name == 'nt' else 'lml')
# Match the standard library candidates used by bootstrap.
CANDIDATES = [ROOT.parent / 'lml-std', ROOT.parent / 'std', ROOT / 'build/std']
if os.getenv('LML_STD_DIR'):
    CANDIDATES.insert(0, Path(os.environ['LML_STD_DIR']))
STD = next(path for path in CANDIDATES if (path / 'core/core.ll').is_file())

TRANSFER = '''
declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1 immarg)
declare void @llvm.memmove.p0.p0.i64(ptr, ptr, i64, i1 immarg)
declare void @llvm.memset.p0.i64(ptr, i8, i64, i1 immarg)

define dso_local void @transfer(ptr %dst, ptr %src, i64 %n) noinline nounwind {
entry:
  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %src, i64 %n, i1 false)
  %p = getelementptr i8, ptr %dst, i64 1
  call void @llvm.memmove.p0.p0.i64(ptr %p, ptr %dst, i64 %n, i1 false)
  call void @llvm.memset.p0.i64(ptr %src, i8 7, i64 %n, i1 false)
  ret void
}
'''

APP = '''
@length = internal global i64 257
@a = internal global [259 x i8] zeroinitializer
@b = internal global [257 x i8] zeroinitializer

define dso_local i32 @main() nounwind {
entry:
  %n = load volatile i64, ptr @length
  store i8 42, ptr getelementptr (i8, ptr @b, i64 256)
  call void @transfer(ptr @a, ptr @b, i64 %n)
  %last = load i8, ptr getelementptr (i8, ptr @a, i64 257)
  %guard = load i8, ptr getelementptr (i8, ptr @a, i64 258)
  %ok = icmp eq i8 %last, 42
  %safe = icmp eq i8 %guard, 0
  %both = and i1 %ok, %safe
  %source = load i8, ptr @b
  %filled = icmp eq i8 %source, 7
  %all = and i1 %both, %filled
  %rc = select i1 %all, i32 0, i32 1
  ret i32 %rc
}
'''


def run(*args, **kwargs):
    return subprocess.check_output(args, timeout=90, text=True, **kwargs)


class Libcalls(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name)

    def native_fixture(self, sources):
        # Use the actual CLI, including its separate Mach-O linker path.
        host, entry = {'linux': ('linux', '_start'), 'win32': ('windows', 'mainCRTStartup'),
                       'darwin': ('macos', 'main')}[sys.platform]
        exe = self.path / ('probe.exe' if os.name == 'nt' else 'probe')
        transfer = 'declare void @transfer(ptr, ptr, i64)\n' if sources else TRANSFER
        app = transfer + APP
        if host != 'macos':
            app += f'''
declare void @lml_exit(i32)
define dso_local void @{entry}() nounwind alignstack(16) {{
entry:
  %rc = call i32 @main()
  call void @lml_exit(i32 %rc)
  unreachable
}}
'''
        shutil.copytree(STD / 'core', self.path / 'core')
        (self.path / 'app.ll').write_text(app)
        manifest = {'name': 'probe', 'version': '0.0.1', 'platforms': [host],
                    'sources': ['app.ll', *sources], 'dependencies': {'lml/core': 'path:core'},
                    'targets': {host: {'entry': entry, 'out': exe.name}}}
        (self.path / 'lml.json').write_text(json.dumps(manifest))
        return host, exe

    def test_full_length_output_names(self):
        # Neither the driver's own suffixes nor the linker's private suffix
        # should limit the final file name. Keep the two link stamps distinct.
        run(LML, 'init', 'long-output', cwd=self.path)
        root = self.path / 'long-output'
        suffix = '.exe' if os.name == 'nt' else ''
        names = ['x' * (254 - len(suffix)) + last + suffix for last in 'ab']
        for name in names:
            run(LML, 'build', '-o', 'bin/' + name, cwd=root)
            self.assertTrue((root / 'bin' / name).is_file())
        for name in names:
            log = run(LML, 'build', '-o', 'bin/' + name, cwd=root)
            self.assertIn('up-to-date', log)
        self.assertEqual(len(list((root / 'bin').glob('*.link.stamp'))), 2)
        self.assertEqual(len(list((root / 'bin').iterdir())), 4)

    def test_timestamp_order_across_epoch(self):
        # Distinguish a missing timestamp from Unix epoch, and keep signed
        # seconds ordered even when the object crosses the epoch boundary.
        _, exe = self.native_fixture([])
        build = [LML, 'build', '--opt', 'O0', '-j', '2']
        run(*build, cwd=self.path)
        source = self.path / 'app.ll'
        obj, = (self.path / 'build/obj').rglob('app_*')
        for src_time, obj_time in [(-1_000_000_000, 0), (0, 0), (0, -1_000_000_000), (100, 0)]:
            with self.subTest(src=src_time, obj=obj_time):
                for path, ns in ((source, src_time), (obj, obj_time)):
                    os.utime(path, ns=(ns, ns))
                    if path.stat().st_mtime_ns != ns:
                        self.skipTest('filesystem cannot preserve the requested timestamp')
                log = run(*build, cwd=self.path)
                self.assertEqual('[cc]' in log, src_time > obj_time, log)
        run(exe, cwd=self.path)

    def test_parallel_recovery(self):
        # More jobs than slots; a failed child must be attributed to its own
        # source. Drain the other jobs and remove temporary files on return.
        sources = [f'part {i}.ll' for i in range(6)]
        _, exe = self.native_fixture(sources)
        for i, name in enumerate(sources):
            (self.path / name).write_text(f'define i32 @part{i}() {{ ret i32 {i} }}\n')
        transfer = self.path / sources[2]
        transfer.write_text(TRANSFER.replace('ret void', 'ret i32 1'))
        build = [LML, 'build', '--opt', 'O0', '-j', '2']
        failed = subprocess.run(build, cwd=self.path, text=True, capture_output=True, timeout=90)
        self.assertNotEqual(failed.returncode, 0)
        self.assertRegex(failed.stderr + failed.stdout, r'lml: compile failed: .*part 2[.]ll')
        self.assertFalse(exe.exists())
        self.assertFalse(list(self.path.rglob('*.tmp.*')))
        transfer.write_text(TRANSFER)
        run(*build, cwd=self.path)
        run(exe, cwd=self.path)
        run(LML, 'build', '--opt', 'O0', '-j', '1', '--rebuild', cwd=self.path)
        run(exe, cwd=self.path)

    def test_native(self):
        host, exe = self.native_fixture([])
        for mode in ('full', 'thin'):
            with self.subTest(mode=mode):
                run(LML, 'build', '--opt', 'O3', '--lto', mode, '--rebuild', cwd=self.path)
                run(exe, cwd=self.path)
                if host == 'macos':
                    libs = run('otool', '-L', exe).splitlines()[1:]
                    self.assertEqual([line.split()[0] for line in libs], ['/usr/lib/libSystem.B.dylib'])
                    self.assertNotRegex(run('nm', '-u', exe), r'\b_mem(?:cpy|move|set)\b')
                elif host == 'windows':
                    imports = run('llvm-readobj', '--coff-imports', exe)
                    self.assertEqual(set(re.findall(r'^\s*name: (\S+)', imports.lower(), re.M)),
                                     {'kernel32.dll'})
                else:
                    self.assertRegex(run('llvm-readobj', '--needed-libs', exe), r'NeededLibraries \[\s*\]')
                    self.assertNotIn('PT_INTERP', run('llvm-readobj', '--program-headers', exe))

    @unittest.skipUnless(sys.platform == 'linux', 'requires both ELF and COFF LLD drivers')
    def test_archive(self):
        # Isolate the runtime leaves. No explicit reference, whole-archive or
        # --undefined option may force their extraction before LTO.
        p = self.path
        (p / 'probe.ll').write_text(TRANSFER)
        run('llvm-extract', '--func=memset', '--func=memcpy', '--func=memmove',
            STD / 'core/core.ll', '-o', p / 'runtime.bc')
        for abi in ('unknown-linux-gnu', 'pc-windows-msvc'):
            for arch in ('x86_64', 'aarch64'):
                for mode in ('full', 'thin'):
                    with self.subTest(abi=abi, arch=arch, mode=mode):
                        self.archive(f'{arch}-{abi}', mode)

    def archive(self, target, mode):
        p = self.path
        for src, out in [('probe.ll', 'probe.o'), ('runtime.bc', 'runtime.o')]:
            run('clang', '-target', target, '-Wno-override-module', '-O3', f'-flto={mode}',
                '-c', src, '-o', out, cwd=p)
        self.assertNotRegex(run('llvm-nm', '--undefined-only', 'probe.o', cwd=p),
                            r'\bmem(?:cpy|move|set)\b')
        run('llvm-ar', 'rcs', 'runtime.a', 'runtime.o', cwd=p)
        if 'windows' in target:
            link = ['lld-link', '/nodefaultlib', '/entry:transfer', '/subsystem:console',
                    '/out:probe.exe', '/map:probe.map', 'probe.o']
        else:
            link = ['ld.lld', '-static', '-e', 'transfer', '-Map=probe.map', '-o', 'probe', 'probe.o']
        missing = subprocess.run(link, cwd=p, capture_output=True, text=True, timeout=30)
        self.assertNotEqual(missing.returncode, 0)
        for symbol in ('memcpy', 'memmove', 'memset'):
            self.assertIn(symbol, missing.stderr)
        run(*link, 'runtime.a', cwd=p)
        symbols = (p / 'probe.map').read_text()
        for symbol in ('memcpy', 'memmove', 'memset'):
            self.assertRegex(symbols, rf'\s{symbol}(?:\s|$)')


if __name__ == '__main__':
    unittest.main()
