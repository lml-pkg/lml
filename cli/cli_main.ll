; cli/cli_main.ll -- Cross-platform lml CLI subcommands:
; help, version, init, add, remove, install, build, test, lint, decls, clean.
; Supports 6 targets: windows-x64, windows-arm64, linux-x64, linux-arm64,
; macos-arm64, macos-x64. Zero OS-specific imports.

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
  [16 x i8], [64 x i8]
}
%struct.LmlLockEntry = type { [128 x i8], [512 x i8], [64 x i8], [512 x i8] }
%struct.LmlLockFile = type { ptr, i32, i32 }
%struct.LmlResolved = type { %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList, %struct.LmlLockFile }

; lml/core imports
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_cstr(ptr, ptr)
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_icase(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare i8 @lml_ascii_lower(i8)

; cli/os_* imports
declare void @cli_slist_init(ptr)
declare void @cli_slist_free(ptr)
declare i32 @cli_slist_push(ptr, ptr)
declare ptr @cli_slist_get(ptr, i32)
declare i32 @cli_slist_push_unique(ptr, ptr, i32)
declare void @cli_out(ptr)
declare void @cli_err(ptr)
declare void @cli_out_u32(i32)
declare ptr @cli_host_os()
declare ptr @cli_host_arch()
declare ptr @cli_host_triple()
declare i32 @cli_is_case_insensitive_fs()
declare void @cli_get_args(ptr)
declare i32 @cli_get_cwd(ptr, i32)
declare void @cli_path_join(ptr, ptr, ptr, i32)
declare void @cli_path_dirname(ptr, ptr, i32)
declare void @cli_path_basename(ptr, ptr, i32)
declare void @cli_path_stem(ptr, ptr, i32)
declare void @cli_path_sanitize_id(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i64 @cli_file_mtime(ptr)
declare i32 @cli_file_size(ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_delete_file(ptr)
declare i32 @cli_move_file_replace(ptr, ptr)
declare i32 @cli_remove_dir_recursive(ptr)
declare void @cli_scan_files_ext(ptr, ptr, i32, ptr)
declare i32 @cli_run_proc(ptr, ptr, ptr, ptr)
declare i32 @cli_find_tool(ptr, ptr, i32)
declare i32 @cli_find_winsdk(ptr, ptr, i32, ptr, i32)

; cli/manifest_lock.ll imports
declare void @cli_manifest_init(ptr)
declare void @cli_manifest_free(ptr)
declare i32 @cli_manifest_add_dep(ptr, ptr, ptr, i32)
declare i32 @cli_manifest_remove_dep(ptr, ptr, i32)
declare i32 @cli_manifest_load(ptr, ptr, ptr, ptr)
declare i32 @cli_manifest_save(ptr, ptr)
declare i32 @cli_lock_save(ptr, ptr)
declare void @cli_resolved_free(ptr)
declare i32 @cli_resolve_all(ptr, ptr, ptr, ptr, i32, i32, ptr)

; cli/lint_decls.ll imports
declare i32 @cli_cmd_lint(ptr)
declare i32 @cli_cmd_decls(ptr, ptr)

; Subcommand & flag strings
@c_help = private unnamed_addr constant [5 x i8] c"help\00", align 1
@c_h1 = private unnamed_addr constant [3 x i8] c"-h\00", align 1
@c_h2 = private unnamed_addr constant [7 x i8] c"--help\00", align 1
@c_ver = private unnamed_addr constant [8 x i8] c"version\00", align 1
@c_v1 = private unnamed_addr constant [3 x i8] c"-V\00", align 1
@c_v2 = private unnamed_addr constant [10 x i8] c"--version\00", align 1
@c_init = private unnamed_addr constant [5 x i8] c"init\00", align 1
@c_add = private unnamed_addr constant [4 x i8] c"add\00", align 1
@c_remove = private unnamed_addr constant [7 x i8] c"remove\00", align 1
@c_rm = private unnamed_addr constant [3 x i8] c"rm\00", align 1
@c_install = private unnamed_addr constant [8 x i8] c"install\00", align 1
@c_sync = private unnamed_addr constant [5 x i8] c"sync\00", align 1
@c_build = private unnamed_addr constant [6 x i8] c"build\00", align 1
@c_test = private unnamed_addr constant [5 x i8] c"test\00", align 1
@c_lint = private unnamed_addr constant [5 x i8] c"lint\00", align 1
@c_decls = private unnamed_addr constant [6 x i8] c"decls\00", align 1
@c_clean = private unnamed_addr constant [6 x i8] c"clean\00", align 1

@f_windows = private unnamed_addr constant [10 x i8] c"--windows\00", align 1
@f_dev = private unnamed_addr constant [6 x i8] c"--dev\00", align 1
@f_update = private unnamed_addr constant [9 x i8] c"--update\00", align 1
@f_debug = private unnamed_addr constant [8 x i8] c"--debug\00", align 1
@f_rebuild = private unnamed_addr constant [10 x i8] c"--rebuild\00", align 1
@f_nocheck = private unnamed_addr constant [11 x i8] c"--no-check\00", align 1
@f_o = private unnamed_addr constant [3 x i8] c"-o\00", align 1
@f_out = private unnamed_addr constant [6 x i8] c"--out\00", align 1
@f_t = private unnamed_addr constant [3 x i8] c"-t\00", align 1
@f_target = private unnamed_addr constant [9 x i8] c"--target\00", align 1
@f_opt = private unnamed_addr constant [6 x i8] c"--opt\00", align 1
@f_cpu = private unnamed_addr constant [6 x i8] c"--cpu\00", align 1
@f_native = private unnamed_addr constant [9 x i8] c"--native\00", align 1
@s_opt_o0 = private unnamed_addr constant [3 x i8] c"O0\00", align 1
@s_opt_o1 = private unnamed_addr constant [3 x i8] c"O1\00", align 1
@s_opt_o2 = private unnamed_addr constant [3 x i8] c"O2\00", align 1
@s_opt_o3 = private unnamed_addr constant [3 x i8] c"O3\00", align 1
@s_cpu_native = private unnamed_addr constant [7 x i8] c"native\00", align 1

; Target identifiers & triples
@s_os_win = private unnamed_addr constant [8 x i8] c"windows\00", align 1
@s_os_linux = private unnamed_addr constant [6 x i8] c"linux\00", align 1
@s_os_macos = private unnamed_addr constant [6 x i8] c"macos\00", align 1
@s_os_darwin = private unnamed_addr constant [7 x i8] c"darwin\00", align 1
@s_arch_x64 = private unnamed_addr constant [7 x i8] c"x86_64\00", align 1
@s_arch_arm64 = private unnamed_addr constant [8 x i8] c"aarch64\00", align 1

@s_tr_wx64 = private unnamed_addr constant [23 x i8] c"x86_64-pc-windows-msvc\00", align 1
@s_tr_wa64 = private unnamed_addr constant [24 x i8] c"aarch64-pc-windows-msvc\00", align 1
@s_tr_lx64 = private unnamed_addr constant [25 x i8] c"x86_64-unknown-linux-gnu\00", align 1
@s_tr_la64 = private unnamed_addr constant [26 x i8] c"aarch64-unknown-linux-gnu\00", align 1
@s_tr_ma64 = private unnamed_addr constant [20 x i8] c"arm64-apple-macos11\00", align 1
@s_tr_mx64 = private unnamed_addr constant [21 x i8] c"x86_64-apple-macos11\00", align 1

@a_wx64 = private unnamed_addr constant [12 x i8] c"windows-x64\00", align 1
@a_wx86 = private unnamed_addr constant [15 x i8] c"windows-x86_64\00", align 1
@a_wa64 = private unnamed_addr constant [14 x i8] c"windows-arm64\00", align 1
@a_wa86 = private unnamed_addr constant [16 x i8] c"windows-aarch64\00", align 1
@a_lx64 = private unnamed_addr constant [10 x i8] c"linux-x64\00", align 1
@a_lx86 = private unnamed_addr constant [13 x i8] c"linux-x86_64\00", align 1
@a_la64 = private unnamed_addr constant [12 x i8] c"linux-arm64\00", align 1
@a_la86 = private unnamed_addr constant [14 x i8] c"linux-aarch64\00", align 1
@a_ma64 = private unnamed_addr constant [12 x i8] c"macos-arm64\00", align 1
@a_ma86 = private unnamed_addr constant [14 x i8] c"macos-aarch64\00", align 1
@a_da64 = private unnamed_addr constant [21 x i8] c"aarch64-apple-darwin\00", align 1
@a_mx64 = private unnamed_addr constant [10 x i8] c"macos-x64\00", align 1
@a_mx86 = private unnamed_addr constant [13 x i8] c"macos-x86_64\00", align 1
@a_dx64 = private unnamed_addr constant [20 x i8] c"x86_64-apple-darwin\00", align 1

; File names & defaults
@s_lml_json = private unnamed_addr constant [9 x i8] c"lml.json\00", align 1
@s_lml_lock = private unnamed_addr constant [9 x i8] c"lml.lock\00", align 1
@s_build_dir = private unnamed_addr constant [6 x i8] c"build\00", align 1
@s_obj_dir = private unnamed_addr constant [10 x i8] c"build/obj\00", align 1
@s_tobj_dir = private unnamed_addr constant [15 x i8] c"build/test-obj\00", align 1
@s_src_dir = private unnamed_addr constant [4 x i8] c"src\00", align 1
@s_tests_dir = private unnamed_addr constant [6 x i8] c"tests\00", align 1
@s_src_main = private unnamed_addr constant [12 x i8] c"src/main.ll\00", align 1
@s_test_main = private unnamed_addr constant [19 x i8] c"tests/test_main.ll\00", align 1
@s_test_exe_w = private unnamed_addr constant [22 x i8] c"build/test_runner.exe\00", align 1
@s_test_exe_u = private unnamed_addr constant [18 x i8] c"build/test_runner\00", align 1
@s_res_file = private unnamed_addr constant [18 x i8] c"build/obj/app.res\00", align 1
@s_ext_ll = private unnamed_addr constant [4 x i8] c".ll\00", align 1
@s_ext_bc = private unnamed_addr constant [4 x i8] c".bc\00", align 1
@s_ext_o = private unnamed_addr constant [3 x i8] c".o\00", align 1
@s_ext_exe = private unnamed_addr constant [5 x i8] c".exe\00", align 1
@s_tmp_exe = private unnamed_addr constant [9 x i8] c".tmp.exe\00", align 1
@s_tmp_bin = private unnamed_addr constant [5 x i8] c".tmp\00", align 1
@s_old_sfx = private unnamed_addr constant [5 x i8] c".old\00", align 1
@s_k32 = private unnamed_addr constant [13 x i8] c"kernel32.lib\00", align 1
@s_console = private unnamed_addr constant [8 x i8] c"console\00", align 1
@s_ent_con = private unnamed_addr constant [15 x i8] c"mainCRTStartup\00", align 1
@s_ent_win = private unnamed_addr constant [18 x i8] c"WinMainCRTStartup\00", align 1
@s_ent_elf = private unnamed_addr constant [7 x i8] c"_start\00", align 1
@s_ent_mac = private unnamed_addr constant [5 x i8] c"main\00", align 1
@s_ver010 = private unnamed_addr constant [6 x i8] c"0.1.0\00", align 1

; Tools (bare names; Windows OS backend auto-appends .exe)
@t_clang = private unnamed_addr constant [6 x i8] c"clang\00", align 1
@t_lld_win = private unnamed_addr constant [9 x i8] c"lld-link\00", align 1
@t_lld_elf = private unnamed_addr constant [7 x i8] c"ld.lld\00", align 1
@t_readobj = private unnamed_addr constant [13 x i8] c"llvm-readobj\00", align 1
@t_otool = private unnamed_addr constant [6 x i8] c"otool\00", align 1

; Compiler & linker flags
@cf_tgt = private unnamed_addr constant [10 x i8] c" -target \00", align 1
@cf_rel_tail = private unnamed_addr constant [57 x i8] c" -Oz -flto -fno-stack-protector -Wno-override-module -c \00", align 1
@cf_dbg_tail = private unnamed_addr constant [51 x i8] c" -O0 -fno-stack-protector -Wno-override-module -c \00", align 1
@cf_tst_tail = private unnamed_addr constant [57 x i8] c" -O1 -flto -fno-stack-protector -Wno-override-module -c \00", align 1
@cf_o2_tail = private unnamed_addr constant [57 x i8] c" -O2 -flto -fno-stack-protector -Wno-override-module -c \00", align 1
@cf_o3_tail = private unnamed_addr constant [57 x i8] c" -O3 -flto -fno-stack-protector -Wno-override-module -c \00", align 1
@cf_march = private unnamed_addr constant [9 x i8] c" -march=\00", align 1
@cf_mcpu = private unnamed_addr constant [8 x i8] c" -mcpu=\00", align 1
@cl_opt_oz = private unnamed_addr constant [5 x i8] c" -Oz\00", align 1
@cl_opt_o1 = private unnamed_addr constant [5 x i8] c" -O1\00", align 1
@cl_opt_o2 = private unnamed_addr constant [5 x i8] c" -O2\00", align 1
@cl_opt_o3 = private unnamed_addr constant [5 x i8] c" -O3\00", align 1
@elf_lto_o2 = private unnamed_addr constant [10 x i8] c" --lto-O2\00", align 1
@elf_lto_o3 = private unnamed_addr constant [10 x i8] c" --lto-O3\00", align 1
@win_lto_o3 = private unnamed_addr constant [15 x i8] c" /opt:lldlto=3\00", align 1
@cf_o = private unnamed_addr constant [5 x i8] c" -o \00", align 1
@rf_cmd = private unnamed_addr constant [14 x i8] c" /nologo /fo \00", align 1
@lf_base_x64 = private unnamed_addr constant [37 x i8] c" /NOLOGO /MACHINE:X64 /NODEFAULTLIB \00", align 1
@lf_base_arm = private unnamed_addr constant [39 x i8] c" /NOLOGO /MACHINE:ARM64 /NODEFAULTLIB \00", align 1
@lf_out = private unnamed_addr constant [7 x i8] c"/OUT:\22\00", align 1
@lf_sub_c = private unnamed_addr constant [20 x i8] c" /SUBSYSTEM:CONSOLE\00", align 1
@lf_sub_w = private unnamed_addr constant [20 x i8] c" /SUBSYSTEM:WINDOWS\00", align 1
@lf_entry = private unnamed_addr constant [9 x i8] c" /ENTRY:\00", align 1
@lf_opt = private unnamed_addr constant [57 x i8] c" /OPT:REF /OPT:ICF /OPT:LLDTAILMERGE /MERGE:.rdata=.text\00", align 1
@lf_libpath = private unnamed_addr constant [12 x i8] c" /LIBPATH:\22\00", align 1
@elf_base = private unnamed_addr constant [9 x i8] c" -static\00", align 1
@elf_opt = private unnamed_addr constant [72 x i8] c" --gc-sections --icf=all --strip-all -z noseparate-code --build-id=none\00", align 1
@elf_entry = private unnamed_addr constant [5 x i8] c" -e \00", align 1
@elf_out = private unnamed_addr constant [6 x i8] c" -o \22\00", align 1
@elf_cl_static = private unnamed_addr constant [25 x i8] c" -nostdlib -static -flto\00", align 1
@elf_cl_dyn = private unnamed_addr constant [7 x i8] c" -flto\00", align 1
@elf_fuse_lld = private unnamed_addr constant [14 x i8] c" -fuse-ld=lld\00", align 1
@elf_cl_gc = private unnamed_addr constant [69 x i8] c" -Wl,--gc-sections -Wl,-s -Wl,-z,noseparate-code -Wl,--build-id=none\00", align 1
@elf_cl_dyn_gc = private unnamed_addr constant [113 x i8] c" -Wl,--gc-sections -Wl,-s -Wl,-z,noseparate-code -Wl,--build-id=none -Wl,--as-needed -Wl,-z,pack-relative-relocs\00", align 1
@mac_nostdlib = private unnamed_addr constant [11 x i8] c" -nostdlib\00", align 1
@mac_opt = private unnamed_addr constant [17 x i8] c" -Wl,-dead_strip\00", align 1
@mac_ent_u = private unnamed_addr constant [10 x i8] c" -Wl,-e,_\00", align 1
@mac_ent_raw = private unnamed_addr constant [9 x i8] c" -Wl,-e,\00", align 1
@mac_lsys = private unnamed_addr constant [10 x i8] c" -lSystem\00", align 1
@ro_flag_win = private unnamed_addr constant [17 x i8] c" --coff-imports \00", align 1
@ro_flag_elf = private unnamed_addr constant [16 x i8] c" --needed-libs \00", align 1
@ro_flag_mac = private unnamed_addr constant [5 x i8] c" -L \00", align 1
@ro_needed_hdr = private unnamed_addr constant [16 x i8] c"neededlibraries\00", align 1

; Forbidden CRT / runtime substrings (lowercase)
@crt_1 = private unnamed_addr constant [5 x i8] c"ucrt\00", align 1
@crt_2 = private unnamed_addr constant [10 x i8] c"vcruntime\00", align 1
@crt_3 = private unnamed_addr constant [7 x i8] c"msvcrt\00", align 1
@crt_4 = private unnamed_addr constant [15 x i8] c"api-ms-win-crt\00", align 1
@ecrt_1 = private unnamed_addr constant [6 x i8] c"libc.\00", align 1
@ecrt_2 = private unnamed_addr constant [10 x i8] c"libstdc++\00", align 1
@ecrt_3 = private unnamed_addr constant [7 x i8] c"libgcc\00", align 1
@ecrt_4 = private unnamed_addr constant [9 x i8] c"ld-linux\00", align 1
@mcrt_1 = private unnamed_addr constant [7 x i8] c"libc++\00", align 1
@mcrt_2 = private unnamed_addr constant [14 x i8] c"/opt/homebrew\00", align 1
@mcrt_3 = private unnamed_addr constant [11 x i8] c"/usr/local\00", align 1

; Output messages
@m_ver1 = private unnamed_addr constant [44 x i8] c"lml 0.0.1 (zero-CRT LLVM IR toolchain, host\00", align 1
@m_ver2 = private unnamed_addr constant [3 x i8] c": \00", align 1
@m_ver3 = private unnamed_addr constant [3 x i8] c")\0A\00", align 1
@m_help1 = private unnamed_addr constant [47 x i8] c"lml 0.0.1 - Zero-CRT LLVM IR package manager\0A\0A\00", align 1
@m_help2 = private unnamed_addr constant [56 x i8] c"Usage: lml <command> [options]\0A\0ACommands:\0A  init [name]\00", align 1
@m_help3 = private unnamed_addr constant [62 x i8] c" [--windows]    Scaffold a new zero-CRT LLVM IR project\0A  add\00", align 1
@m_help4 = private unnamed_addr constant [61 x i8] c" <name> <spec> [--dev]  Add dependency (path:/github:/git:)\0A\00", align 1
@m_help5 = private unnamed_addr constant [61 x i8] c"  remove <name> [--dev]     Remove dependency from lml.json\0A\00", align 1
@m_help6 = private unnamed_addr constant [61 x i8] c"  install [--update]        Resolve dependencies & lml.lock\0A\00", align 1
@m_help7 = private unnamed_addr constant [75 x i8] c"  build [--target <t>|--opt <Oz|O2|O3>|--native|--debug|--rebuild|-o <p>]\0A\00", align 1
@m_help8 = private unnamed_addr constant [68 x i8] c"                            Incremental LTO build + zero-CRT check\0A\00", align 1
@m_help9 = private unnamed_addr constant [61 x i8] c"  test                      Build & run zero-CRT unit tests\0A\00", align 1
@m_help10 = private unnamed_addr constant [61 x i8] c"  lint [path]               Check float exactness & allocas\0A\00", align 1
@m_help11 = private unnamed_addr constant [61 x i8] c"  decls [-o file] [--dev]   Emit declare block for dep APIs\0A\00", align 1
@m_help12 = private unnamed_addr constant [53 x i8] c"  clean                     Remove build/ artifacts\0A\00", align 1
@m_help13 = private unnamed_addr constant [47 x i8] c"  version                   Print lml version\0A\00", align 1

@m_nl = private unnamed_addr constant [2 x i8] c"\0A\00", align 1
@m_sp = private unnamed_addr constant [2 x i8] c" \00", align 1
@m_us = private unnamed_addr constant [2 x i8] c"_\00", align 1
@m_dash = private unnamed_addr constant [2 x i8] c"-\00", align 1
@m_sl = private unnamed_addr constant [2 x i8] c"/\00", align 1
@m_q = private unnamed_addr constant [2 x i8] c"\22\00", align 1
@m_err_cmd = private unnamed_addr constant [23 x i8] c"lml: unknown command: \00", align 1
@m_err_man = private unnamed_addr constant [38 x i8] c"lml: lml.json not found in directory\0A\00", align 1
@m_err_exists = private unnamed_addr constant [30 x i8] c"lml: lml.json already exists\0A\00", align 1
@m_err_add_u = private unnamed_addr constant [38 x i8] c"Usage: lml add <name> <spec> [--dev]\0A\00", align 1
@m_err_rm_u = private unnamed_addr constant [34 x i8] c"Usage: lml remove <name> [--dev]\0A\00", align 1
@m_err_notf = private unnamed_addr constant [28 x i8] c"lml: dependency not found: \00", align 1
@m_err_tool = private unnamed_addr constant [22 x i8] c"lml: tool not found: \00", align 1
@m_err_sdk_z = private unnamed_addr constant [41 x i8] c"lml: Windows 10/11 SDK um lib not found\0A\00", align 1
@m_err_tgt1 = private unnamed_addr constant [26 x i8] c"lml: unsupported target: \00", align 1
@m_err_tgt2 = private unnamed_addr constant [79 x i8] c" (windows-x64, windows-arm64, linux-x64, linux-arm64, macos-arm64, macos-x64)\0A\00", align 1
@m_err_cc = private unnamed_addr constant [22 x i8] c"lml: compile failed: \00", align 1
@m_err_rc = private unnamed_addr constant [24 x i8] c"lml: rc.exe failed on: \00", align 1
@m_err_link = private unnamed_addr constant [18 x i8] c"lml: link failed\0A\00", align 1
@m_err_crt = private unnamed_addr constant [55 x i8] c"lml: ERROR: binary imports forbidden CRT/libc! Found: \00", align 1
@m_err_mv = private unnamed_addr constant [38 x i8] c"lml: failed to replace output binary\0A\00", align 1
@m_err_nosrc = private unnamed_addr constant [32 x i8] c"lml: no .ll source files found\0A\00", align 1
@m_err_notst = private unnamed_addr constant [32 x i8] c"lml: no test .ll sources found\0A\00", align 1

@m_init_ok = private unnamed_addr constant [26 x i8] c"lml: initialized project \00", align 1
@m_add_ok = private unnamed_addr constant [12 x i8] c"lml: added \00", align 1
@m_rm_ok = private unnamed_addr constant [14 x i8] c"lml: removed \00", align 1
@m_inst_ok1 = private unnamed_addr constant [15 x i8] c"lml: resolved \00", align 1
@m_inst_ok2 = private unnamed_addr constant [14 x i8] c" package(s), \00", align 1
@m_inst_ok3 = private unnamed_addr constant [15 x i8] c" source(s) -> \00", align 1
@m_cc_pfx = private unnamed_addr constant [10 x i8] c"  [cc]   \00", align 1
@m_rc_pfx = private unnamed_addr constant [10 x i8] c"  [rc]   \00", align 1
@m_link_pfx = private unnamed_addr constant [10 x i8] c"  [link] \00", align 1
@m_built1 = private unnamed_addr constant [12 x i8] c"lml: built \00", align 1
@m_built2 = private unnamed_addr constant [3 x i8] c" (\00", align 1
@m_built3_crt = private unnamed_addr constant [22 x i8] c" bytes, zero-CRT OK)\0A\00", align 1
@m_built3_raw = private unnamed_addr constant [9 x i8] c" bytes)\0A\00", align 1
@m_cleaned = private unnamed_addr constant [21 x i8] c"lml: cleaned build/\0A\00", align 1

; Project templates for `lml init`
@tpl_win_con = private unnamed_addr constant [458 x i8] c"declare dllimport ptr @GetStdHandle(i32)\0Adeclare dllimport i32 @WriteFile(ptr, ptr, i32, ptr, ptr)\0Adeclare dllimport void @ExitProcess(i32)\0A\0A@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local void @mainCRTStartup() {\0Aentry:\0A  %w = alloca i32, align 4\0A  %h = call ptr @GetStdHandle(i32 -11)\0A  %r = call i32 @WriteFile(ptr %h, ptr @msg, i32 16, ptr %w, ptr null)\0A  call void @ExitProcess(i32 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_win_gui = private unnamed_addr constant [143 x i8] c"declare dllimport void @ExitProcess(i32)\0A\0Adefine dso_local void @WinMainCRTStartup() {\0Aentry:\0A  call void @ExitProcess(i32 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_win_test = private unnamed_addr constant [452 x i8] c"declare dllimport ptr @GetStdHandle(i32)\0Adeclare dllimport i32 @WriteFile(ptr, ptr, i32, ptr, ptr)\0Adeclare dllimport void @ExitProcess(i32)\0A\0A@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local void @mainCRTStartup() {\0Aentry:\0A  %w = alloca i32, align 4\0A  %h = call ptr @GetStdHandle(i32 -11)\0A  %r = call i32 @WriteFile(ptr %h, ptr @ok, i32 12, ptr %w, ptr null)\0A  call void @ExitProcess(i32 0)\0A  unreachable\0A}\0A\00", align 1

@tpl_lx64_main = private unnamed_addr constant [374 x i8] c"@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() {\0Aentry:\0A  %w = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},{rsi},{rdx},~{rcx},~{r11},~{memory}\22(i64 1, i64 1, ptr @msg, i64 16)\0A  %e = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},~{rcx},~{r11},~{memory}\22(i64 231, i64 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_lx64_test = private unnamed_addr constant [368 x i8] c"@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() {\0Aentry:\0A  %w = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},{rsi},{rdx},~{rcx},~{r11},~{memory}\22(i64 1, i64 1, ptr @ok, i64 12)\0A  %e = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},~{rcx},~{r11},~{memory}\22(i64 231, i64 0)\0A  unreachable\0A}\0A\00", align 1

@tpl_la64_main = private unnamed_addr constant [336 x i8] c"@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() {\0Aentry:\0A  %w = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},{x1},{x2},~{memory}\22(i64 64, i64 1, ptr @msg, i64 16)\0A  %e = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},~{memory}\22(i64 94, i64 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_la64_test = private unnamed_addr constant [330 x i8] c"@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() {\0Aentry:\0A  %w = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},{x1},{x2},~{memory}\22(i64 64, i64 1, ptr @ok, i64 12)\0A  %e = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},~{memory}\22(i64 94, i64 0)\0A  unreachable\0A}\0A\00", align 1

@tpl_mac_main = private unnamed_addr constant [271 x i8] c"declare i64 @write(i32, ptr, i64)\0Adeclare void @_exit(i32)\0A\0A@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local i32 @main() {\0Aentry:\0A  %w = call i64 @write(i32 1, ptr @msg, i64 16)\0A  call void @_exit(i32 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_mac_test = private unnamed_addr constant [265 x i8] c"declare i64 @write(i32, ptr, i64)\0Adeclare void @_exit(i32)\0A\0A@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local i32 @main() {\0Aentry:\0A  %w = call i64 @write(i32 1, ptr @ok, i64 12)\0A  call void @_exit(i32 0)\0A  unreachable\0A}\0A\00", align 1

; ============================================================================
; Target Specifier Resolution & OS Kind (0=windows, 1=linux, 2=macos)
; ============================================================================

define internal i32 @os_kind_from_name(ptr %os_name) minsize optsize nounwind {
entry:
  %il = call i32 @lml_str_eq_icase(ptr %os_name, ptr @s_os_linux)
  %bl = icmp ne i32 %il, 0
  br i1 %bl, label %ret1, label %chk_mac
chk_mac:
  %im = call i32 @lml_str_eq_icase(ptr %os_name, ptr @s_os_macos)
  %bm = icmp ne i32 %im, 0
  br i1 %bm, label %ret2, label %ret0
ret1:
  ret i32 1
ret2:
  ret i32 2
ret0:
  ret i32 0
}

define internal i32 @resolve_target(ptr %spec_or_null, ptr %out_os, i32 %os_cap, ptr %out_arch, i32 %arch_cap, ptr %out_triple, i32 %tr_cap) minsize optsize nounwind {
entry:
  %is_null = icmp eq ptr %spec_or_null, null
  br i1 %is_null, label %use_host, label %chk_wx64
use_host:
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %ht = call ptr @cli_host_triple()
  %c1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr %ho)
  %c2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr %ha)
  %c3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr %ht)
  ret i32 1
