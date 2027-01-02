; tests/test_all.ll -- Comprehensive cross-platform CLI & security regression tests:
; path/slist/hash helpers, Win32 argv quoting, git/path/flag validators, split_git_spec,
; fail-closed zero-CRT output parser (Linux/Windows/macOS), native IR linter edge cases,
; decls extractor edge cases, manifest targets/precedence/round-trip & lockfile cleanup,
; plus OS backend tests via @test_platform_extra (tests/test_{win,linux,macos}.ll).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }
%struct.LmlDep = type { [128 x i8], [512 x i8] }
%struct.LmlManifest = type {
  [128 x i8], [64 x i8], [64 x i8], [32 x i8], [260 x i8], [260 x i8],
  i32, i32,
  %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList,
  ptr, i32, i32,
  ptr, i32, i32,
  %struct.LmlStrList,
  [16 x i8], [64 x i8],
  %struct.LmlStrList,
  ptr,
  %struct.LmlStrList, %struct.LmlStrList,
  [16 x i8], [260 x i8]
}
%struct.LmlLockEntry = type { [128 x i8], [512 x i8], [512 x i8], [68 x i8] }
%struct.LmlLockFile = type { ptr, i32, i32 }
%struct.LmlResolved = type { %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList, %struct.LmlLockFile, i32 }

; lml/test
declare void @lml_test_reset()
declare void @lml_test_record(ptr, i32)
declare i32 @lml_test_finish()

; lml/core
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_cstr(ptr, ptr)
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)

; cli/options.ll
%struct.CliOptions = type { [7 x ptr], i32, i32, i32, i32 }
declare hidden i32 @cli_parse_options(ptr, i32, ptr, ptr)
declare hidden i32 @cli_split_cmdline_checked(ptr, ptr)

; cli/os_common.ll
declare void @lml_str_list_init(ptr)
declare void @lml_str_list_free(ptr)
declare i32 @lml_str_list_push_dup(ptr, ptr)
declare ptr @lml_str_list_get(ptr, i32)
declare i32 @lml_str_list_push_unique(ptr, ptr, i32)
declare i64 @cli_hash_cstr(ptr)
declare void @cli_path_basename(ptr, ptr, i32)
declare void @cli_path_stem(ptr, ptr, i32)
declare void @cli_path_sanitize_id(ptr, ptr, i32)
declare i32 @lml_cli_quote_windows(i32, ptr, ptr)
declare void @cli_split_cmdline(ptr, ptr)
declare i32 @cli_validate_cpu_arg(ptr)
declare i32 @cli_validate_entry_sym(ptr)
declare i32 @cli_validate_proj_name(ptr)
declare i32 @cli_validate_lib_entries(ptr, i32)
declare i32 @cli_parse_opt_mode(ptr)
declare i32 @cli_parse_lto_mode(ptr)
declare i32 @cli_parse_pos_int(ptr)
declare i32 @cli_verify_zero_crt_output(ptr, i32, i32, i32, i32)
declare hidden i1 @cli_is_dotted_version(ptr) nounwind memory(read)
declare hidden i32 @cli_cmp_dotted_version(ptr, ptr) nounwind memory(read)

