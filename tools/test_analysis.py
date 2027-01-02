"""Black-box tests for native cross-module analysis and shared declarations."""
import json
import os
import platform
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

    def test_lint_suggests_native_binary32(self):
        cases = {'0.1': 'f0x3DCCCCCD', '-0.1': 'f0xBDCCCCCD',
                 '1.4e-45': 'f0x00000001', '0x3FB999999999999A': 'f0x3DCCCCCD',
                 '1.000000059604644775390625': 'f0x3F800000',
                 '1.000000059604644775390626': 'f0x3F800001'}
        for literal, expected in cases.items():
            with self.subTest(literal=literal):
                code = 'define float @f() nounwind { ret float ' + literal + ' }\n'
                self.app.write_text(code)
                out = self.cli('lint', 'app.ll', status=1)
                self.assertIn(f'{literal} -> use {expected}\n', out)
                self.app.write_text(code.replace(literal, expected))
                self.cli('lint', 'app.ll')

    @unittest.skipUnless(os.name == 'posix', 'POSIX signal handling')
    def test_decls_closed_pipe(self):
        # Close the only reader before launch, with the default SIGPIPE disposition.
        reader, writer = os.pipe()
        os.close(reader)
        with os.fdopen(writer, 'wb') as sink:
            result = subprocess.run([LML, 'decls'], cwd=self.root, stdout=sink,
                                    stderr=subprocess.PIPE, restore_signals=True, timeout=20)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn('@make', self.cli('decls'))

    def test_decls_full_length_component(self):
        # A staging suffix would exceed the maximum 255-byte component.
        name = 'd' * 252 + '.ll'
        target = self.root / 'generated' / name
        self.cli('decls', '-o', 'generated/' + name)
        self.assertIn('@make(', target.read_text())
        self.dep.write_text('define i32 @updated() { ret i32 1 }\n')
        self.cli('decls', '-o', 'generated/' + name)
        self.assertIn('@updated(', target.read_text())
        self.assertNotIn('@make(', target.read_text())
        # A failed rename must clean up the temporary sibling too.
        (target.parent / 'folder').mkdir()
        self.cli('decls', '-o', 'generated/folder', status=1)
        self.assertEqual({p.name for p in target.parent.iterdir()}, {name, 'folder'})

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

    def test_extern_weak_and_index_growth(self):
        # Exercise a resize, alternate spelling, and a real ABI difference.
        many = ''.join(f'declare i32 @fn{i}(i32)\n' for i in range(1200))
        alias = r'declare extern_weak i32 @"m\61ke"(ptr, i32)' + '\n'
        self.app.write_text(many + alias)
        self.cli('lint', '--abi')
        self.app.write_text(many + alias.replace('ptr, i32', 'ptr, i32 zeroext'))
        self.assertIn('lib.ll', self.cli('lint', '--abi', status=1))

    def test_abi_attributes_and_conventions(self):
        for left, right, status in [
            ('fastcc i32 @f()', 'cc 8 i32 @f()', 0),
            ('coldcc i32 @f()', 'cc9 i32 @f()', 0),
            ('ccc void @f()', 'cc 0 void @f()', 0),
            ('cc 77 void @f()', 'cc 76 void @f()', 1),
            ('cc 0134 void @f()', 'cc134 void @f()', 0),
            ('cc 0134 void @f()', 'cc133 void @f()', 1),
            ('cc 8 void @f()', 'void @f()', 1),
            ('inreg zeroext i8 @f(i8 inreg signext)', 'zeroext inreg i8 @f(i8 signext inreg)', 0),
            ('void @f(i8 inreg, i8)', 'void @f(i8, i8 inreg)', 1),
            ('void @f(ptr align 4)', 'void @f(ptr align 8)', 0),
            ('void @f(ptr align(4))', 'void @f(ptr align 8)', 0),
            ('void @f(ptr byval(i64) align(8))', 'void @f(ptr byval(i64) align(16))', 1),
            ('void @f(ptr byval(i64) align(8))', 'void @f(ptr align 08 byval(i64))', 0),
            ('void @f(ptr align(016) byval(i64))', 'void @f(ptr byval(i64) align 8)', 1),
            ('void @f(ptr align(4), ptr byval(i64) align(8))',
             'void @f(ptr align 8, ptr byval(i64) align(16))', 1),
            ('void @f(ptr align(4), ptr byval(i64))', 'void @f(ptr, ptr byval(i64))', 0),
            ('void @f(ptr byval(i64) align 8)', 'void @f(ptr align 16 byval(i64))', 1),
            ('void @f(ptr byval(i64) align 8)', 'void @f(ptr byval(i64))', 1),
            ('void @f(ptr byval({i32,i32}) align 8, ptr align 4)',
             'void @f(ptr align 8 byval({i32,i32}), ptr align 32)', 0),
            ('void @f(ptr align 8 byval({i32,i32}))', 'void @f(ptr align 16 byval({i32,i32}))', 1),
            ('void @f(ptr sret(i32))', 'void @f(ptr sret(i64))', 1),
            ('void @f(ptr addrspace(1))', 'void @f(ptr)', 1),
            ('ptr addrspace(0) @f(ptr addrspace(00))', 'ptr @f(ptr)', 0),
            ('void @f() addrspace(0)', 'void @f()', 0),
            ('void @f() addrspace(1)', 'void @f()', 1),
            ('void @f(ptr addrspace(01))', 'void @f(ptr addrspace(1))', 0),
            ('void @f(ptr addrspace(1))', 'void @f(ptr addrspace(2))', 1),
            ('void @f([04 x i032], <02 x i8>)', 'void @f([4 x i32], <2 x i8>)', 0),
            ('void @f([04 x i032])', 'void @f([4 x i64])', 1),
            ('void @f(ptr writable dead_on_unwind dead_on_return(8) allocptr, i64 allocalign)',
             'void @f(ptr dead_on_return, i64)', 0),
            ('avr_intrcc void @f()', 'cc 84 void @f()', 0),
            ('avr_signalcc void @f()', 'cc 85 void @f()', 0),
        ]:
            with self.subTest(left=left, right=right):
                self.app.write_text('declare ' + left + '\n')
                self.dep.write_text('declare ' + right + '\n')
                self.cli('lint', '--abi', status=status)

    def test_abi_numbers_in_layouts(self):
        self.app.write_text('%A = type { ptr addrspace(0), [04 x i032] }\n'
                            'declare void @f(ptr byval(%A) align(8))\n')
        for name, layout, status in [
            ('%A', '{ ptr, [4 x i32] }', 0),
            ('%B', '{ ptr, [4 x i32] }', 0),
            ('%B', '{ ptr addrspace(1), [4 x i32] }', 1),
            ('%A', '{ ptr, [4 x i16] }', 1),
        ]:
            with self.subTest(name=name, layout=layout):
                self.dep.write_text(f'{name} = type {layout}\n'
                                    f'declare void @f(ptr byval({name}) align 8)\n')
                self.cli('lint', '--abi', status=status)
        self.dep.write_text('declare void @f(ptr byval({ptr, [4 x i32]}) align 8)\n')
        self.cli('lint', '--abi')

    def test_module_local_abi_slots(self):
        self.app.write_text('%0 = type { i32 }\n'
                            'declare void @pass(ptr byval(%0) align 4)\n'
                            'define i32 @0() { ret i32 0 }\n')
        other = ('%0 = type { i64 }\n%1 = type { i32 }\n'
                 'define i64 @0() { ret i64 0 }\n')
        for arg, status in [('%1', 0), ('%01', 0), ('{i32}', 0), ('%0', 1)]:
            with self.subTest(arg=arg):
                self.dep.write_text(other + f'declare void @pass(ptr byval({arg}) align 4)\n')
                out = self.cli('lint', '--abi', status=status)
                if status:
                    self.assertIn('@pass', out)
        # Quoting digits makes them ordinary names, independent of the slots.
        self.dep.write_text('%"0" = type { i64 }\ndeclare i64 @"0"()\n')
        self.cli('lint', '--abi')
        self.app.write_text('%"0" = type { i32 }\n')
        self.assertIn('%"0"', self.cli('lint', '--abi', status=1))
        self.app.write_text('declare i32 @"0"()\n')
        self.assertIn('@"0"', self.cli('lint', '--abi', status=1))

    def test_documented_function_address_space(self):
        for types, arg in [('', 'ptr addrspace(1) %p'), ('%0 = type { i32 }\n', '%0 %0')]:
            for modifier in ('', 'unnamed_addr', 'local_unnamed_addr'):
                with self.subTest(arg=arg, modifier=modifier):
                    self.dep.write_text(types + f'define i32 @read({arg}) {modifier}\n'
                                        '  addrspace(3) nounwind { ret i32 7 }\n')
                    proto, = (s.strip() for s in self.cli('doc').splitlines() if '@read(' in s)
                    self.assertEqual(proto, f'declare i32 @read({arg}) addrspace(3)')
                    self.assertIn(') addrspace(3)', self.cli('decls'))
                    value = 'ptr addrspace(1) null' if not types else '%0 zeroinitializer'
                    caller = (types + proto + '\ndefine i32 @caller() {\n'
                              f'  %r = call addrspace(3) i32 @read({value})\n  ret i32 %r\n}}\n')
                    subprocess.run(['opt', '-passes=verify', '-disable-output', '-'],
                                   input=caller, text=True, check=True)

    def test_numbered_dependency_declarations(self):
        pkg = self.dep.parent
        manifest = pkg / 'lml-pkg.json'
        manifest.write_text(json.dumps({**json.loads(manifest.read_text()),
                                        'sources': ['lib.ll', 'other.ll']}))
        self.dep.write_text('%0 = type { %2, [3 x %02] }\n%2 = type { i32 }\n'
                            '%Record = type { %0, %2 }\n; API: Keep %0.\n'
                            'define %0 @first(ptr byval(%0) align 8 %0, %2 %1, %Record %v) '
                            '{ ret %0 zeroinitializer }\n'
                            'define i32 @0() { ret i32 42 }\n'
                            'define i32 @"0"() { ret i32 2 }\n')
        other = pkg / 'other.ll'
        other.write_text('%"0" = type { i64 }\n%0 = type <{ i16, %1 }>\n%1 = type { i8 }\n'
                         'define %0 @second(%0 %0, ptr byval(%00) align 8 %1, %"0" %"2") '
                         '{ ret %0 %0 }\ndefine i64 @0() { ret i64 0 }\n')
        decls = self.cli('decls')
        docs = self.cli('doc')
        for text in (decls, docs):
            self.assertIn('declare i32 @"0"()', text)
            self.assertNotIn('@0(', text)
        self.assertIn('%1 = type { %0, [3 x %0] }', decls)
        self.assertIn('%0 = type { i32 }', decls)
        self.assertIn('%Record = type { %1, %0 }', decls)
        self.assertIn('%3 = type <{ i16, %2 }>', decls)
        self.assertIn('%2 = type { i8 }', decls)
        self.assertIn('declare %1 @first(ptr byval(%1) align 8, %0, %Record)', decls)
        self.assertIn('declare %3 @second(%3, ptr byval(%3) align 8, %"0")', decls)
        self.assertIn('; Keep %0.', docs)
        self.assertIn('@first(ptr byval(%1) align 8 %0, %0 %1, %Record %v)', docs)
        self.assertIn('@second(%3 %0, ptr byval(%3) align 8 %1, %"0" %"2")', docs)
        for ir in (self.dep.read_text(), other.read_text(), decls):
            subprocess.run(['opt', '-passes=verify', '-disable-output', '-'],
                           input=ir, text=True, check=True, timeout=20)

        # Equivalent slots can be renumbered in a second definition.
        # A layout change must still fail on the shared public symbol.
        self.dep.write_text('%0 = type { i8 }\n'
                            'define linkonce_odr %0 @get() { ret %0 zeroinitializer }\n')
        other.write_text('%7 = type {i8}\n'
                         'define linkonce_odr %7 @get() { ret %7 zeroinitializer }\n')
        for cmd in ('decls', 'doc'):
            self.assertEqual(self.cli(cmd).count('@get('), 1)
        other.write_text(other.read_text().replace('i8', 'i64'))
        for cmd in ('decls', 'doc'):
            self.assertIn('@get', self.cli(cmd, status=1))
        self.dep.write_text('%Tag = type { i8 }\n%0 = type { %Tag }\n'
                            'define linkonce_odr %0 @get() { ret %0 zeroinitializer }\n')
        other.write_text(self.dep.read_text().replace('%Tag', r'%"\54ag"').replace('%0', '%5'))
        self.assertEqual(self.cli('decls').count('@get('), 1)

    def test_chained_type_aliases(self):
        for first, alias in [('%1', '%0'), ('%Word', '%0'), ('%1', '%Word'),
                             ('%Word', '%Result')]:
            with self.subTest(first=first, alias=alias):
                self.dep.write_text(f'{first} = type i32\n{alias} = type {first}\n'
                                    f'define {alias} @echo({alias} %0) {{ ret {alias} %0 }}\n')
                self.app.write_text('declare i32 @echo(i32)\n')
                self.cli('lint', '--abi')
                for ir in (self.dep.read_text(), self.cli('decls')):
                    subprocess.run(['opt', '-passes=verify', '-disable-output', '-'],
                                   input=ir, text=True, check=True, timeout=20)
                self.assertIn('@echo(', self.cli('doc'))
                self.app.write_text('declare i32 @echo(i64)\n')
                self.assertIn('@echo', self.cli('lint', '--abi', status=1))

        # Never treat a cycle as an unresolved external type.
        self.dep.write_text('%A = type %B\n%B = type %A\ndeclare void @use(%A)\n')
        self.cli('lint', '--abi', status=1)

    def test_nested_abi_slots(self):
        # References can precede their definitions. The same slot may
        # have different numbers on the two sides of a named signature.
        for name in ('%Record', '%0'):
            with self.subTest(name=name):
                self.app.write_text(f'{name} = type {{ %1, i16 }}\n%1 = type {{ i32 }}\n'
                                    f'declare void @use({name})\n')
                self.dep.write_text(f'{name} = type {{ %4, i16 }}\n%4 = type {{ i32 }}\n'
                                    f'declare void @use({name})\n')
                self.cli('lint', '--abi')
                self.dep.write_text(f'{name} = type {{ %1, i16 }}\n%1 = type {{ i64 }}\n'
                                    f'declare void @use({name})\n')
                self.cli('lint', '--abi', status=1)

        # Expanding every repeated field as a literal would take 2**30 leaves.
        def graph(start):
            return (''.join(f'%{i} = type {{ %{i+1}, %{i+1} }}\n'
                            for i in range(start, start + 30))
                    + f'%{start+30} = type {{ i32 }}\ndeclare void @use(%{start})\n')
        self.app.write_text(graph(0))
        self.dep.write_text(graph(10))
        self.cli('lint', '--abi')

    def test_shared_and_expanded_abi_layouts(self):
        # Reusing a child is equivalent to defining it twice or spelling
        # both fields literally. Compare actual layouts independent of IDs.
        self.app.write_text('%0 = type { %1, %1 }\n%1 = type { i32 }\n'
                            'declare void @take(ptr byval(%0) align 4)\n')
        for ty, definitions in [
            ('%Pair', '%Pair = type { %Item, %Item }\n%Item = type { i32 }\n'),
            ('%Pair', '%Pair = type { %2, %3 }\n%2 = type { i32 }\n%3 = type { i32 }\n'),
            ('{ %Item, %Item }', '%Item = type { i32 }\n'),
            ('{ { i32 }, { i32 } }', ''),
        ]:
            with self.subTest(ty=ty, definitions=definitions):
                self.dep.write_text(definitions + f'declare void @take(ptr byval({ty}) align 4)\n')
                self.cli('lint', '--abi')
        for other in ('{ { i32 }, { i64 } }', '{ { i32 }, <{ i32 }> }', '[2 x { i32 }]'):
            self.dep.write_text(f'declare void @take(ptr byval({other}) align 4)\n')
            self.assertIn('@take', self.cli('lint', '--abi', status=1))

    def test_layout_index_growth_and_promotion(self):
        # Cache an offset after an opaque type, then promote it and grow both
        # the type buffer and the name table. Match aliases, not just names.
        self.manifest.pop('dependencies')
        self.manifest['sources'].append('pkg/lib.ll')
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))
        self.app.write_text('%O = type opaque\n%Old = type { i32 }\n'
                            'declare void @a(%Old)\n%O = type { i64 }\n'
                            'declare void @b(%O)\ndeclare void @c(%Old)\n')
        types = ''.join(f'%T{i} = type {{ i{i+1} }}\n' for i in range(1200))
        refs = ''.join(f'declare void @fn{i}(%T{i})\n' for i in range(1200))
        self.dep.write_text(types + refs + 'declare void @a(%T31)\ndeclare void @c(%T31)\n'
                            + r'declare void @b(%"T\363")' + '\n')
        self.cli('lint', '--abi')
        self.dep.write_text(types + refs + 'declare void @b(%T64)\n')
        self.assertIn('@b', self.cli('lint', '--abi', status=1))

    def test_repeated_declaration_offsets(self):
        # Rebuild the name table, then shift previously indexed types by
        # replacing an opaque record. The function buffer stays in place.
        def record(i, bits=32):
            return (f'%T{i} = type {{ i32, [4 x float] }}\n'
                    f'declare void @fn{i}(%T{i}, i{bits})\n')

        self.app.write_text('%O = type opaque\n' + ''.join(record(i) for i in range(1300)))
        prefix = (record(4) + ''.join(record(i) for i in range(1300, 2400))
                  + record(1299) + '%O = type { i64 }\n')
        more = ''.join(record(i) for i in reversed(range(1, 1299)) if i != 4)
        alias = record(0).replace('@fn0', r'@"fn\30"')
        self.dep.write_text(prefix + more + alias)
        self.cli('lint', '--abi')
        self.dep.write_text(prefix + more + alias.replace('i32)', 'i64)'))
        error = self.cli('lint', '--abi', status=1)
        self.assertIn('lib.ll', error)
        self.assertIn('app.ll', error)
        self.assertIn('conflicting function signatures', error)
        self.dep.write_text(prefix + more + alias.replace('[4 x float]', '[3 x float]'))
        self.assertIn('conflicting type definitions', self.cli('lint', '--abi', status=1))

    def test_analysis_without_application_sources(self):
        self.manifest.pop('sources')
        self.manifest['devDependencies'] = self.manifest.pop('dependencies')
        self.manifest['targets'] = {'windows': {'testSources': ['app.ll']}}
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))
        for mode in ('--abi', '--duplicates'):
            with self.subTest(mode=mode):
                windows = ('lint', mode, '--target', 'windows-x64')
                hint = self.cli(*windows, status=1)
                self.assertIn('--dev', hint)
                self.assertIn('testSources', hint)
                self.assertNotIn('working directory', hint)
                self.cli(*windows, '--dev')
                # The selected Linux target has no test sources to enable.
                for extra in ((), ('--dev',)):
                    error = self.cli('lint', mode, '--target', 'linux-x64', *extra, status=1)
                    self.assertIn('no .ll source files', error)
                    self.assertNotIn('--dev', error)

    def test_analysis_src_scan_failure(self):
        self.manifest['testSources'] = self.manifest.pop('sources')
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))
        (self.root / 'src').write_text('not a directory')
        for mode in ('--abi', '--duplicates'):
            for extra in ((), ('--dev',)):
                with self.subTest(mode=mode, extra=extra):
                    error = self.cli('lint', mode, *extra, status=1)
                    self.assertIn('directory scan failed', error)
                    self.assertNotIn('working directory', error)
                    self.assertNotIn('--dev', error)

    def test_library_analysis(self):
        self.manifest['testSources'] = self.manifest.pop('sources')
        self.manifest['devDependencies'] = self.manifest.pop('dependencies')
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))
        self.app.write_text('declare i64 @make(ptr, i32)\n')
        self.assertIn('@make', self.cli('lint', '--abi', '--dev', status=1))
        self.app.write_text('declare extern_weak i32 @make(ptr, i32)\n')
        self.cli('lint', '--abi', '--dev')
        self.cli('lint', '--duplicates', '--dev')
        # A real implicit application tree still takes precedence.
        (self.root / 'src').mkdir()
        (self.root / 'src' / 'main.ll').write_text('declare i32 @make(i32)\n')
        self.assertIn('main.ll', self.cli('lint', '--abi', '--dev', status=1))

    @unittest.skipUnless(platform.system() == 'Linux' and platform.machine() == 'x86_64',
                         'checks the Linux x86-64 process entry stack')
    def test_init_entry_alignment(self):
        self.cli('init', 'aligned')
        self.root /= 'aligned'
        # Make the actual address opaque to LLVM so it cannot fold the
        # declared alignment into the result. No external library is needed.
        probe = """entry:
  %slot = alloca [16 x i8], align 16
  %addr = ptrtoaddr ptr %slot to i64
  %raw = call i64 asm sideeffect "", "=r,0"(i64 %addr)
  %misaligned = and i64 %raw, 15
"""
        for source in ('src/main.ll', 'tests/test_main.ll'):
            path = self.root / source
            text = path.read_text()
            self.assertIn('entry:\n', text)
            self.assertIn('i64 231, i64 0', text)
            path.write_text(text.replace('entry:\n', probe, 1)
                            .replace('i64 231, i64 0', 'i64 231, i64 %misaligned', 1))
        for lto in ('full', 'thin'):
            args = ('--opt', 'O2', '--lto', lto, '--rebuild')
            with self.subTest(lto=lto, command='build'):
                self.cli('build', *args, '-o', 'build/app')
                result = subprocess.run([self.root / 'build/app'], capture_output=True, timeout=10)
                self.assertEqual(result.returncode, 0, result.stderr)
            with self.subTest(lto=lto, command='test'):
                self.cli('test', *args)

    @unittest.skipUnless(platform.system() == 'Linux' and platform.machine() == 'x86_64',
                         'fixture uses the Linux x86-64 exit syscall')
    def test_external_assembler_inputs(self):
        self.manifest['targets'] = {'linux': {'entry': '_start', 'out': 'probe'}}
        self.manifest.pop('dependencies')
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))
        src = r"""module asm ".pushsection .rodata"
module asm ".globl blob"
module asm "blob:"
module asm ".incbin \22asset.bin\22"
module asm ".popsection"
@blob = external global i8
define void @_start() nounwind alignstack(16) {
  %a = load volatile i8, ptr @blob
  %r = zext i8 %a to i64
  call void asm sideeffect "syscall", "{rax},{rdi},~{rcx},~{r11},~{memory}"(i64 60, i64 %r)
  unreachable
}
"""
        for lto in ('full', 'thin'):
            for directive in ('.incbin', r'\2Eincbin', '.include'):
                with self.subTest(lto=lto, directive=directive):
                    self.app.write_text(src.replace('.incbin', directive))
                    for value, args in [(7, []), (9, []), (11, ['--rebuild'])]:
                        data = (f'.byte {value}\n'.encode() if directive == '.include'
                                else bytes([value]))
                        (self.root / 'asset.bin').write_bytes(data)
                        self.cli('build', '--opt', 'O3', '--lto', lto, *args)
                        result = subprocess.run([self.root / 'probe'], timeout=10)
                        self.assertEqual(result.returncode, value)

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

    def test_duplicate_spelling(self):
        self.app.write_text(r"""
define i32 @first(i32 %"arg") {
entry:
  br label %"b\62"
bb:
  %"su\6d" = add i32 %arg, 1
  ret i32 %sum
}
define i32 @second(i32 %n) {
"start":
  br label %done
done:
  %x = add i32 %n, 1
  ret i32 %x
}
define i32 @left(i32 %0, i32 %"0") { ret i32 %0 }
define i32 @right(i32 %0, i32 %"0") { ret i32 %"0" }
""")
        output = self.cli('lint', '--duplicates')
        self.assertEqual(output.count('duplicate body'), 1, output)
        self.assertIn('@first', output)
        self.assertIn('@second', output)

    def test_duplicate_type_namespace(self):
        self.app.write_text(r"""
%A = type { i32 }
%B = type { i64 }
define i32 @shadow(i32 %A) { ret i32 %A }
define i32 @plain(i32 %val) { ret i32 %val }
define void @putA(ptr %p) { store %"A" zeroinitializer, ptr %p ret void }
define void @putB(ptr %p) { store %"B" zeroinitializer, ptr %p ret void }
define void @alsoA(ptr %q) { store %A zeroinitializer, ptr %q ret void }
define ptr @aligned(ptr byval(%A) align 4 %A) { ret ptr %A }
define ptr @copy(ptr byval(%"A") align 4 %v) { ret ptr %v }
define void @indirect(ptr %B) { call void %B() ret void }
define void @other(ptr %cb) { call void %cb() ret void }
""")
        output = self.cli('lint', '--duplicates')
        self.assertEqual(output.count('duplicate body'), 4, output)
        for f in ('shadow', 'plain', 'putA', 'alsoA', 'aligned', 'copy', 'indirect', 'other'):
            self.assertIn('@' + f, output)
        self.assertNotIn('@putB', output)

    def test_duplicate_result_types_and_attributes(self):
        self.app.write_text("""
define %A @earlyA() { unreachable }
define %B @earlyB() { unreachable }
%A = type { i32 }
%B = type { i64 }
define ccc %A @laterA() { unreachable }
define ccc %B @laterB() { unreachable }
define void @useA(ptr %p) { %x = call ccc %A %p() ret void }
define void @useB(ptr %q) { %y = call ccc %B %q() ret void }
define void @readArg() memory(argmem: read) { ret void }
define void @readOther() memory(inaccessiblemem: read) { ret void }
""")
        self.assertNotIn('duplicate body', self.cli('lint', '--duplicates'))

    def test_duplicate_argument_boundaries(self):
        self.app.write_text("""
%T = type { i32 }
%U = type { i64 }
define ptr @first(i32 allocalign %T, ptr allocptr %U) { ret ptr %U }
define ptr @second(i32 allocalign %n, ptr allocptr %p) { ret ptr %p }
define void @callerT(ptr %p) { %x = call noundef %T () %p() ret void }
define void @callerU(ptr %q) { %y = call noundef %U () %q() ret void }
define void @spaceT(ptr %p) { %x = call addrspace(0) %T () %p() ret void }
define void @spaceU(ptr %q) { %y = call addrspace(0) %U () %q() ret void }
define i32 @callback(ptr %T) { call void () %T() %z = add i32 0, 1 ret i32 %z }
define i32 @renamed(ptr %f) { call void () %f() %s = add i32 0, 1 ret i32 %s }
define void @loadT(ptr %p) { %x = load %T, ptr %p ret void }
define void @loadU(ptr %p) { %y = load %U, ptr %p ret void }
""")
        output = self.cli('lint', '--duplicates')
        self.assertEqual(output.count('duplicate body'), 2, output)
        for f in ('first', 'second', 'callback', 'renamed'):
            self.assertIn('@' + f, output)

    def test_duplicate_operands_and_calls(self):
        self.app.write_text(r'''
%T = type { i32 }
declare i32 @get(i32)
declare i32 @other(i32)
define i32 @one(i32 %T) {
  %x = add i32 1, %T
  %y = call i32 @"g\65t"(i32 %x)
  %r = sub i32 %y, %T
  ret i32 %r
}
define i32 @two(i32 %v) {
  %a = add i32 1, %v
  %b = call i32 @get(i32 %a)
  %c = sub i32 %b, %v
  ret i32 %c
}
define i32 @three(i32 %v) {
  %a = add i32 1, %v
  %b = call i32 @other(i32 %a)
  %c = sub i32 %b, %v
  ret i32 %c
}
''')
        output = self.cli('lint', '--duplicates')
        self.assertEqual(output.count('duplicate body'), 1, output)
        self.assertIn('@one', output)
        self.assertIn('@two', output)
        self.assertNotIn('@three', output)

    def test_duplicate_growth_and_first_location(self):
        # Exercise both indexes beyond their first table and reuse a body
        # from a different input file after the read buffer has changed.
        def chain(name, var, add):
            code = [f'define i32 @{name}(i32 %{var}0) {{']
            code += [f'  %{var}{i+1} = add i32 %{var}{i}, {add}' for i in range(90)]
            return '\n'.join([*code, f'  ret i32 %{var}90', '}', ''])

        self.dep.write_text(chain('base', 'a', 1) + ''.join(
            f'define i32 @f{i}(i32 %x) {{ ret i32 {i} }}\n' for i in range(180)))
        self.app.write_text(chain('same', 'b', 1) + chain('other', 'a', 2)
                           + chain('again', 'r', 1))
        output = self.cli('lint', '--duplicates')
        reports = [line for line in output.splitlines() if 'duplicate body' in line]
        self.assertEqual(len(reports), 2, output)
        self.assertIn('@same', reports[0])
        self.assertIn('@again', reports[1])
        for line in reports:
            self.assertIn('lib.ll:1 @base', line)

    def test_duplicate_ignores_trivial_stubs(self):
        self.app.write_text('''
define hidden i1 @stub_a(ptr %p) nounwind memory(none) {
entry:
  ret i1 false
}
define hidden i1 @stub_b(ptr %q) nounwind memory(none) {
entry:
  ret i1 false
}
define void @noop_a(ptr %p) {
entry:
  ret void
}
define void @noop_b(ptr %q) {
entry:
  ret void
}
define i32 @zero_a() { ret i32 0 }
define i32 @zero_b() { ret i32 0 }
define i32 @wrap_a(i32 %x) { ret i32 %x }
define i32 @wrap_b(i32 %y) { ret i32 %y }
define i32 @real_a(i32 %x) {
entry:
  %v = add i32 %x, 7
  ret i32 %v
}
define i32 @real_b(i32 %y) {
entry:
  %r = add i32 %y, 7
  ret i32 %r
}
''')
        output = self.cli('lint', '--duplicates')
        self.assertEqual(output.count('duplicate body'), 2, output)
        for stub in ('@stub_a', '@stub_b', '@noop_a', '@noop_b', '@zero_a', '@zero_b'):
            self.assertNotIn(stub, output)
        for real in ('@wrap_a', '@wrap_b', '@real_a', '@real_b'):
            self.assertIn(real, output)

    def test_analysis_path_normalization(self):
        self.dep.write_text(
            'define i32 @make(ptr captures(none) %p, i32 %mode) {\n'
            'entry:\n  %v = add i32 %mode, 1\n  ret i32 %v\n}\n'
        )
        self.app.write_text(
            'declare i32 @make(ptr, i32)\n'
            'define i32 @app_fn(i32 %x) {\n'
            'entry:\n  %v = add i32 %x, 2\n  ret i32 %v\n}\n'
        )
        self.manifest['sources'] = ['app.ll', './app.ll', 'pkg/lib.ll']
        (self.root / 'lml.json').write_text(json.dumps(self.manifest))
        self.cli('lint', '--abi')
        output = self.cli('lint', '--duplicates')
        self.assertNotIn('duplicate body', output)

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
