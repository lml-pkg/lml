"""Windows driver regressions, using disposable projects without network access."""
import ctypes
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


CLI = Path(__file__).resolve().parents[1] / 'build' / 'lml.exe'


def probe_console():
    # Only run in the disposable console created by WindowsConsole. No init
    # or other CLI command may precede the first code-page measurement.
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    original = kernel.GetConsoleOutputCP()
    if not original:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        if not kernel.SetConsoleOutputCP(437):
            raise ctypes.WinError(ctypes.get_last_error())
        for command, expected in [('version', 0), ('build', 1)]:
            before = kernel.GetConsoleOutputCP()
            if before != 437:
                raise AssertionError(f'unexpected console baseline: {before}')
            # The probe itself is captured for diagnostics. Connect the CLI
            # to the new console, not those pipes, to exercise console writes.
            with open('CONOUT$', 'wb', buffering=0) as output:
                result = subprocess.run([CLI, command], stdout=output, stderr=output,
                                        stdin=subprocess.DEVNULL, timeout=30)
            after = kernel.GetConsoleOutputCP()
            if after != before or result.returncode != expected:
                raise AssertionError(
                    f'{command}: CP {before} -> {after}, exit {result.returncode}')
    finally:
        if not kernel.SetConsoleOutputCP(original):
            raise ctypes.WinError(ctypes.get_last_error())


@unittest.skipUnless(sys.platform == 'win32', 'requires Windows')
class WindowsConsole(unittest.TestCase):
    def test_console_code_page(self):
        # Do not change the developer's console or depend on CI having one.
        with tempfile.TemporaryDirectory() as root:
            result = subprocess.run(
                [sys.executable, Path(__file__).resolve(), '--probe-console'],
                cwd=root, creationflags=subprocess.CREATE_NEW_CONSOLE,
                capture_output=True, timeout=90)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_no_console_setter_import(self):
        imports = subprocess.check_output(['llvm-readobj', '--coff-imports', CLI])
        self.assertNotIn(b'SetConsoleOutputCP', imports)


@unittest.skipUnless(sys.platform == 'win32', 'requires Windows and the SDK')
class WindowsDriver(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix='lml 한글 ')
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.project = self.root / 'demo'
        self.cli('init', 'demo', cwd=self.root)

    def cli(self, *args, exe=CLI, cwd=None, status=0, env=None):
        p = subprocess.run([exe, *args], cwd=cwd or self.project, env=env,
                           capture_output=True, timeout=120)
        self.assertEqual(p.returncode, status, (p.stdout[-500:], p.stderr[-800:]))
        return p

    def test_sdk(self):
        env = dict(os.environ, LML_WINSDK_DIR=str(self.root / 'missing'))
        bad = self.cli('build', status=1, env=env)
        self.assertIn(b'SDK', bad.stderr)
        relative = dict(os.environ, LML_WINSDK_DIR='.')
        self.assertIn(b'SDK', self.cli('build', status=1, env=relative).stderr)
        self.cli('build')

    def test_deep_project(self):
        # The working directory fits CreateProcessW; object names, the test
        # runner and temporary sibling names exceed the old MAX_PATH limit.
        nested = self.root / ('a' * max(1, 233 - len(str(self.root))))
        nested.mkdir()
        self.cli('init', 'deep', cwd=nested)
        self.project = nested / 'deep'
        self.cli('build')
        self.cli('test')
        self.cli('clean')
        self.assertFalse((self.project / 'build').exists())

    def test_response_file(self):
        path = self.project / 'lml.json'
        manifest = json.loads(path.read_text(encoding='utf-8'))
        for i in range(380):
            rel = f'src/extra_linker_input_file_{i}.ll'
            (self.project / rel).write_text(
                f'define i32 @extra_{i}() nounwind {{ ret i32 {i} }}\n', encoding='ascii')
            manifest['sources'].append(rel)
        path.write_text(json.dumps(manifest), encoding='utf-8')
        self.cli('build', '-j', '4')
        objects = list((self.project / 'build').rglob('*.bc'))
        self.assertGreater(sum(len(str(p)) + 1 for p in objects), 32767)
        self.assertTrue((self.project / 'build/demo.exe').is_file())
        self.assertFalse(list(self.project.rglob('*.rsp')))
        manifest['winLibs'].append('intentionally-missing.lib')
        path.write_text(json.dumps(manifest), encoding='utf-8')
        self.cli('build', status=1)
        self.assertFalse(list(self.project.rglob('*.rsp')))

    def test_self_rebuild(self):
        host = self.project / 'build' / 'demo.exe'
        host.parent.mkdir()
        shutil.copyfile(CLI, host)
        version = self.cli('version', exe=host).stdout
        cross = 'windows-x64' if b'aarch64' in version else 'windows-arm64'
        refused = self.cli('build', '--target', cross, exe=host, status=1)
        self.assertIn(b'--out', refused.stderr)
        self.assertEqual(host.read_bytes(), CLI.read_bytes())
        self.cli('build', '--target', cross, '--out', 'build/other.exe', exe=host)
        self.assertEqual(self.cli('version', exe=host).stdout, version)
        previous = host.with_name('demo.exe.lml-previous')
        previous.write_bytes(b'unrelated')
        # A marker copied from a different image is not proof of ownership.
        with open(str(previous) + ':lml-rebuild', 'wb') as marker:
            marker.write(b'\xff' * 8)
        self.cli('version', exe=host)
        self.assertEqual(previous.read_bytes(), b'unrelated')
        self.cli('build', exe=host, status=1)
        self.assertEqual(previous.read_bytes(), b'unrelated')
        self.assertEqual(host.read_bytes(), CLI.read_bytes())
        previous.unlink()
        self.cli('build', exe=host)
        self.assertNotEqual(host.read_bytes(), CLI.read_bytes())
        # The template is not a CLI. Restore one to exercise the next startup.
        shutil.copyfile(CLI, host)
        self.cli('version', exe=host)
        self.assertFalse(previous.exists())
        self.assertFalse(list(host.parent.glob('*.old.*')))


if __name__ == '__main__':
    if sys.argv[1:] == ['--probe-console']:
        probe_console()
    else:
        unittest.main()