chk_wx64:
  %w1 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_os_win)
  %w2 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_wx64)
  %w3 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_wx86)
  %w4 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_tr_wx64)
  %wa = or i32 %w1, %w2
  %wb = or i32 %w3, %w4
  %wm = or i32 %wa, %wb
  %is_wx = icmp ne i32 %wm, 0
  br i1 %is_wx, label %emit_wx64, label %chk_wa64
emit_wx64:
  %ew1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr @s_os_win)
  %ew2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr @s_arch_x64)
  %ew3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr @s_tr_wx64)
  ret i32 1
chk_wa64:
  %wa1 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_wa64)
  %wa2 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_wa86)
  %wa3 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_tr_wa64)
  %waa = or i32 %wa1, %wa2
  %wam = or i32 %waa, %wa3
  %is_wa = icmp ne i32 %wam, 0
  br i1 %is_wa, label %emit_wa64, label %chk_lx64
emit_wa64:
  %ewa1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr @s_os_win)
  %ewa2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr @s_arch_arm64)
  %ewa3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr @s_tr_wa64)
  ret i32 1
chk_lx64:
  %l1 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_os_linux)
  %l2 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_lx64)
  %l3 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_lx86)
  %l4 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_tr_lx64)
  %la = or i32 %l1, %l2
  %lb = or i32 %l3, %l4
  %lm = or i32 %la, %lb
  %is_lx = icmp ne i32 %lm, 0
  br i1 %is_lx, label %emit_lx64, label %chk_la64