; cli/os_*.ll
declare i32 @cli_write_file_excl(ptr, ptr, i32)
declare i32 @cli_scan_files_ext_checked(ptr, ptr, i32, ptr)
declare i32 @cli_run_argv(ptr, ptr, ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_is_symlink(ptr)
declare i128 @cli_file_time_key(ptr)
declare i64 @cli_file_size(ptr)
declare i32 @cli_path_kind_nofollow(ptr)
declare void @cli_path_dirname(ptr, ptr, i32)
declare i32 @lml_os_pid()
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_move_file_replace(ptr, ptr)
declare i32 @cli_delete_file(ptr)
declare i32 @cli_remove_dir_recursive(ptr)

; cli/manifest_lock.ll
declare i32 @cli_is_valid_hex_sha(ptr)
declare i32 @cli_validate_github_base(ptr)
declare i32 @cli_validate_git_url(ptr)
declare i32 @cli_validate_git_ref(ptr)
declare i32 @cli_is_safe_rel_subpath(ptr)
declare i32 @cli_split_git_spec(ptr, ptr, i32, ptr, i32, ptr, i32)
declare i32 @cli_manifest_load(ptr, ptr, ptr, ptr)
declare i32 @cli_manifest_load_buf(ptr, i32, ptr, ptr, ptr) nounwind
declare i32 @cli_manifest_save(ptr, ptr)
declare void @cli_manifest_free(ptr)
declare void @cli_lock_init(ptr)
declare i32 @cli_lock_upsert(ptr, ptr, ptr, ptr, ptr)
declare i32 @cli_lock_save(ptr, ptr)
declare i32 @cli_lock_serialize(ptr, ptr)
declare i32 @cli_lock_load(ptr, ptr)
declare ptr @cli_lock_find(ptr, ptr)
declare void @cli_lock_free(ptr)
declare i32 @cli_join_confined(ptr, ptr, ptr, i32)
declare i32 @cli_pkg_supports_target(ptr, ptr, ptr)
declare i32 @cli_resolve_all(ptr, ptr, ptr, ptr, i32, i32, ptr)
declare void @cli_resolved_free(ptr)

; cli/lint_decls.ll
declare i32 @cli_lint_buffer(ptr, ptr, i32, i32)
declare i32 @cli_lint_file(ptr, i32)
declare i32 @cli_decls_extract_buffer(ptr, i32, ptr, ptr, ptr)
declare i32 @cli_doc_extract_buffer(ptr, i32, ptr)

; Platform-specific CLI OS backend tests
declare i32 @test_mkdir_exclusive(ptr)
declare i32 @lml_thread_affinity_cpu_count()
declare i64 @cli_spawn_argv(ptr, ptr)
declare hidden i64 @cli_wait_any(ptr, i32, ptr)
declare void @test_platform_extra(ptr)

; Test names
@t_cli_pth = private unnamed_addr constant [19 x i8] c"cli/path_and_slist\00", align 1
@t_cli_qte = private unnamed_addr constant [19 x i8] c"cli/win_argv_quote\00", align 1
@t_cli_git = private unnamed_addr constant [19 x i8] c"cli/git_validators\00", align 1
@t_cli_spc = private unnamed_addr constant [19 x i8] c"cli/split_git_spec\00", align 1
@t_cli_val = private unnamed_addr constant [21 x i8] c"cli/build_validators\00", align 1
@t_cli_crt = private unnamed_addr constant [20 x i8] c"cli/zero_crt_parser\00", align 1
@t_cli_lnt = private unnamed_addr constant [21 x i8] c"cli/lint_regressions\00", align 1
@t_cli_l23 = private unnamed_addr constant [16 x i8] c"cli/lint_llvm23\00", align 1
@t_cli_dcl = private unnamed_addr constant [22 x i8] c"cli/decls_regressions\00", align 1
@t_cli_man = private unnamed_addr constant [23 x i8] c"cli/manifest_roundtrip\00", align 1
@t_cli_mfw = private unnamed_addr constant [23 x i8] c"cli/macos_fw_and_alias\00", align 1
@t_cli_dia = private unnamed_addr constant [20 x i8] c"cli/rel_path_diamnd\00", align 1

; Path / hash / quote test data
@d_path_in = private unnamed_addr constant [21 x i8] c"C:\\foo\\bar\\hello.ll\00\00", align 1
@d_base_ex = private unnamed_addr constant [9 x i8] c"hello.ll\00", align 1
@d_stem_ex = private unnamed_addr constant [6 x i8] c"hello\00", align 1
@d_trail_in = private unnamed_addr constant [8 x i8] c"/a/b/c/\00", align 1
@d_trail_ex = private unnamed_addr constant [2 x i8] c"c\00", align 1
@d_san_in = private unnamed_addr constant [14 x i8] c"https://a.b/c\00", align 1
@d_san_ex = private unnamed_addr constant [14 x i8] c"https___a_b_c\00", align 1
@d_url_h1 = private unnamed_addr constant [25 x i8] c"https://a.com/org/repo_1\00", align 1
@d_url_h2 = private unnamed_addr constant [25 x i8] c"https://a.com/org/repo-1\00", align 1
@d_qa0 = private unnamed_addr constant [9 x i8] c"prog.exe\00", align 1
@d_qa1 = private unnamed_addr constant [10 x i8] c"a b \22c\22 d\00", align 1
@d_qa2 = private unnamed_addr constant [15 x i8] c"C:\\my dir\\sub\\\00", align 1

; Git / path security validator test data
@d_gh_ok = private unnamed_addr constant [16 x i8] c"lml-pkg/lml-std\00", align 1
@d_gh_bad1 = private unnamed_addr constant [19 x i8] c"--upload-pack=evil\00", align 1
@d_gh_bad2 = private unnamed_addr constant [14 x i8] c"org/repo\22;id;\00", align 1
@d_gu_ok1 = private unnamed_addr constant [32 x i8] c"https://github.com/org/repo.git\00", align 1
@d_gu_ok2 = private unnamed_addr constant [24 x i8] c"git@github.com:org/repo\00", align 1
@d_gu_ok3 = private unnamed_addr constant [39 x i8] c"git@my_host-1.example.com:org/repo.git\00", align 1
@d_gu_bad1 = private unnamed_addr constant [17 x i8] c"file:///etc/pass\00", align 1
@d_gu_bad2 = private unnamed_addr constant [12 x i8] c"ext::sh -c \00", align 1
@d_gu_bad3 = private unnamed_addr constant [15 x i8] c"--config=a=b/x\00", align 1
@d_gu_bad4 = private unnamed_addr constant [23 x i8] c"git@host!evil:org/repo\00", align 1
@d_gu_bad5 = private unnamed_addr constant [21 x i8] c"git@host(1):org/repo\00", align 1
@d_gu_bad6 = private unnamed_addr constant [20 x i8] c"git@host)1:org/repo\00", align 1
@d_gu_bad7 = private unnamed_addr constant [17 x i8] c"git@a@b:org/repo\00", align 1
@d_gu_bad8 = private unnamed_addr constant [20 x i8] c"git@host+1:org/repo\00", align 1
@d_gr_ok = private unnamed_addr constant [12 x i8] c"release/1.0\00", align 1
@d_gr_bad1 = private unnamed_addr constant [12 x i8] c"--git-dir=x\00", align 1
@d_gr_bad2 = private unnamed_addr constant [9 x i8] c"main foo\00", align 1
@d_sha_ok = private unnamed_addr constant [41 x i8] c"0123456789abcdef0123456789abcdef01234567\00", align 1
@d_sha_bad1 = private unnamed_addr constant [12 x i8] c"../tmp/evil\00", align 1
@d_sha_bad2 = private unnamed_addr constant [41 x i8] c"0123456789abcdef0123456789abcdef0123456g\00", align 1
@d_sub_ok = private unnamed_addr constant [9 x i8] c"core/sub\00", align 1
@d_sub_bad1 = private unnamed_addr constant [10 x i8] c"../escape\00", align 1
@d_sub_bad2 = private unnamed_addr constant [9 x i8] c"/abs/dir\00", align 1
@d_sub_bad3 = private unnamed_addr constant [7 x i8] c"C:\\win\00", align 1

; split_git_spec test data (H7)
@d_sp_ssh = private unnamed_addr constant [32 x i8] c"git@github.com:org/repo@v1#core\00", align 1
@d_sp_ssh_b = private unnamed_addr constant [24 x i8] c"git@github.com:org/repo\00", align 1
@d_sp_uinfo = private unnamed_addr constant [45 x i8] c"https://user:pass@git.example/org/r@main#sub\00", align 1
@d_sp_uinfo_b = private unnamed_addr constant [36 x i8] c"https://user:pass@git.example/org/r\00", align 1
@d_sp_v1 = private unnamed_addr constant [3 x i8] c"v1\00", align 1
@d_sp_core = private unnamed_addr constant [5 x i8] c"core\00", align 1
@d_sp_main = private unnamed_addr constant [5 x i8] c"main\00", align 1
@d_sp_sub = private unnamed_addr constant [4 x i8] c"sub\00", align 1

; Build / flag validator test data (C2 / M5 / M6)
@d_cpu_ok = private unnamed_addr constant [10 x i8] c"x86-64-v3\00", align 1
@d_cpu_bad = private unnamed_addr constant [12 x i8] c"x86 -B/evil\00", align 1
@d_ent_ok = private unnamed_addr constant [15 x i8] c"mainCRTStartup\00", align 1
@d_ent_bad = private unnamed_addr constant [13 x i8] c"_start -Wl,x\00", align 1
@d_pn_ok = private unnamed_addr constant [10 x i8] c"my_app-01\00", align 1
@d_pn_bad1 = private unnamed_addr constant [7 x i8] c"../app\00", align 1
@d_pn_bad2 = private unnamed_addr constant [10 x i8] c"--windows\00", align 1
@d_lib_w_ok = private unnamed_addr constant [13 x i8] c"kernel32.lib\00", align 1
@d_lib_w_bad = private unnamed_addr constant [7 x i8] c"/FORCE\00", align 1
@d_lib_l_ok = private unnamed_addr constant [6 x i8] c"-lssl\00", align 1
@d_lib_l_bad = private unnamed_addr constant [8 x i8] c"-B/evil\00", align 1
@d_lib_m_fw = private unnamed_addr constant [11 x i8] c"-framework\00", align 1
@d_lib_m_cc = private unnamed_addr constant [6 x i8] c"Cocoa\00", align 1
@d_lib_m_bad = private unnamed_addr constant [10 x i8] c"-Wl,-evil\00", align 1
@d_o2 = private unnamed_addr constant [3 x i8] c"O2\00", align 1
@d_o9 = private unnamed_addr constant [3 x i8] c"O9\00", align 1

; Abbreviated llvm-readobj and llvm-objdump reports. Lengths include embedded NULs.
@crt_elf_ok = private unnamed_addr constant [156 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0AProgramHeaders [\0A  ProgramHeader {\0A    Type: PT_LOAD (0x1)\0A  }\0A]\0ANeededLibraries [\0A]\0A\00"
@crt_elf_inline = private unnamed_addr constant [91 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [ ]\0A\00"
@crt_elf_inline_lib = private unnamed_addr constant [101 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [ libc.so.6 ]\0A\00"
@crt_elf_trailing = private unnamed_addr constant [96 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [] extra\0A\00"
@crt_elf_lib = private unnamed_addr constant [105 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [\0A  libc++.so.1\0A]\0A\00"
@crt_elf_missing = private unnamed_addr constant [71 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0A\00"
@crt_elf_interp = private unnamed_addr constant [158 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0AProgramHeaders [\0A  ProgramHeader {\0A    Type: PT_INTERP (0x3)\0A  }\0A]\0ANeededLibraries [\0A]\0A\00"
@crt_elf_second = private unnamed_addr constant [109 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [\0A]\0ANeededLibraries [\0A\00"
@crt_elf_long = private unnamed_addr constant [613 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [\0A                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                libc.so.6\0A]\0A\00"
@crt_elf_nul = private unnamed_addr constant [104 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [\0A  \00libc.so.6\0A]\0A\00"
@crt_elf_object = private unnamed_addr constant [92 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Relocatable (0x1)\0A}\0ANeededLibraries [\0A]\0A\00"
@crt_win_ok = private unnamed_addr constant [202 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0A\00"
@crt_win_elf = private unnamed_addr constant [91 x i8] c"File: app\0AFormat: ELF64-x86-64\0AElfHeader {\0A  Type: Executable (0x2)\0A}\0ANeededLibraries [\0A]\0A\00"
@crt_win_file = private unnamed_addr constant [15 x i8] c"File: app.exe\0A\00"
@crt_win_truncated = private unnamed_addr constant [232 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0AImport {\0A  Name: KERNEL32.dll\0A\00"
@crt_win_empty = private unnamed_addr constant [221 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0AImport {\0A  Name:\0A}\0A\00"
@crt_win_other = private unnamed_addr constant [231 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0AImport {\0A  Name: OTHER.dll\0A}\0A\00"
@crt_win_ucrt = private unnamed_addr constant [234 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0AImport {\0A  Name: ucrtbase.dll\0A}\0A\00"
@crt_win_msvcp = private unnamed_addr constant [234 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0AImport {\0A  Name: MSVCP140.dll\0A}\0A\00"
@crt_win_shcore_api = private unnamed_addr constant [258 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0AImport {\0A  Name: api-ms-win-shcore-scaling-l1-1-1.dll\0A}\0A\00"
@crt_win_apicrt = private unnamed_addr constant [255 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.exe\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImport {\0A  Name: KERNEL32.dll\0A  ImportLookupTableRVA: 0x2030\0A  ImportAddressTableRVA: 0x2040\0A  Symbol: ExitProcess (0)\0A}\0AImport {\0A  Name: api-ms-win-crt-runtime-l1-1-0.dll\0A}\0A\00"
@crt_win_object = private unnamed_addr constant [125 x i8] c"File: C:\5Cucrt\5Cbuild\5Capp.obj\0AFormat: COFF-x86-64\0AArch: x86_64\0AAddressSize: 64bit\0AImageFileHeader {\0A  OptionalHeaderSize: 0\0A}\0A\00"
@crt_mac_ok = private unnamed_addr constant [105 x i8] c"/usr/local/tmp/app:\0A\09/usr/lib/libSystem.B.dylib (compatibility version 1.0.0, current version 1336.0.0)\0A\00"
@crt_mac_fw = private unnamed_addr constant [240 x i8] c"/usr/local/tmp/app:\0A\09/usr/lib/libSystem.B.dylib (compatibility version 1.0.0, current version 1336.0.0)\0A\09/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation (compatibility version 1.0.0, current version 1336.0.0)\0A\00"
@crt_mac_swift = private unnamed_addr constant [190 x i8] c"/usr/local/tmp/app:\0A\09/usr/lib/libSystem.B.dylib (compatibility version 1.0.0, current version 1336.0.0)\0A\09/usr/lib/libswiftCore.dylib (compatibility version 1.0.0, current version 1336.0.0)\0A\00"
@crt_mac_header = private unnamed_addr constant [6 x i8] c"app:\0A\00"
@crt_mac_space = private unnamed_addr constant [61 x i8] c"/usr/local/tmp/app:\0A\09/usr/lib/libSystem.B.dylib extra.dylib\0A\00"
@crt_mac_paren = private unnamed_addr constant [61 x i8] c"/usr/local/tmp/app:\0A\09/usr/lib/libSystem.B.dylib(test).dylib\0A\00"
@crt_mac_up = private unnamed_addr constant [204 x i8] c"/usr/local/tmp/app:\0A\09/usr/lib/libSystem.B.dylib (compatibility version 1.0.0, current version 1336.0.0)\0A\09/System/Library/Frameworks/../Other.dylib (compatibility version 1.0.0, current version 1336.0.0)\0A\00"
@crt_mac_missing = private unnamed_addr constant [156 x i8] c"/usr/local/tmp/app:\0A\09/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation (compatibility version 1.0.0, current version 1336.0.0)\0A\00"

; Report, byte length, OS, explicit libraries, expected verdict.
%CrtCase = type { ptr, i32, i32, i32, i32 }
@crt_cases = private constant [32 x %CrtCase] [
  %CrtCase { ptr @crt_elf_ok, i32 155, i32 1, i32 0, i32 1 },
  %CrtCase { ptr @crt_elf_inline, i32 90, i32 1, i32 0, i32 1 },
  %CrtCase { ptr @crt_elf_inline_lib, i32 100, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_trailing, i32 95, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_lib, i32 104, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_missing, i32 70, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_interp, i32 157, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_second, i32 108, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_long, i32 612, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_nul, i32 103, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_object, i32 91, i32 1, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_ok, i32 201, i32 0, i32 0, i32 1 },
  %CrtCase { ptr @crt_win_elf, i32 90, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_file, i32 14, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_truncated, i32 231, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_empty, i32 220, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_other, i32 230, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_ucrt, i32 233, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_msvcp, i32 233, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_shcore_api, i32 257, i32 0, i32 0, i32 1 },
  %CrtCase { ptr @crt_win_apicrt, i32 254, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_win_object, i32 124, i32 0, i32 0, i32 0 },
  %CrtCase { ptr @crt_mac_ok, i32 104, i32 2, i32 0, i32 1 },
  %CrtCase { ptr @crt_mac_fw, i32 239, i32 2, i32 1, i32 1 },
  %CrtCase { ptr @crt_mac_swift, i32 189, i32 2, i32 1, i32 0 },
  %CrtCase { ptr @crt_mac_header, i32 5, i32 2, i32 0, i32 0 },
  %CrtCase { ptr @crt_mac_space, i32 60, i32 2, i32 0, i32 0 },
  %CrtCase { ptr @crt_mac_paren, i32 60, i32 2, i32 0, i32 0 },
  %CrtCase { ptr @crt_mac_up, i32 203, i32 2, i32 1, i32 0 },
  %CrtCase { ptr @crt_mac_missing, i32 155, i32 2, i32 1, i32 0 },
  %CrtCase { ptr @crt_mac_fw, i32 239, i32 2, i32 0, i32 0 },
  %CrtCase { ptr @crt_elf_ok, i32 0, i32 1, i32 0, i32 0 }
]

; Linter regression test inputs (H9)
@d_fname = private unnamed_addr constant [8 x i8] c"mem.ll\00\00", align 1
@d_nofile = private unnamed_addr constant [12 x i8] c"/missing.ll\00"
@ir_clean = private unnamed_addr constant [129 x i8] c"define dso_local float @ok() {\0Aentry:\0A  %a = alloca i32\0A  %x = fadd float 5.000000e-01, f0x400CCCCD\0A  ret float %x\0A}\0A\00\00\00\00\00\00\00\00\00\00\00\00", align 1
@ir_clean_fp = private unnamed_addr constant [151 x i8] c"define dso_local float @ml(\0A  i32 %n\0A) nounwind {\0Aentry:\0A  %a = alloca i32\0A  br label %body\0Abody:\0A  %alloca = add i32 %n, 1\0A  ret float f0x00000001\0A}\0A\00", align 1
@ir_bad_dec = private unnamed_addr constant [100 x i8] c"define dso_local float @bad(float %x) {\0Aentry:\0A  %r = fadd float %x, 2.200000e+00\0A  ret float %r\0A}\0A\00", align 1
@ir_bad_hex = private unnamed_addr constant [84 x i8] c"define dso_local float @badh() {\0Aentry:\0A  ret float 0x400199999999999A\0A}\0A\00\00\00\00\00\00\00\00\00\00\00", align 1
@ir_bad_oor = private unnamed_addr constant [74 x i8] c"define dso_local float @bado() {\0Aentry:\0A  ret float 0x47F0000000000000\0A}\0A\00", align 1
@ir_bad_sub = private unnamed_addr constant [74 x i8] c"define dso_local float @bads() {\0Aentry:\0A  ret float 0x3690000000000000\0A}\0A\00", align 1
@ir_bad_exp = private unnamed_addr constant [64 x i8] c"define dso_local float @bade() {\0Aentry:\0A  ret float 1.0e+500\0A}\0A\00", align 1
@ir_bad_vec = private unnamed_addr constant [99 x i8] c"define dso_local <2 x float> @badv() {\0Aentry:\0A  ret <2 x float> <float 0.0, float 2.200000e+00>\0A}\0A\00", align 1
@ir_bad_tab = private unnamed_addr constant [68 x i8] c"define dso_local float @badt() {\0Aentry:\0A  ret float\092.200000e+00\0A}\0A\00", align 1
@ir_bad_alloca = private unnamed_addr constant [96 x i8] c"define dso_local void @bada() {\0Aentry:\0A  br label %loop\0Aloop:\0A  %x = alloca i32\0A  ret void\0A}\0A\00\00\00", align 1

; Keep the invalid legacy hex inputs above to exercise precise diagnostics.
; LLVM 23 linter test inputs (modern accepted forms & deprecated/removed rejected forms)
@ir23_clean_attrs = private unnamed_addr constant [386 x i8] c"declare i32 @ext_ok(ptr writeonly captures(none)) memory(none)\0Aattributes #0 = { nounwind memory(write) }\0A@s_ign = private constant [49 x i8] c\22readonly nocapture x86_mmx @llvm.convert.to.fp16\\00\22\0A; readonly readnone writeonly nocapture x86_mmx @llvm.convert.from.fp16\0Adefine dso_local i32 @readonly(ptr readonly captures(none) %nocapture) nounwind memory(read) {\0Aentry:\0A  ret i32 0\0A}\0A\00", align 1
@ir23_clean_floats = private unnamed_addr constant [443 x i8] c"declare void @sink(float)\0Adefine dso_local <2 x float> @ok23(float %x) nounwind {\0Aentry:\0A  %a = fadd float %x, f0x400CCCCD\0A  %b = fadd float f0x00000001, 0x1.8p+0\0A  %c = fadd float -0x1.99999ap+1, 0x1.fffffep+127\0A  %d = fadd float 0x1.0p-149, 0x0.0p+500\0A  %e = fadd float +inf, -inf\0A  %f = fadd float +qnan, -qnan\0A  call void @sink(float +nan(0x1))\0A  call void @sink(float -snan(0x3fffff))\0A  ret <2 x float> <float f0x3F800000, float +inf>\0A}\0A\00", align 1
@ir23_bad_ro = private unnamed_addr constant [30 x i8] c"declare i32 @f(ptr) readonly\0A\00", align 1
@ir23_bad_rn = private unnamed_addr constant [30 x i8] c"declare i32 @f(ptr) readnone\0A\00", align 1
@ir23_bad_wo = private unnamed_addr constant [31 x i8] c"declare i32 @f(ptr) writeonly\0A\00", align 1
@ir23_bad_nc = private unnamed_addr constant [31 x i8] c"declare i32 @f(ptr nocapture)\0A\00", align 1
@ir23_bad_ml = private unnamed_addr constant [89 x i8] c"define dso_local i32 @ml(\0A  ptr nocapture %p\0A) nounwind readonly {\0Aentry:\0A  ret i32 0\0A}\0A\00", align 1
@ir23_bad_ag = private unnamed_addr constant [39 x i8] c"attributes #0 = { nounwind readonly }\0A\00", align 1
@ir23_bad_to16 = private unnamed_addr constant [46 x i8] c"declare i16 @llvm.convert.to.fp16.f32(float)\0A\00", align 1
@ir23_bad_fr16 = private unnamed_addr constant [48 x i8] c"declare float @llvm.convert.from.fp16.f32(i16)\0A\00", align 1
@ir23_bad_mmx = private unnamed_addr constant [61 x i8] c"define x86_mmx @mmx(x86_mmx %a) {\0Aentry:\0A  ret x86_mmx %a\0A}\0A\00", align 1
@ir23_bad_f0x_s = private unnamed_addr constant [53 x i8] c"define float @f() {\0Aentry:\0A  ret float f0x400CCCC\0A}\0A\00", align 1
@ir23_bad_f0x_2 = private unnamed_addr constant [88 x i8] c"define float @f(float %x) {\0Aentry:\0A  %r = fadd float %x, f0x400CCCCD0\0A  ret float %r\0A}\0A\00", align 1
@ir23_bad_f0x_c = private unnamed_addr constant [54 x i8] c"define float @f() {\0Aentry:\0A  ret float F0x400CCCCD\0A}\0A\00", align 1
@ir23_bad_hex8 = private unnamed_addr constant [53 x i8] c"define float @f() {\0Aentry:\0A  ret float 0x3FF00000\0A}\0A\00", align 1
@ir23_bad_c99_ov = private unnamed_addr constant [53 x i8] c"define float @f() {\0Aentry:\0A  ret float 0x1.0p+128\0A}\0A\00", align 1
@ir23_bad_c99_un = private unnamed_addr constant [53 x i8] c"define float @f() {\0Aentry:\0A  ret float 0x1.0p-150\0A}\0A\00", align 1
@ir23_bad_c99_in = private unnamed_addr constant [63 x i8] c"define float @f() {\0Aentry:\0A  ret float 0x1.999999999999ap+1\0A}\0A\00", align 1
@ir23_bad_sp_hi = private unnamed_addr constant [47 x i8] c"define float @f() {\0Aentry:\0A  ret float +Inf\0A}\0A\00", align 1
@ir23_bad_sp_un = private unnamed_addr constant [46 x i8] c"define float @f() {\0Aentry:\0A  ret float NaN\0A}\0A\00", align 1
@ir23_bad_sp_np = private unnamed_addr constant [49 x i8] c"define float @f() {\0Aentry:\0A  ret float +nan()\0A}\0A\00", align 1
@ir23_bad_sel = private unnamed_addr constant [109 x i8] c"define float @f(i1 %c) {\0Aentry:\0A  %r = select i1 %c, float f0x3F800000, float 2.200000e+00\0A  ret float %r\0A}\0A\00", align 1

; Decls regression test inputs (H10)
@ir_decls_in = private unnamed_addr constant [329 x i8] c"%struct.Opq = type opaque\0A%struct.Arr = type [4 x i32]\0A%struct.Pkd = type <{ i8, i32 }>\0A%struct.Mul = type {\0A  i32,\0A  ptr\0A}\0Adefine internal void @priv_fn() {\0Aentry:\0A  ret void\0A}\0Adefine i32 @plain_fn({ i32, ptr } %s, i64 %n) nounwind {\0Aentry:\0A  ret i32 0\0A}\0Adefine external i32 @ml_fn(\0A  ptr %a,\0A  i32 %b\0A) {\0Aentry:\0A  ret i32 0\0A}\0A\00", align 1
@d_decl_opq = private unnamed_addr constant [26 x i8] c"%struct.Opq = type opaque\00", align 1
@d_decl_arr = private unnamed_addr constant [29 x i8] c"%struct.Arr = type [4 x i32]\00", align 1
@d_decl_pkd = private unnamed_addr constant [33 x i8] c"%struct.Pkd = type <{ i8, i32 }>\00", align 1
@d_decl_mul = private unnamed_addr constant [21 x i8] c"%struct.Mul = type {\00", align 1
@d_decl_pln = private unnamed_addr constant [41 x i8] c"declare i32 @plain_fn({ i32, ptr }, i64)\00", align 1
@d_decl_mlf = private unnamed_addr constant [29 x i8] c"declare i32 @ml_fn(ptr, i32)\00", align 1
@d_decl_prv = private unnamed_addr constant [9 x i8] c"@priv_fn\00", align 1

; Manifest round-trip & M3 precedence & lockfile error test data (C4 / M3 / M7)
@d_man_f = private unnamed_addr constant [10 x i8] c"/lml.json\00"
@d_lk_f = private unnamed_addr constant [10 x i8] c"/lml.lock\00"
@d_man_json = private unnamed_addr constant [165 x i8] c"{\22name\22:\22p\22,\22optLevel\22:\22O3\22,\22cpu\22:\22native\22,\22winLibs\22:[\22kernel32.lib\22],\22customKey\22:42,\22targets\22:{\22linux-x86_64\22:{\22entry\22:\22arch_entry\22},\22linux\22:{\22entry\22:\22os_entry\22}}}\00", align 1
@d_lk_bad = private unnamed_addr constant [40 x i8] c"{\22packages\22:{\22a\22:{\22commit\22:\22abc\22 BROKEN\00", align 1
@d_o3 = private unnamed_addr constant [3 x i8] c"O3\00", align 1
@d_nat = private unnamed_addr constant [7 x i8] c"native\00", align 1
@d_lin = private unnamed_addr constant [6 x i8] c"linux\00", align 1
@d_x64 = private unnamed_addr constant [7 x i8] c"x86_64\00", align 1
@d_arch_ent = private unnamed_addr constant [11 x i8] c"arch_entry\00", align 1
@d_k_targets = private unnamed_addr constant [10 x i8] c"\22targets\22\00", align 1
@d_k_winlibs = private unnamed_addr constant [10 x i8] c"\22winLibs\22\00", align 1
@d_k_custom = private unnamed_addr constant [12 x i8] c"\22customKey\22\00", align 1

; Verifier regression data (macOS multi-framework dedup, shorthand platform aliases, relative path diamond)
@d_mac = private unnamed_addr constant [6 x i8] c"macos\00", align 1
@d_a64 = private unnamed_addr constant [8 x i8] c"aarch64\00", align 1
@d_fw_cf = private unnamed_addr constant [15 x i8] c"CoreFoundation\00", align 1
@d_short_ent = private unnamed_addr constant [10 x i8] c"short_ent\00", align 1
@d_fw_man_f = private unnamed_addr constant [16 x i8] c"/framework.json\00"
@d_fw_man_j = private unnamed_addr constant [171 x i8] c"{\22name\22:\22fw\22,\22libs\22:[\22-framework\22,\22Cocoa\22,\22-framework\22,\22CoreFoundation\22,\22-framework\22,\22Cocoa\22],\22platforms\22:[\22macos-arm64\22],\22targets\22:{\22macos-arm64\22:{\22entry\22:\22short_ent\22}}}\00"
@d_sh_man_j = private unnamed_addr constant [113 x i8] c"{\22name\22:\22sh\22,\22platforms\22:[\22linux-x64\22],\22targets\22:{\22linux-x64\22:{\22entry\22:\22short_ent\22},\22linux\22:{\22entry\22:\22os_ent\22}}}\00", align 1
@d_dia_a = private unnamed_addr constant [3 x i8] c"/a\00"
@d_dia_b = private unnamed_addr constant [7 x i8] c"/sub/b\00"
@d_dia_u1 = private unnamed_addr constant [6 x i8] c"/util\00"
@d_dia_u2 = private unnamed_addr constant [10 x i8] c"/sub/util\00"
@d_dia_mf = private unnamed_addr constant [10 x i8] c"/lml.json\00"
@d_dia_af = private unnamed_addr constant [16 x i8] c"/a/lml-pkg.json\00"
@d_dia_bf = private unnamed_addr constant [20 x i8] c"/sub/b/lml-pkg.json\00"
@d_dia_u1f = private unnamed_addr constant [19 x i8] c"/util/lml-pkg.json\00"
@d_dia_u2f = private unnamed_addr constant [23 x i8] c"/sub/util/lml-pkg.json\00"
@d_dia_mj = private unnamed_addr constant [60 x i8] c"{\22name\22:\22r\22,\22dependencies\22:{\22a\22:\22path:a\22,\22b\22:\22path:sub/b\22}}\00", align 1
@d_dia_abj = private unnamed_addr constant [62 x i8] c"{\22name\22:\22x\22,\22sources\22:[],\22dependencies\22:{\22u\22:\22path:../util\22}}\00", align 1
@d_dia_shared = private unnamed_addr constant [65 x i8] c"{\22name\22:\22x\22,\22sources\22:[],\22dependencies\22:{\22u\22:\22path:../../util\22}}\00"
@d_dia_uj = private unnamed_addr constant [26 x i8] c"{\22name\22:\22u\22,\22sources\22:[]}\00", align 1

; Audit v2 regression test data (LML-H3/H6/M1..M5/M7/L1/L4/L6/L7)
@t_aud_lnt = private unnamed_addr constant [21 x i8] c"audit/lint_llvm23_v2\00", align 1
@t_aud_dcl = private unnamed_addr constant [15 x i8] c"audit/decls_v2\00", align 1
@t_aud_uqp = private unnamed_addr constant [21 x i8] c"audit/url_quote_path\00", align 1
@t_aud_lkj = private unnamed_addr constant [20 x i8] c"audit/lock_and_json\00", align 1
@t_opt_lpj = private unnamed_addr constant [21 x i8] c"cli/lto_profile_jobs\00", align 1
@d_lto_full = private unnamed_addr constant [5 x i8] c"full\00", align 1
@d_lto_thin = private unnamed_addr constant [5 x i8] c"THIN\00", align 1
@d_lto_bad = private unnamed_addr constant [5 x i8] c"fast\00", align 1
@d_j_ok1 = private unnamed_addr constant [2 x i8] c"1\00", align 1
@d_j_ok16 = private unnamed_addr constant [3 x i8] c"16\00", align 1
@d_j_bad0 = private unnamed_addr constant [2 x i8] c"0\00", align 1
@d_j_badn = private unnamed_addr constant [3 x i8] c"-2\00", align 1
@d_j_bada = private unnamed_addr constant [4 x i8] c"abc\00", align 1
@d_j_badb = private unnamed_addr constant [7 x i8] c"999999\00", align 1
@d_lp_f = private unnamed_addr constant [10 x i8] c"/lml.json\00"
@d_lp_json = private unnamed_addr constant [111 x i8] c"{\22name\22:\22lp\22,\22lto\22:\22thin\22,\22profile\22:\22p.afdo\22,\22targets\22:{\22linux-x86_64\22:{\22lto\22:\22full\22,\22profile\22:\22linux.afdo\22}}}\00", align 1
@d_lp_thin_lo = private unnamed_addr constant [5 x i8] c"thin\00", align 1
@d_lp_p1 = private unnamed_addr constant [7 x i8] c"p.afdo\00", align 1
@d_lp_p2 = private unnamed_addr constant [11 x i8] c"linux.afdo\00", align 1
@d_k_lto = private unnamed_addr constant [6 x i8] c"\22lto\22\00", align 1
@d_k_profile = private unnamed_addr constant [10 x i8] c"\22profile\22\00", align 1
@a_ir_h6 = private unnamed_addr constant [100 x i8] c"define { i32, i32 } @f(\0A  ptr nocapture %p) readonly {\0Aentry:\0A  ret { i32, i32 } zeroinitializer\0A}\0A\00", align 1
@a_ir_m1 = private unnamed_addr constant [82 x i8] c"define void @f() {\0Aentry:\0A  ret void, !readonly !0, !nocapture !1, !x86_mmx !2\0A}\0A\00", align 1
@a_ir_m2_ag = private unnamed_addr constant [56 x i8] c"attributes #0 = {\0A  nounwind\0A  readonly\0A  argmemonly\0A}\0A\00", align 1
@a_ir_m2_dc = private unnamed_addr constant [110 x i8] c"declare void @ext(\0A  ptr nocapture)\0A  readonly\0A  inaccessiblememonly\0Adefine void @ok() {\0Aentry:\0A  ret void\0A}\0A\00", align 1
@a_ir_m2_call_bad = private unnamed_addr constant [222 x i8] c"define void @f(ptr %fp, ptr %p) {\0Aentry:\0A  call void @g(ptr nocapture %p) readonly\0A  %fd = call i32 (ptr, ...) @open(ptr readonly %p) inaccessiblemem_or_argmemonly\0A  call void %fp(ptr nocapture %p) writeonly\0A  ret void\0A}\0A\00", align 1
@a_ir_m2_call_ok = private unnamed_addr constant [160 x i8] c"define void @f(ptr %fp, ptr %p) {\0Aentry:\0A  call void @g(ptr readonly %p) memory(read)\0A  call void %fp(ptr writeonly %p) memory(argmem: readwrite)\0A  ret void\0A}\0A\00", align 1
@a_ir_m3_dyadic = private unnamed_addr constant [73 x i8] c"define float @f() {\0Aentry:\0A  ret float 0.0000038109719753265380859375\0A}\0A\00", align 1
@a_ir_m3_1e0 = private unnamed_addr constant [46 x i8] c"define float @f() {\0Aentry:\0A  ret float 1e0\0A}\0A\00", align 1
@a_ir_m3_dot5 = private unnamed_addr constant [45 x i8] c"define float @f() {\0Aentry:\0A  ret float .5\0A}\0A\00", align 1
@a_ir_m3_nan = private unnamed_addr constant [83 x i8] c"define float @f() {\0Aentry:\0A  %a = fadd float nan(0x1), snan(0x2)\0A  ret float %a\0A}\0A\00", align 1
@a_ir_m3_long = private unnamed_addr constant [168 x i8] c"define float @f() {\0Aentry:\0A  ret float 0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001\0A}\0A\00", align 1
@a_ir_m3_phi = private unnamed_addr constant [100 x i8] c"define float @f(i1 %c) {\0Aentry:\0A  %v = phi float\0A    [ 0.1, %a ],\0A    [ 0.2, %b ]\0A  ret float %v\0A}\0A\00", align 1
@a_ir_l4_oor = private unnamed_addr constant [51 x i8] c"define float @f() {\0Aentry:\0A  ret float 1.0e+200\0A}\0A\00", align 1
@a_ir_l4_1l = private unnamed_addr constant [108 x i8] c"define void @f() { ret void }\0Adefine void @g() {\0Aentry: %a = alloca i32\0Aloop: %b = alloca i32\0A  ret void\0A}\0A\00", align 1
@a_ir_m7_in = private unnamed_addr constant [167 x i8] c"%foo = typeinfo\0A%S_cm = type {\0A  i32, ; comment with }\0A  i64\0A}\0Adefine dso_local { i32, i32 } @ret_pair(i32 %x) nounwind {\0Aentry:\0A  ret { i32, i32 } zeroinitializer\0A}\0A\00", align 1
@a_m7_ok1 = private unnamed_addr constant [36 x i8] c"declare { i32, i32 } @ret_pair(i32)\00", align 1
@a_m7_ok2 = private unnamed_addr constant [47 x i8] c"%S_cm = type {\0A  i32, ; comment with }\0A  i64\0A}\00", align 1
@a_m7_no1 = private unnamed_addr constant [9 x i8] c"typeinfo\00", align 1
@a_u_bad1 = private unnamed_addr constant [21 x i8] c"ssh://-evil/repo.git\00", align 1
@a_u_bad2 = private unnamed_addr constant [26 x i8] c"ssh://user@-evil/repo.git\00", align 1
@a_u_bad3 = private unnamed_addr constant [25 x i8] c"https://.hidden/repo.git\00", align 1
@a_u_bad4 = private unnamed_addr constant [18 x i8] c"https:///repo.git\00", align 1
@a_u_bad5 = private unnamed_addr constant [30 x i8] c"git://-oProxyCommand=id/x.git\00", align 1
@a_u_bad6 = private unnamed_addr constant [23 x i8] c"git@.evil:org/repo.git\00", align 1
@a_u_bad7 = private unnamed_addr constant [24 x i8] c"ssh://a@b@host/repo.git\00", align 1
@a_u_ok1 = private unnamed_addr constant [32 x i8] c"https://github.com/org/repo.git\00", align 1
@a_u_ok2 = private unnamed_addr constant [37 x i8] c"ssh://git@github.com:22/org/repo.git\00", align 1
@a_q_cmd = private unnamed_addr constant [28 x i8] c"prog \22hello \22\22world\22\22\22 tail\00", align 1
@a_q_ex1 = private unnamed_addr constant [14 x i8] c"hello \22world\22\00", align 1
@a_q_ex2 = private unnamed_addr constant [5 x i8] c"tail\00", align 1
@tmp_confined = private unnamed_addr constant [20 x i8] c"build/lml_confined_\00"
@a_jc_base = private unnamed_addr constant [2 x i8] c"/\00"
@a_jc_rel = private unnamed_addr constant [12 x i8] c"sub/file.ll\00", align 1
@a_j_man_tr = private unnamed_addr constant [23 x i8] c"{\22name\22:\22ok\22} trailing\00", align 1
@a_j_lk_tr = private unnamed_addr constant [36 x i8] c"{\22version\22:1,\22packages\22:{}} garbage\00", align 1
@a_j_f = private unnamed_addr constant [14 x i8] c"/invalid.json\00"
@a_lk_mf = private unnamed_addr constant [10 x i8] c"/lml.json\00"
@a_lk_lf = private unnamed_addr constant [10 x i8] c"/lml.lock\00"
@active_only = private unnamed_addr constant [70 x i8] c"{\22name\22:\22app\22,\22platforms\22:[\22linux\22],\22dependencies\22:{\22u\22:\22path:util\22}}\00"
@active_name = private unnamed_addr constant [2 x i8] c"u\00"
@stale_sha = private unnamed_addr constant [41 x i8] c"fedcba9876543210fedcba9876543210fedcba98\00"
@a_lk_mj = private unnamed_addr constant [88 x i8] c"{\22name\22:\22app\22,\22targets\22:{\22windows\22:{\22dependencies\22:{\22winpkg\22:\22github:org/winpkg#v1\22}}}}\00", align 1
@a_lk_bad = private unnamed_addr constant [24 x i8] c"{ \22packages\22: { CORRUPT\00", align 1
@a_lk_ok = private unnamed_addr constant [294 x i8] c"{\22version\22:1,\22packages\22:{\22winpkg\22:{\22spec\22:\22github:org/winpkg#v1\22,\22commit\22:\220123456789abcdef0123456789abcdef01234567\22,\22url\22:\22https://github.com/org/winpkg.git\22},\22stale\22:{\22spec\22:\22github:org/stale#v1\22,\22commit\22:\22fedcba9876543210fedcba9876543210fedcba98\22,\22url\22:\22https://github.com/org/stale.git\22}}}\00", align 1
@a_lk_kwin = private unnamed_addr constant [7 x i8] c"winpkg\00", align 1
@a_lk_kstale = private unnamed_addr constant [6 x i8] c"stale\00", align 1

@tmp_platform = private unnamed_addr constant [20 x i8] c"build/lml_platform_\00"
@tmp_lto = private unnamed_addr constant [15 x i8] c"build/lml_lto_\00"
@tmp_audit = private unnamed_addr constant [17 x i8] c"build/lml_audit_\00"
@tmp_diamond = private unnamed_addr constant [19 x i8] c"build/lml_diamond_\00"
@tmp_verifier = private unnamed_addr constant [20 x i8] c"build/lml_verifier_\00"
@tmp_manifest = private unnamed_addr constant [20 x i8] c"build/lml_manifest_\00"
@tmp_lint = private unnamed_addr constant [16 x i8] c"build/lml_lint_\00"
@build_dir = private unnamed_addr constant [6 x i8] c"build\00"

define internal void @with_tmp(ptr %prefix, ptr %test) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %pid = call i32 @lml_os_pid()
  %a = call i32 @lml_buf_push_cstr(ptr %buf, ptr %prefix)
  %b = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %pid)
  %name = and i32 %a, %b
  %valid = icmp ne i32 %name, 0
  %parent = call i32 @cli_path_kind_nofollow(ptr @build_dir)
  %real = icmp eq i32 %parent, 2
  %safe = and i1 %valid, %real
  br i1 %safe, label %check, label %fail
check:
  %dir = load ptr, ptr %buf
  %kind = call i32 @cli_path_kind_nofollow(ptr %dir)
  %absent = icmp eq i32 %kind, 0
  br i1 %absent, label %create, label %fail
create:
  %created = call i32 @test_mkdir_exclusive(ptr %dir)
  %owned = icmp ne i32 %created, 0
  br i1 %owned, label %run, label %fail
run:
  call void %test(ptr %dir)
  %removed = call i32 @cli_remove_dir_recursive(ptr %dir)
  %after = call i32 @cli_path_kind_nofollow(ptr %dir)
  %gone = icmp eq i32 %after, 0
  %success = icmp ne i32 %removed, 0
  %clean = and i1 %success, %gone
  br i1 %clean, label %done, label %fail
fail:
  call void @lml_test_record(ptr %prefix, i32 0)
  br label %done
done:
  call void @lml_buf_free(ptr %buf)
  ret void
}

; Relative test paths only. Prefix + decimal PID + literal suffix < 64 bytes.
define hidden void @fixture_path(ptr %out, ptr %dir, ptr %suffix) nounwind {
entry:
  %base = call i32 @lml_str_copy(ptr %out, i32 128, ptr %dir)
  %len = call i32 @lml_str_append(ptr %out, i32 128, ptr %suffix)
  ret void
}

define internal void @test_path_and_quoting() nounwind {
entry:
  %base = alloca [64 x i8], align 1
  %base2 = alloca [64 x i8], align 1
  %stem = alloca [64 x i8], align 1
  %san = alloca [64 x i8], align 1
  %san1 = alloca [4 x i8], align 1
  %sl = alloca %struct.LmlStrList, align 8
  %qa = alloca %struct.LmlStrList, align 8
  %qb = alloca %struct.LmlByteBuf, align 8
  %qc = alloca %struct.LmlStrList, align 8

  call void @cli_path_basename(ptr @d_path_in, ptr %base, i32 64)
  call void @cli_path_basename(ptr @d_trail_in, ptr %base2, i32 64)
  call void @cli_path_stem(ptr @d_path_in, ptr %stem, i32 64)
  call void @cli_path_sanitize_id(ptr @d_san_in, ptr %san, i32 64)
  store i8 88, ptr %san1, align 1
  call void @cli_path_sanitize_id(ptr @d_san_in, ptr %san1, i32 1)
  %s1c0 = load i8, ptr %san1, align 1
  %h1 = call i64 @cli_hash_cstr(ptr @d_url_h1)
  %h2 = call i64 @cli_hash_cstr(ptr @d_url_h2)
  call void @lml_str_list_init(ptr %sl)
  %p1 = call i32 @lml_str_list_push_unique(ptr %sl, ptr @d_stem_ex, i32 1)
  %p2 = call i32 @lml_str_list_push_unique(ptr %sl, ptr @d_stem_ex, i32 1)
  %sllp = getelementptr %struct.LmlStrList, ptr %sl, i64 0, i32 1
  %slcnt = load i32, ptr %sllp, align 4
  call void @lml_str_list_free(ptr %sl)
  %e1 = call i32 @lml_str_eq(ptr %base, ptr @d_base_ex)
  %e2 = call i32 @lml_str_eq(ptr %base2, ptr @d_trail_ex)
  %e3 = call i32 @lml_str_eq(ptr %stem, ptr @d_stem_ex)
  %e4 = call i32 @lml_str_eq(ptr %san, ptr @d_san_ex)
  %c1 = icmp ne i32 %e1, 0
  %c2 = icmp ne i32 %e2, 0
  %c3 = icmp ne i32 %e3, 0
  %c4 = icmp ne i32 %e4, 0
  %c5 = icmp eq i8 %s1c0, 0
  %c6 = icmp ne i64 %h1, %h2
  %c7 = icmp eq i32 %slcnt, 1
  %a1 = and i1 %c1, %c2
  %a2 = and i1 %c3, %c4
  %a3 = and i1 %c5, %c6
  %a12 = and i1 %a1, %a2
  %a34 = and i1 %a3, %c7
  %ok1 = and i1 %a12, %a34
  %ok1i = zext i1 %ok1 to i32
  call void @lml_test_record(ptr @t_cli_pth, i32 %ok1i)

  ; H4/D1: Win32 CommandLineToArgvW quote + cli_split_cmdline round-trip
  call void @lml_str_list_init(ptr %qa)
  call void @lml_buf_init(ptr %qb)
  %qp0 = call i32 @lml_str_list_push_dup(ptr %qa, ptr @d_qa0)
  %qp1 = call i32 @lml_str_list_push_dup(ptr %qa, ptr @d_qa1)
  %qp2 = call i32 @lml_str_list_push_dup(ptr %qa, ptr @d_qa2)
  %qitems = load ptr, ptr %qa, align 8
  %qnp = getelementptr %struct.LmlStrList, ptr %qa, i32 0, i32 1
  %qn = load i32, ptr %qnp, align 4
  %qr = call i32 @lml_cli_quote_windows(i32 %qn, ptr %qitems, ptr %qb)
  %qdp = getelementptr %struct.LmlByteBuf, ptr %qb, i64 0, i32 0
  %qstr = load ptr, ptr %qdp, align 8
  call void @cli_split_cmdline(ptr %qstr, ptr %qc)
  %qclp = getelementptr %struct.LmlStrList, ptr %qc, i64 0, i32 1
  %qcc = load i32, ptr %qclp, align 4
  %g0 = call ptr @lml_str_list_get(ptr %qc, i32 0)
  %g1 = call ptr @lml_str_list_get(ptr %qc, i32 1)
  %g2 = call ptr @lml_str_list_get(ptr %qc, i32 2)
  %qe0 = call i32 @lml_str_eq(ptr %g0, ptr @d_qa0)
  %qe1 = call i32 @lml_str_eq(ptr %g1, ptr @d_qa1)
  %qe2 = call i32 @lml_str_eq(ptr %g2, ptr @d_qa2)
  call void @lml_str_list_free(ptr %qc)
  call void @lml_buf_free(ptr %qb)
  call void @lml_str_list_free(ptr %qa)
  %qb0 = icmp ne i32 %qr, 0
  %qb1 = icmp eq i32 %qcc, 3
  %qb2 = icmp ne i32 %qe0, 0
  %qb3 = icmp ne i32 %qe1, 0
  %qb4 = icmp ne i32 %qe2, 0
  %qab = and i1 %qb0, %qb1
  %qcd = and i1 %qb2, %qb3
  %qabc = and i1 %qab, %qcd
  %qok = and i1 %qabc, %qb4
  %qoki = zext i1 %qok to i32
  call void @lml_test_record(ptr @t_cli_qte, i32 %qoki)
  ret void
}

define internal void @test_git_and_spec() nounwind {
entry:
  %base = alloca [128 x i8], align 1
  %ref = alloca [64 x i8], align 1
  %sub = alloca [64 x i8], align 1

  %v1 = call i32 @cli_validate_github_base(ptr @d_gh_ok)
  %v2 = call i32 @cli_validate_github_base(ptr @d_gh_bad1)
  %v3 = call i32 @cli_validate_github_base(ptr @d_gh_bad2)
  %v4 = call i32 @cli_validate_git_url(ptr @d_gu_ok1)
  %v5 = call i32 @cli_validate_git_url(ptr @d_gu_ok2)
  %v6 = call i32 @cli_validate_git_url(ptr @d_gu_bad1)
  %v7 = call i32 @cli_validate_git_url(ptr @d_gu_bad2)
  %v8 = call i32 @cli_validate_git_url(ptr @d_gu_bad3)
  %v9 = call i32 @cli_validate_git_ref(ptr @d_gr_ok)
  %v10 = call i32 @cli_validate_git_ref(ptr @d_gr_bad1)
  %v11 = call i32 @cli_validate_git_ref(ptr @d_gr_bad2)
  %v12 = call i32 @cli_is_valid_hex_sha(ptr @d_sha_ok)
  %v13 = call i32 @cli_is_valid_hex_sha(ptr @d_sha_bad1)
  %v14 = call i32 @cli_is_valid_hex_sha(ptr @d_sha_bad2)
  %v15 = call i32 @cli_is_safe_rel_subpath(ptr @d_sub_ok)
  %v16 = call i32 @cli_is_safe_rel_subpath(ptr @d_sub_bad1)
  %v17 = call i32 @cli_is_safe_rel_subpath(ptr @d_sub_bad2)
  %v18 = call i32 @cli_is_safe_rel_subpath(ptr @d_sub_bad3)
  %v19 = call i32 @cli_validate_git_url(ptr @d_gu_ok3)
  %v20 = call i32 @cli_validate_git_url(ptr @d_gu_bad4)
  %v21 = call i32 @cli_validate_git_url(ptr @d_gu_bad5)
  %v22 = call i32 @cli_validate_git_url(ptr @d_gu_bad6)
  %v23 = call i32 @cli_validate_git_url(ptr @d_gu_bad7)
  %v24 = call i32 @cli_validate_git_url(ptr @d_gu_bad8)
  %b1 = icmp ne i32 %v1, 0
  %b2 = icmp eq i32 %v2, 0
  %b3 = icmp eq i32 %v3, 0
  %b4 = icmp ne i32 %v4, 0
  %b5 = icmp ne i32 %v5, 0
  %b6 = icmp eq i32 %v6, 0
  %b7 = icmp eq i32 %v7, 0
  %b8 = icmp eq i32 %v8, 0
  %b9 = icmp ne i32 %v9, 0
  %b10 = icmp eq i32 %v10, 0
  %b11 = icmp eq i32 %v11, 0
  %b12 = icmp ne i32 %v12, 0
  %b13 = icmp eq i32 %v13, 0
  %b14 = icmp eq i32 %v14, 0
  %b15 = icmp ne i32 %v15, 0
  %b16 = icmp eq i32 %v16, 0
  %b17 = icmp eq i32 %v17, 0
  %b18 = icmp eq i32 %v18, 0
  %b19 = icmp ne i32 %v19, 0
  %b20 = icmp eq i32 %v20, 0
  %b21 = icmp eq i32 %v21, 0
  %b22 = icmp eq i32 %v22, 0
  %b23 = icmp eq i32 %v23, 0
  %b24 = icmp eq i32 %v24, 0
  %g1 = and i1 %b1, %b2
  %g2 = and i1 %b3, %b4
  %g3 = and i1 %b5, %b6
  %g4 = and i1 %b7, %b8
  %g5 = and i1 %b9, %b10
  %g6 = and i1 %b11, %b12
  %g7 = and i1 %b13, %b14
  %g8 = and i1 %b15, %b16
  %g9 = and i1 %b17, %b18
  %g10 = and i1 %b19, %b20
  %g11 = and i1 %b21, %b22
  %g12 = and i1 %b23, %b24
  %ga = and i1 %g1, %g2
  %gb = and i1 %g3, %g4
  %gc = and i1 %g5, %g6
  %gd = and i1 %g7, %g8
  %ge = and i1 %g10, %g11
  %gf = and i1 %ge, %g12
  %gab = and i1 %ga, %gb
  %gcd = and i1 %gc, %gd
  %g0 = and i1 %gab, %gcd
  %g0b = and i1 %g0, %g9
  %gok = and i1 %g0b, %gf
  %goki = zext i1 %gok to i32
  call void @lml_test_record(ptr @t_cli_git, i32 %goki)

  ; H7: split_git_spec for SCP-style git@host:org/repo@ref#sub and https://user:pass@host/org/r@ref#sub
  %ssh = call i32 @cli_split_git_spec(ptr @d_sp_ssh, ptr %base, i32 128, ptr %ref, i32 64, ptr %sub, i32 64)
  %s1 = call i32 @lml_str_eq(ptr %base, ptr @d_sp_ssh_b)
  %s2 = call i32 @lml_str_eq(ptr %ref, ptr @d_sp_v1)
  %s3 = call i32 @lml_str_eq(ptr %sub, ptr @d_sp_core)
  %https = call i32 @cli_split_git_spec(ptr @d_sp_uinfo, ptr %base, i32 128, ptr %ref, i32 64, ptr %sub, i32 64)
  %s4 = call i32 @lml_str_eq(ptr %base, ptr @d_sp_uinfo_b)
  %s5 = call i32 @lml_str_eq(ptr %ref, ptr @d_sp_main)
  %s6 = call i32 @lml_str_eq(ptr %sub, ptr @d_sp_sub)
  %sb1 = icmp ne i32 %s1, 0
  %sb2 = icmp ne i32 %s2, 0
  %sb3 = icmp ne i32 %s3, 0
  %sb4 = icmp ne i32 %s4, 0
  %sb5 = icmp ne i32 %s5, 0
  %sb6 = icmp ne i32 %s6, 0
  %sa = and i1 %sb1, %sb2
  %sb = and i1 %sb3, %sb4
  %sc = and i1 %sb5, %sb6
  %sab = and i1 %sa, %sb
  %sok = and i1 %sab, %sc
  %soki = zext i1 %sok to i32
  ; Leave exactly one byte too little for the URL or ref terminator.
  %url_cut = call i32 @cli_split_git_spec(ptr @d_sp_uinfo, ptr %base, i32 35, ptr %ref, i32 64, ptr %sub, i32 64)
  %ref_cut = call i32 @cli_split_git_spec(ptr @d_sp_uinfo, ptr %base, i32 128, ptr %ref, i32 4, ptr %sub, i32 64)
  %cut = or i32 %url_cut, %ref_cut
  %rejected = icmp eq i32 %cut, 0
  %valid = and i32 %ssh, %https
  %both = and i32 %valid, %soki
  %result = select i1 %rejected, i32 %both, i32 0
  call void @lml_test_record(ptr @t_cli_spc, i32 %result)
  ret void
}

@t_options = private unnamed_addr constant [24 x i8] c"cli/build_option_values\00"
@cmd_values = private unnamed_addr constant [134 x i8] c"lml build --cpu generic --native --rebuild --debug --lto thin --opt O2 --profile p.afdo --jobs 1 -j16 -o hello.ll -t linux --no-check\00"
@cmd_case0 = private unnamed_addr constant [20 x i8] c"lml test --no-check\00"
@cmd_case1 = private unnamed_addr constant [15 x i8] c"lml test --out\00"
@cmd_case2 = private unnamed_addr constant [18 x i8] c"lml test --target\00"
@cmd_case3 = private unnamed_addr constant [18 x i8] c"lml decls --debug\00"
@cmd_case4 = private unnamed_addr constant [16 x i8] c"lml build --dev\00"
@cmd_case5 = private unnamed_addr constant [21 x i8] c"lml build --NO-CHECK\00"
@cmd_case6 = private unnamed_addr constant [19 x i8] c"lml build --opt=O2\00"
@cmd_case7 = private unnamed_addr constant [25 x i8] c"lml build --native --cpu\00"
@cmd_case8 = private unnamed_addr constant [12 x i8] c"lml test -j\00"
@cmd_case9 = private unnamed_addr constant [19 x i8] c"lml decls --dev -t\00"
@cmd_case10 = private unnamed_addr constant [25 x i8] c"lml build -o \22\22 -o valid\00"
@cmd_case11 = private unnamed_addr constant [34 x i8] c"lml decls --dev --out \22\22 -t linux\00"
@cmd_case12 = private unnamed_addr constant [37 x i8] c"lml test --opt --debug -j 1 --native\00"

; Exercise the real command allowlists and check the exact offending word.
define internal void @check_option_case(ptr %line, i32 %cmd, i32 %expected, i32 %position) nounwind {
entry:
  %args = alloca %struct.LmlStrList, align 8
  %opts = alloca %struct.CliOptions, align 8
  %bad = alloca ptr, align 8
  store ptr null, ptr %bad
  %split = call i32 @cli_split_cmdline_checked(ptr %line, ptr %args)
  %rc = call i32 @cli_parse_options(ptr %args, i32 %cmd, ptr %opts, ptr %bad)
  %word = call ptr @lml_str_list_get(ptr %args, i32 %position)
  %actual = load ptr, ptr %bad
  %same = icmp eq ptr %word, %actual
  %success = icmp eq i32 %expected, 0
  %right_word = or i1 %success, %same
  %right_rc = icmp eq i32 %rc, %expected
  %ok = and i1 %right_word, %right_rc
  %result = select i1 %ok, i32 %split, i32 0
  call void @lml_str_list_free(ptr %args)
  call void @lml_test_record(ptr %line, i32 %result)
  ret void
}

define internal void @test_command_options() nounwind {
entry:
  %args = alloca %struct.LmlStrList, align 8
  %opts = alloca %struct.CliOptions, align 8
  %bad = alloca ptr, align 8
  %split = call i32 @cli_split_cmdline_checked(ptr @cmd_values, ptr %args)
  %rc = call i32 @cli_parse_options(ptr %args, i32 0, ptr %opts, ptr %bad)
  %ok = icmp eq i32 %rc, 0
  br i1 %ok, label %values, label %finish
values:
  %all = load %struct.CliOptions, ptr %opts, align 8
  %opt = extractvalue %struct.CliOptions %all, 0, 0
  %eq_opt = call i32 @lml_str_eq(ptr %opt, ptr @d_o2)
  %ok_opt = and i32 %split, %eq_opt
  %cpu = extractvalue %struct.CliOptions %all, 0, 1
  %eq_cpu = call i32 @lml_str_eq(ptr %cpu, ptr @d_nat)
  %ok_cpu = and i32 %ok_opt, %eq_cpu
  %lto = extractvalue %struct.CliOptions %all, 0, 2
  %eq_lto = call i32 @lml_str_eq(ptr %lto, ptr @d_lp_thin_lo)
  %ok_lto = and i32 %ok_cpu, %eq_lto
  %profile = extractvalue %struct.CliOptions %all, 0, 3
  %eq_profile = call i32 @lml_str_eq(ptr %profile, ptr @d_lp_p1)
  %ok_profile = and i32 %ok_lto, %eq_profile
  %jobs = extractvalue %struct.CliOptions %all, 0, 4
  %eq_jobs = call i32 @lml_str_eq(ptr %jobs, ptr @d_j_ok16)
  %ok_jobs = and i32 %ok_profile, %eq_jobs
  %target = extractvalue %struct.CliOptions %all, 0, 5
  %eq_target = call i32 @lml_str_eq(ptr %target, ptr @d_lin)
  %ok_target = and i32 %ok_jobs, %eq_target
  %out = extractvalue %struct.CliOptions %all, 0, 6
  %eq_out = call i32 @lml_str_eq(ptr %out, ptr @d_base_ex)
  %ok_out = and i32 %ok_target, %eq_out
  %dbg = extractvalue %struct.CliOptions %all, 1
  %rebuild = extractvalue %struct.CliOptions %all, 2
  %skip = extractvalue %struct.CliOptions %all, 3
  %dev = extractvalue %struct.CliOptions %all, 4
  %flags = and i32 %dbg, %rebuild
  %all_flags = and i32 %flags, %skip
  %valid = and i32 %ok_out, %all_flags
  %no_dev = icmp eq i32 %dev, 0
  %result = select i1 %no_dev, i32 %valid, i32 0
  br label %finish
finish:
  %passed = phi i32 [ 0, %entry ], [ %result, %values ]
  call void @lml_str_list_free(ptr %args)
  call void @lml_test_record(ptr @t_options, i32 %passed)
  call void @check_option_case(ptr @cmd_case0, i32 1, i32 -1, i32 2)
  call void @check_option_case(ptr @cmd_case1, i32 1, i32 -1, i32 2)
  call void @check_option_case(ptr @cmd_case2, i32 1, i32 -1, i32 2)
  call void @check_option_case(ptr @cmd_case3, i32 2, i32 -1, i32 2)
  call void @check_option_case(ptr @cmd_case4, i32 0, i32 -1, i32 2)
  call void @check_option_case(ptr @cmd_case5, i32 0, i32 -1, i32 2)
  call void @check_option_case(ptr @cmd_case6, i32 0, i32 -1, i32 2)
  call void @check_option_case(ptr @cmd_case7, i32 0, i32 -2, i32 3)
  call void @check_option_case(ptr @cmd_case8, i32 1, i32 -2, i32 2)
  call void @check_option_case(ptr @cmd_case9, i32 2, i32 -2, i32 3)
  call void @check_option_case(ptr @cmd_case10, i32 0, i32 -4, i32 3)
  call void @check_option_case(ptr @cmd_case11, i32 2, i32 0, i32 0)
  call void @check_option_case(ptr @cmd_case12, i32 1, i32 0, i32 0)
  ret void
}

define internal void @test_build_validators() nounwind {
entry:
  %sl = alloca %struct.LmlStrList, align 8
  %c1 = call i32 @cli_validate_cpu_arg(ptr @d_cpu_ok)
  %c2 = call i32 @cli_validate_cpu_arg(ptr @d_cpu_bad)
  %e1 = call i32 @cli_validate_entry_sym(ptr @d_ent_ok)
  %e2 = call i32 @cli_validate_entry_sym(ptr @d_ent_bad)
  %p1 = call i32 @cli_validate_proj_name(ptr @d_pn_ok)
  %p2 = call i32 @cli_validate_proj_name(ptr @d_pn_bad1)
  %p3 = call i32 @cli_validate_proj_name(ptr @d_pn_bad2)
  %o1 = call i32 @cli_parse_opt_mode(ptr @d_o2)
  %o2 = call i32 @cli_parse_opt_mode(ptr @d_o9)

  ; Windows libs
  call void @lml_str_list_init(ptr %sl)
  %w1 = call i32 @lml_str_list_push_dup(ptr %sl, ptr @d_lib_w_ok)
  %lw_ok = call i32 @cli_validate_lib_entries(ptr %sl, i32 0)
  %w2 = call i32 @lml_str_list_push_dup(ptr %sl, ptr @d_lib_w_bad)
  %lw_bad = call i32 @cli_validate_lib_entries(ptr %sl, i32 0)
  call void @lml_str_list_free(ptr %sl)

  ; Linux libs
  call void @lml_str_list_init(ptr %sl)
  %l1 = call i32 @lml_str_list_push_dup(ptr %sl, ptr @d_lib_l_ok)
  %ll_ok = call i32 @cli_validate_lib_entries(ptr %sl, i32 1)
  %l2 = call i32 @lml_str_list_push_dup(ptr %sl, ptr @d_lib_l_bad)
  %ll_bad = call i32 @cli_validate_lib_entries(ptr %sl, i32 1)
  call void @lml_str_list_free(ptr %sl)

  ; macOS libs (-framework Cocoa valid, -Wl,-evil rejected)
  call void @lml_str_list_init(ptr %sl)
  %m1 = call i32 @lml_str_list_push_dup(ptr %sl, ptr @d_lib_m_fw)
  %m2 = call i32 @lml_str_list_push_dup(ptr %sl, ptr @d_lib_m_cc)
  %lm_ok = call i32 @cli_validate_lib_entries(ptr %sl, i32 2)
  %m3 = call i32 @lml_str_list_push_dup(ptr %sl, ptr @d_lib_m_bad)
  %lm_bad = call i32 @cli_validate_lib_entries(ptr %sl, i32 2)
  call void @lml_str_list_free(ptr %sl)

  %b1 = icmp ne i32 %c1, 0
  %b2 = icmp eq i32 %c2, 0
  %b3 = icmp ne i32 %e1, 0
  %b4 = icmp eq i32 %e2, 0
  %b5 = icmp ne i32 %p1, 0
  %b6 = icmp eq i32 %p2, 0
  %b7 = icmp eq i32 %p3, 0
  %b8 = icmp eq i32 %o1, 3
  %b9 = icmp eq i32 %o2, -1
  %b10 = icmp eq i32 %lw_ok, -1
  %b11 = icmp eq i32 %lw_bad, 1
  %b12 = icmp eq i32 %ll_ok, -1
  %b13 = icmp eq i32 %ll_bad, 1
  %b14 = icmp eq i32 %lm_ok, -1
  %b15 = icmp eq i32 %lm_bad, 2
  %x1 = and i1 %b1, %b2
  %x2 = and i1 %b3, %b4
  %x3 = and i1 %b5, %b6
  %x4 = and i1 %b7, %b8
  %x5 = and i1 %b9, %b10
  %x6 = and i1 %b11, %b12
  %x7 = and i1 %b13, %b14
  %y1 = and i1 %x1, %x2
  %y2 = and i1 %x3, %x4
  %y3 = and i1 %x5, %x6
  %y4 = and i1 %x7, %b15
  %z1 = and i1 %y1, %y2
  %z2 = and i1 %y3, %y4
  %ok = and i1 %z1, %z2
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_cli_val, i32 %oki)
  ret void
}

define internal void @test_zero_crt_parser() nounwind {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %next, %loop ]
  %ok = phi i1 [ true, %entry ], [ %all, %loop ]
  %p = getelementptr %CrtCase, ptr @crt_cases, i32 %i
  %case = load %CrtCase, ptr %p
  %text = extractvalue %CrtCase %case, 0
  %len = extractvalue %CrtCase %case, 1
  %os = extractvalue %CrtCase %case, 2
  %libs = extractvalue %CrtCase %case, 3
  %expected = extractvalue %CrtCase %case, 4
  %actual = call i32 @cli_verify_zero_crt_output(ptr %text, i32 %len, i32 %os, i32 %libs, i32 1)
  %match = icmp eq i32 %actual, %expected
  %all = and i1 %ok, %match
  %next = add i32 %i, 1
  %done = icmp eq i32 %next, 32
  br i1 %done, label %finish, label %loop
finish:
  %result = zext i1 %all to i32
  call void @lml_test_record(ptr @t_cli_crt, i32 %result)
  ret void
}

define internal void @test_lint_regressions(ptr %dir) nounwind {
entry:
  %d_nofile = alloca [128 x i8], align 1

  call void @fixture_path(ptr %d_nofile, ptr %dir, ptr @d_nofile)
  %n0 = call i32 @lml_str_len(ptr @ir_clean)
  %n0b = call i32 @lml_str_len(ptr @ir_clean_fp)
  %n1 = call i32 @lml_str_len(ptr @ir_bad_dec)
  %n2 = call i32 @lml_str_len(ptr @ir_bad_hex)
  %n3 = call i32 @lml_str_len(ptr @ir_bad_oor)
  %n4 = call i32 @lml_str_len(ptr @ir_bad_sub)
  %n5 = call i32 @lml_str_len(ptr @ir_bad_exp)
  %n6 = call i32 @lml_str_len(ptr @ir_bad_vec)
  %n7 = call i32 @lml_str_len(ptr @ir_bad_tab)
  %n8 = call i32 @lml_str_len(ptr @ir_bad_alloca)

  %r0 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_clean, i32 %n0, i32 1)
  %r0b = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_clean_fp, i32 %n0b, i32 1)
  %r1 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_dec, i32 %n1, i32 1)
  %r2 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_hex, i32 %n2, i32 1)
  %r3 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_oor, i32 %n3, i32 1)
  %r4 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_sub, i32 %n4, i32 1)
  %r5 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_exp, i32 %n5, i32 1)
  %r6 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_vec, i32 %n6, i32 1)
  %r7 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_tab, i32 %n7, i32 1)
  %r8 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_alloca, i32 %n8, i32 1)
  %r9 = call i32 @cli_lint_file(ptr %d_nofile, i32 1)

  %k0 = icmp eq i32 %r0, 0
  %k0b = icmp eq i32 %r0b, 0
  %k1 = icmp sgt i32 %r1, 0
  %k2 = icmp sgt i32 %r2, 0
  %k3 = icmp sgt i32 %r3, 0
  %k4 = icmp sgt i32 %r4, 0
  %k5 = icmp sgt i32 %r5, 0
  %k6 = icmp sgt i32 %r6, 0
  %k7 = icmp sgt i32 %r7, 0
  %k8 = icmp sgt i32 %r8, 0
  %k9 = icmp sgt i32 %r9, 0
  %a1 = and i1 %k0, %k0b
  %a2 = and i1 %k1, %k2
  %a3 = and i1 %k3, %k4
  %a4 = and i1 %k5, %k6
  %a5 = and i1 %k7, %k8
  %x1 = and i1 %a1, %a2
  %x2 = and i1 %a3, %a4
  %x3 = and i1 %a5, %k9
  %y1 = and i1 %x1, %x2
  %ok = and i1 %y1, %x3
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_cli_lnt, i32 %oki)
  ret void
}

define internal i32 @lint_cstr(ptr captures(address_is_null) %src) nounwind {
entry:
  %n = call i32 @lml_str_len(ptr %src)
  %r = call i32 @cli_lint_buffer(ptr @d_fname, ptr %src, i32 %n, i32 1)
  ret i32 %r
}

define internal void @test_lint_llvm23() nounwind {
entry:
  %c1 = call i32 @lint_cstr(ptr @ir23_clean_attrs)
  %c2 = call i32 @lint_cstr(ptr @ir23_clean_floats)
  %b1 = call i32 @lint_cstr(ptr @ir23_bad_ro)
  %b2 = call i32 @lint_cstr(ptr @ir23_bad_rn)
  %b3 = call i32 @lint_cstr(ptr @ir23_bad_wo)
  %b4 = call i32 @lint_cstr(ptr @ir23_bad_nc)
  %b5 = call i32 @lint_cstr(ptr @ir23_bad_ml)
  %b6 = call i32 @lint_cstr(ptr @ir23_bad_ag)
  %b7 = call i32 @lint_cstr(ptr @ir23_bad_to16)
  %b8 = call i32 @lint_cstr(ptr @ir23_bad_fr16)
  %b9 = call i32 @lint_cstr(ptr @ir23_bad_mmx)
  %b10 = call i32 @lint_cstr(ptr @ir23_bad_f0x_s)
  %b11 = call i32 @lint_cstr(ptr @ir23_bad_f0x_2)
  %b12 = call i32 @lint_cstr(ptr @ir23_bad_f0x_c)
  %b13 = call i32 @lint_cstr(ptr @ir23_bad_hex8)
  %b14 = call i32 @lint_cstr(ptr @ir23_bad_c99_ov)
  %b15 = call i32 @lint_cstr(ptr @ir23_bad_c99_un)
  %b16 = call i32 @lint_cstr(ptr @ir23_bad_c99_in)
  %b17 = call i32 @lint_cstr(ptr @ir23_bad_sp_hi)
  %b18 = call i32 @lint_cstr(ptr @ir23_bad_sp_un)
  %b19 = call i32 @lint_cstr(ptr @ir23_bad_sp_np)
  %b20 = call i32 @lint_cstr(ptr @ir23_bad_sel)

  %k0 = icmp eq i32 %c1, 0
  %k1 = icmp eq i32 %c2, 0
  %k2 = icmp eq i32 %b1, 1
  %k3 = icmp eq i32 %b2, 1
  %k4 = icmp eq i32 %b3, 1
  %k5 = icmp eq i32 %b4, 1
  %k6 = icmp eq i32 %b5, 2
  %k7 = icmp eq i32 %b6, 1
  %k8 = icmp eq i32 %b7, 1
  %k9 = icmp eq i32 %b8, 1
  %k10 = icmp sgt i32 %b9, 0
  %k11 = icmp eq i32 %b10, 1
  %k12 = icmp eq i32 %b11, 1
  %k13 = icmp eq i32 %b12, 1
  %k14 = icmp eq i32 %b13, 1
  %k15 = icmp eq i32 %b14, 1
  %k16 = icmp eq i32 %b15, 1
  %k17 = icmp eq i32 %b16, 1
  %k18 = icmp eq i32 %b17, 1
  %k19 = icmp eq i32 %b18, 1
  %k20 = icmp eq i32 %b19, 1
  %k21 = icmp eq i32 %b20, 1

  %a0 = and i1 %k0, %k1
  %a1 = and i1 %k2, %k3
  %a2 = and i1 %k4, %k5
  %a3 = and i1 %k6, %k7
  %a4 = and i1 %k8, %k9
  %a5 = and i1 %k10, %k11
  %a6 = and i1 %k12, %k13
  %a7 = and i1 %k14, %k15
  %a8 = and i1 %k16, %k17
  %a9 = and i1 %k18, %k19
  %a10 = and i1 %k20, %k21
  %x0 = and i1 %a0, %a1
  %x1 = and i1 %a2, %a3
  %x2 = and i1 %a4, %a5
  %x3 = and i1 %a6, %a7
  %x4 = and i1 %a8, %a9
  %y0 = and i1 %x0, %x1
  %y1 = and i1 %x2, %x3
  %y2 = and i1 %x4, %a10
  %z0 = and i1 %y0, %y1
  %ok = and i1 %z0, %y2
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_cli_l23, i32 %oki)
  ret void
}

@contracts_name = private unnamed_addr constant [18 x i8] c"cli/doc_contracts\00", align 1
@contracts_input = private unnamed_addr constant [433 x i8] c"; API: Not public.\0Adefine dso_local hidden i32 @first(i32 %n) { ret i32 %n }\0A; API: First line <a>\0D\0A  define dso_local i32 @first(\0D\0A    i32 %n) { ret i32 %n }\0D\0A; API: Do not repeat.\0Adefine i32 @first(i32 %other) { ret i32 0 }\0A; API: Invisible.\0Adefine hidden void @hidden_fn() { ret void }\0A; API: Invisible.\0Adefine internal void @internal_fn() { ret void }\0Adeclare void @imported()\0A; API: Detached.\0A\0Adefine void @last() { ret void }\0A\00", align 1
@contracts_expected = private unnamed_addr constant [81 x i8] c"    ; First line <a>\0A    declare i32 @first( i32 %n)\0A\0A    declare void @last()\0A\0A\00", align 1

define internal void @test_doc_contracts() nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %ok = call i32 @cli_doc_extract_buffer(ptr @contracts_input, i32 432, ptr %buf)
  %data = load ptr, ptr %buf, align 8
  %present = icmp ne ptr %data, null
  br i1 %present, label %compare, label %end
compare:
  %equal = call i32 @lml_str_eq(ptr %data, ptr @contracts_expected)
  %all = and i32 %ok, %equal
  br label %end
end:
  %passed = phi i32 [ %all, %compare ], [ 0, %entry ]
  call void @lml_buf_free(ptr %buf)
  call void @lml_test_record(ptr @contracts_name, i32 %passed)
  ret void
}

@doc_hidden_name = private unnamed_addr constant [25 x i8] c"cli/doc_hidden_conflicts\00", align 1
@doc_hidden_first = private unnamed_addr constant [98 x i8] c"define dso_local hidden i32 @same(i32 %n) { ret i32 %n }\0Adefine i64 @same(i64 %n) { ret i64 %n }\0A\00", align 1
@doc_public_first = private unnamed_addr constant [98 x i8] c"define i64 @same(i64 %n) { ret i64 %n }\0Adefine dso_local hidden i32 @same(i32 %n) { ret i32 %n }\0A\00", align 1
@doc_both_hidden = private unnamed_addr constant [105 x i8] c"define dso_local hidden i32 @same(i32 %n) { ret i32 %n }\0Adefine hidden i64 @same(i64 %n) { ret i64 %n }\0A\00", align 1

define internal i1 @doc_rejects(ptr %input) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %len = call i32 @lml_str_len(ptr %input)
  %ok = call i32 @cli_doc_extract_buffer(ptr %input, i32 %len, ptr %buf)
  call void @lml_buf_free(ptr %buf)
  %rejected = icmp eq i32 %ok, 0
  ret i1 %rejected
}

define internal void @test_doc_hidden_conflicts() nounwind {
entry:
  %a = call i1 @doc_rejects(ptr @doc_hidden_first)
  %b = call i1 @doc_rejects(ptr @doc_public_first)
  %c = call i1 @doc_rejects(ptr @doc_both_hidden)
  %mixed = and i1 %a, %b
  %all = and i1 %mixed, %c
  %passed = zext i1 %all to i32
  call void @lml_test_record(ptr @doc_hidden_name, i32 %passed)
  ret void
}

@no_prefix_name = private unnamed_addr constant [18 x i8] c"cli/doc_no_prefix\00", align 1
@no_prefix_input = private unnamed_addr constant [69 x i8] c"define void @plain() { ret void }\0A;\0Adefine void @next() { ret void }\00", align 1
@no_prefix_expected = private unnamed_addr constant [54 x i8] c"    declare void @plain()\0A\0A    declare void @next()\0A\0A\00", align 1

define internal void @test_doc_no_prefix() nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %ok = call i32 @cli_doc_extract_buffer(ptr @no_prefix_input, i32 68, ptr %buf)
  %data = load ptr, ptr %buf, align 8
  %present = icmp ne ptr %data, null
  br i1 %present, label %compare, label %end
compare:
  %equal = call i32 @lml_str_eq(ptr %data, ptr @no_prefix_expected)
  %all = and i32 %ok, %equal
  br label %end
end:
  %passed = phi i32 [ %all, %compare ], [ 0, %entry ]
  call void @lml_buf_free(ptr %buf)
  call void @lml_test_record(ptr @no_prefix_name, i32 %passed)
  ret void
}

define internal void @test_decls_regressions() nounwind {
entry:
  %seen = alloca %struct.LmlStrList, align 8
  %types = alloca %struct.LmlByteBuf, align 8
  %decls = alloca %struct.LmlByteBuf, align 8
  call void @lml_str_list_init(ptr %seen)
  call void @lml_buf_init(ptr %types)
  call void @lml_buf_init(ptr %decls)
  %din_n = call i32 @lml_str_len(ptr @ir_decls_in)
  %extracted = call i32 @cli_decls_extract_buffer(ptr @ir_decls_in, i32 %din_n, ptr %seen, ptr %types, ptr %decls)
  %tdp = getelementptr %struct.LmlByteBuf, ptr %types, i64 0, i32 0
  %ddp = getelementptr %struct.LmlByteBuf, ptr %decls, i64 0, i32 0
  %ts = load ptr, ptr %tdp, align 8
  %ds = load ptr, ptr %ddp, align 8
  %f1 = call i32 @lml_str_find(ptr %ts, ptr @d_decl_opq)
  %f2 = call i32 @lml_str_find(ptr %ts, ptr @d_decl_arr)
  %f3 = call i32 @lml_str_find(ptr %ts, ptr @d_decl_pkd)
  %f4 = call i32 @lml_str_find(ptr %ts, ptr @d_decl_mul)
  %f5 = call i32 @lml_str_find(ptr %ds, ptr @d_decl_pln)
  %f6 = call i32 @lml_str_find(ptr %ds, ptr @d_decl_mlf)
  %f7 = call i32 @lml_str_find(ptr %ds, ptr @d_decl_prv)
  call void @lml_str_list_free(ptr %seen)
  call void @lml_buf_free(ptr %types)
  call void @lml_buf_free(ptr %decls)
  %b1 = icmp sge i32 %f1, 0
  %b2 = icmp sge i32 %f2, 0
  %b3 = icmp sge i32 %f3, 0
  %b4 = icmp sge i32 %f4, 0
  %b5 = icmp sge i32 %f5, 0
  %b6 = icmp sge i32 %f6, 0
  %b7 = icmp slt i32 %f7, 0
  %a1 = and i1 %b1, %b2
  %a2 = and i1 %b3, %b4
  %a3 = and i1 %b5, %b6
  %x1 = and i1 %a1, %a2
  %x2 = and i1 %a3, %b7
  %ok = and i1 %x1, %x2
  %oki = zext i1 %ok to i32
  %valid = and i32 %oki, %extracted
  call void @lml_test_record(ptr @t_cli_dcl, i32 %valid)
  ret void
}

define internal void @test_manifest_and_lock(ptr %dir) nounwind {
entry:
  %man1 = alloca %struct.LmlManifest, align 8
  %man2 = alloca %struct.LmlManifest, align 8
  %man3 = alloca %struct.LmlManifest, align 8
  %raw = alloca %struct.LmlByteBuf, align 8
  %lf = alloca %struct.LmlLockFile, align 8
  %d_man_f = alloca [128 x i8], align 1
  %d_lk_f = alloca [128 x i8], align 1

  call void @fixture_path(ptr %d_man_f, ptr %dir, ptr @d_man_f)
  call void @fixture_path(ptr %d_lk_f, ptr %dir, ptr @d_lk_f)

  %mlen = call i32 @lml_str_len(ptr @d_man_json)
  %mw = call i32 @cli_write_file(ptr %d_man_f, ptr @d_man_json, i32 %mlen)
  ; Load top-level (null, null), save, verify raw "targets", "winLibs", "customKey" preserved (C4)
  %ml1 = call i32 @cli_manifest_load(ptr %d_man_f, ptr null, ptr null, ptr %man1)
  %ms = call i32 @cli_manifest_save(ptr %d_man_f, ptr %man1)
  call void @lml_buf_init(ptr %raw)
  %mr = call i32 @cli_read_file(ptr %d_man_f, ptr %raw)
  %rdp = getelementptr %struct.LmlByteBuf, ptr %raw, i64 0, i32 0
  %rstr = load ptr, ptr %rdp, align 8
  %ft = call i32 @lml_str_find(ptr %rstr, ptr @d_k_targets)
  %fw = call i32 @lml_str_find(ptr %rstr, ptr @d_k_winlibs)
  %fc = call i32 @lml_str_find(ptr %rstr, ptr @d_k_custom)
  call void @lml_buf_free(ptr %raw)
  ; Reload with (null, null) for optLevel/cpu check, and with (linux, x86_64) for M3 precedence check!
  %ml2 = call i32 @cli_manifest_load(ptr %d_man_f, ptr null, ptr null, ptr %man2)
  %ml3 = call i32 @cli_manifest_load(ptr %d_man_f, ptr @d_lin, ptr @d_x64, ptr %man3)

  %m2_opt = getelementptr %struct.LmlManifest, ptr %man2, i64 0, i32 19
  %m2_cpu = getelementptr %struct.LmlManifest, ptr %man2, i64 0, i32 20
  %m3_ent = getelementptr %struct.LmlManifest, ptr %man3, i64 0, i32 2
  %me_o = call i32 @lml_str_eq(ptr %m2_opt, ptr @d_o3)
  %me_c = call i32 @lml_str_eq(ptr %m2_cpu, ptr @d_nat)
  %me_e = call i32 @lml_str_eq(ptr %m3_ent, ptr @d_arch_ent)
  call void @cli_manifest_free(ptr %man1)
  call void @cli_manifest_free(ptr %man2)
  call void @cli_manifest_free(ptr %man3)

  ; M7: Corrupted lockfile returns 0 cleanly without leaking
  %lken = call i32 @lml_str_len(ptr @d_lk_bad)
  %lw = call i32 @cli_write_file(ptr %d_lk_f, ptr @d_lk_bad, i32 %lken)
  %ll = call i32 @cli_lock_load(ptr %d_lk_f, ptr %lf)
  call void @cli_lock_free(ptr %lf)
  call void @test_hash_roundtrip(ptr %d_lk_f)
  call void @test_dependency_order()
  call void @test_lock_variants()
  call void @test_lock_reader(ptr %d_lk_f)

  %b1 = icmp ne i32 %mw, 0
  %b2 = icmp ne i32 %ml1, 0
  %b3 = icmp ne i32 %ms, 0
  %b4 = icmp ne i32 %mr, 0
  %b5 = icmp sge i32 %ft, 0
  %b6 = icmp sge i32 %fw, 0
  %b7 = icmp sge i32 %fc, 0
  %b8 = icmp ne i32 %ml2, 0
  %b9 = icmp ne i32 %ml3, 0
  %b10 = icmp ne i32 %me_o, 0
  %b11 = icmp ne i32 %me_c, 0
  %b12 = icmp ne i32 %me_e, 0
  %b13 = icmp ne i32 %lw, 0
  %b14 = icmp eq i32 %ll, 0
  %a1 = and i1 %b1, %b2
  %a2 = and i1 %b3, %b4
  %a3 = and i1 %b5, %b6
  %a4 = and i1 %b7, %b8
  %a5 = and i1 %b9, %b10
  %a6 = and i1 %b11, %b12
  %a7 = and i1 %b13, %b14
  %x1 = and i1 %a1, %a2
  %x2 = and i1 %a3, %a4
  %x3 = and i1 %a5, %a6
  %y1 = and i1 %x1, %x2
  %y2 = and i1 %x3, %a7
  %ok = and i1 %y1, %y2
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_cli_man, i32 %oki)
  ret void
}

define internal void @test_verifier_regressions(ptr %dir) nounwind {
entry:
  %mfw = alloca %struct.LmlManifest, align 8
  %msh = alloca %struct.LmlManifest, align 8
  %res1 = alloca %struct.LmlResolved, align 8
  %d_fw_man_f = alloca [128 x i8], align 1

  call void @fixture_path(ptr %d_fw_man_f, ptr %dir, ptr @d_fw_man_f)

  ; 1. macOS multi-framework pair dedup + validation
  %fwl = call i32 @lml_str_len(ptr @d_fw_man_j)
  %w1 = call i32 @cli_write_file(ptr %d_fw_man_f, ptr @d_fw_man_j, i32 %fwl)
  %l1 = call i32 @cli_manifest_load(ptr %d_fw_man_f, ptr @d_mac, ptr @d_a64, ptr %mfw)
  %r1 = call i32 @cli_resolve_all(ptr %dir, ptr %mfw, ptr @d_mac, ptr @d_a64, i32 0, i32 0, ptr %res1)
  %rlibs = getelementptr %struct.LmlResolved, ptr %res1, i64 0, i32 2
  %rlp = getelementptr %struct.LmlStrList, ptr %rlibs, i64 0, i32 1
  %rlcnt = load i32, ptr %rlp, align 4
  %lv = call i32 @cli_validate_lib_entries(ptr %rlibs, i32 2)
  %g2 = call ptr @lml_str_list_get(ptr %rlibs, i32 2)
  %g3 = call ptr @lml_str_list_get(ptr %rlibs, i32 3)
  %eq_fw = call i32 @lml_str_eq(ptr %g2, ptr @d_lib_m_fw)
  %eq_cf = call i32 @lml_str_eq(ptr %g3, ptr @d_fw_cf)
  %first_flag = call ptr @lml_str_list_get(ptr %rlibs, i32 0)
  %first_name = call ptr @lml_str_list_get(ptr %rlibs, i32 1)
  %flag_ok = call i32 @lml_str_eq(ptr %first_flag, ptr @d_lib_m_fw)
  %cocoa_ok = call i32 @lml_str_eq(ptr %first_name, ptr @d_lib_m_cc)
  %mac_entry = getelementptr %struct.LmlManifest, ptr %mfw, i64 0, i32 2
  %alias_ok = call i32 @lml_str_eq(ptr %mac_entry, ptr @d_short_ent)
  call void @cli_resolved_free(ptr %res1)
  call void @cli_manifest_free(ptr %mfw)

  ; 2. Shorthand platform & target alias matching ("linux-x64" matches ("linux", "x86_64"))
  %shl = call i32 @lml_str_len(ptr @d_sh_man_j)
  %w2 = call i32 @cli_write_file(ptr %d_fw_man_f, ptr @d_sh_man_j, i32 %shl)
  ; Parsing is target-aware, but root platform enforcement happens at resolution.
  %loaded = call i32 @cli_manifest_load(ptr %d_fw_man_f, ptr @d_mac, ptr @d_a64, ptr %mfw)
  %unsupported = call i32 @cli_resolve_all(ptr %dir, ptr %mfw, ptr @d_mac, ptr @d_a64, i32 0, i32 0, ptr %res1)
  %rejected = icmp eq i32 %unsupported, 0
  %negative = select i1 %rejected, i32 %loaded, i32 0
  call void @cli_resolved_free(ptr %res1)
  call void @cli_manifest_free(ptr %mfw)
  %l2 = call i32 @cli_manifest_load(ptr %d_fw_man_f, ptr @d_lin, ptr @d_x64, ptr %msh)
  %sup1 = call i32 @cli_pkg_supports_target(ptr %msh, ptr @d_lin, ptr @d_x64)
  %sup0 = call i32 @cli_pkg_supports_target(ptr %msh, ptr @d_lin, ptr @d_a64)
  %sh_ent = getelementptr %struct.LmlManifest, ptr %msh, i64 0, i32 2
  %eq_se = call i32 @lml_str_eq(ptr %sh_ent, ptr @d_short_ent)
  call void @cli_manifest_free(ptr %msh)

  %b1 = icmp ne i32 %w1, 0
  %b2 = icmp ne i32 %l1, 0
  %b3 = icmp ne i32 %r1, 0
  %b4 = icmp eq i32 %rlcnt, 4
  %b5 = icmp eq i32 %lv, -1
  %b6 = icmp ne i32 %eq_fw, 0
  %b7 = icmp ne i32 %eq_cf, 0
  %b8 = icmp ne i32 %w2, 0
  %b9 = icmp ne i32 %l2, 0
  %b10 = icmp ne i32 %sup1, 0
  %b11 = icmp eq i32 %sup0, 0
  %b12 = icmp ne i32 %eq_se, 0
  %a1 = and i1 %b1, %b2
  %a2 = and i1 %b3, %b4
  %a3 = and i1 %b5, %b6
  %a4 = and i1 %b7, %b8
  %a5 = and i1 %b9, %b10
  %a6 = and i1 %b11, %b12
  %x1 = and i1 %a1, %a2
  %x2 = and i1 %a3, %a4
  %x3 = and i1 %a5, %a6
  %y1 = and i1 %x1, %x2
  %ok_fw = and i1 %y1, %x3
  %ok_fwi = zext i1 %ok_fw to i32
  %passed0 = and i32 %ok_fwi, %flag_ok
  %passed1 = and i32 %passed0, %cocoa_ok
  %passed2 = and i32 %passed1, %alias_ok
  %passed = and i32 %passed2, %negative
  call void @lml_test_record(ptr @t_cli_mfw, i32 %passed)

  ret void
}

define internal void @test_diamond(ptr %dir) nounwind {
entry:
  %mdia = alloca %struct.LmlManifest, align 8
  %res2 = alloca %struct.LmlResolved, align 8
  %d_dia_a = alloca [128 x i8], align 1
  %d_dia_b = alloca [128 x i8], align 1
  %d_dia_u1 = alloca [128 x i8], align 1
  %d_dia_u2 = alloca [128 x i8], align 1
  %d_dia_mf = alloca [128 x i8], align 1
  %d_dia_af = alloca [128 x i8], align 1
  %d_dia_bf = alloca [128 x i8], align 1
  %d_dia_u1f = alloca [128 x i8], align 1
  %d_dia_u2f = alloca [128 x i8], align 1

  call void @fixture_path(ptr %d_dia_a, ptr %dir, ptr @d_dia_a)
  call void @fixture_path(ptr %d_dia_b, ptr %dir, ptr @d_dia_b)
  call void @fixture_path(ptr %d_dia_u1, ptr %dir, ptr @d_dia_u1)
  call void @fixture_path(ptr %d_dia_u2, ptr %dir, ptr @d_dia_u2)
  call void @fixture_path(ptr %d_dia_mf, ptr %dir, ptr @d_dia_mf)
  call void @fixture_path(ptr %d_dia_af, ptr %dir, ptr @d_dia_af)
  call void @fixture_path(ptr %d_dia_bf, ptr %dir, ptr @d_dia_bf)
  call void @fixture_path(ptr %d_dia_u1f, ptr %dir, ptr @d_dia_u1f)
  call void @fixture_path(ptr %d_dia_u2f, ptr %dir, ptr @d_dia_u2f)

  ; Relative path: diamond conflict at different directory depths ("path:../util" in a/ vs sub/b/)
  %mk1 = call i32 @cli_mkdir_p(ptr %d_dia_a)
  %mk2 = call i32 @cli_mkdir_p(ptr %d_dia_b)
  %mk3 = call i32 @cli_mkdir_p(ptr %d_dia_u1)
  %mk4 = call i32 @cli_mkdir_p(ptr %d_dia_u2)
  %dml = call i32 @lml_str_len(ptr @d_dia_mj)
  %dabl = call i32 @lml_str_len(ptr @d_dia_abj)
  %dul = call i32 @lml_str_len(ptr @d_dia_uj)
  %wm = call i32 @cli_write_file(ptr %d_dia_mf, ptr @d_dia_mj, i32 %dml)
  %wa = call i32 @cli_write_file(ptr %d_dia_af, ptr @d_dia_abj, i32 %dabl)
  %shared_len = call i32 @lml_str_len(ptr @d_dia_shared)
  %wb = call i32 @cli_write_file(ptr %d_dia_bf, ptr @d_dia_shared, i32 %shared_len)
  %wu1 = call i32 @cli_write_file(ptr %d_dia_u1f, ptr @d_dia_uj, i32 %dul)
  %wu2 = call i32 @cli_write_file(ptr %d_dia_u2f, ptr @d_dia_uj, i32 %dul)
  %ld_d = call i32 @cli_manifest_load(ptr %d_dia_mf, ptr @d_lin, ptr @d_x64, ptr %mdia)
  %setup0 = and i32 %mk1, %mk2
  %setup1 = and i32 %setup0, %mk3
  %setup2 = and i32 %setup1, %mk4
  %setup3 = and i32 %setup2, %wm
  %setup4 = and i32 %setup3, %wa
  %setup5 = and i32 %setup4, %wb
  %setup6 = and i32 %setup5, %wu1
  %setup7 = and i32 %setup6, %wu2
  %setup = and i32 %setup7, %ld_d
  %ready = icmp ne i32 %setup, 0
  br i1 %ready, label %control, label %finish
control:
  ; a and sub/b both resolve u to the same directory.
  %resolved = call i32 @cli_resolve_all(ptr %dir, ptr %mdia, ptr @d_lin, ptr @d_x64, i32 0, i32 0, ptr %res2)
  %countp = getelementptr %struct.LmlResolved, ptr %res2, i32 0, i32 0, i32 1
  %count = load i32, ptr %countp
  %three = icmp eq i32 %count, 3
  %success = icmp eq i32 %resolved, 1
  %shared = and i1 %success, %three
  call void @cli_resolved_free(ptr %res2)
  br i1 %shared, label %change, label %finish
change:
  ; Only change b's edge. The same relative spec now points to sub/util.
  %rewrite = call i32 @cli_write_file(ptr %d_dia_bf, ptr @d_dia_abj, i32 %dabl)
  %written = icmp ne i32 %rewrite, 0
  br i1 %written, label %conflict, label %finish
conflict:
  %r_dia = call i32 @cli_resolve_all(ptr %dir, ptr %mdia, ptr @d_lin, ptr @d_x64, i32 0, i32 0, ptr %res2)
  call void @cli_resolved_free(ptr %res2)
  %rejected = icmp eq i32 %r_dia, 0
  br label %finish
finish:
  %ok = phi i1 [ false, %entry ], [ false, %control ], [ false, %change ], [ %rejected, %conflict ]
  call void @cli_manifest_free(ptr %mdia)
  %result = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_cli_dia, i32 %result)
  ret void
}

