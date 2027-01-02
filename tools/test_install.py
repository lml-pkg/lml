"""Exercise the Git cache with independent projects in one isolated home."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest

LML = Path(__file__).resolve().parents[1] / 'build' / ('lml.exe' if os.name == 'nt' else 'lml')
URL = 'https://example.invalid/fixture.git'


def lock_file(file):
    """Try to take the same OS lock as the CLI. Closing the file releases it."""
    if os.name == 'nt':
        import msvcrt
        msvcrt.locking(file.fileno(), msvcrt.LK_NBLCK, 1)
    else:
        import fcntl
        fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)


class Install(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.cache = self.home / '.lml'
        self.source = self.home / 'source'
        self.source.mkdir()
        self.env = dict(os.environ, HOME=tmp.name, USERPROFILE=tmp.name,
                        GIT_CONFIG_GLOBAL=str(self.home / 'config'), GIT_CONFIG_NOSYSTEM='1',
                        GIT_ALLOW_PROTOCOL='file', GIT_TERMINAL_PROMPT='0')
        self.git('init', '-qb', 'main')
        self.git('config', '--global', 'url.' + self.source.as_uri() + '.insteadOf', URL)
        self.git('config', 'user.name', 'Fixture')
        self.git('config', 'user.email', 'fixture@example.invalid')
        (self.source / 'lml-pkg.json').write_text(json.dumps(
            {'name': 'pkg', 'version': '1.0.0', 'sources': ['lib.ll']}))
        self.first = self.revision(1)
        self.second = self.revision(2)

    def git(self, *args):
        return subprocess.check_output(['git', *args], cwd=self.source, env=self.env,
                                       text=True, timeout=20).strip()

    def revision(self, n):
        (self.source / 'lib.ll').write_text('define i32 @value() { ret i32 %d }\n' % n)
        self.git('add', '--all')
        self.git('commit', '-qm', str(n))
        return self.git('rev-parse', 'HEAD')

    def project(self, name, pin, url=URL):
        path = self.home / name
        path.mkdir()
        spec = 'git:' + url + '@main'
        (path / 'lml.json').write_text(json.dumps(
            {'name': name, 'version': '1.0.0', 'dependencies': {'pkg': spec}}))
        (path / 'lml.lock').write_text(json.dumps(
            {'version': 1, 'packages': {'pkg': {'spec': spec, 'commit': pin}}}))
        return path

    def start(self, path, *args, **env):
        p = subprocess.Popen([LML, 'install', *args], cwd=path, env={**self.env, **env},
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

        def cleanup():
            if p.poll() is None:
                p.kill()
            if not p.stdout.closed:
                p.communicate(timeout=20)

        self.addCleanup(cleanup)
        return p

    def check(self, process, error=None):
        output = process.communicate(timeout=20)[0]
        if error is not None:
            self.assertNotEqual(process.returncode, 0, output)
            self.assertIn(error, output)
        else:
            self.assertEqual(process.returncode, 0, output)

    def check_pin(self, path, sha, n):
        self.assertEqual(json.loads((path / 'lml.lock').read_text())['packages']['pkg']['commit'], sha)
        self.assertIn('ret i32 %d ' % n, (self.cache / 'store' / sha / 'lib.ll').read_text())

    def test_concurrent_install_and_update(self):
        a, b = self.project('a', self.first), self.project('b', self.second)
        for _ in range(2):
            clients = [self.start(p) for p in (a, b)]
            for client in clients:
                self.check(client)
            self.check_pin(a, self.first, 1)
            self.check_pin(b, self.second, 2)
        latest = self.revision(3)
        clients = [self.start(p, '--update') for p in (a, b)]
        for client in clients:
            self.check(client)
        for p in (a, b):
            self.check_pin(p, latest, 3)
        self.assertFalse(list(self.cache.glob('*/*.tmp.*')))

    def test_busy_cache_only_blocks_its_own_writers(self):
        seed = self.project('seed', self.first)
        self.check(self.start(seed))
        other = 'https://example.invalid/other.git'
        third = self.revision(3)
        self.git('config', '--global', '--add', 'url.' + self.source.as_uri() + '.insteadOf', other)
        a, b = self.project('a', self.second), self.project('b', self.second)
        with next((self.cache / 'locks').iterdir()).open('r+b') as handle:
            lock_file(handle)
            clients = [self.start(p) for p in (a, b)]
            self.check(self.start(seed, PATH=''))
            self.check(self.start(self.project('other', third, other)))
            for client in clients:
                with self.assertRaises(subprocess.TimeoutExpired):
                    client.wait(timeout=0.1)
        for client in clients:
            self.check(client)
        for p in (a, b):
            self.check_pin(p, self.second, 2)

    def test_occupied_staging_directories(self):
        self.check(self.start(self.project('seed', self.first)))
        bare = next((self.cache / 'cache').iterdir())
        bare.rename(self.home / 'saved')
        project = self.project('app', self.second)
        with next((self.cache / 'locks').iterdir()).open('r+b') as handle:
            lock_file(handle)
            child = self.start(project)
            # Simulate a reused PID. The second clone attempt reserves sequence 2.
            old_clone = bare.with_name(f'{bare.name}.tmp.{child.pid}.1')
            old_store = self.cache / 'store' / f'{self.second}.tmp.{child.pid}.3'
            for directory in (old_clone, old_store):
                directory.mkdir()
                (directory / 'marker').write_text('keep')
        self.check(child)
        self.check_pin(project, self.second, 2)
        for directory in (old_clone, old_store):
            self.assertEqual((directory / 'marker').read_text(), 'keep')

    def test_invalid_lock_paths_and_git_failure(self):
        a, b = self.project('a', self.first), self.project('b', self.second)
        self.check(self.start(a))
        lock = next((self.cache / 'locks').iterdir())
        lock.unlink()
        lock.mkdir()
        self.check(self.start(a))
        self.check(self.start(b), 'cannot lock Git cache')
        lock.rmdir()
        if os.name == 'posix':
            lock.symlink_to(a / 'lml.lock')
            self.check(self.start(b), 'cannot lock Git cache')
            lock.unlink()
        lock.write_text('keep')
        long = str(self.home / ('x' * 520))
        self.check(self.start(b, HOME=long, USERPROFILE=long), 'home directory')
        index = next((self.cache / 'cache').iterdir()) / 'index.lock'
        index.write_text('in use')
        self.check(self.start(b), 'git command failed')
        self.assertEqual(index.read_text(), 'in use')
        index.unlink()
        self.check(self.start(b))
        self.assertEqual(lock.read_text(), 'keep')
        self.check_pin(b, self.second, 2)

    @unittest.skipUnless(os.name == 'posix', 'uses a shell script as a paused Git child')
    def test_killed_owner_releases_lock_while_child_is_alive(self):
        ready, release = self.home / 'ready', self.home / 'release'
        git = self.home / 'git'
        git.write_text('#!/bin/sh\n: > "$READY"\ni=0\n'
                       'while [ ! -f "$RELEASE" ] && [ "$i" -lt 200 ]; do\n'
                       '    sleep 0.05\n    i=$((i + 1))\ndone\n')
        git.chmod(0o755)
        project = self.project('app', self.first)
        owner = self.start(project, PATH=str(self.home) + os.pathsep + os.environ['PATH'],
                           READY=str(ready), RELEASE=str(release))
        try:
            deadline = time.monotonic() + 10
            while not ready.exists():
                self.assertIsNone(owner.poll())
                self.assertLess(time.monotonic(), deadline)
                time.sleep(0.02)
            with next((self.cache / 'locks').iterdir()).open('r+b') as handle:
                with self.assertRaises(BlockingIOError):
                    lock_file(handle)
                owner.kill()
                owner.wait(timeout=10)
                lock_file(handle)
        finally:
            release.touch()
        self.check(self.start(project))

    def test_direct_sha_pin_unadvertised_commit(self):
        # Allow fetching arbitrary reachable commit OIDs by SHA (like GitHub / upload-pack).
        self.git('config', 'uploadpack.allowAnySHA1InWant', 'true')
        self.git('config', 'uploadpack.allowTipSHA1InWant', 'true')
        tip = self.git('rev-parse', 'HEAD')

        def make_unadvertised(n, ref_name):
            sha = self.revision(n)
            self.git('update-ref', ref_name, sha)
            self.git('reset', '--hard', tip)
            return sha

        hidden_a = make_unadvertised(99, 'refs/hidden/pin_a')
        hidden_b = make_unadvertised(100, 'refs/hidden/pin_b')
        hidden_c = make_unadvertised(101, 'refs/hidden/pin_c')
        self.git('tag', '-a', '-m', 'annotated', 'v-ann', self.first)
        tag_oid = self.git('rev-parse', 'v-ann')
        self.assertNotEqual(tag_oid, self.first)

        def direct_project(name, ref):
            path = self.home / name
            path.mkdir()
            spec = f'git:{URL}@{ref}'
            (path / 'lml.json').write_text(json.dumps(
                {'name': name, 'version': '1.0.0', 'dependencies': {'pkg': spec}}))
            return path

        # Initial install (no lml.lock, cold cache) on a direct unadvertised commit SHA.
        init_proj = direct_project('direct-init', hidden_a)
        self.check(self.start(init_proj))
        self.check_pin(init_proj, hidden_a, 99)

        # Warm bare cache does not yet have hidden_b; initial install with uppercase SHA must fetch it.
        bare = next((self.cache / 'cache').iterdir())
        probe = subprocess.run(['git', '-C', str(bare), 'cat-file', '-e', f'{hidden_b}^{{commit}}'],
                               env=self.env, capture_output=True)
        self.assertNotEqual(probe.returncode, 0)
        upper_proj = direct_project('direct-upper', hidden_b.upper())
        self.check(self.start(upper_proj))
        self.check_pin(upper_proj, hidden_b, 100)

        # lml install --update on a direct unadvertised commit SHA must also fall back to exact fetch.
        (upper_proj / 'lml.json').write_text(json.dumps(
            {'name': 'direct-upper', 'version': '1.0.0', 'dependencies': {'pkg': f'git:{URL}@{hidden_c}'}}))
        self.check(self.start(upper_proj, '--update'))
        self.check_pin(upper_proj, hidden_c, 101)

        # Direct annotated tag object OID must not silently peel to a different commit SHA.
        bad_tag = direct_project('direct-tag-oid', tag_oid)
        self.check(self.start(bad_tag), 'git command failed')

    def test_restore_hardening(self):
        # Commit a symlink entry (mode 120000) directly to the index so this works on all OSes.
        blob = subprocess.check_output(
            ['git', 'hash-object', '-w', '--stdin'],
            cwd=self.source, env=self.env, input='../outside', text=True, timeout=20,
        ).strip()
        self.git('update-index', '--add', '--cacheinfo', f'120000,{blob},escape')
        self.git('commit', '-qm', 'add symlink')
        sym_sha = self.git('rev-parse', 'HEAD')

        extra_env = {}
        log_file = self.home / 'git_argv.log'
        if os.name == 'posix':
            import shutil
            real_git = shutil.which('git')
            self.assertIsNotNone(real_git)
            shim = self.home / 'git'
            shim.write_text(
                '#!/bin/sh\n'
                'printf "%s\\n" "$*" >> "$LML_GIT_LOG"\n'
                f'exec "{real_git}" "$@"\n'
            )
            shim.chmod(0o755)
            extra_env = {
                'PATH': str(self.home) + os.pathsep + os.environ['PATH'],
                'LML_GIT_LOG': str(log_file),
            }

        proj = self.project('sym-app', sym_sha)
        self.check(self.start(proj, **extra_env))
        self.check_pin(proj, sym_sha, 2)
        checked_out = self.cache / 'store' / sym_sha / 'escape'
        self.assertTrue(checked_out.is_file())
        self.assertFalse(checked_out.is_symlink())
        self.assertEqual(checked_out.read_text(), '../outside')
        if os.name == 'posix':
            restore_lines = [line for line in log_file.read_text().splitlines() if ' restore ' in line]
            self.assertTrue(restore_lines, log_file.read_text())
            for line in restore_lines:
                before_restore = line.split(' restore ', 1)[0]
                self.assertIn('-c core.symlinks=false', before_restore)
                self.assertIn('-c core.hooksPath=/dev/null', before_restore)
                self.assertIn('-c protocol.ext.allow=never', before_restore)


if __name__ == '__main__':
    unittest.main()