emit_lx64:
  %el1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr @s_os_linux)
  %el2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr @s_arch_x64)
  %el3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr @s_tr_lx64)
  ret i32 1
chk_la64:
  %a1 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_la64)
  %a2 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_la86)
  %a3 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_tr_la64)
  %aa = or i32 %a1, %a2
  %am = or i32 %aa, %a3
  %is_la = icmp ne i32 %am, 0
  br i1 %is_la, label %emit_la64, label %chk_ma64
emit_la64:
  %ea1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr @s_os_linux)
  %ea2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr @s_arch_arm64)
  %ea3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr @s_tr_la64)
  ret i32 1
chk_ma64:
  %m1 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_os_macos)
  %m2 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_os_darwin)
  %m3 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_ma64)
  %m4 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_ma86)
  %m5 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_da64)
  %m6 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_tr_ma64)
  %ma1 = or i32 %m1, %m2
  %ma2 = or i32 %m3, %m4
  %ma3 = or i32 %m5, %m6
  %mab = or i32 %ma1, %ma2
  %mam = or i32 %mab, %ma3
  %is_ma = icmp ne i32 %mam, 0
  br i1 %is_ma, label %emit_ma64, label %chk_mx64
emit_ma64:
  %em1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr @s_os_macos)
  %em2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr @s_arch_arm64)
  %em3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr @s_tr_ma64)
  ret i32 1
chk_mx64:
  %x1 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_mx64)
  %x2 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_mx86)
  %x3 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @a_dx64)
  %x4 = call i32 @lml_str_eq_icase(ptr %spec_or_null, ptr @s_tr_mx64)
  %xa = or i32 %x1, %x2
  %xb = or i32 %x3, %x4
  %xm = or i32 %xa, %xb
  %is_mx = icmp ne i32 %xm, 0
  br i1 %is_mx, label %emit_mx64, label %bad_tgt
emit_mx64:
  %ex1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr @s_os_macos)
  %ex2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr @s_arch_x64)
  %ex3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr @s_tr_mx64)
  ret i32 1
bad_tgt:
  call void @cli_err(ptr @m_err_tgt1)
  call void @cli_err(ptr %spec_or_null)
  call void @cli_err(ptr @m_err_tgt2)
  ret i32 0
}

; ============================================================================
; Help & Version
; ============================================================================

define internal i32 @cmd_help() minsize optsize nounwind {
entry:
  call void @cli_out(ptr @m_help1)
  call void @cli_out(ptr @m_help2)
  call void @cli_out(ptr @m_help3)
  call void @cli_out(ptr @m_help4)
  call void @cli_out(ptr @m_help5)
  call void @cli_out(ptr @m_help6)
  call void @cli_out(ptr @m_help7)
  call void @cli_out(ptr @m_help8)
  call void @cli_out(ptr @m_help9)
  call void @cli_out(ptr @m_help10)
  call void @cli_out(ptr @m_help11)
  call void @cli_out(ptr @m_help12)
  call void @cli_out(ptr @m_help13)
  ret i32 0
}

define internal i32 @cmd_version() minsize optsize nounwind {
entry:
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  call void @cli_out(ptr @m_ver1)
  call void @cli_out(ptr @m_ver2)
  call void @cli_out(ptr %ho)
  call void @cli_out(ptr @m_dash)
  call void @cli_out(ptr %ha)
  call void @cli_out(ptr @m_ver3)
  ret i32 0
}

; ============================================================================
; `lml init [name] [--windows]`
; ============================================================================

define internal i32 @cmd_init(ptr %args) minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %dir = alloca [1024 x i8], align 1
  %name = alloca [128 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %main_path = alloca [1024 x i8], align 1
  %test_path = alloca [1024 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %fbuf = alloca %struct.LmlByteBuf, align 8
  %n_cwd = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  store i8 0, ptr %name, align 1

  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  br label %arg_loop
arg_loop:
  %i = phi i32 [ 2, %entry ], [ %i1, %arg_next ]
  %is_win_gui = phi i32 [ 0, %entry ], [ %is_win_n, %arg_next ]
  %has_nm = phi i32 [ 0, %entry ], [ %has_nm_n, %arg_next ]
  %end = icmp sge i32 %i, %argc
  br i1 %end, label %prep_dir, label %arg_rd
arg_rd:
  %a = call ptr @cli_slist_get(ptr %args, i32 %i)
  %ew = call i32 @lml_str_eq(ptr %a, ptr @f_windows)
  %bw = icmp ne i32 %ew, 0
  br i1 %bw, label %set_win, label %set_nm
set_win:
  br label %arg_next
set_nm:
  %c_nm = call i32 @lml_str_copy(ptr %name, i32 128, ptr %a)
  br label %arg_next
arg_next:
  %is_win_n = phi i32 [ 1, %set_win ], [ %is_win_gui, %set_nm ]
  %has_nm_n = phi i32 [ %has_nm, %set_win ], [ 1, %set_nm ]
  %i1 = add i32 %i, 1
  br label %arg_loop

prep_dir:
  %use_sub = icmp ne i32 %has_nm, 0
  br i1 %use_sub, label %sub_dir, label %cur_dir
sub_dir:
  call void @cli_path_join(ptr %cwd, ptr %name, ptr %dir, i32 1024)
  %mk = call i32 @cli_mkdir_p(ptr %dir)
  br label %chk_man
cur_dir:
  %cc = call i32 @lml_str_copy(ptr %dir, i32 1024, ptr %cwd)
  call void @cli_path_basename(ptr %cwd, ptr %name, i32 128)
  br label %chk_man

chk_man:
  call void @cli_path_join(ptr %dir, ptr @s_lml_json, ptr %man_path, i32 1024)
  %ex = call i32 @cli_file_exists(ptr %man_path)
  %has_m = icmp ne i32 %ex, 0
  br i1 %has_m, label %err_exists, label %write_files
err_exists:
  call void @cli_err(ptr @m_err_exists)
  ret i32 1

write_files:
  call void @cli_manifest_init(ptr %m)
  %f0 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 0
  %f1 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 1
  %f2 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 2
  %f3 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 3
  %f8 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 8
  %f9 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 9
  %f10 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 10
  %f11 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 11
  %c0 = call i32 @lml_str_copy(ptr %f0, i32 128, ptr %name)
  %c1 = call i32 @lml_str_copy(ptr %f1, i32 64, ptr @s_ver010)
  %p1 = call i32 @cli_slist_push(ptr %f8, ptr @s_src_main)
  %p2 = call i32 @cli_slist_push(ptr %f9, ptr @s_test_main)
  %p3 = call i32 @cli_slist_push(ptr %f10, ptr @s_src_main)

  %hos = call ptr @cli_host_os()
  %hk = call i32 @os_kind_from_name(ptr %hos)
  %gui_b = icmp ne i32 %is_win_gui, 0
  br i1 %gui_b, label %init_win, label %chk_host_kind
chk_host_kind:
  %is_hl = icmp eq i32 %hk, 1
  br i1 %is_hl, label %init_linux, label %chk_host_mac
chk_host_mac:
  %is_hm = icmp eq i32 %hk, 2
  br i1 %is_hm, label %init_macos, label %init_win

init_linux:
  %cl_e = call i32 @lml_str_copy(ptr %f2, i32 64, ptr @s_ent_elf)
  %sv_l = call i32 @cli_manifest_save(ptr %man_path, ptr %m)
  call void @cli_manifest_free(ptr %m)
  %harch = call ptr @cli_host_arch()
  %is_arm_i = call i32 @lml_str_eq_icase(ptr %harch, ptr @s_arch_arm64)
  %is_arm = icmp ne i32 %is_arm_i, 0
  %l_main = select i1 %is_arm, ptr @tpl_la64_main, ptr @tpl_lx64_main
  %l_test = select i1 %is_arm, ptr @tpl_la64_test, ptr @tpl_lx64_test
  br label %emit_templates

init_macos:
  %cm_e = call i32 @lml_str_copy(ptr %f2, i32 64, ptr @s_ent_mac)
  %sv_m = call i32 @cli_manifest_save(ptr %man_path, ptr %m)
  call void @cli_manifest_free(ptr %m)
  br label %emit_templates

init_win:
  %sub_s = select i1 %gui_b, ptr @s_os_win, ptr @s_console
  %ent_s = select i1 %gui_b, ptr @s_ent_win, ptr @s_ent_con
  %c2 = call i32 @lml_str_copy(ptr %f2, i32 64, ptr %ent_s)
  %c3 = call i32 @lml_str_copy(ptr %f3, i32 32, ptr %sub_s)
  %p4 = call i32 @cli_slist_push(ptr %f11, ptr @s_k32)
  %sv_w = call i32 @cli_manifest_save(ptr %man_path, ptr %m)
  call void @cli_manifest_free(ptr %m)
  %w_main = select i1 %gui_b, ptr @tpl_win_gui, ptr @tpl_win_con
  br label %emit_templates

emit_templates:
  %main_tpl = phi ptr [ %l_main, %init_linux ], [ @tpl_mac_main, %init_macos ], [ %w_main, %init_win ]
  %test_tpl = phi ptr [ %l_test, %init_linux ], [ @tpl_mac_test, %init_macos ], [ @tpl_win_test, %init_win ]

  call void @cli_path_join(ptr %dir, ptr @s_src_main, ptr %main_path, i32 1024)
  call void @lml_buf_init(ptr %fbuf)
  %b2 = call i32 @lml_buf_push_cstr(ptr %fbuf, ptr %main_tpl)
  %fdp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 0
  %flp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 1
  %fd1 = load ptr, ptr %fdp, align 8
  %fl1 = load i32, ptr %flp, align 4
  %w1 = call i32 @cli_write_file(ptr %main_path, ptr %fd1, i32 %fl1)
  call void @lml_buf_free(ptr %fbuf)

  call void @cli_path_join(ptr %dir, ptr @s_test_main, ptr %test_path, i32 1024)
  call void @lml_buf_init(ptr %fbuf)
  %b4 = call i32 @lml_buf_push_cstr(ptr %fbuf, ptr %test_tpl)
  %fd2 = load ptr, ptr %fdp, align 8
  %fl2 = load i32, ptr %flp, align 4
  %w2 = call i32 @cli_write_file(ptr %test_path, ptr %fd2, i32 %fl2)
  call void @lml_buf_free(ptr %fbuf)

  call void @cli_out(ptr @m_init_ok)
  call void @cli_out(ptr %name)
  call void @cli_out(ptr @m_nl)
  ret i32 0
}

; ============================================================================
; `lml add`, `lml remove`, `lml install`
; ============================================================================

define internal i32 @cmd_add(ptr %args) minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %lock_path = alloca [1024 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %too_few = icmp slt i32 %argc, 4
  br i1 %too_few, label %usage, label %parse_flags
usage:
  call void @cli_err(ptr @m_err_add_u)
  ret i32 1
parse_flags:
  %name = call ptr @cli_slist_get(ptr %args, i32 2)
  %spec = call ptr @cli_slist_get(ptr %args, i32 3)
  %has_f = icmp sge i32 %argc, 5
  br i1 %has_f, label %chk_dev, label %load
chk_dev:
  %a4 = call ptr @cli_slist_get(ptr %args, i32 4)
  %ed = call i32 @lml_str_eq(ptr %a4, ptr @f_dev)
  br label %load
load:
  %is_dev = phi i32 [ 0, %parse_flags ], [ %ed, %chk_dev ]
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_lock, ptr %lock_path, i32 1024)
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr null, ptr null, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %do_add, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1
do_add:
  %ad = call i32 @cli_manifest_add_dep(ptr %m, ptr %name, ptr %spec, i32 %is_dev)
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %ho, ptr %ha, i32 1, i32 1, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %save, label %fail
save:
  %sm = call i32 @cli_manifest_save(ptr %man_path, ptr %m)
  %lk_p = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %sl = call i32 @cli_lock_save(ptr %lock_path, ptr %lk_p)
  call void @cli_out(ptr @m_add_ok)
  call void @cli_out(ptr %name)
  call void @cli_out(ptr @m_sp)
  call void @cli_out(ptr %spec)
  call void @cli_out(ptr @m_nl)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 0
fail:
  call void @cli_manifest_free(ptr %m)
  ret i32 1
}

define internal i32 @cmd_remove(ptr %args) minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %lock_path = alloca [1024 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %too_few = icmp slt i32 %argc, 3
  br i1 %too_few, label %usage, label %load
usage:
  call void @cli_err(ptr @m_err_rm_u)
  ret i32 1
load:
  %name = call ptr @cli_slist_get(ptr %args, i32 2)
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_lock, ptr %lock_path, i32 1024)
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr null, ptr null, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %do_rm, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1
do_rm:
  %r1 = call i32 @cli_manifest_remove_dep(ptr %m, ptr %name, i32 0)
  %r2 = call i32 @cli_manifest_remove_dep(ptr %m, ptr %name, i32 1)
  %r = or i32 %r1, %r2
  %found = icmp ne i32 %r, 0
  br i1 %found, label %save, label %not_found
not_found:
  call void @cli_err(ptr @m_err_notf)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
save:
  %sm = call i32 @cli_manifest_save(ptr %man_path, ptr %m)
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %ho, ptr %ha, i32 1, i32 0, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %save_lk, label %done_ok
save_lk:
  %lk_p = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %sl = call i32 @cli_lock_save(ptr %lock_path, ptr %lk_p)
  call void @cli_resolved_free(ptr %res)
  br label %done_ok
done_ok:
  call void @cli_out(ptr @m_rm_ok)
  call void @cli_out(ptr %name)
  call void @cli_out(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 0
}