define internal void @test_audit_lint_v2() nounwind {
entry:
  %e_h6 = call i32 @lint_cstr(ptr @a_ir_h6)
  %e_m1 = call i32 @lint_cstr(ptr @a_ir_m1)
  %e_ag = call i32 @lint_cstr(ptr @a_ir_m2_ag)
  %e_dc = call i32 @lint_cstr(ptr @a_ir_m2_dc)
  %e_cb = call i32 @lint_cstr(ptr @a_ir_m2_call_bad)
  %e_co = call i32 @lint_cstr(ptr @a_ir_m2_call_ok)
  %e_dy = call i32 @lint_cstr(ptr @a_ir_m3_dyadic)
  %e_1e = call i32 @lint_cstr(ptr @a_ir_m3_1e0)
  %e_d5 = call i32 @lint_cstr(ptr @a_ir_m3_dot5)
  %e_nn = call i32 @lint_cstr(ptr @a_ir_m3_nan)
  %e_lg = call i32 @lint_cstr(ptr @a_ir_m3_long)
  %e_ph = call i32 @lint_cstr(ptr @a_ir_m3_phi)
  %e_or = call i32 @lint_cstr(ptr @a_ir_l4_oor)
  %e_1l = call i32 @lint_cstr(ptr @a_ir_l4_1l)

  %k1 = icmp eq i32 %e_h6, 2
  %k2 = icmp eq i32 %e_m1, 0
  %k3 = icmp eq i32 %e_ag, 2
  %k4 = icmp eq i32 %e_dc, 3
  %k5 = icmp eq i32 %e_cb, 5
  %k6 = icmp eq i32 %e_co, 0
  %k7 = icmp eq i32 %e_dy, 0
  %k8 = icmp eq i32 %e_1e, 1
  %k9 = icmp eq i32 %e_d5, 1
  %k10 = icmp eq i32 %e_nn, 2
  %k11 = icmp eq i32 %e_lg, 1
  %k12 = icmp eq i32 %e_ph, 2
  %k13 = icmp eq i32 %e_or, 1
  %k14 = icmp eq i32 %e_1l, 1

  %a1 = and i1 %k1, %k2
  %a2 = and i1 %k3, %k4
  %a3 = and i1 %k5, %k6
  %a4 = and i1 %k7, %k8
  %a5 = and i1 %k9, %k10
  %a6 = and i1 %k11, %k12
  %a7 = and i1 %k13, %k14
  %x1 = and i1 %a1, %a2
  %x2 = and i1 %a3, %a4
  %x3 = and i1 %a5, %a6
  %y1 = and i1 %x1, %x2
  %y2 = and i1 %x3, %a7
  %ok = and i1 %y1, %y2
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_aud_lnt, i32 %oki)
  ret void
}

