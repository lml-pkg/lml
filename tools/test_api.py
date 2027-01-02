"""Negative and positive fixtures for the library API checker."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

from api import Index, check, signature

CONTRACT = '; API: Return the supplied value unchanged.\n'
HEADER = 'define dso_local i32 @lml_demo(i32 %n) nounwind memory(none) {\n'
BODY = 'entry:\n  ret i32 %n\n}\n'
SOURCE = CONTRACT + HEADER + BODY
TEST = '''declare i32 @lml_demo(i32)
define internal void @test() nounwind {
  %n = call i32 @lml_demo(i32 3)
  ret void
}
'''


class Checker(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.dir = Path(temp.name)
        (self.dir / 'a').mkdir()
        (self.dir / 'tests').mkdir()
        self.src = self.dir / 'a/demo.ll'
        self.test = self.dir / 'tests/unit.ll'
        self.man = self.dir / 'a/lml-pkg.json'
        self.man.write_text(json.dumps(dict(platforms=['linux'], sources=['demo.ll'])))
        self.src.write_text(SOURCE)
        self.test.write_text(TEST)
        self.page = self.dir / 'docs/api/a.md'

    def run_check(self, **kwargs):
        with contextlib.redirect_stdout(io.StringIO()):
            return check(self.dir, **kwargs)

    def test_docs_and_drift(self):
        self.run_check(write=True)
        content = self.page.read_text()
        self.assertIn('tests/unit.ll#L3', content)
        self.assertIn('linux-aarch64', content)
        self.run_check()
        self.src.write_text(SOURCE.replace('supplied', 'input'))
        with self.assertRaisesRegex(ValueError, 'stale page'):
            self.run_check()

    def test_orphan(self):
        self.run_check(write=True)
        old = self.page.with_name('old.md')
        keep = self.page.with_name('notes.md')
        keep.write_text('manual')
        old.write_text(self.page.read_text())
        with self.assertRaisesRegex(ValueError, 'orphaned'):
            self.run_check()
        self.run_check(write=True)
        self.assertFalse(old.exists())
        self.assertTrue(keep.exists())

    def test_missing_contract(self):
        self.src.write_text(HEADER + BODY)
        with self.assertRaisesRegex(ValueError, 'missing ; API:'):
            self.run_check(write=True)

    def test_not_a_test(self):
        self.test.write_text('; call i32 @lml_demo(i32 1)\n@str = constant [17 x i8] c"call @lml_demo()"\n')
        with self.assertRaisesRegex(ValueError, 'no direct test'):
            self.run_check(write=True)

    def test_decl(self):
        self.test.write_text(TEST.replace('demo(i32)', 'demo(i64)'))
        with self.assertRaisesRegex(ValueError, 'declaration'):
            self.run_check(write=True)

    def test_function_address_space(self):
        self.src.write_text(SOURCE.replace('nounwind', 'local_unnamed_addr\n  addrspace(3) nounwind'))
        with self.assertRaisesRegex(ValueError, 'declaration'):
            self.run_check(write=True)
        self.test.write_text(TEST.replace('demo(i32)', 'demo(i32) addrspace(03)')
                             .replace('call i32', 'call addrspace(3) i32'))
        self.run_check(write=True)
        self.assertIn('declare i32 @lml_demo(i32 %n) addrspace(3)', self.page.read_text())
        self.src.write_text(SOURCE.replace('nounwind', 'addrspace(0) nounwind'))
        self.test.write_text(TEST)
        self.run_check(write=True)

    def test_platform_abi(self):
        self.man.write_text(json.dumps({'platforms': ['linux', 'windows'], 'targets': {
            'linux': {'sources': ['demo.ll']}, 'windows': {'sources': ['win.ll']}}}))
        win = self.src.with_name('win.ll')
        win.write_text(SOURCE.replace('i32', 'i64'))
        with self.assertRaisesRegex(ValueError, 'conflicting ABI'):
            self.run_check(write=True)
        win.write_text(SOURCE.replace('%n', '%m'))
        index = self.run_check(write=True)
        self.assertEqual(4, len(index.entries['lml_demo'].origins))

    def test_duplicate(self):
        self.src.write_text(SOURCE * 2)
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            self.run_check(write=True)

    def test_hidden(self):
        self.src.write_text(SOURCE + HEADER.replace('dso_local', 'hidden').replace('demo', 'hidden') + BODY)
        self.assertEqual(1, len(self.run_check(write=True).entries))

    def test_struct_names_are_types(self):
        self.assertEqual(signature('i32', '%A %x, %A %y'), signature('i32', '%A, %A'))
        self.assertNotEqual(signature('i32', '%A, %B'), signature('i32', '%A, %A'))
        self.assertNotEqual(signature('i32', 'i8 signext'), signature('i32', 'i8 zeroext'))

    def test_bad_attributes(self):
        with self.assertRaisesRegex(ValueError, 'captures'):
            Index.check_effects('fixture', 'ptr captures(none) %x', '', 'ret ptr %x')
        with self.assertRaisesRegex(ValueError, 'captures'):
            Index.check_effects('fixture', 'ptr captures(none) %x', '', '  %c = icmp eq ptr %y, %x')
        with self.assertRaisesRegex(ValueError, 'global access'):
            Index.check_effects('fixture', '', 'memory(none)', 'store i32 1, ptr @global')

    def test_captures_with_parameter_attributes_and_ordered_comparisons(self):
        with self.assertRaisesRegex(ValueError, 'captures'):
            Index.check_effects('fixture', 'ptr captures(none) align 8 %p', '', '  ret ptr %p')
        with self.assertRaisesRegex(ValueError, 'captures'):
            Index.check_effects('fixture', 'ptr readonly captures(none) %p', '', '  %a = ptrtoint ptr %p to i64')
        with self.assertRaisesRegex(ValueError, 'captures'):
            Index.check_effects(
                'fixture',
                '{ i32, ptr } %s, ptr noundef captures(none) readonly dereferenceable(16) %p, i32 %n',
                '',
                '  store ptr %p, ptr %out',
            )
        for pred in ('eq', 'ne', 'ult', 'ugt', 'ule', 'uge', 'slt', 'sgt', 'sle', 'sge'):
            with self.assertRaisesRegex(ValueError, 'captures'):
                Index.check_effects(
                    'fixture', 'ptr captures(none) align 8 %p, ptr %end', '',
                    f'  %c = icmp {pred} ptr %p, %end',
                )
            with self.assertRaisesRegex(ValueError, 'captures'):
                Index.check_effects(
                    'fixture', 'ptr %start, ptr captures(none) readonly %p', '',
                    f'  %c = icmp {pred} ptr %start, %p',
                )
        # Storing through %p, comparing an unrelated prefix %p2, or widening to address_is_null are sound.
        Index.check_effects('fixture', 'ptr captures(none) align 8 %p, ptr %v', '', '  store ptr %v, ptr %p')
        Index.check_effects('fixture', 'ptr captures(none) %p, ptr %p2', '', '  %c = icmp ult ptr %p2, null')
        Index.check_effects('fixture', 'ptr captures(address_is_null) align 8 %p', '', '  %c = icmp eq ptr %p, null')

    def test_cross_file_memory_consistency(self):
        # Clean matching pass (including whitespace/clause-order normalization and #N attribute groups).
        self.src.write_text(
            CONTRACT
            + 'define dso_local i32 @lml_demo(i32 %n) #1 {\n'
            + BODY
            + 'attributes #1 = { nounwind memory(argmem: read, inaccessiblemem: write) }\n'
        )
        self.test.write_text(
            'declare i32 @lml_demo(i32) nounwind memory(inaccessiblemem:write, argmem:  read)\n'
            'declare void @lml_external_outside_repo() nounwind memory(none)\n'
            'define internal void @test() nounwind {\n'
            '  %n = call i32 @lml_demo(i32 3)\n'
            '  ret void\n'
            '}\n'
        )
        self.run_check(write=True)

        # Omitting memory(...) on a declaration is conservative and allowed.
        self.test.write_text(TEST)
        self.run_check(write=True)

        # Stricter declaration than definition (argmem: read vs read) must fail.
        self.src.write_text(
            CONTRACT
            + 'define dso_local i32 @lml_demo(i32 %n) #1 {\n'
            + BODY
            + 'attributes #1 = { nounwind memory(read) }\n'
        )
        self.test.write_text(TEST.replace('demo(i32)', 'demo(i32) nounwind memory(argmem: read)'))
        with self.assertRaisesRegex(ValueError, r'declaration memory\(argmem: read\) != definition memory\(read\)'):
            self.run_check(write=True)

        # Stricter declaration than unconstrained default definition must fail.
        self.src.write_text(CONTRACT + 'define dso_local i32 @lml_demo(i32 %n) nounwind {\n' + BODY)
        self.test.write_text(TEST.replace('demo(i32)', 'demo(i32) nounwind memory(none)'))
        with self.assertRaisesRegex(ValueError, r'declaration memory\(none\) != definition default'):
            self.run_check(write=True)

        # Mismatched declaration (read vs argmem: read) must fail.
        self.src.write_text(CONTRACT + 'define dso_local i32 @lml_demo(i32 %n) nounwind memory(argmem: read) {\n' + BODY)
        self.test.write_text(TEST.replace('demo(i32)', 'demo(i32) nounwind memory(read)'))
        with self.assertRaisesRegex(ValueError, r'declaration memory\(read\) != definition memory\(argmem: read\)'):
            self.run_check(write=True)

        # Mismatched declaration of a hidden cross-file helper must also fail.
        self.src.write_text(
            SOURCE
            + 'define hidden i32 @lml_helper(i32 %n) nounwind memory(read) {\n'
            + BODY
        )
        self.test.write_text(
            'declare hidden i32 @lml_helper(i32) nounwind memory(none)\n' + TEST
        )
        with self.assertRaisesRegex(ValueError, r'lml_helper declaration memory\(none\) != definition memory\(read\)'):
            self.run_check(write=True)

        # Platform-specific definitions with differing memory(...): matching per-platform decl passes,
        # while a cross-platform/test decl conflicting with one platform fails.
        self.man.write_text(json.dumps({
            'platforms': ['linux', 'windows'],
            'targets': {
                'linux': {'sources': ['demo.ll', 'linux_user.ll']},
                'windows': {'sources': ['win.ll']},
            },
        }))
        self.src.write_text(SOURCE)
        self.src.with_name('win.ll').write_text(CONTRACT + 'define dso_local i32 @lml_demo(i32 %n) nounwind {\n' + BODY)
        self.src.with_name('linux_user.ll').write_text(
            'declare i32 @lml_demo(i32) nounwind memory(none)\n'
        )
        self.test.write_text(TEST)
        self.run_check(write=True)
        self.test.write_text(TEST.replace('demo(i32)', 'demo(i32) nounwind memory(none)'))
        with self.assertRaisesRegex(ValueError, r'declaration memory\(none\) != definition default'):
            self.run_check(write=True)

    def test_ambiguous_name(self):
        self.src.write_text(SOURCE.replace('demo', 'demo_fast'))
        with self.assertRaisesRegex(ValueError, 'ambiguous'):
            self.run_check(write=True)

    def test_struct_drift(self):
        self.src.write_text(SOURCE + '%struct.LmlA = type {i32}\n%struct.LmlA = type {i64}\n')
        with self.assertRaisesRegex(ValueError, 'layout mismatch'):
            self.run_check(write=True)

    def test_missing_source(self):
        self.src.with_name('missing.ll').write_text(SOURCE)
        with self.assertRaisesRegex(ValueError, 'manifest/source mismatch'):
            self.run_check(write=True)


if __name__ == '__main__':
    unittest.main()