define internal i32 @cmd_install(ptr %args) minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %lock_path = alloca [1024 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %has_f = icmp sge i32 %argc, 3
  br i1 %has_f, label %chk_u, label %load
chk_u:
  %a2 = call ptr @cli_slist_get(ptr %args, i32 2)
  %eu = call i32 @lml_str_eq(ptr %a2, ptr @f_update)
  br label %load
load:
  %upd = phi i32 [ 0, %entry ], [ %eu, %chk_u ]
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_lock, ptr %lock_path, i32 1024)
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %ho, ptr %ha, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %resolve, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1
resolve:
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %ho, ptr %ha, i32 1, i32 %upd, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %save, label %fail
save:
  %lk_p = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %sl = call i32 @cli_lock_save(ptr %lock_path, ptr %lk_p)
  %np = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 0, i32 1
  %sp = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1, i32 1
  %npkg = load i32, ptr %np, align 4
  %nsrc = load i32, ptr %sp, align 4
  call void @cli_out(ptr @m_inst_ok1)
  call void @cli_out_u32(i32 %npkg)
  call void @cli_out(ptr @m_inst_ok2)
  call void @cli_out_u32(i32 %nsrc)
  call void @cli_out(ptr @m_inst_ok3)
  call void @cli_out(ptr @s_lml_lock)
  call void @cli_out(ptr @m_nl)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 0
fail:
  call void @cli_manifest_free(ptr %m)
  ret i32 1
}

; ============================================================================
; Shared Compile / Link / Zero-CRT Verification Engine
; ============================================================================

; Parses optimization level string -> 0=Oz, 1=O0, 2=O1, 3=O2, 4=O3.
define internal i32 @parse_opt_mode(ptr %s) minsize optsize nounwind {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ret_oz, label %chk_empty
chk_empty:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %ret_oz, label %chk_o3
chk_o3:
  %e3 = call i32 @lml_str_eq_icase(ptr %s, ptr @s_opt_o3)
  %b3 = icmp ne i32 %e3, 0
  br i1 %b3, label %ret_o3, label %chk_o2
chk_o2:
  %e2 = call i32 @lml_str_eq_icase(ptr %s, ptr @s_opt_o2)
  %b2 = icmp ne i32 %e2, 0
  br i1 %b2, label %ret_o2, label %chk_o1
chk_o1:
  %e1 = call i32 @lml_str_eq_icase(ptr %s, ptr @s_opt_o1)
  %b1 = icmp ne i32 %e1, 0
  br i1 %b1, label %ret_o1, label %chk_o0
chk_o0:
  %e0 = call i32 @lml_str_eq_icase(ptr %s, ptr @s_opt_o0)
  %b0 = icmp ne i32 %e0, 0
  br i1 %b0, label %ret_o0, label %ret_oz
ret_o3:
  ret i32 4
ret_o2:
  ret i32 3
ret_o1:
  ret i32 2
ret_o0:
  ret i32 1
ret_oz:
  ret i32 0
}

define internal void @push_cpu_flag(ptr %cmd, ptr %target_arch, ptr %cpu_opt) minsize optsize nounwind {
entry:
  %is_null = icmp eq ptr %cpu_opt, null
  br i1 %is_null, label %done, label %chk_empty
chk_empty:
  %c0 = load i8, ptr %cpu_opt, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %done, label %emit
emit:
  %is_arm_i = call i32 @lml_str_eq_icase(ptr %target_arch, ptr @s_arch_arm64)
  %is_arm = icmp ne i32 %is_arm_i, 0
  %pfx = select i1 %is_arm, ptr @cf_mcpu, ptr @cf_march
  %p1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %pfx)
  %p2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %cpu_opt)
  br label %done
done:
  ret void
}

define internal i32 @compile_sources(ptr %clang_exe, ptr %target_triple, ptr %target_arch, ptr %srcs, ptr %obj_dir, i32 %mode, ptr %cpu_opt, i32 %rebuild, ptr %out_bcs) minsize optsize nounwind {
entry:
  %stem = alloca [128 x i8], align 1
  %san = alloca [128 x i8], align 1
  %rel_bc = alloca [256 x i8], align 1
  %idx_buf = alloca %struct.LmlByteBuf, align 8
  %bc_path = alloca [1024 x i8], align 1
  %cmd = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  %mk = call i32 @cli_mkdir_p(ptr %obj_dir)
  %lp = getelementptr %struct.LmlStrList, ptr %srcs, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %ret1
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %src = call ptr @cli_slist_get(ptr %srcs, i32 %i)
  call void @cli_path_stem(ptr %src, ptr %stem, i32 128)
  call void @cli_path_sanitize_id(ptr %stem, ptr %san, i32 128)
  call void @lml_buf_init(ptr %idx_buf)
  %p2 = call i32 @lml_buf_push_u32_dec(ptr %idx_buf, i32 %i)
  %p3 = call i32 @lml_buf_push_cstr(ptr %idx_buf, ptr @m_us)
  %p4 = call i32 @lml_buf_push_cstr(ptr %idx_buf, ptr %san)
  %is_dbg_ext = icmp eq i32 %mode, 1
  %obj_ext = select i1 %is_dbg_ext, ptr @s_ext_o, ptr @s_ext_bc
  %p5 = call i32 @lml_buf_push_cstr(ptr %idx_buf, ptr %obj_ext)
  %idp = getelementptr %struct.LmlByteBuf, ptr %idx_buf, i64 0, i32 0
  %ids = load ptr, ptr %idp, align 8
  %cp_rel = call i32 @lml_str_copy(ptr %rel_bc, i32 256, ptr %ids)
  call void @lml_buf_free(ptr %idx_buf)
  call void @cli_path_join(ptr %obj_dir, ptr %rel_bc, ptr %bc_path, i32 1024)
  %ps = call i32 @cli_slist_push(ptr %out_bcs, ptr %bc_path)

  %force = icmp ne i32 %rebuild, 0
  br i1 %force, label %do_cc, label %chk_mtime
chk_mtime:
  %tm_src = call i64 @cli_file_mtime(ptr %src)
  %tm_bc = call i64 @cli_file_mtime(ptr %bc_path)
  %has_bc = icmp ne i64 %tm_bc, 0
  %fresh = icmp uge i64 %tm_bc, %tm_src
  %skip = and i1 %has_bc, %fresh
  br i1 %skip, label %next, label %do_cc

do_cc:
  call void @cli_out(ptr @m_cc_pfx)
  call void @cli_out(ptr %src)
  call void @cli_out(ptr @m_nl)
  call void @lml_buf_init(ptr %cmd)
  %c1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %c2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %clang_exe)
  %c3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %ct1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @cf_tgt)
  %ct2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %target_triple)
  call void @push_cpu_flag(ptr %cmd, ptr %target_arch, ptr %cpu_opt)
  %is_dbg = icmp eq i32 %mode, 1
  %is_tst = icmp eq i32 %mode, 2
  %is_o2 = icmp eq i32 %mode, 3
  %is_o3 = icmp eq i32 %mode, 4
  %fl0 = select i1 %is_dbg, ptr @cf_dbg_tail, ptr @cf_rel_tail
  %fl1 = select i1 %is_tst, ptr @cf_tst_tail, ptr %fl0
  %fl2 = select i1 %is_o2, ptr @cf_o2_tail, ptr %fl1
  %fl = select i1 %is_o3, ptr @cf_o3_tail, ptr %fl2
  %c4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %fl)
  %c5 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %c6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %src)
  %c7 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %c8 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @cf_o)
  %c9 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %c10 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %bc_path)
  %c11 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %cdp = getelementptr %struct.LmlByteBuf, ptr %cmd, i64 0, i32 0
  %cds = load ptr, ptr %cdp, align 8
  %rp = call i32 @cli_run_proc(ptr %cds, ptr null, ptr null, ptr %ec)
  %ecv = load i32, ptr %ec, align 4
  %ok1 = icmp ne i32 %rp, 0
  %ok2 = icmp eq i32 %ecv, 0
  %ok = and i1 %ok1, %ok2
  call void @lml_buf_free(ptr %cmd)
  br i1 %ok, label %next, label %fail_cc
fail_cc:
  call void @cli_err(ptr @m_err_cc)
  call void @cli_err(ptr %src)
  call void @cli_err(ptr @m_nl)
  ret i32 0
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %cnt
  br i1 %more, label %loop, label %ret1
ret1:
  ret i32 1
}

; Helper: checks if haystack contains needle; prints error and returns 0 if found, 1 if clean.
define internal i32 @reject_substr(ptr %hay, ptr %needle) minsize optsize nounwind {
entry:
  %f = call i32 @lml_str_find(ptr %hay, ptr %needle)
  %hit = icmp sge i32 %f, 0
  br i1 %hit, label %bad, label %ok
bad:
  call void @cli_err(ptr @m_err_crt)
  call void @cli_err(ptr %needle)
  call void @cli_err(ptr @m_nl)
  ret i32 0
ok:
  ret i32 1
}

; Verifies zero-CRT / zero-libc / libSystem-only contract for os_kind (0=win, 1=linux, 2=macos).
define internal i32 @verify_zero_crt(ptr %checker_exe, ptr %bin_path, i32 %os_kind) minsize optsize nounwind {
entry:
  %cmd = alloca %struct.LmlByteBuf, align 8
  %cap = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  call void @lml_buf_init(ptr %cmd)
  call void @lml_buf_init(ptr %cap)
  %c1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %c2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %checker_exe)
  %c3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %is_l = icmp eq i32 %os_kind, 1
  %is_m = icmp eq i32 %os_kind, 2
  %fl0 = select i1 %is_l, ptr @ro_flag_elf, ptr @ro_flag_win
  %ro_fl = select i1 %is_m, ptr @ro_flag_mac, ptr %fl0
  %c4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %ro_fl)
  %c5 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %c6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %bin_path)
  %c7 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %cdp = getelementptr %struct.LmlByteBuf, ptr %cmd, i64 0, i32 0
  %cds = load ptr, ptr %cdp, align 8
  %rp = call i32 @cli_run_proc(ptr %cds, ptr null, ptr %cap, ptr %ec)
  call void @lml_buf_free(ptr %cmd)
  %ecv = load i32, ptr %ec, align 4
  %ok1 = icmp ne i32 %rp, 0
  %ok2 = icmp eq i32 %ecv, 0
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %lower, label %cleanup_ok
lower:
  %dp = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %has = icmp sgt i32 %len, 0
  br i1 %has, label %lloop, label %cleanup_ok
lloop:
  %i = phi i32 [ 0, %lower ], [ %i1, %lloop ]
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %data, i64 %i64
  %ch = load i8, ptr %p, align 1
  %lo = call i8 @lml_ascii_lower(i8 %ch)
  store i8 %lo, ptr %p, align 1
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %lloop, label %prep_scan
prep_scan:
  br i1 %is_l, label %scan_elf_prep, label %chk_mac_scan
chk_mac_scan:
  br i1 %is_m, label %scan_mac_prep, label %scan_win

scan_elf_prep:
  %nh = call i32 @lml_str_find(ptr %data, ptr @ro_needed_hdr)
  %has_nh = icmp sge i32 %nh, 0
  br i1 %has_nh, label %scan_elf, label %cleanup_ok
scan_elf:
  %nh64 = sext i32 %nh to i64
  %edata = getelementptr i8, ptr %data, i64 %nh64
  %e1 = call i32 @reject_substr(ptr %edata, ptr @ecrt_1)
  %e2 = call i32 @reject_substr(ptr %edata, ptr @ecrt_2)
  %e3 = call i32 @reject_substr(ptr %edata, ptr @ecrt_3)
  %e4 = call i32 @reject_substr(ptr %edata, ptr @ecrt_4)
  %ea = and i32 %e1, %e2
  %eb = and i32 %e3, %e4
  %eok = and i32 %ea, %eb
  %e_good = icmp ne i32 %eok, 0
  br i1 %e_good, label %cleanup_ok, label %cleanup_fail

scan_mac_prep:
  ; Skip first line ("<bin>:\n") so binary path never false-matches /usr/local etc.
  %nl = call i32 @lml_str_find(ptr %data, ptr @m_nl)
  %has_nl = icmp sge i32 %nl, 0
  br i1 %has_nl, label %scan_mac, label %cleanup_ok
scan_mac:
  %nl1 = add i32 %nl, 1
  %nl64 = sext i32 %nl1 to i64
  %mdata = getelementptr i8, ptr %data, i64 %nl64
  %m1 = call i32 @reject_substr(ptr %mdata, ptr @mcrt_1)
  %m2 = call i32 @reject_substr(ptr %mdata, ptr @ecrt_2)
  %m3 = call i32 @reject_substr(ptr %mdata, ptr @ecrt_3)
  %m4 = call i32 @reject_substr(ptr %mdata, ptr @mcrt_2)
  %m5 = call i32 @reject_substr(ptr %mdata, ptr @mcrt_3)
  %ma = and i32 %m1, %m2
  %mb = and i32 %m3, %m4
  %mc = and i32 %ma, %mb
  %mok = and i32 %mc, %m5
  %m_good = icmp ne i32 %mok, 0
  br i1 %m_good, label %cleanup_ok, label %cleanup_fail

scan_win:
  %w1 = call i32 @reject_substr(ptr %data, ptr @crt_1)
  %w2 = call i32 @reject_substr(ptr %data, ptr @crt_2)
  %w3 = call i32 @reject_substr(ptr %data, ptr @crt_3)
  %w4 = call i32 @reject_substr(ptr %data, ptr @crt_4)
  %wa = and i32 %w1, %w2
  %wb = and i32 %w3, %w4
  %wok = and i32 %wa, %wb
  %w_good = icmp ne i32 %wok, 0
  br i1 %w_good, label %cleanup_ok, label %cleanup_fail

cleanup_ok:
  call void @lml_buf_free(ptr %cap)
  ret i32 1
cleanup_fail:
  call void @lml_buf_free(ptr %cap)
  ret i32 0
}

; Links bcs via lld-link (Windows x64/arm64), ld.lld / clang (Linux), or clang -nostdlib (macOS).
; opt_mode: 0=Oz, 1=O0 (no release strip/opt), 2=O1, 3=O2, 4=O3.
; elf_mode (Linux only): 0 = ld.lld static, 1 = clang static zero-libc, 2 = clang dynamic (libc/shared libs).
define internal i32 @link_binary(ptr %lld_exe, ptr %target_triple, ptr %target_arch, ptr %sdk_lib_dir, ptr %bcs, ptr %res_path, ptr %libs, ptr %out_path, i32 %os_kind, i32 %is_windows_sub, ptr %entry_sym, i32 %opt_mode, ptr %cpu_opt, i32 %elf_mode) minsize optsize nounwind {
entry:
  %cmd = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  call void @lml_buf_init(ptr %cmd)
  %c1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %c2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %lld_exe)
  %c3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %is_rel = icmp ne i32 %opt_mode, 1
  %is_l = icmp eq i32 %os_kind, 1
  %is_m = icmp eq i32 %os_kind, 2
  br i1 %is_l, label %elf_dispatch, label %chk_mac_fl
chk_mac_fl:
  br i1 %is_m, label %mac_flags, label %win_flags