define internal void @test_audit_decls_v2() nounwind {
entry:
  %seen = alloca %struct.LmlStrList, align 8
  %types = alloca %struct.LmlByteBuf, align 8
  %decls = alloca %struct.LmlByteBuf, align 8
  call void @lml_str_list_init(ptr %seen)
  call void @lml_buf_init(ptr %types)
  call void @lml_buf_init(ptr %decls)
  %n = call i32 @lml_str_len(ptr @a_ir_m7_in)
  %extracted = call i32 @cli_decls_extract_buffer(ptr @a_ir_m7_in, i32 %n, ptr %seen, ptr %types, ptr %decls)
  %tdp = getelementptr %struct.LmlByteBuf, ptr %types, i64 0, i32 0
  %ddp = getelementptr %struct.LmlByteBuf, ptr %decls, i64 0, i32 0
  %ts = load ptr, ptr %tdp, align 8
  %ds = load ptr, ptr %ddp, align 8
  %f1 = call i32 @lml_str_find(ptr %ds, ptr @a_m7_ok1)
  %f2 = call i32 @lml_str_find(ptr %ts, ptr @a_m7_ok2)
  %f3 = call i32 @lml_str_find(ptr %ts, ptr @a_m7_no1)
  call void @lml_str_list_free(ptr %seen)
  call void @lml_buf_free(ptr %types)
  call void @lml_buf_free(ptr %decls)
  %b1 = icmp sge i32 %f1, 0
  %b2 = icmp sge i32 %f2, 0
  %b3 = icmp slt i32 %f3, 0
  %a1 = and i1 %b1, %b2
  %ok = and i1 %a1, %b3
  %oki = zext i1 %ok to i32
  %valid = and i32 %oki, %extracted
  call void @lml_test_record(ptr @t_aud_dcl, i32 %valid)
  ret void
}

define internal void @test_audit_url_quote_path(ptr %dir) nounwind {
entry:
  %base = alloca [128 x i8], align 1
  %sl = alloca %struct.LmlStrList, align 8
  %jbuf = alloca [1024 x i8], align 1

  ; LML-M4: git URL host validation
  %u1 = call i32 @cli_validate_git_url(ptr @a_u_bad1)
  %u2 = call i32 @cli_validate_git_url(ptr @a_u_bad2)
  %u3 = call i32 @cli_validate_git_url(ptr @a_u_bad3)
  %u4 = call i32 @cli_validate_git_url(ptr @a_u_bad4)
  %u5 = call i32 @cli_validate_git_url(ptr @a_u_bad5)
  %u6 = call i32 @cli_validate_git_url(ptr @a_u_bad6)
  %u7 = call i32 @cli_validate_git_url(ptr @a_u_bad7)
  %o1 = call i32 @cli_validate_git_url(ptr @a_u_ok1)
  %o2 = call i32 @cli_validate_git_url(ptr @a_u_ok2)

  ; LML-L6: UCRT doubled "" inside quotes
  call void @lml_str_list_init(ptr %sl)
  call void @cli_split_cmdline(ptr @a_q_cmd, ptr %sl)
  %slp = getelementptr %struct.LmlStrList, ptr %sl, i64 0, i32 1
  %scnt = load i32, ptr %slp, align 4
  %s1 = call ptr @lml_str_list_get(ptr %sl, i32 1)
  %s2 = call ptr @lml_str_list_get(ptr %sl, i32 2)
  %qe1 = call i32 @lml_str_eq(ptr %s1, ptr @a_q_ex1)
  %qe2 = call i32 @lml_str_eq(ptr %s2, ptr @a_q_ex2)
  call void @lml_str_list_free(ptr %sl)

  ; LML-L1: cli_join_confined with trailing slash in base_dir
  call void @fixture_path(ptr %base, ptr %dir, ptr @a_jc_base)
  %jc = call i32 @cli_join_confined(ptr %base, ptr @a_jc_rel, ptr %jbuf, i32 1024)

  %k1 = icmp eq i32 %u1, 0
  %k2 = icmp eq i32 %u2, 0
  %k3 = icmp eq i32 %u3, 0
  %k4 = icmp eq i32 %u4, 0
  %k5 = icmp eq i32 %u5, 0
  %k6 = icmp eq i32 %u6, 0
  %k7 = icmp eq i32 %u7, 0
  %k8 = icmp ne i32 %o1, 0
  %k9 = icmp ne i32 %o2, 0
  %k10 = icmp eq i32 %scnt, 3
  %k11 = icmp ne i32 %qe1, 0
  %k12 = icmp ne i32 %qe2, 0
  %k13 = icmp ne i32 %jc, 0

  %a1 = and i1 %k1, %k2
  %a2 = and i1 %k3, %k4
  %a3 = and i1 %k5, %k6
  %a4 = and i1 %k7, %k8
  %a5 = and i1 %k9, %k10
  %a6 = and i1 %k11, %k12
  %x1 = and i1 %a1, %a2
  %x2 = and i1 %a3, %a4
  %x3 = and i1 %a5, %a6
  %y1 = and i1 %x1, %x2
  %y2 = and i1 %x3, %k13
  %ok = and i1 %y1, %y2
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_aud_uqp, i32 %oki)
  ret void
}