elf_dispatch:
  %is_elf_lld = icmp eq i32 %elf_mode, 0
  br i1 %is_elf_lld, label %elf_flags, label %elf_clang_flags

elf_flags:
  %ef1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_base)
  br i1 %is_rel, label %elf_add_opt, label %elf_tail
elf_add_opt:
  %ef2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_opt)
  %el_o3 = icmp eq i32 %opt_mode, 4
  br i1 %el_o3, label %elf_add_lto3, label %elf_chk_lto2
elf_add_lto3:
  %ef_l3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_lto_o3)
  br label %elf_tail
elf_chk_lto2:
  %el_o2 = icmp eq i32 %opt_mode, 3
  br i1 %el_o2, label %elf_add_lto2, label %elf_tail
elf_add_lto2:
  %ef_l2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_lto_o2)
  br label %elf_tail
elf_tail:
  %ef3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_entry)
  %ef4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %entry_sym)
  %ef5 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_out)
  %ef6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %out_path)
  %ef7 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  br label %add_bcs

elf_clang_flags:
  %ecf1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @cf_tgt)
  %ecf2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %target_triple)
  call void @push_cpu_flag(ptr %cmd, ptr %target_arch, ptr %cpu_opt)
  %em_kind = and i32 %elf_mode, 3
  %em_lld_bit = and i32 %elf_mode, 4
  %use_flld = icmp ne i32 %em_lld_bit, 0
  br i1 %use_flld, label %elf_cl_add_lld, label %elf_cl_base
elf_cl_add_lld:
  %ecf_lld = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_fuse_lld)
  br label %elf_cl_base
elf_cl_base:
  %is_edyn = icmp eq i32 %em_kind, 2
  %ec_base = select i1 %is_edyn, ptr @elf_cl_dyn, ptr @elf_cl_static
  %ecf3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %ec_base)
  br i1 %is_rel, label %elf_cl_add_opt, label %elf_cl_ent_chk
elf_cl_add_opt:
  %ec_is_o1 = icmp eq i32 %opt_mode, 2
  %ec_is_o2 = icmp eq i32 %opt_mode, 3
  %ec_is_o3 = icmp eq i32 %opt_mode, 4
  %ec_of0 = select i1 %ec_is_o1, ptr @cl_opt_o1, ptr @cl_opt_oz
  %ec_of1 = select i1 %ec_is_o2, ptr @cl_opt_o2, ptr %ec_of0
  %ec_of = select i1 %ec_is_o3, ptr @cl_opt_o3, ptr %ec_of1
  %ecf4a = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %ec_of)
  %eco = select i1 %is_edyn, ptr @elf_cl_dyn_gc, ptr @elf_cl_gc
  %ecf4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %eco)
  br label %elf_cl_ent_chk
elf_cl_ent_chk:
  br i1 %is_edyn, label %elf_cl_dyn_ent, label %elf_cl_add_ent
elf_cl_dyn_ent:
  %ent_is_main = call i32 @lml_str_eq(ptr %entry_sym, ptr @s_ent_mac)
  %skip_ent = icmp ne i32 %ent_is_main, 0
  br i1 %skip_ent, label %elf_cl_out, label %elf_cl_add_ent
elf_cl_add_ent:
  %ecf5 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @mac_ent_raw)
  %ecf6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %entry_sym)
  br label %elf_cl_out
elf_cl_out:
  %ecf7 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_out)
  %ecf8 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %out_path)
  %ecf9 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  br label %add_bcs

mac_flags:
  %mf1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @cf_tgt)
  %mf2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %target_triple)
  call void @push_cpu_flag(ptr %cmd, ptr %target_arch, ptr %cpu_opt)
  %mf3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @mac_nostdlib)
  br i1 %is_rel, label %mac_add_opt, label %mac_tail
mac_add_opt:
  %mf4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @mac_opt)
  %mc_o3 = icmp eq i32 %opt_mode, 4
  br i1 %mc_o3, label %mac_add_o3, label %mac_chk_o2
mac_add_o3:
  %mf_o3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @cl_opt_o3)
  br label %mac_tail
mac_chk_o2:
  %mc_o2 = icmp eq i32 %opt_mode, 3
  br i1 %mc_o2, label %mac_add_o2, label %mac_tail
mac_add_o2:
  %mf_o2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @cl_opt_o2)
  br label %mac_tail
mac_tail:
  %ec0 = load i8, ptr %entry_sym, align 1
  %has_us = icmp eq i8 %ec0, 95 ; '_'
  %me_pfx = select i1 %has_us, ptr @mac_ent_raw, ptr @mac_ent_u
  %mf5 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %me_pfx)
  %mf6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %entry_sym)
  %mf7 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @elf_out)
  %mf8 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %out_path)
  %mf9 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  br label %add_bcs

win_flags:
  %is_arm_i = call i32 @lml_str_eq_icase(ptr %target_arch, ptr @s_arch_arm64)
  %is_arm = icmp ne i32 %is_arm_i, 0
  %wbase = select i1 %is_arm, ptr @lf_base_arm, ptr @lf_base_x64
  %c4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %wbase)
  %c5 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @lf_out)
  %c6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %out_path)
  %c7 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %win_b = icmp ne i32 %is_windows_sub, 0
  %sub_fl = select i1 %win_b, ptr @lf_sub_w, ptr @lf_sub_c
  %c8 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %sub_fl)
  %c9 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @lf_entry)
  %c10 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %entry_sym)
  br i1 %is_rel, label %win_add_opt, label %win_add_lp
win_add_opt:
  %c11 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @lf_opt)
  %wl_o3 = icmp eq i32 %opt_mode, 4
  br i1 %wl_o3, label %win_add_lto3, label %win_add_lp
win_add_lto3:
  %c11b = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @win_lto_o3)
  br label %win_add_lp
win_add_lp:
  %c12 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @lf_libpath)
  %c13 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %sdk_lib_dir)
  %c14 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  br label %add_bcs

add_bcs:
  %blp = getelementptr %struct.LmlStrList, ptr %bcs, i64 0, i32 1
  %bcnt = load i32, ptr %blp, align 4
  %has_b = icmp sgt i32 %bcnt, 0
  br i1 %has_b, label %bloop, label %chk_res
bloop:
  %bi = phi i32 [ 0, %add_bcs ], [ %bi1, %bloop ]
  %bp = call ptr @cli_slist_get(ptr %bcs, i32 %bi)
  %b1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_sp)
  %b2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %b3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %bp)
  %b4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %bi1 = add i32 %bi, 1
  %bmore = icmp slt i32 %bi1, %bcnt
  br i1 %bmore, label %bloop, label %chk_res

chk_res:
  %has_res = icmp ne ptr %res_path, null
  br i1 %has_res, label %add_res, label %add_mac_sys
add_res:
  %r1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_sp)
  %r2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  %r3 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %res_path)
  %r4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_q)
  br label %add_mac_sys

add_mac_sys:
  br i1 %is_m, label %push_lsys, label %add_libs
push_lsys:
  %ms1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @mac_lsys)
  br label %add_libs

add_libs:
  %llp = getelementptr %struct.LmlStrList, ptr %libs, i64 0, i32 1
  %lcnt = load i32, ptr %llp, align 4
  %has_l = icmp sgt i32 %lcnt, 0
  br i1 %has_l, label %lloop, label %chk_k32_def
chk_k32_def:
  %is_win = icmp eq i32 %os_kind, 0
  br i1 %is_win, label %add_k32_def, label %run_lld
add_k32_def:
  %k1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_sp)
  %k2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @s_k32)
  br label %run_lld
lloop:
  %li = phi i32 [ 0, %add_libs ], [ %li1, %lloop ]
  %lp_s = call ptr @cli_slist_get(ptr %libs, i32 %li)
  %l1 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @m_sp)
  %l2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %lp_s)
  %li1 = add i32 %li, 1
  %lmore = icmp slt i32 %li1, %lcnt
  br i1 %lmore, label %lloop, label %run_lld

run_lld:
  %cdp = getelementptr %struct.LmlByteBuf, ptr %cmd, i64 0, i32 0
  %cds = load ptr, ptr %cdp, align 8
  %rp = call i32 @cli_run_proc(ptr %cds, ptr null, ptr null, ptr %ec)
  %ecv = load i32, ptr %ec, align 4
  %ok1 = icmp ne i32 %rp, 0
  %ok2 = icmp eq i32 %ecv, 0
  %ok = and i1 %ok1, %ok2
  call void @lml_buf_free(ptr %cmd)
  br i1 %ok, label %ret1, label %fail
fail:
  call void @cli_err(ptr @m_err_link)
  ret i32 0
ret1:
  ret i32 1
}

; Compiles Windows manifest.rc into build/obj/app.res if specified.
define internal i32 @compile_rc_if_needed(ptr %cwd, ptr %rc_field, ptr %rc_exe, ptr %out_res_full, i32 %res_cap, ptr %out_has_res) minsize optsize nounwind {
entry:
  %rc_full = alloca [1024 x i8], align 1
  %res_dir = alloca [1024 x i8], align 1
  %cmd_rc = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  store i32 0, ptr %out_has_res, align 4
  %rc0 = load i8, ptr %rc_field, align 1
  %has_rc = icmp ne i8 %rc0, 0
  br i1 %has_rc, label %chk_exe, label %ret1
chk_exe:
  %rce0 = load i8, ptr %rc_exe, align 1
  %has_rce = icmp ne i8 %rce0, 0
  br i1 %has_rce, label %run_rc, label %err_rc
err_rc:
  call void @cli_err(ptr @m_err_rc)
  call void @cli_err(ptr %rc_field)
  call void @cli_err(ptr @m_nl)
  ret i32 0
run_rc:
  call void @cli_path_join(ptr %cwd, ptr %rc_field, ptr %rc_full, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_res_file, ptr %out_res_full, i32 %res_cap)
  call void @cli_path_dirname(ptr %out_res_full, ptr %res_dir, i32 1024)
  %mk = call i32 @cli_mkdir_p(ptr %res_dir)
  call void @cli_out(ptr @m_rc_pfx)
  call void @cli_out(ptr %rc_full)
  call void @cli_out(ptr @m_nl)
  call void @lml_buf_init(ptr %cmd_rc)
  %rc1 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @m_q)
  %rc2 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr %rc_exe)
  %rc3 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @m_q)
  %rc4 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @rf_cmd)
  %rc5 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @m_q)
  %rc6 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr %out_res_full)
  %rc7 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @m_q)
  %rc8 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @m_sp)
  %rc9 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @m_q)
  %rc10 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr %rc_full)
  %rc11 = call i32 @lml_buf_push_cstr(ptr %cmd_rc, ptr @m_q)
  %rcdp = getelementptr %struct.LmlByteBuf, ptr %cmd_rc, i64 0, i32 0
  %rcds = load ptr, ptr %rcdp, align 8
  %rpr = call i32 @cli_run_proc(ptr %rcds, ptr %cwd, ptr null, ptr %ec)
  %ecr = load i32, ptr %ec, align 4
  %rok1 = icmp ne i32 %rpr, 0
  %rok2 = icmp eq i32 %ecr, 0
  %rok = and i1 %rok1, %rok2
  call void @lml_buf_free(ptr %cmd_rc)
  br i1 %rok, label %ok_res, label %err_rc
ok_res:
  store i32 1, ptr %out_has_res, align 4
  ret i32 1
ret1:
  ret i32 1
}

; ============================================================================
; `lml build [--target <os-arch>] [--debug] [--rebuild] [--no-check] [-o <p>]`
; ============================================================================

define internal i32 @cmd_build(ptr %args) minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %tgt_os = alloca [32 x i8], align 1
  %tgt_arch = alloca [32 x i8], align 1
  %tgt_triple = alloca [64 x i8], align 1
  %tgt_tag = alloca [160 x i8], align 1
  %cpu_san = alloca [64 x i8], align 1
  %cli_opt_v = alloca ptr, align 8
  %cli_cpu_v = alloca ptr, align 8
  %clang_exe = alloca [512 x i8], align 1
  %lld_exe = alloca [512 x i8], align 1
  %ro_exe = alloca [512 x i8], align 1
  %sdk_lib = alloca [512 x i8], align 1
  %rc_exe = alloca [512 x i8], align 1
  %obj_base = alloca [1024 x i8], align 1
  %obj_dir = alloca [1024 x i8], align 1
  %out_path = alloca [1024 x i8], align 1
  %tmp_out = alloca [1024 x i8], align 1
  %old_out = alloca [1024 x i8], align 1
  %out_dir = alloca [1024 x i8], align 1
  %src_full = alloca [1024 x i8], align 1
  %res_full = alloca [1024 x i8], align 1
  %has_res_v = alloca i32, align 4
  %has_lld_v = alloca i32, align 4
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %all_srcs = alloca %struct.LmlStrList, align 8
  %bcs = alloca %struct.LmlStrList, align 8

  store i8 0, ptr %out_path, align 1
  store i8 0, ptr %sdk_lib, align 1
  store i8 0, ptr %rc_exe, align 1
  store i32 0, ptr %has_res_v, align 4
  store i32 0, ptr %has_lld_v, align 4
  store ptr null, ptr %cli_opt_v, align 8
  store ptr null, ptr %cli_cpu_v, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  br label %flag_loop
flag_loop:
  %fi = phi i32 [ 2, %entry ], [ %fi_n, %flag_next ]
  %is_dbg = phi i32 [ 0, %entry ], [ %dbg_n, %flag_next ]
  %is_reb = phi i32 [ 0, %entry ], [ %reb_n, %flag_next ]
  %no_chk = phi i32 [ 0, %entry ], [ %chk_n, %flag_next ]
  %tgt_arg = phi ptr [ null, %entry ], [ %tgt_n, %flag_next ]
  %fend = icmp sge i32 %fi, %argc
  br i1 %fend, label %resolve_tgt, label %flag_rd
flag_rd:
  %fa = call ptr @cli_slist_get(ptr %args, i32 %fi)
  %e1 = call i32 @lml_str_eq(ptr %fa, ptr @f_debug)
  %b1 = icmp ne i32 %e1, 0
  br i1 %b1, label %f_dbg, label %chk_f2
f_dbg:
  %fi_d = add i32 %fi, 1
  br label %flag_next
chk_f2:
  %e2 = call i32 @lml_str_eq(ptr %fa, ptr @f_rebuild)
  %b2 = icmp ne i32 %e2, 0
  br i1 %b2, label %f_reb, label %chk_f3
f_reb:
  %fi_r = add i32 %fi, 1
  br label %flag_next
chk_f3:
  %e3 = call i32 @lml_str_eq(ptr %fa, ptr @f_nocheck)
  %b3 = icmp ne i32 %e3, 0
  br i1 %b3, label %f_nc, label %chk_f4
f_nc:
  %fi_c = add i32 %fi, 1
  br label %flag_next