define internal void @test_audit_lock_and_json(ptr %dir) nounwind {
entry:
  %man = alloca %struct.LmlManifest, align 8
  %man2 = alloca %struct.LmlManifest, align 8
  %lf = alloca %struct.LmlLockFile, align 8
  %res1 = alloca %struct.LmlResolved, align 8
  %res2 = alloca %struct.LmlResolved, align 8
  %pkg = alloca [128 x i8], align 1
  %a_j_f = alloca [128 x i8], align 1
  %a_lk_mf = alloca [128 x i8], align 1
  %a_lk_lf = alloca [128 x i8], align 1

  call void @fixture_path(ptr %a_j_f, ptr %dir, ptr @a_j_f)
  call void @fixture_path(ptr %a_lk_mf, ptr %dir, ptr @a_lk_mf)
  call void @fixture_path(ptr %a_lk_lf, ptr %dir, ptr @a_lk_lf)

  ; LML-L7: trailing garbage after closing '}' rejected by manifest and lock loaders
  %ml1 = call i32 @lml_str_len(ptr @a_j_man_tr)
  %w1 = call i32 @cli_write_file(ptr %a_j_f, ptr @a_j_man_tr, i32 %ml1)
  %lm_bad = call i32 @cli_manifest_load(ptr %a_j_f, ptr null, ptr null, ptr %man)
  %ll1 = call i32 @lml_str_len(ptr @a_j_lk_tr)
  %w2 = call i32 @cli_write_file(ptr %a_j_f, ptr @a_j_lk_tr, i32 %ll1)
  %lk_bad = call i32 @cli_lock_load(ptr %a_j_f, ptr %lf)
  call void @cli_lock_free(ptr %lf)
  call void @cli_manifest_free(ptr %man)

  ; LML-H3 + LML-M5: corrupted lml.lock fails closed; v1 records have no edges, so keep possible transitive pins
  %mjl = call i32 @lml_str_len(ptr @a_lk_mj)
  %wm = call i32 @cli_write_file(ptr %a_lk_mf, ptr @a_lk_mj, i32 %mjl)
  %lbl = call i32 @lml_str_len(ptr @a_lk_bad)
  %wlb = call i32 @cli_write_file(ptr %a_lk_lf, ptr @a_lk_bad, i32 %lbl)
  %lm2 = call i32 @cli_manifest_load(ptr %a_lk_mf, ptr @d_lin, ptr @d_x64, ptr %man2)
  %r_fail = call i32 @cli_resolve_all(ptr %dir, ptr %man2, ptr @d_lin, ptr @d_x64, i32 0, i32 0, ptr %res1)
  call void @cli_resolved_free(ptr %res1)

  %lol = call i32 @lml_str_len(ptr @a_lk_ok)
  %wlo = call i32 @cli_write_file(ptr %a_lk_lf, ptr @a_lk_ok, i32 %lol)
  %r_ok = call i32 @cli_resolve_all(ptr %dir, ptr %man2, ptr @d_lin, ptr @d_x64, i32 0, i32 0, ptr %res2)
  %r2_lk = getelementptr %struct.LmlResolved, ptr %res2, i64 0, i32 3
  %preserved_win = call i32 @check_pin(ptr %r2_lk, ptr @a_lk_kwin, ptr @d_sha_ok)
  %preserved_other = call i32 @check_pin(ptr %r2_lk, ptr @a_lk_kstale, ptr @stale_sha)
  call void @cli_resolved_free(ptr %res2)
  call void @cli_manifest_free(ptr %man2)

  ; The same pins can both be pruned when there is no inactive graph.
  call void @fixture_path(ptr %pkg, ptr %dir, ptr @d_dia_u1f)
  %pkglen = call i32 @lml_str_len(ptr @d_dia_uj)
  %write_pkg = call i32 @cli_write_file(ptr %pkg, ptr @d_dia_uj, i32 %pkglen)
  %active_len = call i32 @lml_str_len(ptr @active_only)
  %active_write = call i32 @cli_write_file(ptr %a_lk_mf, ptr @active_only, i32 %active_len)
  %active_load = call i32 @cli_manifest_load(ptr %a_lk_mf, ptr @d_lin, ptr @d_x64, ptr %man2)
  %active_run = call i32 @cli_resolve_all(ptr %dir, ptr %man2, ptr @d_lin, ptr @d_x64, i32 0, i32 0, ptr %res1)
  %lenp = getelementptr %struct.LmlResolved, ptr %res1, i32 0, i32 3, i32 1
  %len = load i32, ptr %lenp
  %active_lock = getelementptr %struct.LmlResolved, ptr %res1, i32 0, i32 3
  %pin = call ptr @cli_lock_find(ptr %active_lock, ptr @active_name)
  %present = icmp ne ptr %pin, null
  %one = icmp eq i32 %len, 1
  %only_active = and i1 %one, %present
  call void @cli_resolved_free(ptr %res1)
  call void @cli_manifest_free(ptr %man2)

  %k1 = icmp ne i32 %w1, 0
  %k2 = icmp eq i32 %lm_bad, 0
  %k3 = icmp ne i32 %w2, 0
  %k4 = icmp eq i32 %lk_bad, 0
  %k5 = icmp ne i32 %wm, 0
  %k6 = icmp ne i32 %wlb, 0
  %k7 = icmp ne i32 %lm2, 0
  %k8 = icmp eq i32 %r_fail, 0
  %k9 = icmp ne i32 %wlo, 0
  %k10 = icmp ne i32 %r_ok, 0
  %k11 = icmp eq i32 %preserved_win, 1
  %k12 = icmp eq i32 %preserved_other, 1

  %a1 = and i1 %k1, %k2
  %a2 = and i1 %k3, %k4
  %a3 = and i1 %k5, %k6
  %a4 = and i1 %k7, %k8
  %a5 = and i1 %k9, %k10
  %a6 = and i1 %k11, %k12
  %x1 = and i1 %a1, %a2
  %x2 = and i1 %a3, %a4
  %x3 = and i1 %a5, %a6
  %y1 = and i1 %x1, %x2
  %ok = and i1 %y1, %x3
  %oki = zext i1 %ok to i32
  %passed0 = and i32 %oki, %active_write
  %passed1 = and i32 %passed0, %active_load
  %passed = and i32 %passed1, %active_run
  %setup = and i32 %passed, %write_pkg
  %result = select i1 %only_active, i32 %setup, i32 0
  call void @lml_test_record(ptr @t_aud_lkj, i32 %result)
  ret void
}

define internal void @test_lto_profile_jobs(ptr %dir) nounwind {
entry:
  %m1 = alloca %struct.LmlManifest, align 8
  %m2 = alloca %struct.LmlManifest, align 8
  %raw = alloca %struct.LmlByteBuf, align 8
  %d_lp_f = alloca [128 x i8], align 1

  call void @fixture_path(ptr %d_lp_f, ptr %dir, ptr @d_lp_f)

  %l0 = call i32 @cli_parse_lto_mode(ptr null)
  %l1 = call i32 @cli_parse_lto_mode(ptr @d_lto_full)
  %l2 = call i32 @cli_parse_lto_mode(ptr @d_lto_thin)
  %l3 = call i32 @cli_parse_lto_mode(ptr @d_lto_bad)

  %j1 = call i32 @cli_parse_pos_int(ptr @d_j_ok1)
  %j2 = call i32 @cli_parse_pos_int(ptr @d_j_ok16)
  %j3 = call i32 @cli_parse_pos_int(ptr @d_j_bad0)
  %j4 = call i32 @cli_parse_pos_int(ptr @d_j_badn)
  %j5 = call i32 @cli_parse_pos_int(ptr @d_j_bada)
  %j6 = call i32 @cli_parse_pos_int(ptr @d_j_badb)

  %jlen = call i32 @lml_str_len(ptr @d_lp_json)
  %wr = call i32 @cli_write_file(ptr %d_lp_f, ptr @d_lp_json, i32 %jlen)
  %ld1 = call i32 @cli_manifest_load(ptr %d_lp_f, ptr null, ptr null, ptr %m1)
  %sv = call i32 @cli_manifest_save(ptr %d_lp_f, ptr %m1)
  call void @lml_buf_init(ptr %raw)
  %rd = call i32 @cli_read_file(ptr %d_lp_f, ptr %raw)
  %rdp = getelementptr %struct.LmlByteBuf, ptr %raw, i64 0, i32 0
  %rstr = load ptr, ptr %rdp, align 8
  %f_lto = call i32 @lml_str_find(ptr %rstr, ptr @d_k_lto)
  %f_prf = call i32 @lml_str_find(ptr %rstr, ptr @d_k_profile)
  call void @lml_buf_free(ptr %raw)
  %ld2 = call i32 @cli_manifest_load(ptr %d_lp_f, ptr @d_lin, ptr @d_x64, ptr %m2)

  %m1_lto = getelementptr %struct.LmlManifest, ptr %m1, i64 0, i32 25
  %m1_prf = getelementptr %struct.LmlManifest, ptr %m1, i64 0, i32 26
  %m2_lto = getelementptr %struct.LmlManifest, ptr %m2, i64 0, i32 25
  %m2_prf = getelementptr %struct.LmlManifest, ptr %m2, i64 0, i32 26
  %e_l1 = call i32 @lml_str_eq(ptr %m1_lto, ptr @d_lp_thin_lo)
  %e_p1 = call i32 @lml_str_eq(ptr %m1_prf, ptr @d_lp_p1)
  %e_l2 = call i32 @lml_str_eq(ptr %m2_lto, ptr @d_lto_full)
  %e_p2 = call i32 @lml_str_eq(ptr %m2_prf, ptr @d_lp_p2)
  call void @cli_manifest_free(ptr %m1)
  call void @cli_manifest_free(ptr %m2)

  %k0 = icmp eq i32 %l0, 0
  %k1 = icmp eq i32 %l1, 0
  %k2 = icmp eq i32 %l2, 1
  %k3 = icmp eq i32 %l3, -1
  %k4 = icmp eq i32 %j1, 1
  %k5 = icmp eq i32 %j2, 16
  %k6 = icmp eq i32 %j3, -1
  %k7 = icmp eq i32 %j4, -1
  %k8 = icmp eq i32 %j5, -1
  %k9 = icmp eq i32 %j6, -1
  %k10 = icmp ne i32 %wr, 0
  %k11 = icmp ne i32 %ld1, 0
  %k12 = icmp ne i32 %sv, 0
  %k13 = icmp ne i32 %rd, 0
  %k14 = icmp sge i32 %f_lto, 0
  %k15 = icmp sge i32 %f_prf, 0
  %k16 = icmp ne i32 %ld2, 0
  %k17 = icmp ne i32 %e_l1, 0
  %k18 = icmp ne i32 %e_p1, 0
  %k19 = icmp ne i32 %e_l2, 0
  %k20 = icmp ne i32 %e_p2, 0
  %a0 = and i1 %k0, %k1
  %a1 = and i1 %k2, %k3
  %a2 = and i1 %k4, %k5
  %a3 = and i1 %k6, %k7
  %a4 = and i1 %k8, %k9
  %a5 = and i1 %k10, %k11
  %a6 = and i1 %k12, %k13
  %a7 = and i1 %k14, %k15
  %a8 = and i1 %k16, %k17
  %a9 = and i1 %k18, %k19
  %x0 = and i1 %a0, %a1
  %x1 = and i1 %a2, %a3
  %x2 = and i1 %a4, %a5
  %x3 = and i1 %a6, %a7
  %x4 = and i1 %a8, %a9
  %y0 = and i1 %x0, %x1
  %y1 = and i1 %x2, %x3
  %y2 = and i1 %x4, %k20
  %z0 = and i1 %y0, %y1
  %ok = and i1 %z0, %y2
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_opt_lpj, i32 %oki)
  ret void
}

@t_hashes = private unnamed_addr constant [24 x i8] c"cli/lock_hash_roundtrip\00"
@empty = private unnamed_addr constant [1 x i8] c"\00"
@sha256 = private unnamed_addr constant [65 x i8] c"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\00"
@spec1 = private unnamed_addr constant [15 x i8] c"github:org/one\00"
@spec2 = private unnamed_addr constant [15 x i8] c"github:org/two\00"

@t_variants = private unnamed_addr constant [23 x i8] c"cli/lock_variant_order\00"
@img_name = private unnamed_addr constant [4 x i8] c"img\00"
@spec_a = private unnamed_addr constant [7 x i8] c"path:a\00"
@spec_b = private unnamed_addr constant [7 x i8] c"path:b\00"
@spec_c = private unnamed_addr constant [7 x i8] c"path:c\00"
@lock_empty = private unnamed_addr constant [41 x i8] c"{\0A  \22version\22: 1,\0A  \22packages\22: {\0A  }\0A}\0A\00"
@lock_variants = private unnamed_addr constant [267 x i8] c"{\0A  \22version\22: 1,\0A  \22packages\22: {\0A    \22core\22: [{\0A      \22spec\22: \22path:a\22\0A    },{\0A      \22spec\22: \22path:b\22\0A    },{\0A      \22spec\22: \22path:c\22\0A    }],\0A    \22img\22: [{\0A      \22spec\22: \22path:a\22\0A    },{\0A      \22spec\22: \22path:c\22\0A    }],\0A    \22sub\22: {\0A      \22spec\22: \22path:b\22\0A    }\0A  }\0A}\0A\00"

define internal i32 @check_lock_bytes(ptr %lock, ptr %expected) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %rc = call i32 @cli_lock_serialize(ptr %lock, ptr %buf)
  %ok = icmp ne i32 %rc, 0
  br i1 %ok, label %check, label %failed
check:
  %text = load ptr, ptr %buf, align 8
  %equal = call i32 @lml_str_eq(ptr %text, ptr %expected)
  call void @lml_buf_free(ptr %buf)
  ret i32 %equal
failed:
  ret i32 0
}

define internal void @test_lock_variants() nounwind {
entry:
  %lock = alloca %struct.LmlLockFile, align 8
  call void @cli_lock_init(ptr %lock)
  %initial = call i32 @check_lock_bytes(ptr %lock, ptr @lock_empty)
  ; core and img collide in a 12-slot table. Interleave their variants
  ; around a singleton and keep each name's first spec active.
  call i32 @cli_lock_upsert(ptr %lock, ptr @d_sp_core, ptr @spec_a, ptr @empty, ptr @empty)
  call i32 @cli_lock_upsert(ptr %lock, ptr @img_name, ptr @spec_a, ptr @empty, ptr @empty)
  call i32 @cli_lock_upsert(ptr %lock, ptr @d_sp_core, ptr @spec_b, ptr @empty, ptr @empty)
  call i32 @cli_lock_upsert(ptr %lock, ptr @d_sp_sub, ptr @spec_b, ptr @empty, ptr @empty)
  call i32 @cli_lock_upsert(ptr %lock, ptr @img_name, ptr @spec_c, ptr @empty, ptr @empty)
  call i32 @cli_lock_upsert(ptr %lock, ptr @d_sp_core, ptr @spec_c, ptr @empty, ptr @empty)
  %mixed = call i32 @check_lock_bytes(ptr %lock, ptr @lock_variants)
  call void @cli_lock_free(ptr %lock)
  %ok = and i32 %initial, %mixed
  call void @lml_test_record(ptr @t_variants, i32 %ok)
  ret void
}

@t_lock_read = private unnamed_addr constant [23 x i8] c"cli/lock_read_variants\00"
@dup_keys = private unnamed_addr constant [88 x i8] c"{\22version\22:1,\22packages\22:{\22core\22:{\22spec\22:\22a\22},\22img\22:{\22spec\22:\22a\22},\22core\22:[{\22spec\22:\22b\22}]}}\00"
@dup_specs = private unnamed_addr constant [153 x i8] c"{\22version\22:1,\22packages\22:{\22core\22:[{\22spec\22:\22a\22},{\22spec\22:\22b\22},{\22spec\22:\22c\22},{\22spec\22:\22d\22},{\22spec\22:\22e\22},{\22spec\22:\22f\22},{\22spec\22:\22g\22},{\22spec\22:\22h\22},{\22spec\22:\22a\22}]}}\00"
@empty_lock = private unnamed_addr constant [3 x i8] c"{}\00"
@ver_only_lock = private unnamed_addr constant [14 x i8] c"{\22version\22:1}\00"
@pkgs_only_lock = private unnamed_addr constant [16 x i8] c"{\22packages\22:{}}\00"