chk_f4:
  %e4a = call i32 @lml_str_eq(ptr %fa, ptr @f_out)
  %e4b = call i32 @lml_str_eq(ptr %fa, ptr @f_o)
  %e4 = or i32 %e4a, %e4b
  %b4 = icmp ne i32 %e4, 0
  %fi_p1 = add i32 %fi, 1
  %has_v = icmp slt i32 %fi_p1, %argc
  %do_out = and i1 %b4, %has_v
  br i1 %do_out, label %f_out_set, label %chk_f5
f_out_set:
  %ov = call ptr @cli_slist_get(ptr %args, i32 %fi_p1)
  %co = call i32 @lml_str_copy(ptr %out_path, i32 1024, ptr %ov)
  %fi_o = add i32 %fi, 2
  br label %flag_next
chk_f5:
  %e5a = call i32 @lml_str_eq(ptr %fa, ptr @f_target)
  %e5b = call i32 @lml_str_eq(ptr %fa, ptr @f_t)
  %e5 = or i32 %e5a, %e5b
  %b5 = icmp ne i32 %e5, 0
  %do_tgt = and i1 %b5, %has_v
  br i1 %do_tgt, label %f_tgt_set, label %chk_f6
f_tgt_set:
  %tv = call ptr @cli_slist_get(ptr %args, i32 %fi_p1)
  %fi_t = add i32 %fi, 2
  br label %flag_next
chk_f6:
  %e6 = call i32 @lml_str_eq(ptr %fa, ptr @f_opt)
  %b6 = icmp ne i32 %e6, 0
  %do_opt_f = and i1 %b6, %has_v
  br i1 %do_opt_f, label %f_opt_set, label %chk_f7
f_opt_set:
  %optv = call ptr @cli_slist_get(ptr %args, i32 %fi_p1)
  store ptr %optv, ptr %cli_opt_v, align 8
  %fi_opt = add i32 %fi, 2
  br label %flag_next
chk_f7:
  %e7 = call i32 @lml_str_eq(ptr %fa, ptr @f_cpu)
  %b7 = icmp ne i32 %e7, 0
  %do_cpu_f = and i1 %b7, %has_v
  br i1 %do_cpu_f, label %f_cpu_set, label %chk_f8
f_cpu_set:
  %cpuv = call ptr @cli_slist_get(ptr %args, i32 %fi_p1)
  store ptr %cpuv, ptr %cli_cpu_v, align 8
  %fi_cpu = add i32 %fi, 2
  br label %flag_next
chk_f8:
  %e8 = call i32 @lml_str_eq(ptr %fa, ptr @f_native)
  %b8 = icmp ne i32 %e8, 0
  br i1 %b8, label %f_nat_set, label %f_other
f_nat_set:
  store ptr @s_cpu_native, ptr %cli_cpu_v, align 8
  %fi_nat = add i32 %fi, 1
  br label %flag_next
f_other:
  %fi_x = add i32 %fi, 1
  br label %flag_next
flag_next:
  %fi_n = phi i32 [ %fi_d, %f_dbg ], [ %fi_r, %f_reb ], [ %fi_c, %f_nc ], [ %fi_o, %f_out_set ], [ %fi_t, %f_tgt_set ], [ %fi_opt, %f_opt_set ], [ %fi_cpu, %f_cpu_set ], [ %fi_nat, %f_nat_set ], [ %fi_x, %f_other ]
  %dbg_n = phi i32 [ 1, %f_dbg ], [ %is_dbg, %f_reb ], [ %is_dbg, %f_nc ], [ %is_dbg, %f_out_set ], [ %is_dbg, %f_tgt_set ], [ %is_dbg, %f_opt_set ], [ %is_dbg, %f_cpu_set ], [ %is_dbg, %f_nat_set ], [ %is_dbg, %f_other ]
  %reb_n = phi i32 [ %is_reb, %f_dbg ], [ 1, %f_reb ], [ %is_reb, %f_nc ], [ %is_reb, %f_out_set ], [ %is_reb, %f_tgt_set ], [ %is_reb, %f_opt_set ], [ %is_reb, %f_cpu_set ], [ %is_reb, %f_nat_set ], [ %is_reb, %f_other ]
  %chk_n = phi i32 [ %no_chk, %f_dbg ], [ %no_chk, %f_reb ], [ 1, %f_nc ], [ %no_chk, %f_out_set ], [ %no_chk, %f_tgt_set ], [ %no_chk, %f_opt_set ], [ %no_chk, %f_cpu_set ], [ %no_chk, %f_nat_set ], [ %no_chk, %f_other ]
  %tgt_n = phi ptr [ %tgt_arg, %f_dbg ], [ %tgt_arg, %f_reb ], [ %tgt_arg, %f_nc ], [ %tgt_arg, %f_out_set ], [ %tv, %f_tgt_set ], [ %tgt_arg, %f_opt_set ], [ %tgt_arg, %f_cpu_set ], [ %tgt_arg, %f_nat_set ], [ %tgt_arg, %f_other ]
  br label %flag_loop

resolve_tgt:
  %tok = call i32 @resolve_target(ptr %tgt_arg, ptr %tgt_os, i32 32, ptr %tgt_arch, i32 32, ptr %tgt_triple, i32 64)
  %tok_b = icmp ne i32 %tok, 0
  br i1 %tok_b, label %load_man, label %ret1_early
ret1_early:
  ret i32 1

load_man:
  %os_k = call i32 @os_kind_from_name(ptr %tgt_os)
  %is_win_t = icmp eq i32 %os_k, 0
  %is_lin_t = icmp eq i32 %os_k, 1
  %is_mac_t = icmp eq i32 %os_k, 2
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %tgt_os, ptr %tgt_arch, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %find_tools, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1

find_tools:
  %fc = call i32 @cli_find_tool(ptr @t_clang, ptr %clang_exe, i32 512)
  %ok_c = icmp ne i32 %fc, 0
  br i1 %ok_c, label %find_linker, label %no_clang
no_clang:
  call void @cli_err(ptr @m_err_tool)
  call void @cli_err(ptr @t_clang)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
find_linker:
  br i1 %is_mac_t, label %use_clang_link, label %find_lld
use_clang_link:
  %cl_cp = call i32 @lml_str_copy(ptr %lld_exe, i32 512, ptr %clang_exe)
  br label %resolve
find_lld:
  %lld_name = select i1 %is_lin_t, ptr @t_lld_elf, ptr @t_lld_win
  %fl = call i32 @cli_find_tool(ptr %lld_name, ptr %lld_exe, i32 512)
  %ok_l = icmp ne i32 %fl, 0
  br i1 %ok_l, label %got_lld, label %chk_lin_fb
got_lld:
  store i32 1, ptr %has_lld_v, align 4
  br label %chk_sdk
chk_lin_fb:
  br i1 %is_lin_t, label %use_clang_link, label %no_lld
no_lld:
  call void @cli_err(ptr @m_err_tool)
  call void @cli_err(ptr %lld_name)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
chk_sdk:
  br i1 %is_win_t, label %find_sdk, label %resolve
find_sdk:
  %fs = call i32 @cli_find_winsdk(ptr %tgt_arch, ptr %sdk_lib, i32 512, ptr %rc_exe, i32 512)
  %ok_s = icmp ne i32 %fs, 0
  br i1 %ok_s, label %resolve, label %no_sdk
no_sdk:
  call void @cli_err(ptr @m_err_sdk_z)
  call void @cli_manifest_free(ptr %m)
  ret i32 1

resolve:
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %tgt_os, ptr %tgt_arch, i32 0, i32 0, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %gather_srcs, label %fail_m
fail_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1

gather_srcs:
  %ic_fs = call i32 @cli_is_case_insensitive_fs()
  call void @cli_slist_init(ptr %all_srcs)
  call void @cli_slist_init(ptr %bcs)
  %rsrcs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %rslp = getelementptr %struct.LmlStrList, ptr %rsrcs, i64 0, i32 1
  %rslen = load i32, ptr %rslp, align 4
  %has_rs = icmp sgt i32 %rslen, 0
  br i1 %has_rs, label %rs_loop, label %add_proj_srcs
rs_loop:
  %ri = phi i32 [ 0, %gather_srcs ], [ %ri1, %rs_loop ]
  %rp_s = call ptr @cli_slist_get(ptr %rsrcs, i32 %ri)
  %pu1 = call i32 @cli_slist_push_unique(ptr %all_srcs, ptr %rp_s, i32 %ic_fs)
  %ri1 = add i32 %ri, 1
  %rmore = icmp slt i32 %ri1, %rslen
  br i1 %rmore, label %rs_loop, label %add_proj_srcs

add_proj_srcs:
  %msrcs = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 8
  %mslp = getelementptr %struct.LmlStrList, ptr %msrcs, i64 0, i32 1
  %mslen = load i32, ptr %mslp, align 4
  %has_ms = icmp sgt i32 %mslen, 0
  br i1 %has_ms, label %ms_loop, label %scan_src_dir
ms_loop:
  %mi = phi i32 [ 0, %add_proj_srcs ], [ %mi1, %ms_loop ]
  %mp_s = call ptr @cli_slist_get(ptr %msrcs, i32 %mi)
  call void @cli_path_join(ptr %cwd, ptr %mp_s, ptr %src_full, i32 1024)
  %pu2 = call i32 @cli_slist_push_unique(ptr %all_srcs, ptr %src_full, i32 %ic_fs)
  %mi1 = add i32 %mi, 1
  %mmore = icmp slt i32 %mi1, %mslen
  br i1 %mmore, label %ms_loop, label %chk_any_src
scan_src_dir:
  call void @cli_path_join(ptr %cwd, ptr @s_src_dir, ptr %src_full, i32 1024)
  call void @cli_scan_files_ext(ptr %src_full, ptr @s_ext_ll, i32 1, ptr %all_srcs)
  br label %chk_any_src

chk_any_src:
  %aslp = getelementptr %struct.LmlStrList, ptr %all_srcs, i64 0, i32 1
  %ascnt = load i32, ptr %aslp, align 4
  %has_any = icmp sgt i32 %ascnt, 0
  br i1 %has_any, label %do_compile, label %err_nosrc
err_nosrc:
  call void @cli_err(ptr @m_err_nosrc)
  br label %fail_all

do_compile:
  %copt_p = load ptr, ptr %cli_opt_v, align 8
  %has_copt = icmp ne ptr %copt_p, null
  %mopt_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 19
  %eff_opt_s = select i1 %has_copt, ptr %copt_p, ptr %mopt_p
  %parsed_mode = call i32 @parse_opt_mode(ptr %eff_opt_s)
  %is_dbg_b = icmp ne i32 %is_dbg, 0
  %eff_mode = select i1 %is_dbg_b, i32 1, i32 %parsed_mode
  %ccpu_p = load ptr, ptr %cli_cpu_v, align 8
  %has_ccpu = icmp ne ptr %ccpu_p, null
  %mcpu_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 20
  %eff_cpu_s = select i1 %has_ccpu, ptr %ccpu_p, ptr %mcpu_p
  %cpu_c0 = load i8, ptr %eff_cpu_s, align 1
  %has_cpu = icmp ne i8 %cpu_c0, 0

  call void @cli_path_join(ptr %cwd, ptr @s_obj_dir, ptr %obj_base, i32 1024)
  %tt1 = call i32 @lml_str_copy(ptr %tgt_tag, i32 160, ptr %tgt_os)
  %tt2 = call i32 @lml_str_append(ptr %tgt_tag, i32 160, ptr @m_dash)
  %tt3 = call i32 @lml_str_append(ptr %tgt_tag, i32 160, ptr %tgt_arch)
  %non_def_opt = icmp ne i32 %eff_mode, 0
  br i1 %non_def_opt, label %tag_add_opt, label %tag_chk_cpu
tag_add_opt:
  %to_m1 = icmp eq i32 %eff_mode, 1
  %to_m2 = icmp eq i32 %eff_mode, 2
  %to_m3 = icmp eq i32 %eff_mode, 3
  %to_s0 = select i1 %to_m1, ptr @s_opt_o0, ptr @s_opt_o3
  %to_s1 = select i1 %to_m2, ptr @s_opt_o1, ptr %to_s0
  %to_s = select i1 %to_m3, ptr @s_opt_o2, ptr %to_s1
  %tt4 = call i32 @lml_str_append(ptr %tgt_tag, i32 160, ptr @m_dash)
  %tt5 = call i32 @lml_str_append(ptr %tgt_tag, i32 160, ptr %to_s)
  br label %tag_chk_cpu
tag_chk_cpu:
  br i1 %has_cpu, label %tag_add_cpu, label %run_cc
tag_add_cpu:
  call void @cli_path_sanitize_id(ptr %eff_cpu_s, ptr %cpu_san, i32 64)
  %tt6 = call i32 @lml_str_append(ptr %tgt_tag, i32 160, ptr @m_dash)
  %tt7 = call i32 @lml_str_append(ptr %tgt_tag, i32 160, ptr %cpu_san)
  br label %run_cc
run_cc:
  call void @cli_path_join(ptr %obj_base, ptr %tgt_tag, ptr %obj_dir, i32 1024)
  %cc_ok = call i32 @compile_sources(ptr %clang_exe, ptr %tgt_triple, ptr %tgt_arch, ptr %all_srcs, ptr %obj_dir, i32 %eff_mode, ptr %eff_cpu_s, i32 %is_reb, ptr %bcs)
  %cc_good = icmp ne i32 %cc_ok, 0
  br i1 %cc_good, label %chk_rc, label %fail_all

chk_rc:
  br i1 %is_win_t, label %do_rc, label %prep_link
do_rc:
  %rc_field = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 4
  %rc_ok = call i32 @compile_rc_if_needed(ptr %cwd, ptr %rc_field, ptr %rc_exe, ptr %res_full, i32 1024, ptr %has_res_v)
  %rc_good = icmp ne i32 %rc_ok, 0
  br i1 %rc_good, label %prep_link, label %fail_all

prep_link:
  %hrv = load i32, ptr %has_res_v, align 4
  %hrb = icmp ne i32 %hrv, 0
  %use_res = select i1 %hrb, ptr %res_full, ptr null
  %op0 = load i8, ptr %out_path, align 1
  %has_cli_out = icmp ne i8 %op0, 0
  br i1 %has_cli_out, label %canon_out, label %chk_man_out
chk_man_out:
  %mo_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 5
  %mo0 = load i8, ptr %mo_f, align 1
  %has_mo = icmp ne i8 %mo0, 0
  br i1 %has_mo, label %use_mo, label %def_out
use_mo:
  call void @cli_path_join(ptr %cwd, ptr %mo_f, ptr %out_path, i32 1024)
  br label %mk_out_dir