; A rejected load must discard both its temporary index and partial entries.
define internal i32 @reject_lock(ptr %path, ptr %json) nounwind {
entry:
  %lock = alloca %struct.LmlLockFile, align 8
  %size = call i32 @lml_str_len(ptr %json)
  %written = call i32 @cli_write_file(ptr %path, ptr %json, i32 %size)
  %loaded = call i32 @cli_lock_load(ptr %path, ptr %lock)
  %failed = icmp eq i32 %loaded, 0
  %data = load ptr, ptr %lock, align 8
  %clear = icmp eq ptr %data, null
  %lp = getelementptr %struct.LmlLockFile, ptr %lock, i32 0, i32 1
  %cp = getelementptr %struct.LmlLockFile, ptr %lock, i32 0, i32 2
  %len = load i32, ptr %lp, align 4
  %cap = load i32, ptr %cp, align 4
  %counts = or i32 %len, %cap
  %empty = icmp eq i32 %counts, 0
  call void @cli_lock_free(ptr %lock)
  %a = and i1 %failed, %clear
  %b = and i1 %a, %empty
  %ok = zext i1 %b to i32
  %result = and i32 %written, %ok
  ret i32 %result
}

define internal void @test_lock_reader(ptr %path) nounwind {
entry:
  %lock = alloca %struct.LmlLockFile, align 8
  ; Reject a repeated key even with disjoint specs, a repeated spec after
  ; growing past eight entries, and missing version/packages fields.
  %keys = call i32 @reject_lock(ptr %path, ptr @dup_keys)
  %specs = call i32 @reject_lock(ptr %path, ptr @dup_specs)
  %miss_both = call i32 @reject_lock(ptr %path, ptr @empty_lock)
  %miss_pkgs = call i32 @reject_lock(ptr %path, ptr @ver_only_lock)
  %miss_ver = call i32 @reject_lock(ptr %path, ptr @pkgs_only_lock)
  %size = call i32 @lml_str_len(ptr @lock_variants)
  %written = call i32 @cli_write_file(ptr %path, ptr @lock_variants, i32 %size)
  %loaded = call i32 @cli_lock_load(ptr %path, ptr %lock)
  %same = call i32 @check_lock_bytes(ptr %lock, ptr @lock_variants)
  %pin = call ptr @cli_lock_find(ptr %lock, ptr @d_sp_core)
  %found = icmp ne ptr %pin, null
  br i1 %found, label %check, label %done
check:
  %spec = getelementptr %struct.LmlLockEntry, ptr %pin, i32 0, i32 1
  %first = call i32 @lml_str_eq(ptr %spec, ptr @spec_a)
  br label %done
done:
  %active = phi i32 [ 0, %entry ], [ %first, %check ]
  call void @cli_lock_free(ptr %lock)
  %dups = and i32 %keys, %specs
  %req0 = and i32 %miss_both, %miss_pkgs
  %req1 = and i32 %req0, %miss_ver
  %rejects = and i32 %dups, %req1
  %io = and i32 %written, %loaded
  %order = and i32 %same, %active
  %valid = and i32 %io, %order
  %ok = and i32 %valid, %rejects
  call void @lml_test_record(ptr @t_lock_read, i32 %ok)
  ret void
}

define internal i32 @check_pin(ptr %lock, ptr %name, ptr %expected) nounwind {
entry:
  %pin = call ptr @cli_lock_find(ptr %lock, ptr %name)
  %found = icmp ne ptr %pin, null
  br i1 %found, label %compare, label %missing
compare:
  %sha = getelementptr %struct.LmlLockEntry, ptr %pin, i32 0, i32 3
  %equal = call i32 @lml_str_eq(ptr %sha, ptr %expected)
  ret i32 %equal
missing:
  ret i32 0
}

define internal void @test_hash_roundtrip(ptr %path) nounwind {
entry:
  %lock = alloca %struct.LmlLockFile, align 8
  call void @cli_lock_init(ptr %lock)
  %one = call i32 @cli_lock_upsert(ptr %lock, ptr @d_sp_core, ptr @spec1, ptr @d_sha_ok, ptr @empty)
  %two = call i32 @cli_lock_upsert(ptr %lock, ptr @d_sp_sub, ptr @spec2, ptr @sha256, ptr @empty)
  %original1 = call i32 @check_pin(ptr %lock, ptr @d_sp_core, ptr @d_sha_ok)
  %original2 = call i32 @check_pin(ptr %lock, ptr @d_sp_sub, ptr @sha256)
  %saved = call i32 @cli_lock_save(ptr %path, ptr %lock)
  call void @cli_lock_free(ptr %lock)
  %loaded = call i32 @cli_lock_load(ptr %path, ptr %lock)
  %reloaded1 = call i32 @check_pin(ptr %lock, ptr @d_sp_core, ptr @d_sha_ok)
  %reloaded2 = call i32 @check_pin(ptr %lock, ptr @d_sp_sub, ptr @sha256)
  call void @cli_lock_free(ptr %lock)
  %passed0 = and i32 %one, %two
  %passed1 = and i32 %passed0, %original1
  %passed2 = and i32 %passed1, %original2
  %passed3 = and i32 %passed2, %saved
  %passed4 = and i32 %passed3, %loaded
  %passed5 = and i32 %passed4, %reloaded1
  %passed = and i32 %passed5, %reloaded2
  call void @lml_test_record(ptr @t_hashes, i32 %passed)
  ret void
}

@t_bad_names = private unnamed_addr constant [19 x i8] c"cli/reserved_names\00"
@t_cap = private unnamed_addr constant [23 x i8] c"cli/path_zero_capacity\00"
@ent_num = private unnamed_addr constant [4 x i8] c"123\00"
@ent_prefix = private unnamed_addr constant [7 x i8] c"0start\00"
@proj_nul = private unnamed_addr constant [4 x i8] c"NUL\00"
@proj_con = private unnamed_addr constant [4 x i8] c"CON\00"
@proj_dot = private unnamed_addr constant [3 x i8] c"x.\00"
@lazy_lib = private unnamed_addr constant [14 x i8] c"-lazy_library\00"
@lazy_fw = private unnamed_addr constant [16 x i8] c"-lazy_framework\00"
@hidden_lib = private unnamed_addr constant [13 x i8] c"-load_hidden\00"
@lto_o2 = private unnamed_addr constant [8 x i8] c"-lto-O2\00"
@lto_cgo0 = private unnamed_addr constant [10 x i8] c"-lto-CGO0\00"
@ld64_opt = private unnamed_addr constant [10 x i8] c"-ld64_alt\00"
@sentinel = private unnamed_addr constant [6 x i8] c"a/b.c\00"

define internal i32 @reject_darwin_option(ptr %option) nounwind {
entry:
  %list = alloca %struct.LmlStrList, align 8
  call void @lml_str_list_init(ptr %list)
  %added = call i32 @lml_str_list_push_dup(ptr %list, ptr %option)
  %index = call i32 @cli_validate_lib_entries(ptr %list, i32 2)
  call void @lml_str_list_free(ptr %list)
  %invalid = icmp eq i32 %index, 0
  %ok = select i1 %invalid, i32 %added, i32 0
  ret i32 %ok
}

define internal void @test_reserved_names() nounwind {
entry:
  %a = call i32 @cli_validate_entry_sym(ptr @ent_num)
  %b = call i32 @cli_validate_entry_sym(ptr @ent_prefix)
  %c = call i32 @cli_validate_proj_name(ptr @proj_nul)
  %d = call i32 @cli_validate_proj_name(ptr @proj_con)
  %e = call i32 @cli_validate_proj_name(ptr @proj_dot)
  %ab = or i32 %a, %b
  %cd = or i32 %c, %d
  %abcd = or i32 %ab, %cd
  %any = or i32 %abcd, %e
  %none = icmp eq i32 %any, 0
  %lib = call i32 @reject_darwin_option(ptr @lazy_lib)
  %fw = call i32 @reject_darwin_option(ptr @lazy_fw)
  %hidden = call i32 @reject_darwin_option(ptr @hidden_lib)
  %lto1 = call i32 @reject_darwin_option(ptr @lto_o2)
  %lto2 = call i32 @reject_darwin_option(ptr @lto_cgo0)
  %ld64 = call i32 @reject_darwin_option(ptr @ld64_opt)
  %lazy = and i32 %lib, %fw
  %opt0 = and i32 %lazy, %hidden
  %opt1 = and i32 %lto1, %lto2
  %opt2 = and i32 %opt0, %opt1
  %options = and i32 %opt2, %ld64
  %valid = select i1 %none, i32 %options, i32 0
  call void @lml_test_record(ptr @t_bad_names, i32 %valid)
  ret void
}

define internal void @test_zero_capacity() nounwind {
entry:
  %out = alloca [6 x i8], align 1
  ; The output may be inaccessible. Also catch any writes to valid storage.
  call void @cli_path_basename(ptr @d_path_in, ptr null, i32 0)
  call void @cli_path_stem(ptr @d_path_in, ptr null, i32 0)
  call void @cli_path_dirname(ptr @d_path_in, ptr null, i32 0)
  %n = call i32 @lml_str_copy(ptr %out, i32 6, ptr @sentinel)
  call void @cli_path_basename(ptr @d_path_in, ptr %out, i32 0)
  %a = call i32 @lml_str_eq(ptr %out, ptr @sentinel)
  call void @cli_path_stem(ptr @d_path_in, ptr %out, i32 0)
  %b = call i32 @lml_str_eq(ptr %out, ptr @sentinel)
  call void @cli_path_dirname(ptr @d_path_in, ptr %out, i32 0)
  %c = call i32 @lml_str_eq(ptr %out, ptr @sentinel)
  %ab = and i32 %a, %b
  %ok = and i32 %ab, %c
  call void @lml_test_record(ptr @t_cap, i32 %ok)
  ret void
}

@ir_insert_0 = private unnamed_addr constant [49 x i8] c"insertvalue { float, float } poison, float %x, 0\00"
@ir_insert_1 = private unnamed_addr constant [49 x i8] c"insertvalue { float, float } poison, float %x, 1\00"
@ir_insert_2 = private unnamed_addr constant [56 x i8] c"insertvalue { float, float, float } poison, float %x, 2\00"
@ir_insert_value = private unnamed_addr constant [43 x i8] c"insertvalue { float } poison, float 0.1, 0\00"
@ir_fadd_rhs = private unnamed_addr constant [19 x i8] c"fadd float %a, 0.1\00"
@ir_fmul_flags = private unnamed_addr constant [29 x i8] c"fmul fast nnan float %a, 0.1\00"
@ir_fcmp_flag = private unnamed_addr constant [28 x i8] c"fcmp fast oeq float %a, 0.1\00"
@ir_fcmp_both = private unnamed_addr constant [24 x i8] c"fcmp oeq float 0.1, 0.2\00"
@ir_fcmp_vector = private unnamed_addr constant [28 x i8] c"fcmp oeq <4 x float> %a, %b\00"
@ir_fcmp_invalid = private unnamed_addr constant [27 x i8] c"fcmp invalid float %a, 0.1\00"
@ir_phi_flags = private unnamed_addr constant [46 x i8] c"phi reassoc nsz float [ %x, %a ], [ 0.1, %b ]\00"
@ir_ok_nan0 = private unnamed_addr constant [25 x i8] c"fadd float %a, +nan(0x0)\00"
@ir_bad_snan0 = private unnamed_addr constant [26 x i8] c"fadd float %a, +snan(0x0)\00"
@ir_bad_nan_ov = private unnamed_addr constant [30 x i8] c"fadd float %a, +nan(0x400000)\00"
@ir_bad_snan_ov = private unnamed_addr constant [31 x i8] c"fadd float %a, -snan(0x400000)\00"
@ir_bad_c99_huge = private unnamed_addr constant [36 x i8] c"fadd float %a, 0x1.0p-1000000000000\00"

define internal void @check_float_operands(ptr %ir, i32 %expected) nounwind {
entry:
  %errors = call i32 @lint_cstr(ptr %ir)
  %match = icmp eq i32 %errors, %expected
  %passed = zext i1 %match to i32
  call void @lml_test_record(ptr %ir, i32 %passed)
  ret void
}

define internal void @test_float_operands() nounwind {
entry:
  call void @check_float_operands(ptr @ir_insert_0, i32 0)
  call void @check_float_operands(ptr @ir_insert_1, i32 0)
  call void @check_float_operands(ptr @ir_insert_2, i32 0)
  call void @check_float_operands(ptr @ir_insert_value, i32 1)
  call void @check_float_operands(ptr @ir_fadd_rhs, i32 1)
  call void @check_float_operands(ptr @ir_fmul_flags, i32 1)
  call void @check_float_operands(ptr @ir_fcmp_flag, i32 1)
  call void @check_float_operands(ptr @ir_fcmp_both, i32 2)
  call void @check_float_operands(ptr @ir_fcmp_vector, i32 0)
  call void @check_float_operands(ptr @ir_fcmp_invalid, i32 0)
  call void @check_float_operands(ptr @ir_phi_flags, i32 1)
  call void @check_float_operands(ptr @ir_ok_nan0, i32 0)
  call void @check_float_operands(ptr @ir_bad_snan0, i32 1)
  call void @check_float_operands(ptr @ir_bad_nan_ov, i32 1)
  call void @check_float_operands(ptr @ir_bad_snan_ov, i32 1)
  call void @check_float_operands(ptr @ir_bad_c99_huge, i32 1)
  ret void
}

@t_lex = private unnamed_addr constant [29 x i8] c"cli/lint_tokens_and_rounding\00"
@ir_nul = private unnamed_addr constant [74 x i8] c"define void @ok() { ret void }\0A\00define float @hidden() { ret float 0.1 }\0A\00"
@lex_call = private unnamed_addr constant [79 x i8] c"define float @f() {\0Aentry:\0A  %v = call float @foo(float 0.1)\0A  ret float %v\0A}\0A\00"
@lex_attr = private unnamed_addr constant [87 x i8] c"define float @f() {\0Aentry:\0A  %v = call float @foo(float noundef 0.1)\0A  ret float %v\0A}\0A\00"
@lex_multiline = private unnamed_addr constant [76 x i8] c"define float @f() {\0Aentry:\0A  %v = fadd float 1.0,\0A    0.1\0A  ret float %v\0A}\0A\00"
@lex_alloca = private unnamed_addr constant [93 x i8] c"define void @f() {\0Aentry:\0A  br label %\22next;}\22\0A\22next;}\22:\0A  %x =\0A    alloca i32\0A  ret void\0A}\0A\00"
@lex_halfway = private unnamed_addr constant [69 x i8] c"define float @f() {\0Aentry:\0A  ret float 1.000000059604644775390625\0A}\0A\00"
@lex_above = private unnamed_addr constant [77 x i8] c"define float @f() {\0Aentry:\0A  ret float 1.00000011920928955078125000000001\0A}\0A\00"
@lex_exact = private unnamed_addr constant [68 x i8] c"define float @f() {\0Aentry:\0A  ret float 1.00000011920928955078125\0A}\0A\00"
@lex_quoted = private unnamed_addr constant [81 x i8] c"define void @\22quoted;{()\22() {\0Aentry:\0A  %\22alloca;\22 =\0A    alloca i32\0A  ret void\0A}\0A\00"

define internal void @test_tokens() nounwind {
entry:
  %nul = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_nul, i32 73, i32 1)
  ; The non-exact operand after NUL must still be visited.
  %bad_nul = icmp eq i32 %nul, 1
  %call = call i32 @lint_cstr(ptr @lex_call)
  %ok_call = icmp sgt i32 %call, 0
  %attr = call i32 @lint_cstr(ptr @lex_attr)
  %ok_attr = icmp sgt i32 %attr, 0
  %multiline = call i32 @lint_cstr(ptr @lex_multiline)
  %ok_multiline = icmp sgt i32 %multiline, 0
  %alloca = call i32 @lint_cstr(ptr @lex_alloca)
  %ok_alloca = icmp sgt i32 %alloca, 0
  %halfway = call i32 @lint_cstr(ptr @lex_halfway)
  %ok_halfway = icmp sgt i32 %halfway, 0
  %above = call i32 @lint_cstr(ptr @lex_above)
  %ok_above = icmp sgt i32 %above, 0
  %exact = call i32 @lint_cstr(ptr @lex_exact)
  %ok_exact = icmp eq i32 %exact, 0
  %quoted = call i32 @lint_cstr(ptr @lex_quoted)
  %ok_quoted = icmp eq i32 %quoted, 0
  %passed0 = and i1 %bad_nul, %ok_call
  %passed1 = and i1 %passed0, %ok_attr
  %passed2 = and i1 %passed1, %ok_multiline
  %passed3 = and i1 %passed2, %ok_alloca
  %passed4 = and i1 %passed3, %ok_halfway
  %passed5 = and i1 %passed4, %ok_above
  %passed6 = and i1 %passed5, %ok_exact
  %passed = and i1 %passed6, %ok_quoted
  %result = zext i1 %passed to i32
  call void @lml_test_record(ptr @t_lex, i32 %result)
  ret void
}

@t_extract = private unnamed_addr constant [29 x i8] c"cli/decls_merge_and_conflict\00"
@opaque = private unnamed_addr constant [21 x i8] c"%Node = type opaque\0A\00"
@concrete = private unnamed_addr constant [28 x i8] c"%Node = type <{ i8, ptr }>\0A\00"
@quoted_def = private unnamed_addr constant [70 x i8] c"define i32 @\22a;() b\22(ptr %\22x)y\22) addrspace(3) {\0Aentry:\0A  ret i32 0\0A}\0A\00"
@quoted_decl = private unnamed_addr constant [40 x i8] c"declare i32 @\22a;() b\22(ptr) addrspace(3)\00"
@conflict = private unnamed_addr constant [59 x i8] c"define i64 @\22a;() b\22(ptr %arg) addrspace(3) { ret i64 0 }\0A\00"

define internal void @test_extraction() nounwind {
entry:
  %seen = alloca %struct.LmlStrList, align 8
  %types = alloca %struct.LmlByteBuf, align 8
  %decls = alloca %struct.LmlByteBuf, align 8
  call void @lml_str_list_init(ptr %seen)
  call void @lml_buf_init(ptr %types)
  call void @lml_buf_init(ptr %decls)
  %n1 = call i32 @lml_str_len(ptr @opaque)
  %n2 = call i32 @lml_str_len(ptr @concrete)
  %n3 = call i32 @lml_str_len(ptr @quoted_def)
  %n4 = call i32 @lml_str_len(ptr @conflict)
  %a = call i32 @cli_decls_extract_buffer(ptr @opaque, i32 %n1, ptr %seen, ptr %types, ptr %decls)
  %b = call i32 @cli_decls_extract_buffer(ptr @concrete, i32 %n2, ptr %seen, ptr %types, ptr %decls)
  %c = call i32 @cli_decls_extract_buffer(ptr @quoted_def, i32 %n3, ptr %seen, ptr %types, ptr %decls)
  %ts = load ptr, ptr %types
  %ds = load ptr, ptr %decls
  %promoted = call i32 @lml_str_eq(ptr %ts, ptr @concrete)
  %pos = call i32 @lml_str_find(ptr %ds, ptr @quoted_decl)
  %signature = icmp sge i32 %pos, 0
  %abi = call i32 @cli_decls_extract_buffer(ptr @conflict, i32 %n4, ptr %seen, ptr %types, ptr %decls)
  %nul = call i32 @cli_decls_extract_buffer(ptr @ir_nul, i32 73, ptr %seen, ptr %types, ptr %decls)
  call void @lml_str_list_free(ptr %seen)
  call void @lml_buf_free(ptr %types)
  call void @lml_buf_free(ptr %decls)
  %accepted = or i32 %abi, %nul
  %rejected = icmp eq i32 %accepted, 0
  %valid = and i1 %signature, %rejected
  %ab = and i32 %a, %b
  %cp = and i32 %c, %promoted
  %positive = and i32 %ab, %cp
  %result = select i1 %valid, i32 %positive, i32 0
  call void @lml_test_record(ptr @t_extract, i32 %result)
  ret void
}

; Shared by each backend's platform tests.
@tmp_file = private unnamed_addr constant [13 x i8] c"/payload.tmp\00"
@tmp_name = private unnamed_addr constant [12 x i8] c"payload.tmp\00"
@tmp_ext = private unnamed_addr constant [5 x i8] c".tmp\00"
@payload = private unnamed_addr constant [15 x i8] c"hello-zero-crt\00"

@t_read = private unnamed_addr constant [24 x i8] c"cli/regular_file_append\00"
@tmp_src = private unnamed_addr constant [12 x i8] c"/source.tmp\00"
@zeros = private constant [8193 x i8] zeroinitializer