def_out:
  %nm_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 0
  %do1 = call i32 @lml_str_copy(ptr %out_dir, i32 1024, ptr @s_build_dir)
  %do2 = call i32 @lml_str_append(ptr %out_dir, i32 1024, ptr @m_sl)
  %do3 = call i32 @lml_str_append(ptr %out_dir, i32 1024, ptr %nm_f)
  br i1 %is_win_t, label %def_out_exe, label %def_out_join
def_out_exe:
  %do4 = call i32 @lml_str_append(ptr %out_dir, i32 1024, ptr @s_ext_exe)
  br label %def_out_join
def_out_join:
  call void @cli_path_join(ptr %cwd, ptr %out_dir, ptr %out_path, i32 1024)
  br label %mk_out_dir
canon_out:
  %co_tmp = call i32 @lml_str_copy(ptr %out_dir, i32 1024, ptr %out_path)
  call void @cli_path_join(ptr %cwd, ptr %out_dir, ptr %out_path, i32 1024)
  br label %mk_out_dir
mk_out_dir:
  call void @cli_path_dirname(ptr %out_path, ptr %out_dir, i32 1024)
  %mkd = call i32 @cli_mkdir_p(ptr %out_dir)

  %t1 = call i32 @lml_str_copy(ptr %tmp_out, i32 1024, ptr %out_path)
  %tmp_sfx = select i1 %is_win_t, ptr @s_tmp_exe, ptr @s_tmp_bin
  %t2 = call i32 @lml_str_append(ptr %tmp_out, i32 1024, ptr %tmp_sfx)
  %o1 = call i32 @lml_str_copy(ptr %old_out, i32 1024, ptr %out_path)
  %o2 = call i32 @lml_str_append(ptr %old_out, i32 1024, ptr @s_old_sfx)
  %del_old = call i32 @cli_delete_file(ptr %old_out)

  ; Subsystem, Linux link mode (0=ld.lld static, 1=clang static, 2=clang dynamic), & default entry
  %rlibs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %rl_lp = getelementptr %struct.LmlStrList, ptr %rlibs, i64 0, i32 1
  %rl_cnt = load i32, ptr %rl_lp, align 4
  %ac_b_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 6
  %ac_b = load i32, ptr %ac_b_p, align 4
  %dyn_a = icmp ne i32 %ac_b, 0
  %dyn_l = icmp sgt i32 %rl_cnt, 0
  %dyn_any = or i1 %dyn_a, %dyn_l
  %is_lin_dyn = and i1 %is_lin_t, %dyn_any
  %hlld = load i32, ptr %has_lld_v, align 4
  %hlld_b = icmp ne i32 %hlld, 0
  %no_cpu = xor i1 %has_cpu, true
  %can_lld = and i1 %hlld_b, %no_cpu
  %elf_st_cl = select i1 %hlld_b, i32 5, i32 1
  %elf_st_mode = select i1 %can_lld, i32 0, i32 %elf_st_cl
  %elf_dyn_mode = select i1 %hlld_b, i32 6, i32 2
  %elf_mode = select i1 %is_lin_dyn, i32 %elf_dyn_mode, i32 %elf_st_mode
  %use_cl_lin = icmp ne i32 %elf_mode, 0
  %pick_cl = and i1 %is_lin_t, %use_cl_lin
  %use_lnk = select i1 %pick_cl, ptr %clang_exe, ptr %lld_exe

  %sub_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 3
  %is_w = call i32 @lml_str_eq_icase(ptr %sub_f, ptr @s_os_win)
  %ent_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 2
  %e0 = load i8, ptr %ent_f, align 1
  %has_ent = icmp ne i8 %e0, 0
  %wb = icmp ne i32 %is_w, 0
  %def_win_ent = select i1 %wb, ptr @s_ent_win, ptr @s_ent_con
  %def_lin_ent = select i1 %is_lin_dyn, ptr @s_ent_mac, ptr @s_ent_elf
  %def_e1 = select i1 %is_lin_t, ptr %def_lin_ent, ptr %def_win_ent
  %def_ent = select i1 %is_mac_t, ptr @s_ent_mac, ptr %def_e1
  %use_ent = select i1 %has_ent, ptr %ent_f, ptr %def_ent

  call void @cli_out(ptr @m_link_pfx)
  call void @cli_out(ptr %out_path)
  call void @cli_out(ptr @m_nl)
  %lk_ok = call i32 @link_binary(ptr %use_lnk, ptr %tgt_triple, ptr %tgt_arch, ptr %sdk_lib, ptr %bcs, ptr %use_res, ptr %rlibs, ptr %tmp_out, i32 %os_k, i32 %is_w, ptr %use_ent, i32 %eff_mode, ptr %eff_cpu_s, i32 %elf_mode)
  %lk_good = icmp ne i32 %lk_ok, 0
  br i1 %lk_good, label %chk_crt, label %fail_all

chk_crt:
  %ac_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 6
  %ac = load i32, ptr %ac_p, align 4
  %skip_crt1 = icmp ne i32 %ac, 0
  %skip_crt2 = icmp ne i32 %no_chk, 0
  %skip_crt = or i1 %skip_crt1, %skip_crt2
  br i1 %skip_crt, label %install_bin, label %find_ro
find_ro:
  %chk_tool = select i1 %is_mac_t, ptr @t_otool, ptr @t_readobj
  %fro = call i32 @cli_find_tool(ptr %chk_tool, ptr %ro_exe, i32 512)
  %has_ro = icmp ne i32 %fro, 0
  br i1 %has_ro, label %do_crt_chk, label %install_bin
do_crt_chk:
  %zc = call i32 @verify_zero_crt(ptr %ro_exe, ptr %tmp_out, i32 %os_k)
  %zc_ok = icmp ne i32 %zc, 0
  br i1 %zc_ok, label %install_bin, label %fail_crt
fail_crt:
  %dt = call i32 @cli_delete_file(ptr %tmp_out)
  br label %fail_all

install_bin:
  %checked_crt = phi i32 [ 0, %chk_crt ], [ 0, %find_ro ], [ 1, %do_crt_chk ]
  %mv1 = call i32 @cli_move_file_replace(ptr %tmp_out, ptr %out_path)
  %mv1_ok = icmp ne i32 %mv1, 0
  br i1 %mv1_ok, label %done_built, label %try_self_swap
try_self_swap:
  %mv_old = call i32 @cli_move_file_replace(ptr %out_path, ptr %old_out)
  %mv2 = call i32 @cli_move_file_replace(ptr %tmp_out, ptr %out_path)
  %mv2_ok = icmp ne i32 %mv2, 0
  br i1 %mv2_ok, label %done_built, label %fail_mv
fail_mv:
  call void @cli_err(ptr @m_err_mv)
  br label %fail_all

done_built:
  %sz = call i32 @cli_file_size(ptr %out_path)
  call void @cli_out(ptr @m_built1)
  call void @cli_out(ptr %out_path)
  call void @cli_out(ptr @m_built2)
  call void @cli_out_u32(i32 %sz)
  %is_zc = icmp ne i32 %checked_crt, 0
  %sfx = select i1 %is_zc, ptr @m_built3_crt, ptr @m_built3_raw
  call void @cli_out(ptr %sfx)
  call void @cli_slist_free(ptr %bcs)
  call void @cli_slist_free(ptr %all_srcs)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 0

fail_all:
  call void @cli_slist_free(ptr %bcs)
  call void @cli_slist_free(ptr %all_srcs)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
}

; ============================================================================
; `lml test`
; ============================================================================

define internal i32 @is_excluded_src(ptr %cwd, ptr %src_full, ptr %excl_list) minsize optsize nounwind {
entry:
  %efull = alloca [1024 x i8], align 1
  %ic_fs = call i32 @cli_is_case_insensitive_fs()
  %lp = getelementptr %struct.LmlStrList, ptr %excl_list, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %ret0
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %ex = call ptr @cli_slist_get(ptr %excl_list, i32 %i)
  call void @cli_path_join(ptr %cwd, ptr %ex, ptr %efull, i32 1024)
  %use_ic = icmp ne i32 %ic_fs, 0
  br i1 %use_ic, label %cmp_ic, label %cmp_cs
cmp_ic:
  %eq1 = call i32 @lml_str_eq_icase(ptr %src_full, ptr %efull)
  br label %chk_eq
cmp_cs:
  %eq2 = call i32 @lml_str_eq(ptr %src_full, ptr %efull)
  br label %chk_eq
chk_eq:
  %eq = phi i32 [ %eq1, %cmp_ic ], [ %eq2, %cmp_cs ]
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %ret1, label %next
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %cnt
  br i1 %more, label %loop, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define internal i32 @cmd_test(ptr %args) minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %clang_exe = alloca [512 x i8], align 1
  %lld_exe = alloca [512 x i8], align 1
  %sdk_lib = alloca [512 x i8], align 1
  %rc_exe = alloca [512 x i8], align 1
  %res_full = alloca [1024 x i8], align 1
  %has_res_v = alloca i32, align 4
  %has_lld_v = alloca i32, align 4
  %tobj_dir = alloca [1024 x i8], align 1
  %texe = alloca [1024 x i8], align 1
  %src_full = alloca [1024 x i8], align 1
  %run_cmd = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %all_srcs = alloca %struct.LmlStrList, align 8
  %bcs = alloca %struct.LmlStrList, align 8

  store i8 0, ptr %sdk_lib, align 1
  store i8 0, ptr %rc_exe, align 1
  store i32 0, ptr %has_res_v, align 4
  store i32 0, ptr %has_lld_v, align 4
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %ht = call ptr @cli_host_triple()
  %os_k = call i32 @os_kind_from_name(ptr %ho)
  %is_win = icmp eq i32 %os_k, 0
  %is_lin = icmp eq i32 %os_k, 1
  %is_mac = icmp eq i32 %os_k, 2
  %ic_fs = call i32 @cli_is_case_insensitive_fs()

  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %ho, ptr %ha, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %tools, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1

tools:
  %fc = call i32 @cli_find_tool(ptr @t_clang, ptr %clang_exe, i32 512)
  %ok_c = icmp ne i32 %fc, 0
  br i1 %ok_c, label %find_linker, label %no_clang
no_clang:
  call void @cli_err(ptr @m_err_tool)
  call void @cli_err(ptr @t_clang)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
find_linker:
  br i1 %is_mac, label %use_clang_link, label %find_lld
use_clang_link:
  %cl_cp = call i32 @lml_str_copy(ptr %lld_exe, i32 512, ptr %clang_exe)
  br label %resolve
find_lld:
  %lld_name = select i1 %is_lin, ptr @t_lld_elf, ptr @t_lld_win
  %fl = call i32 @cli_find_tool(ptr %lld_name, ptr %lld_exe, i32 512)
  %ok_l = icmp ne i32 %fl, 0
  br i1 %ok_l, label %got_lld, label %chk_lin_fb
got_lld:
  store i32 1, ptr %has_lld_v, align 4
  br label %chk_sdk
chk_lin_fb:
  br i1 %is_lin, label %use_clang_link, label %no_lld
no_lld:
  call void @cli_err(ptr @m_err_tool)
  call void @cli_err(ptr %lld_name)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
chk_sdk:
  br i1 %is_win, label %find_sdk, label %resolve
find_sdk:
  %fs = call i32 @cli_find_winsdk(ptr %ha, ptr %sdk_lib, i32 512, ptr %rc_exe, i32 512)
  %ok_s = icmp ne i32 %fs, 0
  br i1 %ok_s, label %resolve, label %err_sdk
err_sdk:
  call void @cli_err(ptr @m_err_sdk_z)
  call void @cli_manifest_free(ptr %m)
  ret i32 1

resolve:
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %ho, ptr %ha, i32 1, i32 0, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %gather, label %fail_m
fail_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1

gather:
  call void @cli_slist_init(ptr %all_srcs)
  call void @cli_slist_init(ptr %bcs)
  %rsrcs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %rslp = getelementptr %struct.LmlStrList, ptr %rsrcs, i64 0, i32 1
  %rslen = load i32, ptr %rslp, align 4
  %has_rs = icmp sgt i32 %rslen, 0
  br i1 %has_rs, label %rs_loop, label %proj_srcs
rs_loop:
  %ri = phi i32 [ 0, %gather ], [ %ri1, %rs_loop ]
  %rps = call ptr @cli_slist_get(ptr %rsrcs, i32 %ri)
  %pu1 = call i32 @cli_slist_push_unique(ptr %all_srcs, ptr %rps, i32 %ic_fs)
  %ri1 = add i32 %ri, 1
  %rm = icmp slt i32 %ri1, %rslen
  br i1 %rm, label %rs_loop, label %proj_srcs

proj_srcs:
  %msrcs = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 8
  %excl = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 10
  %mslp = getelementptr %struct.LmlStrList, ptr %msrcs, i64 0, i32 1
  %mslen = load i32, ptr %mslp, align 4
  %has_ms = icmp sgt i32 %mslen, 0
  br i1 %has_ms, label %ms_loop, label %test_srcs
ms_loop:
  %mi = phi i32 [ 0, %proj_srcs ], [ %mi1, %ms_next ]
  %mps = call ptr @cli_slist_get(ptr %msrcs, i32 %mi)
  call void @cli_path_join(ptr %cwd, ptr %mps, ptr %src_full, i32 1024)
  %isex = call i32 @is_excluded_src(ptr %cwd, ptr %src_full, ptr %excl)
  %skip = icmp ne i32 %isex, 0
  br i1 %skip, label %ms_next, label %ms_add
ms_add:
  %pu2 = call i32 @cli_slist_push_unique(ptr %all_srcs, ptr %src_full, i32 %ic_fs)
  br label %ms_next
ms_next:
  %mi1 = add i32 %mi, 1
  %mm = icmp slt i32 %mi1, %mslen
  br i1 %mm, label %ms_loop, label %test_srcs

test_srcs:
  %tsrcs = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 9
  %tslp = getelementptr %struct.LmlStrList, ptr %tsrcs, i64 0, i32 1
  %tslen = load i32, ptr %tslp, align 4
  %has_ts = icmp sgt i32 %tslen, 0
  br i1 %has_ts, label %ts_loop, label %scan_tests
ts_loop:
  %ti = phi i32 [ 0, %test_srcs ], [ %ti1, %ts_loop ]
  %tps = call ptr @cli_slist_get(ptr %tsrcs, i32 %ti)
  call void @cli_path_join(ptr %cwd, ptr %tps, ptr %src_full, i32 1024)
  %pu3 = call i32 @cli_slist_push_unique(ptr %all_srcs, ptr %src_full, i32 %ic_fs)
  %ti1 = add i32 %ti, 1
  %tm = icmp slt i32 %ti1, %tslen
  br i1 %tm, label %ts_loop, label %do_build_test
scan_tests:
  call void @cli_path_join(ptr %cwd, ptr @s_tests_dir, ptr %src_full, i32 1024)
  call void @cli_scan_files_ext(ptr %src_full, ptr @s_ext_ll, i32 1, ptr %all_srcs)
  br label %do_build_test

do_build_test:
  %aslp = getelementptr %struct.LmlStrList, ptr %all_srcs, i64 0, i32 1
  %ascnt = load i32, ptr %aslp, align 4
  %has_any = icmp sgt i32 %ascnt, 0
  br i1 %has_any, label %cc_test, label %err_notst
err_notst:
  call void @cli_err(ptr @m_err_notst)
  br label %fail_all
cc_test:
  call void @cli_path_join(ptr %cwd, ptr @s_tobj_dir, ptr %tobj_dir, i32 1024)
  %texe_rel = select i1 %is_win, ptr @s_test_exe_w, ptr @s_test_exe_u
  call void @cli_path_join(ptr %cwd, ptr %texe_rel, ptr %texe, i32 1024)
  %cc_ok = call i32 @compile_sources(ptr %clang_exe, ptr %ht, ptr %ha, ptr %all_srcs, ptr %tobj_dir, i32 2, ptr null, i32 0, ptr %bcs)
  %cc_g = icmp ne i32 %cc_ok, 0
  br i1 %cc_g, label %lk_test, label %fail_all
lk_test:
  br i1 %is_win, label %do_trc, label %do_lk_test
do_trc:
  %trc_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 4
  %trc_ok = call i32 @compile_rc_if_needed(ptr %cwd, ptr %trc_f, ptr %rc_exe, ptr %res_full, i32 1024, ptr %has_res_v)
  %trc_g = icmp ne i32 %trc_ok, 0
  br i1 %trc_g, label %do_lk_test, label %fail_all
do_lk_test:
  %thrv = load i32, ptr %has_res_v, align 4
  %thrb = icmp ne i32 %thrv, 0
  %tuse_res = select i1 %thrb, ptr %res_full, ptr null
  %rlibs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %trl_lp = getelementptr %struct.LmlStrList, ptr %rlibs, i64 0, i32 1
  %trl_cnt = load i32, ptr %trl_lp, align 4
  %tac_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 6
  %tac = load i32, ptr %tac_p, align 4
  %tdyn_a = icmp ne i32 %tac, 0
  %tdyn_l = icmp sgt i32 %trl_cnt, 0
  %tdyn_any = or i1 %tdyn_a, %tdyn_l
  %tis_lin_dyn = and i1 %is_lin, %tdyn_any
  %thlld = load i32, ptr %has_lld_v, align 4
  %thlld_b = icmp ne i32 %thlld, 0
  %telf_st = select i1 %thlld_b, i32 0, i32 1
  %telf_dyn = select i1 %thlld_b, i32 6, i32 2
  %telf_mode = select i1 %tis_lin_dyn, i32 %telf_dyn, i32 %telf_st
  %tuse_cl = icmp ne i32 %telf_mode, 0
  %tpick_cl = and i1 %is_lin, %tuse_cl
  %tuse_lnk = select i1 %tpick_cl, ptr %clang_exe, ptr %lld_exe
  %tdef_lin = select i1 %tis_lin_dyn, ptr @s_ent_mac, ptr @s_ent_elf
  %tent0 = select i1 %is_lin, ptr %tdef_lin, ptr @s_ent_con
  %tent = select i1 %is_mac, ptr @s_ent_mac, ptr %tent0
  %lk_ok = call i32 @link_binary(ptr %tuse_lnk, ptr %ht, ptr %ha, ptr %sdk_lib, ptr %bcs, ptr %tuse_res, ptr %rlibs, ptr %texe, i32 %os_k, i32 0, ptr %tent, i32 1, ptr null, i32 %telf_mode)
  %lk_g = icmp ne i32 %lk_ok, 0
  br i1 %lk_g, label %run_test, label %fail_all
run_test:
  call void @lml_buf_init(ptr %run_cmd)
  %q1 = call i32 @lml_buf_push_cstr(ptr %run_cmd, ptr @m_q)
  %q2 = call i32 @lml_buf_push_cstr(ptr %run_cmd, ptr %texe)
  %q3 = call i32 @lml_buf_push_cstr(ptr %run_cmd, ptr @m_q)
  %rcp = getelementptr %struct.LmlByteBuf, ptr %run_cmd, i64 0, i32 0
  %rcs = load ptr, ptr %rcp, align 8
  %rp = call i32 @cli_run_proc(ptr %rcs, ptr %cwd, ptr null, ptr %ec)
  call void @lml_buf_free(ptr %run_cmd)
  %ecv = load i32, ptr %ec, align 4
  %ran = icmp ne i32 %rp, 0
  %ret_code = select i1 %ran, i32 %ecv, i32 1
  call void @cli_slist_free(ptr %bcs)
  call void @cli_slist_free(ptr %all_srcs)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 %ret_code

fail_all:
  call void @cli_slist_free(ptr %bcs)
  call void @cli_slist_free(ptr %all_srcs)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
}

; ============================================================================
; `lml decls [-o <file>] [--dev] [--target <os-arch>]` & `lml clean`
; ============================================================================

define internal i32 @cmd_decls(ptr %args) minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %tgt_os = alloca [32 x i8], align 1
  %tgt_arch = alloca [32 x i8], align 1
  %tgt_triple = alloca [64 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  br label %floop
floop:
  %i = phi i32 [ 2, %entry ], [ %i_n, %fnext ]
  %inc_dev = phi i32 [ 0, %entry ], [ %dev_n, %fnext ]
  %out_f = phi ptr [ null, %entry ], [ %out_n, %fnext ]
  %tgt_arg = phi ptr [ null, %entry ], [ %tgt_n, %fnext ]
  %end = icmp sge i32 %i, %argc
  br i1 %end, label %run, label %frd
frd:
  %a = call ptr @cli_slist_get(ptr %args, i32 %i)
  %ed = call i32 @lml_str_eq(ptr %a, ptr @f_dev)
  %bd = icmp ne i32 %ed, 0
  br i1 %bd, label %s_dev, label %chk_o
s_dev:
  %id1 = add i32 %i, 1
  br label %fnext
chk_o:
  %eo1 = call i32 @lml_str_eq(ptr %a, ptr @f_o)
  %eo2 = call i32 @lml_str_eq(ptr %a, ptr @f_out)
  %eo = or i32 %eo1, %eo2
  %bo = icmp ne i32 %eo, 0
  %ip1 = add i32 %i, 1
  %hv = icmp slt i32 %ip1, %argc
  %do_o = and i1 %bo, %hv
  br i1 %do_o, label %s_o, label %chk_t
s_o:
  %ov = call ptr @cli_slist_get(ptr %args, i32 %ip1)
  %io2 = add i32 %i, 2
  br label %fnext
chk_t:
  %et1 = call i32 @lml_str_eq(ptr %a, ptr @f_target)
  %et2 = call i32 @lml_str_eq(ptr %a, ptr @f_t)
  %et = or i32 %et1, %et2
  %bt = icmp ne i32 %et, 0
  %do_t = and i1 %bt, %hv
  br i1 %do_t, label %s_t, label %s_ign
s_t:
  %tv = call ptr @cli_slist_get(ptr %args, i32 %ip1)
  %it2 = add i32 %i, 2
  br label %fnext
s_ign:
  %ix = add i32 %i, 1
  br label %fnext
fnext:
  %i_n = phi i32 [ %id1, %s_dev ], [ %io2, %s_o ], [ %it2, %s_t ], [ %ix, %s_ign ]
  %dev_n = phi i32 [ 1, %s_dev ], [ %inc_dev, %s_o ], [ %inc_dev, %s_t ], [ %inc_dev, %s_ign ]
  %out_n = phi ptr [ %out_f, %s_dev ], [ %ov, %s_o ], [ %out_f, %s_t ], [ %out_f, %s_ign ]
  %tgt_n = phi ptr [ %tgt_arg, %s_dev ], [ %tgt_arg, %s_o ], [ %tv, %s_t ], [ %tgt_arg, %s_ign ]
  br label %floop

run:
  %tok = call i32 @resolve_target(ptr %tgt_arg, ptr %tgt_os, i32 32, ptr %tgt_arch, i32 32, ptr %tgt_triple, i32 64)
  %tok_b = icmp ne i32 %tok, 0
  br i1 %tok_b, label %do_load, label %ret1_early
ret1_early:
  ret i32 1
do_load:
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %tgt_os, ptr %tgt_arch, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %resolve, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1
resolve:
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %tgt_os, ptr %tgt_arch, i32 %inc_dev, i32 0, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %emit, label %fail_m
fail_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1
emit:
  %rsrcs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %rc = call i32 @cli_cmd_decls(ptr %rsrcs, ptr %out_f)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 %rc
}

define internal i32 @cmd_clean() minsize optsize nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %bdir = alloca [1024 x i8], align 1
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  call void @cli_path_join(ptr %cwd, ptr @s_build_dir, ptr %bdir, i32 1024)
  %r = call i32 @cli_remove_dir_recursive(ptr %bdir)
  call void @cli_out(ptr @m_cleaned)
  ret i32 0
}

; ============================================================================
; Portable Entry Point (invoked by cli/os_win/linux/macos.ll)
; ============================================================================

define dso_local i32 @lml_entry() minsize optsize nounwind {
entry:
  %args = alloca %struct.LmlStrList, align 8
  %cwd = alloca [1024 x i8], align 1
  call void @cli_get_args(ptr %args)
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %no_cmd = icmp slt i32 %argc, 2
  br i1 %no_cmd, label %do_help, label %dispatch

dispatch:
  %cmd = call ptr @cli_slist_get(ptr %args, i32 1)
  %e_h0 = call i32 @lml_str_eq(ptr %cmd, ptr @c_help)
  %e_h1 = call i32 @lml_str_eq(ptr %cmd, ptr @c_h1)
  %e_h2 = call i32 @lml_str_eq(ptr %cmd, ptr @c_h2)
  %e_ha = or i32 %e_h0, %e_h1
  %e_h = or i32 %e_ha, %e_h2
  %is_h = icmp ne i32 %e_h, 0
  br i1 %is_h, label %do_help, label %chk_ver

do_help:
  %rh = call i32 @cmd_help()
  br label %exit_app

chk_ver:
  %e_v0 = call i32 @lml_str_eq(ptr %cmd, ptr @c_ver)
  %e_v1 = call i32 @lml_str_eq(ptr %cmd, ptr @c_v1)
  %e_v2 = call i32 @lml_str_eq(ptr %cmd, ptr @c_v2)
  %e_va = or i32 %e_v0, %e_v1
  %e_v = or i32 %e_va, %e_v2
  %is_v = icmp ne i32 %e_v, 0
  br i1 %is_v, label %do_ver, label %chk_init
do_ver:
  %rv = call i32 @cmd_version()
  br label %exit_app

chk_init:
  %e_in = call i32 @lml_str_eq(ptr %cmd, ptr @c_init)
  %is_in = icmp ne i32 %e_in, 0
  br i1 %is_in, label %do_init, label %chk_add
do_init:
  %ri = call i32 @cmd_init(ptr %args)
  br label %exit_app

chk_add:
  %e_ad = call i32 @lml_str_eq(ptr %cmd, ptr @c_add)
  %is_ad = icmp ne i32 %e_ad, 0
  br i1 %is_ad, label %do_add, label %chk_rm
do_add:
  %ra = call i32 @cmd_add(ptr %args)
  br label %exit_app

chk_rm:
  %e_r1 = call i32 @lml_str_eq(ptr %cmd, ptr @c_remove)
  %e_r2 = call i32 @lml_str_eq(ptr %cmd, ptr @c_rm)
  %e_r = or i32 %e_r1, %e_r2
  %is_r = icmp ne i32 %e_r, 0
  br i1 %is_r, label %do_rm, label %chk_inst
do_rm:
  %rr = call i32 @cmd_remove(ptr %args)
  br label %exit_app

chk_inst:
  %e_i1 = call i32 @lml_str_eq(ptr %cmd, ptr @c_install)
  %e_i2 = call i32 @lml_str_eq(ptr %cmd, ptr @c_sync)
  %e_is = or i32 %e_i1, %e_i2
  %is_is = icmp ne i32 %e_is, 0
  br i1 %is_is, label %do_inst, label %chk_build
do_inst:
  %rin = call i32 @cmd_install(ptr %args)
  br label %exit_app

chk_build:
  %e_b = call i32 @lml_str_eq(ptr %cmd, ptr @c_build)
  %is_b = icmp ne i32 %e_b, 0
  br i1 %is_b, label %do_build, label %chk_test
do_build:
  %rb = call i32 @cmd_build(ptr %args)
  br label %exit_app

chk_test:
  %e_t = call i32 @lml_str_eq(ptr %cmd, ptr @c_test)
  %is_t = icmp ne i32 %e_t, 0
  br i1 %is_t, label %do_test, label %chk_lint
do_test:
  %rt = call i32 @cmd_test(ptr %args)
  br label %exit_app

chk_lint:
  %e_l = call i32 @lml_str_eq(ptr %cmd, ptr @c_lint)
  %is_l = icmp ne i32 %e_l, 0
  br i1 %is_l, label %do_lint, label %chk_decls
do_lint:
  %has_tgt = icmp sge i32 %argc, 3
  br i1 %has_tgt, label %lint_arg, label %lint_cwd
lint_arg:
  %ltgt = call ptr @cli_slist_get(ptr %args, i32 2)
  %rl1 = call i32 @cli_cmd_lint(ptr %ltgt)
  br label %exit_app
lint_cwd:
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %rl2 = call i32 @cli_cmd_lint(ptr %cwd)
  br label %exit_app

chk_decls:
  %e_d = call i32 @lml_str_eq(ptr %cmd, ptr @c_decls)
  %is_d = icmp ne i32 %e_d, 0
  br i1 %is_d, label %do_decls, label %chk_clean
do_decls:
  %rd = call i32 @cmd_decls(ptr %args)
  br label %exit_app

chk_clean:
  %e_cl = call i32 @lml_str_eq(ptr %cmd, ptr @c_clean)
  %is_cl = icmp ne i32 %e_cl, 0
  br i1 %is_cl, label %do_clean, label %unknown
do_clean:
  %rcl = call i32 @cmd_clean()
  br label %exit_app

unknown:
  call void @cli_err(ptr @m_err_cmd)
  call void @cli_err(ptr %cmd)
  call void @cli_err(ptr @m_nl)
  br label %exit_app

exit_app:
  %code = phi i32 [ %rh, %do_help ], [ %rv, %do_ver ], [ %ri, %do_init ],
                  [ %ra, %do_add ], [ %rr, %do_rm ], [ %rin, %do_inst ],
                  [ %rb, %do_build ], [ %rt, %do_test ], [ %rl1, %lint_arg ],
                  [ %rl2, %lint_cwd ], [ %rd, %do_decls ], [ %rcl, %do_clean ],
                  [ 1, %unknown ]
  call void @cli_slist_free(ptr %args)
  ret i32 %code
}