; The CLI appends bytes to an existing buffer. Empty files succeed and
; directories fail without changing it. Force two reads with binary data.
define internal void @test_regular_file(ptr %dir) nounwind {
entry:
  %file = alloca [128 x i8], align 1
  %src = alloca [128 x i8], align 1
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @fixture_path(ptr %file, ptr %dir, ptr @tmp_file)
  call void @fixture_path(ptr %src, ptr %dir, ptr @tmp_src)
  call void @lml_buf_init(ptr %buf)
  %init = call i32 @lml_buf_push_cstr(ptr %buf, ptr @payload)
  %create = call i32 @cli_write_file_excl(ptr %file, ptr null, i32 0)
  %empty = call i32 @cli_read_file(ptr %file, ptr %buf)
  %directory = call i32 @cli_read_file(ptr %dir, ptr %buf)
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i32 0, i32 1
  %before = load i32, ptr %lp
  %write = call i32 @cli_write_file_excl(ptr %src, ptr @zeros, i32 8193)
  %moved = call i32 @cli_move_file_replace(ptr %src, ptr %file)
  %read = call i32 @cli_read_file(ptr %file, ptr %buf)
  %after = load i32, ptr %lp
  %data = load ptr, ptr %buf
  %prefix = call i32 @lml_str_eq(ptr %data, ptr @payload)
  call void @lml_buf_free(ptr %buf)
  %deleted = call i32 @cli_delete_file(ptr %file)
  %unchanged = icmp eq i32 %before, 14
  %size = icmp eq i32 %after, 8207
  %reject = icmp eq i32 %directory, 0
  %lengths = and i1 %unchanged, %size
  %checks = and i1 %lengths, %reject
  %ok0 = and i32 %init, %create
  %ok1 = and i32 %ok0, %empty
  %ok2 = and i32 %ok1, %write
  %ok3 = and i32 %ok2, %moved
  %ok4 = and i32 %ok3, %read
  %ok5 = and i32 %ok4, %prefix
  %ok6 = and i32 %ok5, %deleted
  %passed = select i1 %checks, i32 %ok6, i32 0
  call void @lml_test_record(ptr @t_read, i32 %passed)
  ret void
}

@scan_title = private unnamed_addr constant [19 x i8] c"cli/recursive_scan\00"
@scan_keep = private unnamed_addr constant [18 x i8] c"/src/sub/keep.tmp\00"
@scan_skip = private unnamed_addr constant [16 x i8] c"/build/drop.tmp\00"
@scan_other = private unnamed_addr constant [15 x i8] c"/src/other.bin\00"
@scan_leaf = private unnamed_addr constant [9 x i8] c"keep.tmp\00"

; Search twice into the same owned list. A failed scan must preserve the
; previous result, and cleanup must also visit the ignored build directory.
define internal void @test_recursive_scan(ptr %dir) nounwind {
entry:
  %keep = alloca [128 x i8], align 1
  %skip = alloca [128 x i8], align 1
  %other = alloca [128 x i8], align 1
  %files = alloca %struct.LmlStrList, align 8
  call void @fixture_path(ptr %keep, ptr %dir, ptr @scan_keep)
  call void @fixture_path(ptr %skip, ptr %dir, ptr @scan_skip)
  call void @fixture_path(ptr %other, ptr %dir, ptr @scan_other)
  %a = call i32 @cli_write_file_excl(ptr %keep, ptr null, i32 0)
  %b = call i32 @cli_write_file_excl(ptr %skip, ptr null, i32 0)
  %c = call i32 @cli_write_file_excl(ptr %other, ptr null, i32 0)
  call void @lml_str_list_init(ptr %files)
  %lp = getelementptr %struct.LmlStrList, ptr %files, i32 0, i32 1
  %flat = call i32 @cli_scan_files_ext_checked(ptr %dir, ptr @tmp_ext, i32 0, ptr %files)
  %n0 = load i32, ptr %lp, align 4
  %one = call i32 @cli_scan_files_ext_checked(ptr %dir, ptr @tmp_ext, i32 1, ptr %files)
  %n1 = load i32, ptr %lp, align 4
  %failed = call i32 @cli_scan_files_ext_checked(ptr %keep, ptr @tmp_ext, i32 1, ptr %files)
  %n2 = load i32, ptr %lp, align 4
  %two = call i32 @cli_scan_files_ext_checked(ptr %dir, ptr @tmp_ext, i32 1, ptr %files)
  %n3 = load i32, ptr %lp, align 4
  %initial = icmp eq i32 %n0, 0
  %found = icmp eq i32 %n1, 1
  %unchanged = icmp eq i32 %n2, 1
  %again = icmp eq i32 %n3, 2
  %x = and i1 %initial, %found
  %y = and i1 %unchanged, %again
  %count = and i1 %x, %y
  br i1 %count, label %verify, label %done
verify:
  %first = call ptr @lml_str_list_get(ptr %files, i32 0)
  %second = call ptr @lml_str_list_get(ptr %files, i32 1)
  %match = call i32 @lml_str_ends_with(ptr %first, ptr @scan_leaf)
  %same = call i32 @lml_str_eq(ptr %first, ptr %second)
  %both = and i32 %match, %same
  %writes = and i32 %a, %b
  %created = and i32 %writes, %c
  %passes = and i32 %one, %two
  %scans = and i32 %flat, %passes
  %setup = and i32 %created, %scans
  %ok = and i32 %setup, %both
  %rejected = icmp eq i32 %failed, 0
  %result = select i1 %rejected, i32 %ok, i32 0
  br label %done
done:
  %passed = phi i32 [ 0, %entry ], [ %result, %verify ]
  call void @lml_str_list_free(ptr %files)
  call void @lml_test_record(ptr @scan_title, i32 %passed)
  ret void
}

define hidden void @test_backend_files(ptr %dir, ptr %name) nounwind {
entry:
  %file = alloca [128 x i8], align 1
  %buf = alloca %struct.LmlByteBuf, align 8
  %files = alloca %struct.LmlStrList, align 8
  call void @fixture_path(ptr %file, ptr %dir, ptr @tmp_file)
  %folder = call i32 @cli_path_kind_nofollow(ptr %dir)
  %before = call i32 @cli_path_kind_nofollow(ptr %file)
  %created = call i32 @cli_write_file_excl(ptr %file, ptr @empty, i32 0)
  %written = call i32 @cli_write_file(ptr %file, ptr @payload, i32 14)
  %overwrite = call i32 @cli_write_file_excl(ptr %file, ptr @empty, i32 0)
  %regular = call i32 @cli_path_kind_nofollow(ptr %file)
  %exists = call i32 @cli_file_exists(ptr %file)
  %link = call i32 @cli_is_symlink(ptr %file)
  %size = call i64 @cli_file_size(ptr %file)
  %mtime = call i128 @cli_file_time_key(ptr %file)
  call void @lml_buf_init(ptr %buf)
  %read = call i32 @cli_read_file(ptr %file, ptr %buf)
  %data = load ptr, ptr %buf
  %same = call i32 @lml_str_eq(ptr %data, ptr @payload)
  call void @lml_buf_free(ptr %buf)

  call void @lml_str_list_init(ptr %files)
  %scan = call i32 @cli_scan_files_ext_checked(ptr %dir, ptr @tmp_ext, i32 0, ptr %files)
  %countp = getelementptr %struct.LmlStrList, ptr %files, i32 0, i32 1
  %count = load i32, ptr %countp
  %bad = call i32 @cli_scan_files_ext_checked(ptr %file, ptr @tmp_ext, i32 0, ptr %files)
  %after = load i32, ptr %countp
  %first = call ptr @lml_str_list_get(ptr %files, i32 0)
  %found = call i32 @lml_str_ends_with(ptr %first, ptr @tmp_name)
  call void @lml_str_list_free(ptr %files)
  %deleted = call i32 @cli_delete_file(ptr %file)
  %gone = call i32 @cli_file_exists(ptr %file)

  %isdir = icmp eq i32 %folder, 2
  %absent = icmp eq i32 %before, 0
  %isfile = icmp eq i32 %regular, 1
  %refused = icmp eq i32 %overwrite, 0
  %plain = icmp eq i32 %link, 0
  %length = icmp eq i64 %size, 14
  %time = icmp ne i128 %mtime, 0
  %one = icmp eq i32 %count, 1
  %invalid = icmp eq i32 %bad, 0
  %unchanged = icmp eq i32 %after, 1
  %removed = icmp eq i32 %gone, 0
  %checks0 = and i1 %isdir, %absent
  %checks1 = and i1 %checks0, %isfile
  %checks2 = and i1 %checks1, %refused
  %checks3 = and i1 %checks2, %plain
  %checks4 = and i1 %checks3, %length
  %checks5 = and i1 %checks4, %time
  %checks6 = and i1 %checks5, %one
  %checks7 = and i1 %checks6, %invalid
  %checks8 = and i1 %checks7, %unchanged
  %checks = and i1 %checks8, %removed
  %ops0 = and i32 %created, %written
  %ops1 = and i32 %ops0, %exists
  %ops2 = and i32 %ops1, %read
  %ops3 = and i32 %ops2, %same
  %ops4 = and i32 %ops3, %scan
  %ops5 = and i32 %ops4, %found
  %ops = and i32 %ops5, %deleted
  %passed = select i1 %checks, i32 %ops, i32 0
  call void @lml_test_record(ptr %name, i32 %passed)
  ret void
}

define hidden void @test_parallel(ptr %yes, ptr %no, ptr %name) nounwind {
entry:
  %ec = alloca i32, align 4
  store i32 -1, ptr %ec
  %tokens = alloca [2 x i64], align 8
  %second_slot = getelementptr i64, ptr %tokens, i32 1
  %cpus = call i32 @lml_thread_affinity_cpu_count()
  %p1 = call i64 @cli_spawn_argv(ptr %yes, ptr null)
  %p2 = call i64 @cli_spawn_argv(ptr %no, ptr null)
  store i64 %p1, ptr %tokens, align 8
  store i64 %p2, ptr %second_slot, align 8
  %w1 = call i64 @cli_wait_any(ptr %tokens, i32 2, ptr %ec)
  %is_first = icmp eq i64 %w1, %p1
  %slot = select i1 %is_first, ptr %tokens, ptr %second_slot
  store i64 0, ptr %slot, align 8
  %ec1 = load i32, ptr %ec
  store i32 -1, ptr %ec
  %w2 = call i64 @cli_wait_any(ptr %tokens, i32 2, ptr %ec)
  %ec2 = load i32, ptr %ec
  %first = icmp eq i64 %w1, %p1
  %true_pid = select i1 %first, i64 %w1, i64 %w2
  %false_pid = select i1 %first, i64 %w2, i64 %w1
  %true_ec = select i1 %first, i32 %ec1, i32 %ec2
  %false_ec = select i1 %first, i32 %ec2, i32 %ec1
  %a = icmp sgt i64 %w1, 0
  %b = icmp sge i32 %cpus, 1
  %c = icmp sgt i64 %p1, 0
  %d = icmp sgt i64 %p2, 0
  %e = icmp eq i64 %true_pid, %p1
  %f = icmp eq i64 %false_pid, %p2
  %g = icmp eq i32 %true_ec, 0
  %h = icmp eq i32 %false_ec, 1
  %passed0 = and i1 %a, %b
  %passed1 = and i1 %passed0, %c
  %passed2 = and i1 %passed1, %d
  %passed3 = and i1 %passed2, %e
  %passed4 = and i1 %passed3, %f
  %passed5 = and i1 %passed4, %g
  %passed = and i1 %passed5, %h
  %different = icmp ne i64 %p1, %p2
  %valid = and i1 %passed, %different
  %ok = zext i1 %valid to i32
  call void @lml_test_record(ptr %name, i32 %ok)
  ret void
}

define hidden i32 @test_child_output(ptr %argv, ptr %expected) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %exit = alloca i32, align 4
  call void @lml_buf_init(ptr %buf)
  %started = call i32 @cli_run_argv(ptr %argv, ptr null, ptr %buf, ptr %exit)
  %code = load i32, ptr %exit
  %data = load ptr, ptr %buf
  %lenp = getelementptr %struct.LmlByteBuf, ptr %buf, i32 0, i32 1
  %len = load i32, ptr %lenp
  %n = call i32 @lml_str_len(ptr %expected)
  %same = call i32 @lml_str_eq(ptr %data, ptr %expected)
  call void @lml_buf_free(ptr %buf)
  %size = icmp eq i32 %len, %n
  %zero = icmp eq i32 %code, 0
  %ok = and i1 %size, %zero
  %run = and i32 %started, %same
  %result = select i1 %ok, i32 %run, i32 0
  ret i32 %result
}

define dso_local i32 @lml_entry() nounwind {
entry:
  call void @lml_test_reset()
  call void @test_path_and_quoting()
  call void @test_dotted_version()
  call void @test_git_and_spec()
  call void @test_command_options()
  call void @test_build_validators()
  call void @test_reserved_names()
  call void @test_zero_capacity()
  call void @test_tokens()
  call void @test_float_operands()
  call void @test_extraction()
  call void @test_zero_crt_parser()
  call void @with_tmp(ptr @tmp_lint, ptr @test_lint_regressions)
  call void @test_lint_llvm23()
  call void @test_decls_regressions()
  call void @test_doc_contracts()
  call void @test_doc_hidden_conflicts()
  call void @test_doc_no_prefix()
  call void @with_tmp(ptr @tmp_manifest, ptr @test_manifest_and_lock)
  call void @with_tmp(ptr @tmp_verifier, ptr @test_verifier_regressions)
  call void @with_tmp(ptr @tmp_diamond, ptr @test_diamond)
  call void @test_audit_lint_v2()
  call void @test_audit_decls_v2()
  call void @with_tmp(ptr @tmp_confined, ptr @test_audit_url_quote_path)
  call void @with_tmp(ptr @tmp_audit, ptr @test_audit_lock_and_json)
  call void @with_tmp(ptr @tmp_lto, ptr @test_lto_profile_jobs)
  call void @with_tmp(ptr @tmp_platform, ptr @test_regular_file)
  call void @with_tmp(ptr @tmp_platform, ptr @test_recursive_scan)
  call void @with_tmp(ptr @tmp_platform, ptr @test_platform_extra)
  %rc = call i32 @lml_test_finish()
  ret i32 %rc
}

; Cross the index threshold, replace the first key and apply an OS overlay.
@t_dep_order = private unnamed_addr constant [30 x i8] c"cli/manifest_dependency_order\00"
@dep_order = private unnamed_addr constant [351 x i8] c"{\22name\22:\22app\22,\22dependencies\22:{\22img\22:\22path:a\22,\22a\22:\22path:a\22,\22b\22:\22path:a\22,\22c\22:\22path:a\22,\22d\22:\22path:a\22,\22e\22:\22path:a\22,\22f\22:\22path:a\22,\22g\22:\22path:a\22,\22h\22:\22path:a\22,\22i\22:\22path:a\22,\22j\22:\22path:a\22,\22k\22:\22path:a\22,\22l\22:\22path:a\22,\22m\22:\22path:a\22,\22n\22:\22path:a\22,\22o\22:\22path:a\22,\22p\22:\22path:a\22,\22q\22:\22path:a\22,\22img\22:\22path:b\22},\22targets\22:{\22linux\22:{\22dependencies\22:{\22q\22:\22path:c\22,\22core\22:\22path:b\22}}}}\00"

define internal void @test_dependency_order() nounwind {
entry:
  %m = alloca %struct.LmlManifest, align 8
  %read = call i32 @cli_manifest_load_buf(ptr @dep_order, i32 350, ptr @d_lin, ptr @d_x64, ptr %m)
  %ok = icmp eq i32 %read, 1
  br i1 %ok, label %size, label %done
size:
  %lp = getelementptr %struct.LmlManifest, ptr %m, i32 0, i32 13
  %len = load i32, ptr %lp, align 4
  %enough = icmp eq i32 %len, 19
  br i1 %enough, label %check, label %done
check:
  %dp = getelementptr %struct.LmlManifest, ptr %m, i32 0, i32 12
  %deps = load ptr, ptr %dp, align 8
  %img = getelementptr %struct.LmlDep, ptr %deps, i32 0, i32 1
  %q = getelementptr %struct.LmlDep, ptr %deps, i32 17, i32 1
  %core = getelementptr %struct.LmlDep, ptr %deps, i32 18, i32 1
  %a = call i32 @lml_str_eq(ptr %img, ptr @spec_b)
  %b = call i32 @lml_str_eq(ptr %q, ptr @spec_c)
  %c = call i32 @lml_str_eq(ptr %core, ptr @spec_b)
  %ab = and i32 %a, %b
  %all = and i32 %ab, %c
  br label %done
done:
  %result = phi i32 [ 0, %entry ], [ 0, %size ], [ %all, %check ]
  call void @cli_manifest_free(ptr %m)
  call void @lml_test_record(ptr @t_dep_order, i32 %result)
  ret void
}

@t_dver = private unnamed_addr constant [19 x i8] c"cli/dotted_version\00", align 1
@dv_26100 = private unnamed_addr constant [13 x i8] c"10.0.26100.0\00", align 1
@dv_9999 = private unnamed_addr constant [12 x i8] c"10.0.9999.0\00", align 1
@dv_19041 = private unnamed_addr constant [13 x i8] c"10.0.19041.0\00", align 1
@dv_22621 = private unnamed_addr constant [13 x i8] c"10.0.22621.0\00", align 1
@dv_lead0 = private unnamed_addr constant [14 x i8] c"10.0.026100.0\00", align 1
@dv_short = private unnamed_addr constant [11 x i8] c"10.0.26100\00", align 1
@dv_rev1 = private unnamed_addr constant [13 x i8] c"10.0.26100.1\00", align 1
@dv_100k = private unnamed_addr constant [14 x i8] c"10.0.100000.0\00", align 1
@dv_two = private unnamed_addr constant [5 x i8] c"10.0\00", align 1
@dv_one = private unnamed_addr constant [3 x i8] c"10\00", align 1
@dv_bak = private unnamed_addr constant [17 x i8] c"10.0.26100.0.bak\00", align 1
@dv_rc = private unnamed_addr constant [16 x i8] c"10.0.26100.0-rc\00", align 1
@dv_ddot = private unnamed_addr constant [6 x i8] c"10..0\00", align 1
@dv_wdf = private unnamed_addr constant [4 x i8] c"wdf\00", align 1

define internal void @test_dotted_version() nounwind {
entry:
  %c1 = call i32 @cli_cmp_dotted_version(ptr @dv_26100, ptr @dv_9999)
  %c2 = call i32 @cli_cmp_dotted_version(ptr @dv_9999, ptr @dv_26100)
  %c3 = call i32 @cli_cmp_dotted_version(ptr @dv_19041, ptr @dv_22621)
  %c4 = call i32 @cli_cmp_dotted_version(ptr @dv_26100, ptr @dv_26100)
  %c5 = call i32 @cli_cmp_dotted_version(ptr @dv_lead0, ptr @dv_26100)
  %c6 = call i32 @cli_cmp_dotted_version(ptr @dv_rev1, ptr @dv_short)
  %c7 = call i32 @cli_cmp_dotted_version(ptr @dv_100k, ptr @dv_26100)
  %c8 = call i32 @cli_cmp_dotted_version(ptr @dv_26100, ptr @empty)
  %c9 = call i32 @cli_cmp_dotted_version(ptr @empty, ptr @empty)
  %c10 = call i32 @cli_cmp_dotted_version(ptr @empty, ptr @dv_9999)

  %v1 = call i1 @cli_is_dotted_version(ptr @dv_26100)
  %v2 = call i1 @cli_is_dotted_version(ptr @dv_9999)
  %v3 = call i1 @cli_is_dotted_version(ptr @dv_two)
  %v4 = call i1 @cli_is_dotted_version(ptr @dv_one)
  %v5 = call i1 @cli_is_dotted_version(ptr @dv_bak)
  %v6 = call i1 @cli_is_dotted_version(ptr @dv_rc)
  %v7 = call i1 @cli_is_dotted_version(ptr @dv_ddot)
  %v8 = call i1 @cli_is_dotted_version(ptr @dv_wdf)
  %v9 = call i1 @cli_is_dotted_version(ptr @empty)

  %p1 = icmp sgt i32 %c1, 0
  %p2 = icmp slt i32 %c2, 0
  %p3 = icmp slt i32 %c3, 0
  %p4 = icmp eq i32 %c4, 0
  %p5 = icmp eq i32 %c5, 0
  %p6 = icmp sgt i32 %c6, 0
  %p7 = icmp sgt i32 %c7, 0
  %p8 = icmp sgt i32 %c8, 0
  %p9 = icmp eq i32 %c9, 0
  %p10 = icmp slt i32 %c10, 0
  %q4 = xor i1 %v4, true
  %q5 = xor i1 %v5, true
  %q6 = xor i1 %v6, true
  %q7 = xor i1 %v7, true
  %q8 = xor i1 %v8, true
  %q9 = xor i1 %v9, true

  %a0 = and i1 %p1, %p2
  %a1 = and i1 %p3, %p4
  %a2 = and i1 %p5, %p6
  %a3 = and i1 %p7, %p8
  %a4 = and i1 %p9, %p10
  %a5 = and i1 %v1, %v2
  %a6 = and i1 %v3, %q4
  %a7 = and i1 %q5, %q6
  %a8 = and i1 %q7, %q8
  %b0 = and i1 %a0, %a1
  %b1 = and i1 %a2, %a3
  %b2 = and i1 %a4, %a5
  %b3 = and i1 %a6, %a7
  %b4 = and i1 %a8, %q9
  %d0 = and i1 %b0, %b1
  %d1 = and i1 %b2, %b3
  %d2 = and i1 %d0, %d1
  %ok = and i1 %d2, %b4
  %oki = zext i1 %ok to i32
  call void @lml_test_record(ptr @t_dver, i32 %oki)
  ret void
}
