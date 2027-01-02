; cli/cli_main.ll -- Cross-platform lml CLI subcommands:
; help, version, init, add, remove, install, build, test, lint, decls, doc, clean.
; Supports 5 targets: windows-x64, windows-arm64, linux-x64, linux-arm64,
; macos-arm64. Zero OS-specific imports.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }
; Borrowed opt, cpu, lto, profile, jobs, target, output; debug, rebuild, no-check, dev.
%struct.CliOptions = type { [7 x ptr], i32, i32, i32, i32 }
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

; lml/core imports
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_u8(ptr, i8)
declare i32 @lml_buf_push_cstr(ptr, ptr)
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare i32 @lml_buf_push_u64_hex16(ptr, i64)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_ascii_icase(ptr, ptr)
declare i32 @lml_str_starts_with(ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare void @lml_str_trim_inplace(ptr)
declare i8 @lml_ascii_lower(i8)
declare i32 @lml_slice_eq(ptr, i32, ptr, i32, i32) nounwind memory(argmem: read)

; cli/os_* imports
declare void @lml_str_list_init(ptr)
declare void @lml_str_list_free(ptr)
declare i32 @lml_str_list_push_dup(ptr, ptr)
declare ptr @lml_str_list_get(ptr, i32)
declare i32 @lml_str_list_push_unique(ptr, ptr, i32)
declare void @cli_out(ptr)
declare void @cli_err(ptr)
declare void @cli_out_u32(i32)
declare void @cli_out_u64(i64)
declare i64 @cli_hash64(ptr, i32)
declare ptr @cli_host_os()
declare ptr @cli_host_arch()
declare ptr @cli_host_triple()
declare i32 @cli_get_args_checked(ptr)
declare i32 @cli_path_kind_nofollow(ptr)
declare i32 @cli_write_file_excl(ptr, ptr, i32)
declare i32 @cli_dir_is_case_insensitive(ptr)
declare i32 @lml_str_list_index_of(ptr, ptr, i32)
declare i32 @cli_get_env(ptr, ptr, i32)
declare i32 @cli_get_cwd(ptr, i32)
declare hidden i1 @cli_running_file(ptr)
declare hidden i1 @cli_mark_previous(ptr)
declare i32 @cli_move_dir_atomic(ptr, ptr)
declare i32 @lml_cli_quote_windows(i32, ptr, ptr)
declare i32 @lml_os_pid()
declare i32 @cli_path_join(ptr, ptr, ptr, i32)
declare void @cli_path_dirname(ptr, ptr, i32)
declare void @cli_path_basename(ptr, ptr, i32)
declare void @cli_path_stem(ptr, ptr, i32)
declare void @cli_path_sanitize_id(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i128 @cli_file_time_key(ptr)
declare i64 @cli_file_size(ptr)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_delete_file(ptr)
declare i32 @cli_move_file_replace(ptr, ptr)
declare i32 @cli_remove_rel_dir_in_cwd(ptr)
declare i32 @cli_run_argv_stdout(ptr, ptr, ptr, ptr)
declare i32 @cli_scan_files_ext_checked(ptr, ptr, i32, ptr)
declare i32 @cli_run_argv(ptr, ptr, ptr, ptr)
declare i32 @lml_thread_affinity_cpu_count()
declare i64 @cli_spawn_argv(ptr, ptr)
declare hidden i64 @cli_wait_any(ptr, i32, ptr)
declare i32 @cli_find_tool(ptr, ptr, i32)
declare i32 @cli_find_winsdk(ptr, ptr, i32, ptr, i32)
declare i32 @cli_validate_cpu_arg(ptr)
declare i32 @cli_validate_entry_sym(ptr)
declare i32 @cli_validate_proj_name(ptr)
declare i32 @cli_validate_lib_entries(ptr, i32)
declare hidden i32 @cli_parse_options(ptr, i32, ptr, ptr)
declare i32 @cli_parse_opt_mode(ptr)
declare i32 @cli_parse_lto_mode(ptr)
declare i32 @cli_parse_pos_int(ptr)
declare i32 @cli_verify_zero_crt_output(ptr, i32, i32, i32, i32)

; cli/manifest_lock.ll imports
declare i32 @cli_join_confined(ptr, ptr, ptr, i32)
declare void @cli_manifest_init(ptr)
declare void @cli_manifest_free(ptr)
declare i32 @cli_manifest_add_dep(ptr, ptr, ptr, i32)
declare i32 @cli_manifest_remove_dep(ptr, ptr, i32)
declare i32 @cli_manifest_load(ptr, ptr, ptr, ptr)
declare i32 @cli_manifest_serialize(ptr, ptr)
declare i32 @cli_manifest_load_buf(ptr, i32, ptr, ptr, ptr)
declare i32 @cli_lock_serialize(ptr, ptr)
declare i32 @cli_lock_save(ptr, ptr)
declare void @cli_resolved_free(ptr)
declare i32 @cli_pkg_supports_target(ptr, ptr, ptr)
declare i32 @cli_resolve_all(ptr, ptr, ptr, ptr, i32, i32, ptr)

; cli/lint_decls.ll imports
declare i32 @cli_cmd_lint(ptr)
declare i32 @cli_cmd_decls(ptr, ptr, i1)
declare hidden i32 @cli_analyze(ptr, i32)
declare hidden i32 @cli_shared(ptr, i1)
@f_abi = private unnamed_addr constant [6 x i8] c"--abi\00", align 1
@f_dups = private unnamed_addr constant [13 x i8] c"--duplicates\00", align 1
@f_sync = private unnamed_addr constant [7 x i8] c"--sync\00", align 1
@f_check = private unnamed_addr constant [8 x i8] c"--check\00", align 1
@here = private unnamed_addr constant [2 x i8] c".\00", align 1
@m_analysis = private unnamed_addr constant [31 x i8] c"lml: invalid analysis options\0A\00", align 1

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
@c_doc = private unnamed_addr constant [4 x i8] c"doc\00", align 1
@c_clean = private unnamed_addr constant [6 x i8] c"clean\00", align 1

@f_windows = private unnamed_addr constant [10 x i8] c"--windows\00", align 1
@f_dev = private unnamed_addr constant [6 x i8] c"--dev\00", align 1
@f_update = private unnamed_addr constant [9 x i8] c"--update\00", align 1
@s_opt_oz = private unnamed_addr constant [3 x i8] c"Oz\00", align 1
@s_opt_o0 = private unnamed_addr constant [3 x i8] c"O0\00", align 1
@s_opt_o1 = private unnamed_addr constant [3 x i8] c"O1\00", align 1
@s_opt_o2 = private unnamed_addr constant [3 x i8] c"O2\00", align 1
@s_opt_o3 = private unnamed_addr constant [3 x i8] c"O3\00", align 1
@s_cpu_native = private unnamed_addr constant [7 x i8] c"native\00", align 1
@s_thin = private unnamed_addr constant [5 x i8] c"thin\00", align 1
@s_pgo = private unnamed_addr constant [4 x i8] c"pgo\00", align 1
@s_thin_cache = private unnamed_addr constant [14 x i8] c"thinlto-cache\00", align 1
@m_input = private unnamed_addr constant [52 x i8] c"lml: failed to read arguments or working directory\0A\00", align 1
@m_rollback = private unnamed_addr constant [40 x i8] c"lml: rollback failed, original file at \00", align 1
@m_manifest_rb = private unnamed_addr constant [58 x i8] c"lml: failed to restore lml.json after lock write failure\0A\00", align 1
@m_oom = private unnamed_addr constant [55 x i8] c"lml: failed to allocate buffer or construct arguments\0A\00", align 1
@m_err_wait = private unnamed_addr constant [54 x i8] c"lml: wait failed, draining outstanding compiler jobs\0A\00", align 1
@m_err_scan = private unnamed_addr constant [28 x i8] c"lml: directory scan failed\0A\00", align 1
@m_lint_dev = private unnamed_addr constant [77 x i8] c"lml: no application sources for this target. Use --dev to lint testSources.\0A\00", align 1
@m_lint_copy = private unnamed_addr constant [44 x i8] c"lml: failed to copy a source path for lint\0A\00", align 1
@m_err_path = private unnamed_addr constant [40 x i8] c"lml: unsafe or inaccessible build path\0A\00", align 1
@av_dash = private unnamed_addr constant [2 x i8] c"-\00", align 1
@av_dry = private unnamed_addr constant [5 x i8] c"-###\00", align 1
@av_x = private unnamed_addr constant [3 x i8] c"-x\00", align 1
@av_ir = private unnamed_addr constant [3 x i8] c"ir\00", align 1
@av_ro_file = private unnamed_addr constant [15 x i8] c"--file-headers\00", align 1
@av_ro_program = private unnamed_addr constant [18 x i8] c"--program-headers\00", align 1
@av_fatal = private unnamed_addr constant [17 x i8] c"--fatal-warnings\00", align 1
@av_wl_fatal = private unnamed_addr constant [21 x i8] c"-Wl,--fatal-warnings\00", align 1
@av_po_attr = private unnamed_addr constant [20 x i8] c"-plugin-opt=-mattr=\00", align 1
@av_w_attr = private unnamed_addr constant [15 x i8] c"/mllvm:-mattr=\00", align 1
@s_plus = private unnamed_addr constant [2 x i8] c"+\00", align 1
@s_no = private unnamed_addr constant [3 x i8] c"no\00", align 1
@m_dyn_start = private unnamed_addr constant [98 x i8] c"lml: dynamic Linux linking supplies _start via the CRT. Define main and remove the _start entry.\0A\00", align 1
@s_elf_fmt = private unnamed_addr constant [16 x i8] c"\0AFormat: elf64-\00", align 1
@s_elf_type = private unnamed_addr constant [26 x i8] c"\0A  Type: Executable (0x2)\00", align 1
@s_elf_ph = private unnamed_addr constant [18 x i8] c"\0AProgramHeaders [\00", align 1
@s_elf_load = private unnamed_addr constant [20 x i8] c"\0A    Type: PT_LOAD \00", align 1
@m_bad_elf = private unnamed_addr constant [62 x i8] c"lml: incomplete ELF report or invalid executable entry point\0A\00", align 1
@m_old_kept = private unnamed_addr constant [44 x i8] c"lml: could not remove previous executable: \00", align 1
@s_link_stamp = private unnamed_addr constant [12 x i8] c".link.stamp\00", align 1
@s_short_leaf = private unnamed_addr constant [6 x i8] c".lml-\00", align 1
@s_stamp_hdr = private unnamed_addr constant [13 x i8] c"lml-link-v2\0A\00", align 1
@s_st_bcs = private unnamed_addr constant [6 x i8] c"bcs:\0A\00", align 1
@s_st_libs = private unnamed_addr constant [7 x i8] c"libs:\0A\00", align 1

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

; File names & defaults
@s_lml_json = private unnamed_addr constant [9 x i8] c"lml.json\00", align 1
@s_lml_lock = private unnamed_addr constant [9 x i8] c"lml.lock\00", align 1
@s_build = private unnamed_addr constant [6 x i8] c"build\00", align 1
@s_obj_dir = private unnamed_addr constant [4 x i8] c"obj\00", align 1
@s_tobj_dir = private unnamed_addr constant [9 x i8] c"test-obj\00", align 1
@s_src_dir = private unnamed_addr constant [4 x i8] c"src\00", align 1
@s_tests_dir = private unnamed_addr constant [6 x i8] c"tests\00", align 1
@s_src_main = private unnamed_addr constant [12 x i8] c"src/main.ll\00", align 1
@s_test_main = private unnamed_addr constant [19 x i8] c"tests/test_main.ll\00", align 1
@s_test_exe_u = private unnamed_addr constant [12 x i8] c"test_runner\00", align 1
@s_res_name = private unnamed_addr constant [8 x i8] c"app.res\00", align 1
@s_ext_ll = private unnamed_addr constant [4 x i8] c".ll\00", align 1
@s_ext_bc = private unnamed_addr constant [4 x i8] c".bc\00", align 1
@s_ext_o = private unnamed_addr constant [3 x i8] c".o\00", align 1
@s_ext_exe = private unnamed_addr constant [5 x i8] c".exe\00", align 1
@s_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@s_tmp_dot = private unnamed_addr constant [6 x i8] c".tmp.\00", align 1
@s_previous_image = private unnamed_addr constant [14 x i8] c".lml-previous\00"
@s_old_dot = private unnamed_addr constant [6 x i8] c".old.\00", align 1
@s_comb_bc = private unnamed_addr constant [13 x i8] c".combined.bc\00", align 1
@s_comb_o = private unnamed_addr constant [12 x i8] c".combined.o\00", align 1
@g_build_seq = internal global i32 0, align 4
@s_k32 = private unnamed_addr constant [13 x i8] c"kernel32.lib\00", align 1
@s_console = private unnamed_addr constant [8 x i8] c"console\00", align 1
@s_ent_con = private unnamed_addr constant [15 x i8] c"mainCRTStartup\00", align 1
@s_ent_win = private unnamed_addr constant [18 x i8] c"WinMainCRTStartup\00", align 1
@s_ent_elf = private unnamed_addr constant [7 x i8] c"_start\00", align 1
@s_ent_mac = private unnamed_addr constant [5 x i8] c"main\00", align 1
@s_ver010 = private unnamed_addr constant [6 x i8] c"0.1.0\00", align 1

; Tools (bare names; Windows OS backend auto-appends .exe)
@t_clang = private unnamed_addr constant [6 x i8] c"clang\00", align 1
@t_llvm_link = private unnamed_addr constant [10 x i8] c"llvm-link\00", align 1
@t_lld_win = private unnamed_addr constant [9 x i8] c"lld-link\00", align 1
@t_lld_elf = private unnamed_addr constant [7 x i8] c"ld.lld\00", align 1
@t_readobj = private unnamed_addr constant [13 x i8] c"llvm-readobj\00", align 1
@t_otool = private unnamed_addr constant [6 x i8] c"otool\00", align 1
@t_objdump = private unnamed_addr constant [13 x i8] c"llvm-objdump\00", align 1
@t_otool_or_od = private unnamed_addr constant [19 x i8] c"otool/llvm-objdump\00", align 1

; Argv-level compiler, linker, rc, & verifier flags (zero shell quoting)
@av_target = private unnamed_addr constant [8 x i8] c"-target\00", align 1
@av_march = private unnamed_addr constant [8 x i8] c"-march=\00", align 1
@av_mcpu = private unnamed_addr constant [7 x i8] c"-mcpu=\00", align 1
@av_Oz = private unnamed_addr constant [4 x i8] c"-Oz\00", align 1
@av_O0 = private unnamed_addr constant [4 x i8] c"-O0\00", align 1
@av_O1 = private unnamed_addr constant [4 x i8] c"-O1\00", align 1
@av_O2 = private unnamed_addr constant [4 x i8] c"-O2\00", align 1
@av_O3 = private unnamed_addr constant [4 x i8] c"-O3\00", align 1
@av_flto = private unnamed_addr constant [11 x i8] c"-flto=full\00", align 1
@av_flto_thin = private unnamed_addr constant [11 x i8] c"-flto=thin\00", align 1
@av_prof_use = private unnamed_addr constant [22 x i8] c"-fprofile-sample-use=\00", align 1
@av_nosp = private unnamed_addr constant [21 x i8] c"-fno-stack-protector\00", align 1
@av_wno = private unnamed_addr constant [21 x i8] c"-Wno-override-module\00", align 1
@av_c = private unnamed_addr constant [3 x i8] c"-c\00", align 1
@av_o = private unnamed_addr constant [3 x i8] c"-o\00", align 1
@av_static = private unnamed_addr constant [8 x i8] c"-static\00", align 1
@av_nostdlib = private unnamed_addr constant [10 x i8] c"-nostdlib\00", align 1
@av_fuse_lld = private unnamed_addr constant [13 x i8] c"-fuse-ld=lld\00", align 1
@av_gc_sec = private unnamed_addr constant [14 x i8] c"--gc-sections\00", align 1
@av_icf_safe = private unnamed_addr constant [11 x i8] c"--icf=safe\00", align 1
@av_strip_all = private unnamed_addr constant [12 x i8] c"--strip-all\00", align 1
@av_z = private unnamed_addr constant [3 x i8] c"-z\00", align 1
@av_nosep = private unnamed_addr constant [16 x i8] c"noseparate-code\00", align 1
@av_bid_none = private unnamed_addr constant [16 x i8] c"--build-id=none\00", align 1
@av_lto_o1 = private unnamed_addr constant [9 x i8] c"--lto-O1\00", align 1
@av_lto_o2 = private unnamed_addr constant [9 x i8] c"--lto-O2\00", align 1
@av_lto_o3 = private unnamed_addr constant [9 x i8] c"--lto-O3\00", align 1
@av_po_mcpu = private unnamed_addr constant [18 x i8] c"-plugin-opt=mcpu=\00", align 1
@av_po_sprof = private unnamed_addr constant [29 x i8] c"--plugin-opt=sample-profile=\00", align 1
@av_thin_cache = private unnamed_addr constant [21 x i8] c"--thinlto-cache-dir=\00", align 1
@av_e = private unnamed_addr constant [3 x i8] c"-e\00", align 1
@av_wl_gc = private unnamed_addr constant [18 x i8] c"-Wl,--gc-sections\00", align 1
@av_wl_icf = private unnamed_addr constant [15 x i8] c"-Wl,--icf=safe\00", align 1

@av_wl_s = private unnamed_addr constant [7 x i8] c"-Wl,-s\00", align 1
@av_wl_nosep = private unnamed_addr constant [23 x i8] c"-Wl,-z,noseparate-code\00", align 1
@av_wl_bid = private unnamed_addr constant [20 x i8] c"-Wl,--build-id=none\00", align 1
@av_wl_asneed = private unnamed_addr constant [16 x i8] c"-Wl,--as-needed\00", align 1
@av_wl_packrel = private unnamed_addr constant [28 x i8] c"-Wl,-z,pack-relative-relocs\00", align 1
@av_wl_dead = private unnamed_addr constant [16 x i8] c"-Wl,-dead_strip\00", align 1
@av_xlinker = private unnamed_addr constant [9 x i8] c"-Xlinker\00", align 1
@av_mac_cache = private unnamed_addr constant [16 x i8] c"-cache_path_lto\00", align 1
@av_wl_e = private unnamed_addr constant [8 x i8] c"-Wl,-e,\00", align 1
@av_wl_eu = private unnamed_addr constant [9 x i8] c"-Wl,-e,_\00", align 1
@av_lsys = private unnamed_addr constant [9 x i8] c"-lSystem\00", align 1
@av_isysroot = private unnamed_addr constant [10 x i8] c"-isysroot\00", align 1
@s_env_sdkroot = private unnamed_addr constant [8 x i8] c"SDKROOT\00", align 1
@av_w_nologo = private unnamed_addr constant [8 x i8] c"/NOLOGO\00", align 1
@av_w_x64 = private unnamed_addr constant [13 x i8] c"/MACHINE:X64\00", align 1
@av_w_arm64 = private unnamed_addr constant [15 x i8] c"/MACHINE:ARM64\00", align 1
@av_w_nodef = private unnamed_addr constant [14 x i8] c"/NODEFAULTLIB\00", align 1
@av_w_out = private unnamed_addr constant [6 x i8] c"/OUT:\00", align 1
@av_w_sub_c = private unnamed_addr constant [19 x i8] c"/SUBSYSTEM:CONSOLE\00", align 1
@av_w_sub_w = private unnamed_addr constant [19 x i8] c"/SUBSYSTEM:WINDOWS\00", align 1
@av_w_entry = private unnamed_addr constant [8 x i8] c"/ENTRY:\00", align 1
@av_w_ref = private unnamed_addr constant [9 x i8] c"/OPT:REF\00", align 1
@av_w_icf = private unnamed_addr constant [9 x i8] c"/OPT:ICF\00", align 1
@av_w_tm = private unnamed_addr constant [18 x i8] c"/OPT:LLDTAILMERGE\00", align 1
@av_w_merge = private unnamed_addr constant [20 x i8] c"/MERGE:.rdata=.text\00", align 1
@av_w_lto1 = private unnamed_addr constant [14 x i8] c"/opt:lldlto=1\00", align 1
@av_w_lto2 = private unnamed_addr constant [14 x i8] c"/opt:lldlto=2\00", align 1
@av_w_lto3 = private unnamed_addr constant [14 x i8] c"/opt:lldlto=3\00", align 1
@av_w_ltocache = private unnamed_addr constant [14 x i8] c"/lldltocache:\00", align 1
@av_w_sprof = private unnamed_addr constant [21 x i8] c"/lto-sample-profile:\00", align 1
@av_w_mcpu = private unnamed_addr constant [14 x i8] c"/mllvm:-mcpu=\00", align 1
@av_w_libpath = private unnamed_addr constant [10 x i8] c"/LIBPATH:\00", align 1
@av_rc_nologo = private unnamed_addr constant [8 x i8] c"/nologo\00", align 1
@av_rc_fo = private unnamed_addr constant [4 x i8] c"/fo\00", align 1
@av_ro_coff = private unnamed_addr constant [15 x i8] c"--coff-imports\00", align 1
@av_ro_need = private unnamed_addr constant [14 x i8] c"--needed-libs\00", align 1
@av_otool_L = private unnamed_addr constant [3 x i8] c"-L\00", align 1
@av_od_macho = private unnamed_addr constant [8 x i8] c"--macho\00", align 1
@av_od_dylib = private unnamed_addr constant [14 x i8] c"--dylibs-used\00", align 1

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
@m_help7 = private unnamed_addr constant [117 x i8] c"  build [--target <t>|--opt <l>|--cpu <c>|--native|--lto <full|thin>|--profile <p>|-j <n>|--debug|--rebuild|-o <p>]\0A\00", align 1
@m_help8 = private unnamed_addr constant [68 x i8] c"                            Incremental LTO build + zero-CRT check\0A\00", align 1
@m_help9 = private unnamed_addr constant [114 x i8] c"  test [--opt <l>|--cpu <c>|--native|--lto <full|thin>|--profile <p>|-j <n>|--debug|--rebuild] Build & run tests\0A\00", align 1
@m_help10 = private unnamed_addr constant [61 x i8] c"  lint [path] | --abi | --duplicates [--target <t>] [--dev]\0A\00", align 1
@m_help11 = private unnamed_addr constant [60 x i8] c"  decls [-o file] [--dev] | --check [path] | --sync [path]\0A\00", align 1
@m_help_doc = private unnamed_addr constant [66 x i8] c"  doc [-o file] [--dev]     Document dependency APIs in Markdown\0A\00", align 1
@m_help12 = private unnamed_addr constant [53 x i8] c"  clean                     Remove build/ artifacts\0A\00", align 1
@m_help13 = private unnamed_addr constant [47 x i8] c"  version                   Print lml version\0A\00", align 1

@m_nl = private unnamed_addr constant [2 x i8] c"\0A\00", align 1
@m_sp = private unnamed_addr constant [2 x i8] c" \00", align 1
@m_us = private unnamed_addr constant [2 x i8] c"_\00", align 1
@m_dash = private unnamed_addr constant [2 x i8] c"-\00", align 1
@m_sl = private unnamed_addr constant [2 x i8] c"/\00", align 1
@m_err_cmd = private unnamed_addr constant [23 x i8] c"lml: unknown command: \00", align 1
@m_err_opt = private unnamed_addr constant [22 x i8] c"lml: unknown option: \00", align 1
@m_err_mval = private unnamed_addr constant [32 x i8] c"lml: missing value for option: \00", align 1
@m_err_xarg = private unnamed_addr constant [27 x i8] c"lml: unexpected argument: \00", align 1
@m_err_man = private unnamed_addr constant [38 x i8] c"lml: lml.json not found in directory\0A\00", align 1
@m_err_exists = private unnamed_addr constant [57 x i8] c"lml: init destination already exists or is inaccessible\0A\00", align 1
@m_err_pname = private unnamed_addr constant [28 x i8] c"lml: invalid project name: \00", align 1
@m_self_target = private unnamed_addr constant [85 x i8] c"lml: cannot replace the running CLI with a different target; use --out <other-path>\0A\00"
@m_response = private unnamed_addr constant [54 x i8] c"lml: could not create or remove linker response file\0A\00"
@s_response = private unnamed_addr constant [5 x i8] c".rsp\00"
@s_at_sign = private unnamed_addr constant [2 x i8] c"@\00"
@m_err_bad_out = private unnamed_addr constant [26 x i8] c"lml: unsafe output path: \00", align 1
@m_err_bad_rc = private unnamed_addr constant [31 x i8] c"lml: unsafe manifest rc path: \00", align 1
@m_err_write = private unnamed_addr constant [27 x i8] c"lml: failed to write file\0A\00", align 1
@m_err_add_u = private unnamed_addr constant [38 x i8] c"Usage: lml add <name> <spec> [--dev]\0A\00", align 1
@m_err_rm_u = private unnamed_addr constant [34 x i8] c"Usage: lml remove <name> [--dev]\0A\00", align 1
@m_err_notf = private unnamed_addr constant [28 x i8] c"lml: dependency not found: \00", align 1
@m_err_tool = private unnamed_addr constant [22 x i8] c"lml: tool not found: \00", align 1
@m_err_sdk_z = private unnamed_addr constant [41 x i8] c"lml: Windows 10/11 SDK um lib not found\0A\00", align 1
@m_err_tgt1 = private unnamed_addr constant [26 x i8] c"lml: unsupported target: \00", align 1
@m_err_tgt2 = private unnamed_addr constant [68 x i8] c" (windows-x64, windows-arm64, linux-x64, linux-arm64, macos-arm64)\0A\00", align 1
@m_err_plat = private unnamed_addr constant [38 x i8] c"lml: project does not support target \00", align 1
@m_err_bad_opt1 = private unnamed_addr constant [34 x i8] c"lml: invalid optimization level: \00", align 1
@m_err_bad_opt2 = private unnamed_addr constant [32 x i8] c" (expected Oz, O0, O1, O2, O3)\0A\00", align 1
@m_err_bad_cpu = private unnamed_addr constant [24 x i8] c"lml: invalid cpu flag: \00", align 1
@m_err_bad_lto1 = private unnamed_addr constant [24 x i8] c"lml: invalid LTO mode: \00", align 1
@m_err_bad_lto2 = private unnamed_addr constant [24 x i8] c" (expected full, thin)\0A\00", align 1
@m_err_bad_jobs = private unnamed_addr constant [26 x i8] c"lml: invalid jobs value: \00", align 1
@m_err_bad_prof = private unnamed_addr constant [31 x i8] c"lml: unsafe manifest profile: \00", align 1
@m_err_no_prof = private unnamed_addr constant [30 x i8] c"lml: profile file not found: \00", align 1
@m_err_nat_x = private unnamed_addr constant [71 x i8] c"lml: --cpu native / --native cannot be used when cross-compiling arch\0A\00", align 1
@m_err_bad_ent = private unnamed_addr constant [28 x i8] c"lml: invalid entry symbol: \00", align 1
@m_err_bad_lib = private unnamed_addr constant [40 x i8] c"lml: invalid library flag in manifest: \00", align 1
@m_err_cc = private unnamed_addr constant [22 x i8] c"lml: compile failed: \00", align 1
@m_err_rc = private unnamed_addr constant [24 x i8] c"lml: rc.exe failed on: \00", align 1
@m_err_link = private unnamed_addr constant [18 x i8] c"lml: link failed\0A\00", align 1
@m_err_crt_tool1 = private unnamed_addr constant [47 x i8] c"lml: ERROR: zero-CRT verifier tool not found (\00", align 1
@m_err_crt_tool2 = private unnamed_addr constant [34 x i8] c"); install it or pass --no-check\0A\00", align 1
@m_err_crt_run = private unnamed_addr constant [39 x i8] c"lml: ERROR: zero-CRT verifier failed: \00", align 1
@m_err_mv = private unnamed_addr constant [38 x i8] c"lml: failed to replace output binary\0A\00", align 1
@m_err_nosrc = private unnamed_addr constant [32 x i8] c"lml: no .ll source files found\0A\00", align 1
@m_err_notst = private unnamed_addr constant [32 x i8] c"lml: no test .ll sources found\0A\00", align 1
@m_err_clean = private unnamed_addr constant [29 x i8] c"lml: failed to clean build/\0A\00", align 1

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
@m_uptodate1 = private unnamed_addr constant [17 x i8] c"lml: up-to-date \00", align 1
@m_built2 = private unnamed_addr constant [3 x i8] c" (\00", align 1
@m_built3_crt = private unnamed_addr constant [22 x i8] c" bytes, zero-CRT OK)\0A\00", align 1
@m_built3_raw = private unnamed_addr constant [9 x i8] c" bytes)\0A\00", align 1
@m_cleaned = private unnamed_addr constant [21 x i8] c"lml: cleaned build/\0A\00", align 1

; Project templates for `lml init` (all functions marked nounwind for Zero-CRT hygiene)
@tpl_win_con = private unnamed_addr constant [467 x i8] c"declare dllimport ptr @GetStdHandle(i32)\0Adeclare dllimport i32 @WriteFile(ptr, ptr, i32, ptr, ptr)\0Adeclare dllimport void @ExitProcess(i32)\0A\0A@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local void @mainCRTStartup() nounwind {\0Aentry:\0A  %w = alloca i32, align 4\0A  %h = call ptr @GetStdHandle(i32 -11)\0A  %r = call i32 @WriteFile(ptr %h, ptr @msg, i32 16, ptr %w, ptr null)\0A  call void @ExitProcess(i32 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_win_gui = private unnamed_addr constant [152 x i8] c"declare dllimport void @ExitProcess(i32)\0A\0Adefine dso_local void @WinMainCRTStartup() nounwind {\0Aentry:\0A  call void @ExitProcess(i32 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_win_test = private unnamed_addr constant [461 x i8] c"declare dllimport ptr @GetStdHandle(i32)\0Adeclare dllimport i32 @WriteFile(ptr, ptr, i32, ptr, ptr)\0Adeclare dllimport void @ExitProcess(i32)\0A\0A@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local void @mainCRTStartup() nounwind {\0Aentry:\0A  %w = alloca i32, align 4\0A  %h = call ptr @GetStdHandle(i32 -11)\0A  %r = call i32 @WriteFile(ptr %h, ptr @ok, i32 12, ptr %w, ptr null)\0A  call void @ExitProcess(i32 0)\0A  unreachable\0A}\0A\00", align 1

; Linux enters _start without a return address. Realign the stack before
; the generated x86-64 entry points use aligned locals or call functions.
@tpl_lx64_main = private unnamed_addr constant [398 x i8] c"@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() nounwind alignstack(16) {\0Aentry:\0A  %w = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},{rsi},{rdx},~{rcx},~{r11},~{memory}\22(i64 1, i64 1, ptr @msg, i64 16)\0A  %e = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},~{rcx},~{r11},~{memory}\22(i64 231, i64 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_lx64_test = private unnamed_addr constant [392 x i8] c"@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() nounwind alignstack(16) {\0Aentry:\0A  %w = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},{rsi},{rdx},~{rcx},~{r11},~{memory}\22(i64 1, i64 1, ptr @ok, i64 12)\0A  %e = call i64 asm sideeffect \22syscall\22, \22={rax},{rax},{rdi},~{rcx},~{r11},~{memory}\22(i64 231, i64 0)\0A  unreachable\0A}\0A\00", align 1

@tpl_la64_main = private unnamed_addr constant [345 x i8] c"@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() nounwind {\0Aentry:\0A  %w = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},{x1},{x2},~{memory}\22(i64 64, i64 1, ptr @msg, i64 16)\0A  %e = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},~{memory}\22(i64 94, i64 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_la64_test = private unnamed_addr constant [339 x i8] c"@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local void @_start() nounwind {\0Aentry:\0A  %w = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},{x1},{x2},~{memory}\22(i64 64, i64 1, ptr @ok, i64 12)\0A  %e = call i64 asm sideeffect \22svc #0\22, \22={x0},{x8},{x0},~{memory}\22(i64 94, i64 0)\0A  unreachable\0A}\0A\00", align 1

@tpl_mac_main = private unnamed_addr constant [280 x i8] c"declare i64 @write(i32, ptr, i64)\0Adeclare void @_exit(i32)\0A\0A@msg = private unnamed_addr constant [17 x i8] c\22Hello from lml!\\0A\\00\22, align 1\0A\0Adefine dso_local i32 @main() nounwind {\0Aentry:\0A  %w = call i64 @write(i32 1, ptr @msg, i64 16)\0A  call void @_exit(i32 0)\0A  unreachable\0A}\0A\00", align 1
@tpl_mac_test = private unnamed_addr constant [274 x i8] c"declare i64 @write(i32, ptr, i64)\0Adeclare void @_exit(i32)\0A\0A@ok = private unnamed_addr constant [13 x i8] c\22PASS: smoke\\0A\\00\22, align 1\0A\0Adefine dso_local i32 @main() nounwind {\0Aentry:\0A  %w = call i64 @write(i32 1, ptr @ok, i64 12)\0A  call void @_exit(i32 0)\0A  unreachable\0A}\0A\00", align 1

; ============================================================================
; Target Specifier Resolution & OS Kind (0=windows, 1=linux, 2=macos)
; ============================================================================

define internal i32 @os_kind_from_name(ptr captures(address_is_null) %os_name) nounwind memory(read) {
entry:
  %il = call i32 @lml_str_eq_ascii_icase(ptr %os_name, ptr @s_os_linux)
  %bl = icmp ne i32 %il, 0
  br i1 %bl, label %ret1, label %chk_mac
chk_mac:
  %im = call i32 @lml_str_eq_ascii_icase(ptr %os_name, ptr @s_os_macos)
  %bm = icmp ne i32 %im, 0
  br i1 %bm, label %ret2, label %ret0
ret1:
  ret i32 1
ret2:
  ret i32 2
ret0:
  ret i32 0
}

define internal i32 @resolve_target(ptr %spec_or_null, ptr %out_os, i32 %os_cap, ptr %out_arch, i32 %arch_cap, ptr %out_triple, i32 %tr_cap) nounwind {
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
  %w1 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_os_win)
  %w2 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_wx64)
  %w3 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_wx86)
  %w4 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_tr_wx64)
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
  %wa1 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_wa64)
  %wa2 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_wa86)
  %wa3 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_tr_wa64)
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
  %l1 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_os_linux)
  %l2 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_lx64)
  %l3 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_lx86)
  %l4 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_tr_lx64)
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
  %a1 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_la64)
  %a2 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_la86)
  %a3 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_tr_la64)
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
  %m1 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_os_macos)
  %m2 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_os_darwin)
  %m3 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_ma64)
  %m4 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_ma86)
  %m5 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @a_da64)
  %m6 = call i32 @lml_str_eq_ascii_icase(ptr %spec_or_null, ptr @s_tr_ma64)
  %ma1 = or i32 %m1, %m2
  %ma2 = or i32 %m3, %m4
  %ma3 = or i32 %m5, %m6
  %mab = or i32 %ma1, %ma2
  %mam = or i32 %mab, %ma3
  %is_ma = icmp ne i32 %mam, 0
  br i1 %is_ma, label %emit_ma64, label %bad_tgt
emit_ma64:
  %em1 = call i32 @lml_str_copy(ptr %out_os, i32 %os_cap, ptr @s_os_macos)
  %em2 = call i32 @lml_str_copy(ptr %out_arch, i32 %arch_cap, ptr @s_arch_arm64)
  %em3 = call i32 @lml_str_copy(ptr %out_triple, i32 %tr_cap, ptr @s_tr_ma64)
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

define internal i32 @cmd_help() nounwind {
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
  call void @cli_out(ptr @m_help_doc)
  call void @cli_out(ptr @m_help12)
  call void @cli_out(ptr @m_help13)
  ret i32 0
}

define internal i32 @cmd_version() nounwind {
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
; `lml init [name] [--windows]` (M5)
; ============================================================================

define internal i32 @cmd_init(ptr %args) nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %dir = alloca [1024 x i8], align 1
  %name = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %main_path = alloca [1024 x i8], align 1
  %test_path = alloca [1024 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %fbuf = alloca %struct.LmlByteBuf, align 8
  %n_cwd = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cwd_ok = icmp sgt i32 %n_cwd, 0
  br i1 %cwd_ok, label %parse_init, label %err_wr
parse_init:
  store i8 0, ptr %name, align 1

  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  br label %arg_loop
arg_loop:
  %i = phi i32 [ 2, %parse_init ], [ %i1, %arg_next ]
  %is_win_gui = phi i32 [ 0, %parse_init ], [ %is_win_n, %arg_next ]
  %has_nm = phi i32 [ 0, %parse_init ], [ %has_nm_n, %arg_next ]
  %end = icmp sge i32 %i, %argc
  br i1 %end, label %prep_dir, label %arg_rd
arg_rd:
  %a = call ptr @lml_str_list_get(ptr %args, i32 %i)
  %ew = call i32 @lml_str_eq(ptr %a, ptr @f_windows)
  %bw = icmp ne i32 %ew, 0
  br i1 %bw, label %set_win, label %chk_flag
set_win:
  br label %arg_next
chk_flag:
  %ac0 = load i8, ptr %a, align 1
  %is_fl = icmp eq i8 %ac0, 45
  br i1 %is_fl, label %err_opt, label %chk_dup_nm
err_opt:
  call void @cli_err(ptr @m_err_opt)
  call void @cli_err(ptr %a)
  call void @cli_err(ptr @m_nl)
  ret i32 1
chk_dup_nm:
  %dup_nm = icmp ne i32 %has_nm, 0
  br i1 %dup_nm, label %err_extra, label %chk_valid_nm
err_extra:
  call void @cli_err(ptr @m_err_xarg)
  call void @cli_err(ptr %a)
  call void @cli_err(ptr @m_nl)
  ret i32 1
chk_valid_nm:
  %vn = call i32 @cli_validate_proj_name(ptr %a)
  %valid_name = icmp ne i32 %vn, 0
  %arg_len = call i32 @lml_str_len(ptr %a)
  %fits_name = icmp ult i32 %arg_len, 128
  %vn_ok = and i1 %valid_name, %fits_name
  br i1 %vn_ok, label %set_nm, label %err_bad_nm
err_bad_nm:
  call void @cli_err(ptr @m_err_pname)
  call void @cli_err(ptr %a)
  call void @cli_err(ptr @m_nl)
  ret i32 1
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
  %j_dir = call i32 @cli_join_confined(ptr %cwd, ptr %name, ptr %dir, i32 1024)
  %j_dir_ok = icmp ne i32 %j_dir, 0
  br i1 %j_dir_ok, label %chk_man, label %err_wr
cur_dir:
  %cc = call i32 @lml_str_copy(ptr %dir, i32 1024, ptr %cwd)
  call void @cli_path_basename(ptr %cwd, ptr %name, i32 1024)
  %len = call i32 @lml_str_len(ptr %name)
  %fits = icmp ult i32 %len, 128
  %valid = call i32 @cli_validate_proj_name(ptr %name)
  %good = icmp ne i32 %valid, 0
  %accept = and i1 %fits, %good
  br i1 %accept, label %chk_man, label %bad_default
bad_default:
  call void @cli_err(ptr @m_err_pname)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @m_nl)
  ret i32 1
chk_man:
  %j_man = call i32 @cli_join_confined(ptr %dir, ptr @s_lml_json, ptr %man_path, i32 1024)
  %j_main = call i32 @cli_join_confined(ptr %dir, ptr @s_src_main, ptr %main_path, i32 1024)
  %j_test = call i32 @cli_join_confined(ptr %dir, ptr @s_test_main, ptr %test_path, i32 1024)
  %joined = and i32 %j_man, %j_main
  %joined_all = and i32 %joined, %j_test
  %paths_ok = icmp ne i32 %joined_all, 0
  br i1 %paths_ok, label %preflight, label %err_wr
preflight:
  %man_kind = call i32 @cli_path_kind_nofollow(ptr %man_path)
  %main_kind = call i32 @cli_path_kind_nofollow(ptr %main_path)
  %test_kind = call i32 @cli_path_kind_nofollow(ptr %test_path)
  %any = or i32 %man_kind, %main_kind
  %all = or i32 %any, %test_kind
  %absent = icmp eq i32 %all, 0
  br i1 %absent, label %write_files, label %err_exists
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
  %f21 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 21
  %c0 = call i32 @lml_str_copy(ptr %f0, i32 128, ptr %name)
  %c1 = call i32 @lml_str_copy(ptr %f1, i32 64, ptr @s_ver010)
  %p1 = call i32 @lml_str_list_push_dup(ptr %f8, ptr @s_src_main)
  %p2 = call i32 @lml_str_list_push_dup(ptr %f9, ptr @s_test_main)
  %p3 = call i32 @lml_str_list_push_dup(ptr %f10, ptr @s_src_main)

  %sources = and i32 %p1, %p2
  %lists = and i32 %sources, %p3
  %ready = icmp ne i32 %lists, 0
  br i1 %ready, label %init_host, label %fail_manifest
fail_manifest:
  call void @cli_manifest_free(ptr %m)
  br label %err_wr
init_host:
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
  br label %init_linux_tpl
init_linux_tpl:
  %harch = call ptr @cli_host_arch()
  %is_arm_i = call i32 @lml_str_eq_ascii_icase(ptr %harch, ptr @s_arch_arm64)
  %is_arm = icmp ne i32 %is_arm_i, 0
  %l_main = select i1 %is_arm, ptr @tpl_la64_main, ptr @tpl_lx64_main
  %l_test = select i1 %is_arm, ptr @tpl_la64_test, ptr @tpl_lx64_test
  br label %emit_templates

init_macos:
  %cm_e = call i32 @lml_str_copy(ptr %f2, i32 64, ptr @s_ent_mac)
  br label %emit_templates

init_win:
  %sub_s = select i1 %gui_b, ptr @s_os_win, ptr @s_console
  %ent_s = select i1 %gui_b, ptr @s_ent_win, ptr @s_ent_con
  %c2 = call i32 @lml_str_copy(ptr %f2, i32 64, ptr %ent_s)
  %c3 = call i32 @lml_str_copy(ptr %f3, i32 32, ptr %sub_s)
  ; M5: Emit "winLibs" (field 21) regardless of host OS
  %p4 = call i32 @lml_str_list_push_dup(ptr %f21, ptr @s_k32)
  %win_ok = icmp ne i32 %p4, 0
  br i1 %win_ok, label %init_win_tpl, label %fail_manifest
init_win_tpl:
  %w_main = select i1 %gui_b, ptr @tpl_win_gui, ptr @tpl_win_con
  br label %emit_templates

emit_templates:
  %main_tpl = phi ptr [ %l_main, %init_linux_tpl ], [ @tpl_mac_main, %init_macos ], [ %w_main, %init_win_tpl ]
  %test_tpl = phi ptr [ %l_test, %init_linux_tpl ], [ @tpl_mac_test, %init_macos ], [ @tpl_win_test, %init_win_tpl ]

  call void @lml_buf_init(ptr %fbuf)
  %serialized = call i32 @cli_manifest_serialize(ptr %m, ptr %fbuf)
  call void @cli_manifest_free(ptr %m)
  %serialized_ok = icmp ne i32 %serialized, 0
  br i1 %serialized_ok, label %emit_main, label %fail_buf
emit_main:
  %ml = call i32 @lml_str_len(ptr %main_tpl)
  %w1 = call i32 @cli_write_file_excl(ptr %main_path, ptr %main_tpl, i32 %ml)
  %w1_ok = icmp ne i32 %w1, 0
  br i1 %w1_ok, label %emit_test, label %fail_buf
emit_test:
  %tl = call i32 @lml_str_len(ptr %test_tpl)
  %w2 = call i32 @cli_write_file_excl(ptr %test_path, ptr %test_tpl, i32 %tl)
  %w2_ok = icmp ne i32 %w2, 0
  br i1 %w2_ok, label %emit_manifest, label %undo_main
emit_manifest:
  %fd = load ptr, ptr %fbuf
  %flp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 1
  %fl = load i32, ptr %flp
  %w3 = call i32 @cli_write_file_excl(ptr %man_path, ptr %fd, i32 %fl)
  %w3_ok = icmp ne i32 %w3, 0
  br i1 %w3_ok, label %done_init, label %undo_test
undo_test:
  %dt = call i32 @cli_delete_file(ptr %test_path)
  br label %undo_main
undo_main:
  %dm = call i32 @cli_delete_file(ptr %main_path)
  br label %fail_buf
fail_buf:
  call void @lml_buf_free(ptr %fbuf)
  br label %err_wr
err_wr:
  call void @cli_err(ptr @m_err_write)
  ret i32 1

done_init:
  call void @lml_buf_free(ptr %fbuf)
  call void @cli_out(ptr @m_init_ok)
  call void @cli_out(ptr %name)
  call void @cli_out(ptr @m_nl)
  ret i32 0
}

; ============================================================================
; `lml add`, `lml remove`, `lml install` (C4 / M6)
; ============================================================================

define internal i32 @cmd_add(ptr %args) nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  br label %arg_loop

arg_loop:
  %i = phi i32 [ 2, %entry ], [ %i1, %arg_next ]
  %is_dev = phi i32 [ 0, %entry ], [ %dev_n, %arg_next ]
  %name = phi ptr [ null, %entry ], [ %name_n, %arg_next ]
  %spec = phi ptr [ null, %entry ], [ %spec_n, %arg_next ]
  %done_a = icmp sge i32 %i, %argc
  br i1 %done_a, label %chk_args, label %arg_rd
arg_rd:
  %a = call ptr @lml_str_list_get(ptr %args, i32 %i)
  %ed = call i32 @lml_str_eq(ptr %a, ptr @f_dev)
  %bd = icmp ne i32 %ed, 0
  br i1 %bd, label %set_dev, label %chk_fl
set_dev:
  br label %arg_next
chk_fl:
  %c0 = load i8, ptr %a, align 1
  %is_fl = icmp eq i8 %c0, 45
  br i1 %is_fl, label %err_opt, label %chk_pos1
err_opt:
  call void @cli_err(ptr @m_err_opt)
  call void @cli_err(ptr %a)
  call void @cli_err(ptr @m_nl)
  ret i32 1
chk_pos1:
  %no_nm = icmp eq ptr %name, null
  br i1 %no_nm, label %set_nm, label %chk_pos2
set_nm:
  br label %arg_next
chk_pos2:
  %no_sp = icmp eq ptr %spec, null
  br i1 %no_sp, label %set_sp, label %usage
set_sp:
  br label %arg_next
arg_next:
  %dev_n = phi i32 [ 1, %set_dev ], [ %is_dev, %set_nm ], [ %is_dev, %set_sp ]
  %name_n = phi ptr [ %name, %set_dev ], [ %a, %set_nm ], [ %name, %set_sp ]
  %spec_n = phi ptr [ %spec, %set_dev ], [ %spec, %set_nm ], [ %a, %set_sp ]
  %i1 = add i32 %i, 1
  br label %arg_loop

chk_args:
  %has_nm = icmp ne ptr %name, null
  %has_sp = icmp ne ptr %spec, null
  %both = and i1 %has_nm, %has_sp
  br i1 %both, label %load, label %usage
usage:
  call void @cli_err(ptr @m_err_add_u)
  ret i32 1

load:
  %nl = call i32 @lml_str_len(ptr %name)
  %nm1 = sub i32 %nl, 1
  %name_ok = icmp ult i32 %nm1, 127
  %sl = call i32 @lml_str_len(ptr %spec)
  %sm1 = sub i32 %sl, 1
  %spec_ok = icmp ult i32 %sm1, 511
  %inputs_ok = and i1 %name_ok, %spec_ok
  br i1 %inputs_ok, label %update, label %usage
update:
  %result = call i32 @change_dep(ptr %name, ptr %spec, i32 %is_dev)
  %ok = icmp ne i32 %result, 0
  br i1 %ok, label %done_ok, label %fail
fail:
  ret i32 1
done_ok:
  call void @cli_out(ptr @m_add_ok)
  call void @cli_out(ptr %name)
  call void @cli_out(ptr @m_sp)
  call void @cli_out(ptr %spec)
  call void @cli_out(ptr @m_nl)
  ret i32 0
}

define internal i32 @cmd_remove(ptr %args) nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  br label %arg_loop

arg_loop:
  %i = phi i32 [ 2, %entry ], [ %i1, %arg_next ]
  %is_dev = phi i32 [ 0, %entry ], [ %dev_n, %arg_next ]
  %name = phi ptr [ null, %entry ], [ %name_n, %arg_next ]
  %done_a = icmp sge i32 %i, %argc
  br i1 %done_a, label %chk_args, label %arg_rd
arg_rd:
  %a = call ptr @lml_str_list_get(ptr %args, i32 %i)
  %ed = call i32 @lml_str_eq(ptr %a, ptr @f_dev)
  %bd = icmp ne i32 %ed, 0
  br i1 %bd, label %set_dev, label %chk_fl
set_dev:
  br label %arg_next
chk_fl:
  %c0 = load i8, ptr %a, align 1
  %is_fl = icmp eq i8 %c0, 45
  br i1 %is_fl, label %err_opt, label %chk_pos
err_opt:
  call void @cli_err(ptr @m_err_opt)
  call void @cli_err(ptr %a)
  call void @cli_err(ptr @m_nl)
  ret i32 1
chk_pos:
  %no_nm = icmp eq ptr %name, null
  br i1 %no_nm, label %set_nm, label %usage
set_nm:
  br label %arg_next
arg_next:
  %dev_n = phi i32 [ 1, %set_dev ], [ %is_dev, %set_nm ]
  %name_n = phi ptr [ %name, %set_dev ], [ %a, %set_nm ]
  %i1 = add i32 %i, 1
  br label %arg_loop

chk_args:
  %has_nm = icmp ne ptr %name, null
  br i1 %has_nm, label %load, label %usage
usage:
  call void @cli_err(ptr @m_err_rm_u)
  ret i32 1

load:
  %nl = call i32 @lml_str_len(ptr %name)
  %nm1 = sub i32 %nl, 1
  %name_ok = icmp ult i32 %nm1, 127
  br i1 %name_ok, label %update, label %usage
update:
  %result = call i32 @change_dep(ptr %name, ptr null, i32 %is_dev)
  %ok = icmp ne i32 %result, 0
  br i1 %ok, label %done_ok, label %fail
fail:
  ret i32 1
done_ok:
  call void @cli_out(ptr @m_rm_ok)
  call void @cli_out(ptr %name)
  call void @cli_out(ptr @m_nl)
  ret i32 0
}

; A null spec selects removal. Keep the exact original bytes for rollback.
define internal i32 @change_dep(ptr %name, ptr %spec, i32 %is_dev) nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %lock_path = alloca [1024 x i8], align 1
  %m_base = alloca %struct.LmlManifest, align 8
  %m_res = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %original = alloca %struct.LmlByteBuf, align 8
  %json = alloca %struct.LmlByteBuf, align 8
  %lock = alloca %struct.LmlByteBuf, align 8
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cwd_ok = icmp sgt i32 %nc, 0
  br i1 %cwd_ok, label %have_cwd, label %bad_cwd
bad_cwd:
  call void @cli_err(ptr @m_input)
  ret i32 0
have_cwd:
  call void @lml_buf_init(ptr %original)
  call void @lml_buf_init(ptr %json)
  call void @lml_buf_init(ptr %lock)
  %jm = call i32 @confined_file(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %jl = call i32 @confined_file(ptr %cwd, ptr @s_lml_lock, ptr %lock_path, i32 1024)
  %both = and i32 %jm, %jl
  %paths_ok = icmp ne i32 %both, 0
  br i1 %paths_ok, label %read, label %bad_manifest
read:
  %rd = call i32 @cli_read_file(ptr %man_path, ptr %original)
  %rd_ok = icmp ne i32 %rd, 0
  br i1 %rd_ok, label %parse, label %bad_manifest
parse:
  %old_data = load ptr, ptr %original
  %old_lp = getelementptr %struct.LmlByteBuf, ptr %original, i64 0, i32 1
  %old_len = load i32, ptr %old_lp
  %ld = call i32 @cli_manifest_load_buf(ptr %old_data, i32 %old_len, ptr null, ptr null, ptr %m_base)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %mutate, label %bad_manifest
bad_manifest:
  call void @cli_err(ptr @m_err_man)
  br label %fail
mutate:
  %remove = icmp eq ptr %spec, null
  br i1 %remove, label %do_remove, label %do_add
do_remove:
  %rm = call i32 @cli_manifest_remove_dep(ptr %m_base, ptr %name, i32 %is_dev)
  %found = icmp ne i32 %rm, 0
  br i1 %found, label %serialize, label %not_found
not_found:
  call void @cli_err(ptr @m_err_notf)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m_base)
  br label %fail
do_add:
  %ad = call i32 @cli_manifest_add_dep(ptr %m_base, ptr %name, ptr %spec, i32 %is_dev)
  %added = icmp ne i32 %ad, 0
  br i1 %added, label %serialize, label %add_failed
add_failed:
  call void @cli_manifest_free(ptr %m_base)
  br label %write_error
serialize:
  %sm = call i32 @cli_manifest_serialize(ptr %m_base, ptr %json)
  call void @cli_manifest_free(ptr %m_base)
  %sm_ok = icmp ne i32 %sm, 0
  br i1 %sm_ok, label %reload, label %write_error
reload:
  ; Reapply targets to the edited top level before resolving or publishing.
  %data = load ptr, ptr %json
  %lp = getelementptr %struct.LmlByteBuf, ptr %json, i64 0, i32 1
  %len = load i32, ptr %lp
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %merged = call i32 @cli_manifest_load_buf(ptr %data, i32 %len, ptr %ho, ptr %ha, ptr %m_res)
  %merged_ok = icmp ne i32 %merged, 0
  br i1 %merged_ok, label %resolve, label %bad_manifest
resolve:
  %supported = call i32 @cli_pkg_supports_target(ptr %m_res, ptr %ho, ptr %ha)
  %compatible = icmp ne i32 %supported, 0
  br i1 %compatible, label %resolve_deps, label %unsupported
unsupported:
  call void @cli_err(ptr @m_err_plat)
  call void @cli_err(ptr %ho)
  call void @cli_err(ptr @m_dash)
  call void @cli_err(ptr %ha)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m_res)
  br label %fail
resolve_deps:
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m_res, ptr %ho, ptr %ha, i32 1, i32 0, ptr %res)
  call void @cli_manifest_free(ptr %m_res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %serialize_lock, label %fail
serialize_lock:
  %lk_p = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %sl = call i32 @cli_lock_serialize(ptr %lk_p, ptr %lock)
  call void @cli_resolved_free(ptr %res)
  %sl_ok = icmp ne i32 %sl, 0
  br i1 %sl_ok, label %write_json, label %write_error
write_json:
  %wj = call i32 @cli_write_file(ptr %man_path, ptr %data, i32 %len)
  %wj_ok = icmp ne i32 %wj, 0
  br i1 %wj_ok, label %write_lock, label %write_error
write_lock:
  %ldat = load ptr, ptr %lock
  %llp = getelementptr %struct.LmlByteBuf, ptr %lock, i64 0, i32 1
  %llen = load i32, ptr %llp
  %wl = call i32 @cli_write_file(ptr %lock_path, ptr %ldat, i32 %llen)
  %wl_ok = icmp ne i32 %wl, 0
  br i1 %wl_ok, label %cleanup, label %restore
restore:
  %rb = call i32 @cli_write_file(ptr %man_path, ptr %old_data, i32 %old_len)
  %rb_ok = icmp ne i32 %rb, 0
  br i1 %rb_ok, label %write_error, label %rollback_error
rollback_error:
  call void @cli_err(ptr @m_manifest_rb)
  br label %fail
write_error:
  call void @cli_err(ptr @m_err_write)
  br label %fail
fail:
  br label %cleanup
cleanup:
  %ok = phi i32 [ 0, %fail ], [ 1, %write_lock ]
  call void @lml_buf_free(ptr %lock)
  call void @lml_buf_free(ptr %json)
  call void @lml_buf_free(ptr %original)
  ret i32 %ok
}

define internal i32 @cmd_install(ptr %args) nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %lock_path = alloca [1024 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  br label %arg_loop

arg_loop:
  %i = phi i32 [ 2, %entry ], [ %i1, %arg_next ]
  %upd = phi i32 [ 0, %entry ], [ 1, %arg_next ]
  %done_a = icmp sge i32 %i, %argc
  br i1 %done_a, label %load, label %arg_rd
arg_rd:
  %a = call ptr @lml_str_list_get(ptr %args, i32 %i)
  %eu = call i32 @lml_str_eq(ptr %a, ptr @f_update)
  %bu = icmp ne i32 %eu, 0
  br i1 %bu, label %arg_next, label %err_opt
err_opt:
  call void @cli_err(ptr @m_err_opt)
  call void @cli_err(ptr %a)
  call void @cli_err(ptr @m_nl)
  ret i32 1
arg_next:
  %i1 = add i32 %i, 1
  br label %arg_loop

load:
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cwd_ok = icmp sgt i32 %nc, 0
  br i1 %cwd_ok, label %have_cwd, label %bad_cwd
bad_cwd:
  call void @cli_err(ptr @m_input)
  ret i32 1
have_cwd:
  %ji1 = call i32 @confined_file(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %ji2 = call i32 @confined_file(ptr %cwd, ptr @s_lml_lock, ptr %lock_path, i32 1024)
  %ji_ok = and i32 %ji1, %ji2
  %ji_good = icmp ne i32 %ji_ok, 0
  br i1 %ji_good, label %load_inst, label %no_man
load_inst:
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %ho, ptr %ha, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %resolve, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1
resolve:
  %supported = call i32 @cli_pkg_supports_target(ptr %m, ptr %ho, ptr %ha)
  %compatible = icmp ne i32 %supported, 0
  br i1 %compatible, label %resolve_deps, label %unsupported
unsupported:
  call void @cli_err(ptr @m_err_plat)
  call void @cli_err(ptr %ho)
  call void @cli_err(ptr @m_dash)
  call void @cli_err(ptr %ha)
  call void @cli_err(ptr @m_nl)
  br label %fail
resolve_deps:
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %ho, ptr %ha, i32 1, i32 %upd, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %save, label %fail
save:
  %lk_p = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %sl = call i32 @cli_lock_save(ptr %lock_path, ptr %lk_p)
  %sl_ok = icmp ne i32 %sl, 0
  br i1 %sl_ok, label %done_ok, label %fail_wr
fail_wr:
  call void @cli_err(ptr @m_err_write)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
done_ok:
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
; Shared Compile / Link / Zero-CRT Verification Engine (C2 / H2 / H3 / H8 / D1)
; ============================================================================

; Pushes `<pfx><val>` onto argv if val is non-null and non-empty.
define internal i32 @push_prefixed_arg(ptr %argv, ptr %pfx, ptr %val) nounwind {
entry:
  %buf = alloca [1088 x i8], align 1
  %is_null = icmp eq ptr %val, null
  br i1 %is_null, label %done, label %chk_emp
chk_emp:
  %c0 = load i8, ptr %val, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %done, label %emit
emit:
  %c1 = call i32 @lml_str_copy(ptr %buf, i32 1088, ptr %pfx)
  %c2 = call i32 @lml_str_append(ptr %buf, i32 1088, ptr %val)
  %p1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %buf)
  ret i32 %p1
done:
  ret i32 1
}

; Returns default parallel job count: clamp(lml_thread_affinity_cpu_count(), 1, 16).
define internal i32 @default_jobs() nounwind {
entry:
  %n = call i32 @lml_thread_affinity_cpu_count()
  %lo = icmp slt i32 %n, 1
  %n1 = select i1 %lo, i32 1, i32 %n
  %hi = icmp sgt i32 %n1, 16
  %res = select i1 %hi, i32 16, i32 %n1
  ret i32 %res
}

; Resolves CLI --profile or manifest "profile" (confined inside cwd).
; Writes resolved path (or "") to %out_prof. Returns 1 on ok, 0 on error (prints error).
define internal i32 @resolve_profile_path(ptr %cwd, ptr %cli_prof, ptr %man_prof, ptr %out_prof, i32 %cap) nounwind {
entry:
  store i8 0, ptr %out_prof, align 1
  %has_cli = icmp ne ptr %cli_prof, null
  br i1 %has_cli, label %use_cli, label %chk_man
use_cli:
  %cc0 = load i8, ptr %cli_prof, align 1
  %c_emp = icmp eq i8 %cc0, 0
  br i1 %c_emp, label %err_nf_cli, label %join_cli
join_cli:
  %jc = call i32 @cli_path_join(ptr %cwd, ptr %cli_prof, ptr %out_prof, i32 %cap)
  %jc_ok = icmp ne i32 %jc, 0
  br i1 %jc_ok, label %chk_exists, label %err_nf_cli
err_nf_cli:
  call void @cli_err(ptr @m_err_no_prof)
  call void @cli_err(ptr %cli_prof)
  call void @cli_err(ptr @m_nl)
  ret i32 0
chk_man:
  %has_mp = icmp ne ptr %man_prof, null
  br i1 %has_mp, label %chk_man0, label %ret1
chk_man0:
  %mc0 = load i8, ptr %man_prof, align 1
  %m_emp = icmp eq i8 %mc0, 0
  br i1 %m_emp, label %ret1, label %join_man
join_man:
  %jm = call i32 @cli_join_confined(ptr %cwd, ptr %man_prof, ptr %out_prof, i32 %cap)
  %jm_ok = icmp ne i32 %jm, 0
  br i1 %jm_ok, label %chk_exists, label %err_bad_man
err_bad_man:
  call void @cli_err(ptr @m_err_bad_prof)
  call void @cli_err(ptr %man_prof)
  call void @cli_err(ptr @m_nl)
  ret i32 0
chk_exists:
  %ex = call i32 @cli_file_exists(ptr %out_prof)
  %is_ex = icmp ne i32 %ex, 0
  br i1 %is_ex, label %ret1, label %err_nf_res
err_nf_res:
  call void @cli_err(ptr @m_err_no_prof)
  call void @cli_err(ptr %out_prof)
  call void @cli_err(ptr @m_nl)
  ret i32 0
ret1:
  ret i32 1
}

; Compares two LmlByteBuf buffers byte-for-byte. Returns 1 if identical, 0 otherwise.
define internal i32 @buf_eq(ptr %a, ptr %b) nounwind memory(read) {
entry:
  %alp = getelementptr %struct.LmlByteBuf, ptr %a, i64 0, i32 1
  %blp = getelementptr %struct.LmlByteBuf, ptr %b, i64 0, i32 1
  %alen = load i32, ptr %alp, align 4
  %blen = load i32, ptr %blp, align 4
  %ad = load ptr, ptr %a, align 8
  %bd = load ptr, ptr %b, align 8
  %equal = call i32 @lml_slice_eq(ptr %ad, i32 %alen, ptr %bd, i32 %blen, i32 0)
  ret i32 %equal
}

; Append a fixed-width digest of the bytes actually read. A missing input
; or allocation failure must never produce a usable partial cache key.
declare hidden i1 @cli_asm_reads_files(ptr, i32) nounwind memory(read)

define internal i32 @append_file_hash(ptr %buf, ptr %path) nounwind {
entry:
  %ok = call i32 @append_hash_checked(ptr %buf, ptr %path, ptr null)
  ret i32 %ok
}

; Inspect the exact source bytes we hash, without a second file read.
define internal i32 @append_hash_checked(ptr %buf, ptr %path, ptr %external) nounwind {
entry:
  %bytes = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %bytes)
  %read = call i32 @cli_read_file(ptr %path, ptr %bytes)
  %ok = icmp ne i32 %read, 0
  br i1 %ok, label %hash, label %cleanup
hash:
  %data = load ptr, ptr %bytes
  %lp = getelementptr %struct.LmlByteBuf, ptr %bytes, i64 0, i32 1
  %len = load i32, ptr %lp
  %source = icmp ne ptr %external, null
  br i1 %source, label %inspect, label %digest
inspect:
  %reads = call i1 @cli_asm_reads_files(ptr %data, i32 %len)
  store i1 %reads, ptr %external
  br label %digest
digest:
  %h = call i64 @cli_hash64(ptr %data, i32 %len)
  %push = call i32 @lml_buf_push_u64_hex16(ptr %buf, i64 %h)
  br label %cleanup
cleanup:
  %result = phi i32 [ 0, %entry ], [ %push, %digest ]
  call void @lml_buf_free(ptr %bytes)
  ret i32 %result
}

define internal i32 @stamp_push_line(ptr %buf, ptr %s) nounwind {
entry:
  %nn = icmp ne ptr %s, null
  br i1 %nn, label %push_s, label %push_nl
push_s:
  %p1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr %s)
  %ok = icmp ne i32 %p1, 0
  br i1 %ok, label %push_nl, label %fail
fail:
  ret i32 0
push_nl:
  %p2 = call i32 @lml_buf_push_u8(ptr %buf, i8 0)
  ret i32 %p2
}

define internal i32 @stamp_push_u32(ptr %buf, i32 %v) nounwind {
entry:
  %p1 = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %v)
  %p2 = call i32 @lml_buf_push_u8(ptr %buf, i8 10)
  %ok = and i32 %p1, %p2
  ret i32 %ok
}

define internal i32 @build_link_stamp(ptr %out_buf, ptr %clang_ver, ptr %use_lnk, ptr %tgt_triple, ptr %tgt_arch, i32 %os_k, i32 %eff_mode, i32 %eff_lto_thin, i32 %elf_mode, i32 %is_w, i32 %skip_crt, ptr %eff_cpu_s, ptr %eff_prof, ptr %use_ent, ptr %sdk_lib, ptr %use_res, ptr %out_path, ptr %bcs, ptr %rlibs) nounwind {
entry:
  %linker = call i32 @tool_fingerprint(ptr %use_lnk, ptr %out_buf, ptr null)
  %valid = icmp ne i32 %linker, 0
  br i1 %valid, label %header, label %fail
header:
  %h = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @s_stamp_hdr)
  %arg1 = call i32 @stamp_push_line(ptr %out_buf, ptr %clang_ver)
  %arg2 = call i32 @stamp_push_line(ptr %out_buf, ptr %use_lnk)
  %arg3 = call i32 @stamp_push_line(ptr %out_buf, ptr %tgt_triple)
  %arg4 = call i32 @stamp_push_line(ptr %out_buf, ptr %tgt_arch)
  %arg5 = call i32 @stamp_push_u32(ptr %out_buf, i32 %os_k)
  %arg6 = call i32 @stamp_push_u32(ptr %out_buf, i32 %eff_mode)
  %arg7 = call i32 @stamp_push_u32(ptr %out_buf, i32 %eff_lto_thin)
  %arg8 = call i32 @stamp_push_u32(ptr %out_buf, i32 %elf_mode)
  %arg9 = call i32 @stamp_push_u32(ptr %out_buf, i32 %is_w)
  %arg10 = call i32 @stamp_push_u32(ptr %out_buf, i32 %skip_crt)
  %arg11 = call i32 @stamp_push_line(ptr %out_buf, ptr %eff_cpu_s)
  %arg12 = call i32 @stamp_push_line(ptr %out_buf, ptr %eff_prof)
  %arg13 = call i32 @stamp_push_line(ptr %out_buf, ptr %use_ent)
  %arg14 = call i32 @stamp_push_line(ptr %out_buf, ptr %sdk_lib)
  %arg15 = call i32 @stamp_push_line(ptr %out_buf, ptr %use_res)
  %arg16 = call i32 @stamp_push_line(ptr %out_buf, ptr %out_path)
  %bh = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @s_st_bcs)
  %ok_arg1 = and i32 %h, %arg1
  %ok_arg2 = and i32 %ok_arg1, %arg2
  %ok_arg3 = and i32 %ok_arg2, %arg3
  %ok_arg4 = and i32 %ok_arg3, %arg4
  %ok_arg5 = and i32 %ok_arg4, %arg5
  %ok_arg6 = and i32 %ok_arg5, %arg6
  %ok_arg7 = and i32 %ok_arg6, %arg7
  %ok_arg8 = and i32 %ok_arg7, %arg8
  %ok_arg9 = and i32 %ok_arg8, %arg9
  %ok_arg10 = and i32 %ok_arg9, %arg10
  %ok_arg11 = and i32 %ok_arg10, %arg11
  %ok_arg12 = and i32 %ok_arg11, %arg12
  %ok_arg13 = and i32 %ok_arg12, %arg13
  %ok_arg14 = and i32 %ok_arg13, %arg14
  %ok_arg15 = and i32 %ok_arg14, %arg15
  %ok_arg16 = and i32 %ok_arg15, %arg16
  %ok_bh = and i32 %ok_arg16, %bh
  %check1 = icmp ne i32 %ok_bh, 0
  br i1 %check1, label %entry_ok1, label %fail
entry_ok1:
  %blp = getelementptr %struct.LmlStrList, ptr %bcs, i64 0, i32 1
  %bcnt = load i32, ptr %blp, align 4
  %has_b = icmp sgt i32 %bcnt, 0
  br i1 %has_b, label %bloop, label %libs_hdr
bloop:
  %bi = phi i32 [ 0, %entry_ok1 ], [ %bi1, %bloop_ok2 ]
  %bp = call ptr @lml_str_list_get(ptr %bcs, i32 %bi)
  %arg17 = call i32 @stamp_push_line(ptr %out_buf, ptr %bp)
  %check2 = icmp ne i32 %arg17, 0
  br i1 %check2, label %bloop_ok2, label %fail
bloop_ok2:
  %bi1 = add i32 %bi, 1
  %bmore = icmp slt i32 %bi1, %bcnt
  br i1 %bmore, label %bloop, label %libs_hdr
libs_hdr:
  %lh = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @s_st_libs)
  %check3 = icmp ne i32 %lh, 0
  br i1 %check3, label %libs_hdr_ok3, label %fail
libs_hdr_ok3:
  %llp = getelementptr %struct.LmlStrList, ptr %rlibs, i64 0, i32 1
  %lcnt = load i32, ptr %llp, align 4
  %has_l = icmp sgt i32 %lcnt, 0
  br i1 %has_l, label %lloop, label %done
lloop:
  %li = phi i32 [ 0, %libs_hdr_ok3 ], [ %li1, %lloop_ok4 ]
  %lp = call ptr @lml_str_list_get(ptr %rlibs, i32 %li)
  %arg18 = call i32 @stamp_push_line(ptr %out_buf, ptr %lp)
  %check4 = icmp ne i32 %arg18, 0
  br i1 %check4, label %lloop_ok4, label %fail
lloop_ok4:
  %li1 = add i32 %li, 1
  %lmore = icmp slt i32 %li1, %lcnt
  br i1 %lmore, label %lloop, label %done
done:
  ret i32 1
fail:
  ret i32 0
}

; Checks whether relink can be skipped: out_path exists, mtime >= max(man, lock, res, prof, all bcs),
; and <out_path>.link.stamp matches the inputs and binary digest byte-for-byte.
; Return -1 if the output cannot be hashed.
define internal i32 @can_skip_link(ptr %out_path, ptr %stamp_path, ptr %expected_stamp, ptr %man_path, ptr %lock_path, ptr %bcs, ptr %use_res, ptr %eff_prof) nounwind {
entry:
  %old_stamp = alloca %struct.LmlByteBuf, align 8
  %ex = call i32 @cli_file_exists(ptr %out_path)
  %is_ex = icmp ne i32 %ex, 0
  br i1 %is_ex, label %chk_out_mt, label %ret0
chk_out_mt:
  %tm_out = call i128 @cli_file_time_key(ptr %out_path)
  %has_out = icmp ne i128 %tm_out, 0
  br i1 %has_out, label %chk_man, label %ret0
chk_man:
  %tm_man = call i128 @cli_file_time_key(ptr %man_path)
  %has_man = icmp ne i128 %tm_man, 0
  %man_ok = icmp uge i128 %tm_out, %tm_man
  %m_ok = and i1 %has_man, %man_ok
  br i1 %m_ok, label %chk_lock, label %ret0
chk_lock:
  %tm_lk = call i128 @cli_file_time_key(ptr %lock_path)
  %has_lk = icmp ne i128 %tm_lk, 0
  br i1 %has_lk, label %chk_lock_mt, label %chk_res
chk_lock_mt:
  %lk_ok = icmp uge i128 %tm_out, %tm_lk
  br i1 %lk_ok, label %chk_res, label %ret0
chk_res:
  %has_res = icmp ne ptr %use_res, null
  br i1 %has_res, label %chk_res_mt, label %chk_prof
chk_res_mt:
  %tm_res = call i128 @cli_file_time_key(ptr %use_res)
  %res_nz = icmp ne i128 %tm_res, 0
  %res_ok = icmp uge i128 %tm_out, %tm_res
  %r_ok = and i1 %res_nz, %res_ok
  br i1 %r_ok, label %chk_prof, label %ret0
chk_prof:
  %has_pp = icmp ne ptr %eff_prof, null
  br i1 %has_pp, label %chk_prof0, label %chk_bcs
chk_prof0:
  %pc0 = load i8, ptr %eff_prof, align 1
  %has_p = icmp ne i8 %pc0, 0
  br i1 %has_p, label %chk_prof_mt, label %chk_bcs
chk_prof_mt:
  %tm_prof = call i128 @cli_file_time_key(ptr %eff_prof)
  %prof_nz = icmp ne i128 %tm_prof, 0
  %prof_ok = icmp uge i128 %tm_out, %tm_prof
  %p_ok = and i1 %prof_nz, %prof_ok
  br i1 %p_ok, label %chk_bcs, label %ret0
chk_bcs:
  %blp = getelementptr %struct.LmlStrList, ptr %bcs, i64 0, i32 1
  %bcnt = load i32, ptr %blp, align 4
  %any_b = icmp sgt i32 %bcnt, 0
  br i1 %any_b, label %bloop, label %chk_stamp
bloop:
  %bi = phi i32 [ 0, %chk_bcs ], [ %bi1, %bnext ]
  %bp = call ptr @lml_str_list_get(ptr %bcs, i32 %bi)
  %tm_bc = call i128 @cli_file_time_key(ptr %bp)
  %bc_nz = icmp ne i128 %tm_bc, 0
  %bc_ok = icmp uge i128 %tm_out, %tm_bc
  %b_ok = and i1 %bc_nz, %bc_ok
  br i1 %b_ok, label %bnext, label %ret0
bnext:
  %bi1 = add i32 %bi, 1
  %bmore = icmp slt i32 %bi1, %bcnt
  br i1 %bmore, label %bloop, label %chk_stamp
chk_stamp:
  call void @lml_buf_init(ptr %old_stamp)
  %rd = call i32 @cli_read_file(ptr %stamp_path, ptr %old_stamp)
  %rd_ok = icmp ne i32 %rd, 0
  br i1 %rd_ok, label %cmp_stamp, label %fail_stamp
cmp_stamp:
  ; Restore the input-only length on a miss. A fresh link hashes its own
  ; staged file before installation, never another writer's published file.
  %lenp = getelementptr %struct.LmlByteBuf, ptr %expected_stamp, i64 0, i32 1
  %base = load i32, ptr %lenp
  %digest = call i32 @append_file_hash(ptr %expected_stamp, ptr %out_path)
  %match = call i32 @buf_eq(ptr %old_stamp, ptr %expected_stamp)
  store i32 %base, ptr %lenp
  %digest_ok = icmp ne i32 %digest, 0
  %eq = select i1 %digest_ok, i32 %match, i32 -1
  call void @lml_buf_free(ptr %old_stamp)
  ret i32 %eq
fail_stamp:
  call void @lml_buf_free(ptr %old_stamp)
  br label %ret0
ret0:
  ret i32 0
}

; Builds clang compile argv for one .ll source -> .bc/.o object.
define internal i32 @push_cc_argv(ptr %argv, ptr %clang_exe, ptr %target_triple, ptr %target_arch, ptr %cpu_opt, ptr %opt_fl, i32 %is_dbg, i32 %lto_thin, ptr %profile_path, ptr %src, ptr %bc_path) nounwind {
entry:
  %a0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %clang_exe)
  %a1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_target)
  %a2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %target_triple)
  %arg1 = call i32 @push_cpu_argv(ptr %argv, ptr %target_arch, ptr %cpu_opt)
  %a3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %opt_fl)
  %ok_a1 = and i32 %a0, %a1
  %ok_a2 = and i32 %ok_a1, %a2
  %ok_arg1 = and i32 %ok_a2, %arg1
  %ok_a3 = and i32 %ok_arg1, %a3
  %check1 = icmp ne i32 %ok_a3, 0
  br i1 %check1, label %entry_ok1, label %fail
entry_ok1:
  %dbg_b = icmp ne i32 %is_dbg, 0
  br i1 %dbg_b, label %cc_prof, label %cc_lto
cc_lto:
  %thin_b = icmp ne i32 %lto_thin, 0
  %lto_fl = select i1 %thin_b, ptr @av_flto_thin, ptr @av_flto
  %a4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %lto_fl)
  %check2 = icmp ne i32 %a4, 0
  br i1 %check2, label %cc_prof, label %fail
cc_prof:
  %arg2 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_prof_use, ptr %profile_path)
  %a5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_nosp)
  %a6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wno)
  %a7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_c)
  %a8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %src)
  %a9 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_o)
  %a10 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %bc_path)
  %ok_a5 = and i32 %arg2, %a5
  %ok_a6 = and i32 %ok_a5, %a6
  %ok_a7 = and i32 %ok_a6, %a7
  %ok_a8 = and i32 %ok_a7, %a8
  %ok_a9 = and i32 %ok_a8, %a9
  %ok_a10 = and i32 %ok_a9, %a10
  %check3 = icmp ne i32 %ok_a10, 0
  br i1 %check3, label %cc_prof_ok3, label %fail
cc_prof_ok3:
  ret i32 1
fail:
  ret i32 0
}

; Pushes `-march=<cpu>` (x86_64) or `-mcpu=<cpu>` (aarch64) as a single argv token.
define internal i32 @push_cpu_argv(ptr %argv, ptr %target_arch, ptr %cpu_opt) nounwind {
entry:
  %buf = alloca [128 x i8], align 1
  %is_null = icmp eq ptr %cpu_opt, null
  br i1 %is_null, label %done, label %chk_empty
chk_empty:
  %c0 = load i8, ptr %cpu_opt, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %done, label %emit
emit:
  %is_arm_i = call i32 @lml_str_eq_ascii_icase(ptr %target_arch, ptr @s_arch_arm64)
  %is_arm = icmp ne i32 %is_arm_i, 0
  %pfx = select i1 %is_arm, ptr @av_mcpu, ptr @av_march
  %c1 = call i32 @lml_str_copy(ptr %buf, i32 128, ptr %pfx)
  %c2 = call i32 @lml_str_append(ptr %buf, i32 128, ptr %cpu_opt)
  %p1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %buf)
  ret i32 %p1
done:
  ret i32 1
}

; Hash the complete tool version, or Clang's expanded -### native CPU/features.
; Dry-run has no file inputs or outputs and writes its cc1 command to stderr.
define internal i32 @tool_fingerprint(ptr %tool, ptr %key, ptr %native_arch) nounwind {
entry:
  %argv = alloca %struct.LmlStrList, align 8
  %cap = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32
  call void @lml_str_list_init(ptr %argv)
  call void @lml_buf_init(ptr %cap)
  %a0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %tool)
  %check1 = icmp ne i32 %a0, 0
  br i1 %check1, label %entry_ok1, label %fail
entry_ok1:
  %dry = icmp ne ptr %native_arch, null
  br i1 %dry, label %cpu, label %version
version:
  %v = call i32 @lml_str_list_push_dup(ptr %argv, ptr @c_v2)
  %check2 = icmp ne i32 %v, 0
  br i1 %check2, label %run, label %fail
cpu:
  %a1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_dry)
  %a2 = call i32 @push_cpu_argv(ptr %argv, ptr %native_arch, ptr @s_cpu_native)
  %a3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_x)
  %a4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_ir)
  %a5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_c)
  %a6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_dash)
  %a7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_o)
  %a8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_dash)
  %ok_a2 = and i32 %a1, %a2
  %ok_a3 = and i32 %ok_a2, %a3
  %ok_a4 = and i32 %ok_a3, %a4
  %ok_a5 = and i32 %ok_a4, %a5
  %ok_a6 = and i32 %ok_a5, %a6
  %ok_a7 = and i32 %ok_a6, %a7
  %ok_a8 = and i32 %ok_a7, %a8
  %check3 = icmp ne i32 %ok_a8, 0
  br i1 %check3, label %run, label %fail
run:
  %rp = call i32 @cli_run_argv(ptr %argv, ptr null, ptr %cap, ptr %ec)
  %code = load i32, ptr %ec
  %lp = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 1
  %len = load i32, ptr %lp
  %ran = icmp ne i32 %rp, 0
  %success = icmp eq i32 %code, 0
  %has_output = icmp sgt i32 %len, 0
  %ok = and i1 %ran, %success
  %valid = and i1 %ok, %has_output
  br i1 %valid, label %digest, label %fail
digest:
  %data = load ptr, ptr %cap
  %hash = call i64 @cli_hash64(ptr %data, i32 %len)
  %p = call i32 @lml_buf_push_u64_hex16(ptr %key, i64 %hash)
  br label %cleanup
fail:
  br label %cleanup
cleanup:
  %result = phi i32 [ %p, %digest ], [ 0, %fail ]
  call void @lml_str_list_free(ptr %argv)
  call void @lml_buf_free(ptr %cap)
  ret i32 %result
}

; Compact fingerprint shared by every object and the link stamp.
define internal i32 @get_clang_version(ptr %clang, ptr %arch, ptr %cpu, i1 %mac, ptr %out) nounwind {
entry:
  %key = alloca %struct.LmlByteBuf, align 8
  %sdk = alloca [1024 x i8], align 1
  call void @lml_buf_init(ptr %key)
  %ver = call i32 @tool_fingerprint(ptr %clang, ptr %key, ptr null)
  %ver_ok = icmp ne i32 %ver, 0
  br i1 %ver_ok, label %native, label %fail
native:
  %nat = call i32 @lml_str_eq_ascii_icase(ptr %cpu, ptr @s_cpu_native)
  %is_nat = icmp ne i32 %nat, 0
  br i1 %is_nat, label %features, label %check_sdk
features:
  %feat = call i32 @tool_fingerprint(ptr %clang, ptr %key, ptr %arch)
  %feat_ok = icmp ne i32 %feat, 0
  br i1 %feat_ok, label %check_sdk, label %fail
check_sdk:
  br i1 %mac, label %sdkroot, label %done
sdkroot:
  %n = call i32 @cli_get_env(ptr @s_env_sdkroot, ptr %sdk, i32 1024)
  %h = call i64 @cli_hash64(ptr %sdk, i32 %n)
  %push = call i32 @lml_buf_push_u64_hex16(ptr %key, i64 %h)
  %push_ok = icmp ne i32 %push, 0
  br i1 %push_ok, label %done, label %fail
done:
  %data = load ptr, ptr %key
  %copied = call i32 @lml_str_copy(ptr %out, i32 256, ptr %data)
  call void @lml_buf_free(ptr %key)
  ret i32 1
fail:
  call void @lml_buf_free(ptr %key)
  ret i32 0
}

; Compiles .ll sources into content-keyed .bc (or .o for O0) objects (parallel when jobs > 1).
; Sets *out_recompiled to number of sources that required compilation. Returns 1 on success, 0 on failure.
define internal i32 @compile_sources(ptr %clang_exe, ptr %clang_ver, ptr %target_triple, ptr %target_arch, ptr %srcs, ptr %obj_dir, i32 %mode, ptr %cpu_opt, i32 %lto_thin, ptr %profile_path, i32 %jobs, i32 %rebuild, ptr %out_bcs, ptr %out_recompiled, ptr %bypass_cache) nounwind {
entry:
  %external = alloca i1, align 1
  %stem = alloca [128 x i8], align 1
  %san = alloca [64 x i8], align 1
  %rel_bc = alloca [256 x i8], align 1
  %key_buf = alloca %struct.LmlByteBuf, align 8
  %name_buf = alloca %struct.LmlByteBuf, align 8
  %bc_path = alloca [1024 x i8], align 1
  %tmp_path = alloca [1024 x i8], align 1
  %temps = alloca %struct.LmlStrList, align 8
  %profile_hash = alloca %struct.LmlByteBuf, align 8
  %todo_srcs = alloca %struct.LmlStrList, align 8
  %todo_bcs = alloca %struct.LmlStrList, align 8
  %argv = alloca %struct.LmlStrList, align 8
  %slot_pid = alloca [64 x i64], align 8
  %slot_idx = alloca [64 x i32], align 4
  %ec = alloca i32, align 4

  %forced = icmp ne i32 %rebuild, 0
  store i1 %forced, ptr %bypass_cache
  %has_rc = icmp ne ptr %out_recompiled, null
  br i1 %has_rc, label %z_rc, label %prep
z_rc:
  store i32 0, ptr %out_recompiled, align 4
  br label %prep
prep:
  %mk = call i32 @cli_mkdir_p(ptr %obj_dir)
  call void @lml_str_list_init(ptr %todo_srcs)
  call void @lml_str_list_init(ptr %todo_bcs)
  call void @lml_str_list_init(ptr %temps)
  call void @lml_buf_init(ptr %profile_hash)
  %pid = call i32 @lml_os_pid()
  %mk_ok = icmp ne i32 %mk, 0
  br i1 %mk_ok, label %options, label %fail_setup
fail_setup:
  call void @cli_err(ptr @m_err_path)
  br label %ret0_free
options:

  %is_dbg = icmp eq i32 %mode, 1
  %is_dbg_i = zext i1 %is_dbg to i32
  %is_tst = icmp eq i32 %mode, 2
  %is_o2 = icmp eq i32 %mode, 3
  %is_o3 = icmp eq i32 %mode, 4
  %of0 = select i1 %is_dbg, ptr @av_O0, ptr @av_Oz
  %of1 = select i1 %is_tst, ptr @av_O1, ptr %of0
  %of2 = select i1 %is_o2, ptr @av_O2, ptr %of1
  %opt_fl = select i1 %is_o3, ptr @av_O3, ptr %of2
  %thin_b = icmp ne i32 %lto_thin, 0
  %lto_act = select i1 %thin_b, ptr @av_flto_thin, ptr @av_flto
  %lto_s = select i1 %is_dbg, ptr @av_O0, ptr %lto_act

  %has_pp = icmp ne ptr %profile_path, null
  br i1 %has_pp, label %chk_prof0, label %prof_z
chk_prof0:
  %pc0 = load i8, ptr %profile_path, align 1
  %has_prof = icmp ne i8 %pc0, 0
  br i1 %has_prof, label %prof_mt, label %prof_z
prof_mt:
  %pmt = call i128 @cli_file_time_key(ptr %profile_path)
  %ph = call i32 @append_file_hash(ptr %profile_hash, ptr %profile_path)
  %ph_ok = icmp ne i32 %ph, 0
  br i1 %ph_ok, label %chk_cnt, label %fail_setup
prof_z:
  br label %chk_cnt

chk_cnt:
  %tm_prof = phi i128 [ %pmt, %prof_mt ], [ 0, %prof_z ]
  %lp = getelementptr %struct.LmlStrList, ptr %srcs, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %scan_loop, label %scan_done

scan_loop:
  %i = phi i32 [ 0, %chk_cnt ], [ %i1, %scan_next ]
  %src = call ptr @lml_str_list_get(ptr %srcs, i32 %i)
  call void @cli_path_stem(ptr %src, ptr %stem, i32 128)
  call void @cli_path_sanitize_id(ptr %stem, ptr %san, i32 64)

  ; Object paths carry source and profile content digests into the link stamp.
  call void @lml_buf_init(ptr %key_buf)
  %profile_data = load ptr, ptr %profile_hash
  %k0 = call i32 @stamp_push_line(ptr %key_buf, ptr @s_stamp_hdr)
  %k1 = call i32 @stamp_push_line(ptr %key_buf, ptr %src)
  %k2 = call i32 @stamp_push_line(ptr %key_buf, ptr %target_triple)
  %k3 = call i32 @stamp_push_line(ptr %key_buf, ptr %opt_fl)
  %k4 = call i32 @stamp_push_line(ptr %key_buf, ptr %cpu_opt)
  %k5 = call i32 @stamp_push_line(ptr %key_buf, ptr %lto_s)
  %k6 = call i32 @stamp_push_line(ptr %key_buf, ptr %profile_path)
  %k7 = call i32 @stamp_push_line(ptr %key_buf, ptr %profile_data)
  %k8 = call i32 @stamp_push_line(ptr %key_buf, ptr %clang_ver)
  %k9 = call i32 @append_hash_checked(ptr %key_buf, ptr %src, ptr %external)
  %ok_k1 = and i32 %k0, %k1
  %ok_k2 = and i32 %ok_k1, %k2
  %ok_k3 = and i32 %ok_k2, %k3
  %ok_k4 = and i32 %ok_k3, %k4
  %ok_k5 = and i32 %ok_k4, %k5
  %ok_k6 = and i32 %ok_k5, %k6
  %ok_k7 = and i32 %ok_k6, %k7
  %ok_k8 = and i32 %ok_k7, %k8
  %ok_k9 = and i32 %ok_k8, %k9
  %check1 = icmp ne i32 %ok_k9, 0
  br i1 %check1, label %scan_loop_ok1, label %fail_key
scan_loop_ok1:
  %kdp = getelementptr %struct.LmlByteBuf, ptr %key_buf, i64 0, i32 0
  %klp = getelementptr %struct.LmlByteBuf, ptr %key_buf, i64 0, i32 1
  %kdata = load ptr, ptr %kdp, align 8
  %klen = load i32, ptr %klp, align 4
  %hval = call i64 @cli_hash64(ptr %kdata, i32 %klen)
  call void @lml_buf_free(ptr %key_buf)

  call void @lml_buf_init(ptr %name_buf)
  %p1 = call i32 @lml_buf_push_cstr(ptr %name_buf, ptr %san)
  %p2 = call i32 @lml_buf_push_cstr(ptr %name_buf, ptr @m_us)
  %p3 = call i32 @lml_buf_push_u64_hex16(ptr %name_buf, i64 %hval)
  %ok_p2 = and i32 %p1, %p2
  %ok_p3 = and i32 %ok_p2, %p3
  %check2 = icmp ne i32 %ok_p3, 0
  br i1 %check2, label %scan_loop_ok2, label %fail_name
scan_loop_ok2:
  %obj_ext = select i1 %is_dbg, ptr @s_ext_o, ptr @s_ext_bc
  %p4 = call i32 @lml_buf_push_cstr(ptr %name_buf, ptr %obj_ext)
  %check3 = icmp ne i32 %p4, 0
  br i1 %check3, label %scan_loop_ok3, label %fail_name
scan_loop_ok3:
  %ndp = getelementptr %struct.LmlByteBuf, ptr %name_buf, i64 0, i32 0
  %nstr = load ptr, ptr %ndp, align 8
  %cp_rel = call i32 @lml_str_copy(ptr %rel_bc, i32 256, ptr %nstr)
  call void @lml_buf_free(ptr %name_buf)
  %j_bc = call i32 @confined_file(ptr %obj_dir, ptr %rel_bc, ptr %bc_path, i32 1024)
  %j_bc_ok = icmp ne i32 %j_bc, 0
  br i1 %j_bc_ok, label %push_bc, label %fail_scan
push_bc:
  %ps = call i32 @lml_str_list_push_dup(ptr %out_bcs, ptr %bc_path)
  %check4 = icmp ne i32 %ps, 0
  br i1 %check4, label %push_bc_ok4, label %fail_scan
push_bc_ok4:
  ; Only this object needs to be recompiled. Thin LTO caches at link
  ; time are per invocation and do not account for assembler inputs.
  %uncached = load i1, ptr %external
  %previous = load i1, ptr %bypass_cache
  %bypass = or i1 %previous, %uncached
  store i1 %bypass, ptr %bypass_cache
  %force = or i1 %forced, %uncached
  br i1 %force, label %queue_cc, label %chk_mtime
chk_mtime:
  %tm_src = call i128 @cli_file_time_key(ptr %src)
  %tm_bc = call i128 @cli_file_time_key(ptr %bc_path)
  %has_src = icmp ne i128 %tm_src, 0
  %has_bc = icmp ne i128 %tm_bc, 0
  %fresh_s = icmp uge i128 %tm_bc, %tm_src
  %no_prof = icmp eq i128 %tm_prof, 0
  %fresh_p = icmp uge i128 %tm_bc, %tm_prof
  %prof_ok = or i1 %no_prof, %fresh_p
  %hb = and i1 %has_src, %has_bc
  %fsp = and i1 %fresh_s, %prof_ok
  %skip = and i1 %hb, %fsp
  br i1 %skip, label %scan_next, label %queue_cc
queue_cc:
  %temp_ok = call i32 @make_build_temp_path(ptr %bc_path, ptr @s_tmp_dot, i32 %pid, i32 %i, i32 0, ptr %tmp_path, i32 1024)
  %temp_ready = icmp ne i32 %temp_ok, 0
  br i1 %temp_ready, label %reserve_object, label %fail_scan
reserve_object:
  ; Claim the temporary leaf exclusively. Only claimed files enter cleanup.
  %claim = call i32 @cli_write_file_excl(ptr %tmp_path, ptr @s_dot, i32 0)
  %claimed = icmp ne i32 %claim, 0
  br i1 %claimed, label %enqueue, label %fail_scan
enqueue:
  %qt = call i32 @lml_str_list_push_dup(ptr %temps, ptr %tmp_path)
  %tracked = icmp ne i32 %qt, 0
  br i1 %tracked, label %queue_job, label %untracked
untracked:
  %discard = call i32 @cli_delete_file(ptr %tmp_path)
  br label %fail_scan
queue_job:
  %qs = call i32 @lml_str_list_push_dup(ptr %todo_srcs, ptr %src)
  %qb = call i32 @lml_str_list_push_dup(ptr %todo_bcs, ptr %bc_path)
  %q_ok = and i32 %qs, %qb
  %q_good = icmp ne i32 %q_ok, 0
  br i1 %q_good, label %scan_next, label %fail_scan
fail_key:
  call void @lml_buf_free(ptr %key_buf)
  br label %fail_scan
fail_name:
  call void @lml_buf_free(ptr %name_buf)
  br label %fail_scan
fail_scan:
  call void @cli_err(ptr @m_err_cc)
  call void @cli_err(ptr %src)
  call void @cli_err(ptr @m_nl)
  br label %ret0_free
scan_next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %cnt
  br i1 %more, label %scan_loop, label %scan_done

scan_done:
  %tlp = getelementptr %struct.LmlStrList, ptr %todo_srcs, i64 0, i32 1
  %todo_cnt = load i32, ptr %tlp, align 4
  br i1 %has_rc, label %store_rc, label %chk_todo
store_rc:
  store i32 %todo_cnt, ptr %out_recompiled, align 4
  br label %chk_todo
chk_todo:
  %any_todo = icmp sgt i32 %todo_cnt, 0
  br i1 %any_todo, label %choose_exec, label %ret1_free

choose_exec:
  %j_gt1 = icmp sgt i32 %jobs, 1
  %t_gt1 = icmp sgt i32 %todo_cnt, 1
  %use_par = and i1 %j_gt1, %t_gt1
  br i1 %use_par, label %par_init, label %ser_loop

; Serial fallback path (jobs == 1 or single file)
ser_loop:
  %si = phi i32 [ 0, %choose_exec ], [ %si1, %ser_next ]
  %ssrc = call ptr @lml_str_list_get(ptr %todo_srcs, i32 %si)
  %sbc = call ptr @lml_str_list_get(ptr %temps, i32 %si)
  call void @cli_out(ptr @m_cc_pfx)
  call void @cli_out(ptr %ssrc)
  call void @cli_out(ptr @m_nl)
  call void @lml_str_list_init(ptr %argv)
  %arg1 = call i32 @push_cc_argv(ptr %argv, ptr %clang_exe, ptr %target_triple, ptr %target_arch, ptr %cpu_opt, ptr %opt_fl, i32 %is_dbg_i, i32 %lto_thin, ptr %profile_path, ptr %ssrc, ptr %sbc)
  %check5 = icmp ne i32 %arg1, 0
  br i1 %check5, label %ser_loop_ok5, label %ser_args_fail
ser_loop_ok5:
  %rp = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %ecv = load i32, ptr %ec, align 4
  %ok1 = icmp ne i32 %rp, 0
  %ok2 = icmp eq i32 %ecv, 0
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %publish_serial, label %ser_fail
publish_serial:
  %dest = call ptr @lml_str_list_get(ptr %todo_bcs, i32 %si)
  %moved = call i32 @cli_move_file_replace(ptr %sbc, ptr %dest)
  %published = icmp ne i32 %moved, 0
  br i1 %published, label %ser_next, label %ser_fail
ser_args_fail:
  call void @lml_str_list_free(ptr %argv)
  br label %ser_fail
ser_fail:
  call void @cli_err(ptr @m_err_cc)
  call void @cli_err(ptr %ssrc)
  call void @cli_err(ptr @m_nl)
  br label %ret0_free
ser_next:
  %si1 = add i32 %si, 1
  %smore = icmp slt i32 %si1, %todo_cnt
  br i1 %smore, label %ser_loop, label %ret1_free

; Parallel job pool (up to min(jobs, todo_cnt, 64) concurrent clang processes via the native spawn/wait backend)
par_init:
  %j_lt_t = icmp slt i32 %jobs, %todo_cnt
  %ej0 = select i1 %j_lt_t, i32 %jobs, i32 %todo_cnt
  %ej_gt64 = icmp sgt i32 %ej0, 64
  %eff_jobs = select i1 %ej_gt64, i32 64, i32 %ej0
  br label %zero_slots
zero_slots:
  %zi = phi i32 [ 0, %par_init ], [ %zi1, %zero_slots ]
  %zi64 = zext i32 %zi to i64
  %zpp = getelementptr [64 x i64], ptr %slot_pid, i64 0, i64 %zi64
  store i64 0, ptr %zpp, align 8
  %zi1 = add i32 %zi, 1
  %zmore = icmp slt i32 %zi1, %eff_jobs
  br i1 %zmore, label %zero_slots, label %par_loop

par_loop:
  %next_k = phi i32 [ 0, %zero_slots ], [ %next_k_n, %par_iter_done ]
  %running = phi i32 [ 0, %zero_slots ], [ %running_n, %par_iter_done ]
  %failed = phi i32 [ 0, %zero_slots ], [ %failed_n, %par_iter_done ]
  %not_failed = icmp eq i32 %failed, 0
  %has_more_k = icmp slt i32 %next_k, %todo_cnt
  %want_launch = and i1 %not_failed, %has_more_k
  %any_run = icmp sgt i32 %running, 0
  %keep_going = or i1 %want_launch, %any_run
  br i1 %keep_going, label %par_step, label %par_finish

par_step:
  %has_slot = icmp slt i32 %running, %eff_jobs
  %do_spawn = and i1 %want_launch, %has_slot
  br i1 %do_spawn, label %find_slot, label %do_wait

find_slot:
  %fs = phi i32 [ 0, %par_step ], [ %fs1, %find_slot_next ]
  %fs64 = zext i32 %fs to i64
  %fsp_p = getelementptr [64 x i64], ptr %slot_pid, i64 0, i64 %fs64
  %fpid = load i64, ptr %fsp_p, align 8
  %is_free = icmp eq i64 %fpid, 0
  br i1 %is_free, label %spawn_in_slot, label %find_slot_next
find_slot_next:
  %fs1 = add i32 %fs, 1
  %fs_more = icmp slt i32 %fs1, %eff_jobs
  br i1 %fs_more, label %find_slot, label %do_wait

spawn_in_slot:
  %psrc = call ptr @lml_str_list_get(ptr %todo_srcs, i32 %next_k)
  %pbc = call ptr @lml_str_list_get(ptr %temps, i32 %next_k)
  call void @cli_out(ptr @m_cc_pfx)
  call void @cli_out(ptr %psrc)
  call void @cli_out(ptr @m_nl)
  call void @lml_str_list_init(ptr %argv)
  %arg2 = call i32 @push_cc_argv(ptr %argv, ptr %clang_exe, ptr %target_triple, ptr %target_arch, ptr %cpu_opt, ptr %opt_fl, i32 %is_dbg_i, i32 %lto_thin, ptr %profile_path, ptr %psrc, ptr %pbc)
  %check6 = icmp ne i32 %arg2, 0
  br i1 %check6, label %spawn_in_slot_ok6, label %spawn_args_fail
spawn_in_slot_ok6:
  %cpid = call i64 @cli_spawn_argv(ptr %argv, ptr null)
  call void @lml_str_list_free(ptr %argv)
  %sp_ok_p = icmp sgt i64 %cpid, 0
  br i1 %sp_ok_p, label %spawn_ok, label %spawn_err
spawn_ok:
  store i64 %cpid, ptr %fsp_p, align 8
  %fsi_p = getelementptr [64 x i32], ptr %slot_idx, i64 0, i64 %fs64
  store i32 %next_k, ptr %fsi_p, align 4
  %nk1 = add i32 %next_k, 1
  %rn1 = add i32 %running, 1
  br label %par_iter_done
spawn_args_fail:
  call void @lml_str_list_free(ptr %argv)
  br label %spawn_err
spawn_err:
  call void @cli_err(ptr @m_err_cc)
  call void @cli_err(ptr %psrc)
  call void @cli_err(ptr @m_nl)
  br label %par_iter_done

do_wait:
  %wpid = call i64 @cli_wait_any(ptr %slot_pid, i32 %eff_jobs, ptr %ec)
  %w_ok = icmp sgt i64 %wpid, 0
  br i1 %w_ok, label %match_slot, label %wait_err
wait_err:
  ; One failed token must not prevent waiting for the other compiler jobs.
  call void @cli_err(ptr @m_err_wait)
  br label %drain
drain:
  %di = phi i32 [ 0, %wait_err ], [ %di1, %drain_next ]
  %dpid = getelementptr i64, ptr %slot_pid, i32 %di
  %active = load i64, ptr %dpid, align 8
  %live = icmp ne i64 %active, 0
  br i1 %live, label %drain_one, label %drain_next
drain_one:
  %child = call i64 @cli_wait_any(ptr %dpid, i32 1, ptr %ec)
  store i64 0, ptr %dpid, align 8
  br label %drain_next
drain_next:
  %di1 = add i32 %di, 1
  %more_jobs = icmp slt i32 %di1, %eff_jobs
  br i1 %more_jobs, label %drain, label %ret0_free
match_slot:
  %ms = phi i32 [ 0, %do_wait ], [ %ms1, %match_slot_next ]
  %ms64 = zext i32 %ms to i64
  %msp = getelementptr [64 x i64], ptr %slot_pid, i64 0, i64 %ms64
  %mpid = load i64, ptr %msp, align 8
  %is_hit = icmp eq i64 %mpid, %wpid
  br i1 %is_hit, label %reap_slot, label %match_slot_next
match_slot_next:
  %ms1 = add i32 %ms, 1
  %ms_more = icmp slt i32 %ms1, %eff_jobs
  br i1 %ms_more, label %match_slot, label %par_iter_done
reap_slot:
  store i64 0, ptr %msp, align 8
  %msi_p = getelementptr [64 x i32], ptr %slot_idx, i64 0, i64 %ms64
  %midx = load i32, ptr %msi_p, align 4
  %rn_dec = sub i32 %running, 1
  %wec = load i32, ptr %ec, align 4
  %wec_ok = icmp eq i32 %wec, 0
  br i1 %wec_ok, label %publish_parallel, label %reap_fail
publish_parallel:
  %from = call ptr @lml_str_list_get(ptr %temps, i32 %midx)
  %to = call ptr @lml_str_list_get(ptr %todo_bcs, i32 %midx)
  %mv = call i32 @cli_move_file_replace(ptr %from, ptr %to)
  %mv_ok = icmp ne i32 %mv, 0
  br i1 %mv_ok, label %par_iter_done, label %reap_fail
reap_fail:
  %fsrc = call ptr @lml_str_list_get(ptr %todo_srcs, i32 %midx)
  call void @cli_err(ptr @m_err_cc)
  call void @cli_err(ptr %fsrc)
  call void @cli_err(ptr @m_nl)
  br label %par_iter_done

par_iter_done:
  %next_k_n = phi i32 [ %nk1, %spawn_ok ], [ %next_k, %spawn_err ], [ %next_k, %match_slot_next ], [ %next_k, %publish_parallel ], [ %next_k, %reap_fail ]
  %running_n = phi i32 [ %rn1, %spawn_ok ], [ %running, %spawn_err ], [ %running, %match_slot_next ], [ %rn_dec, %publish_parallel ], [ %rn_dec, %reap_fail ]
  %failed_n = phi i32 [ %failed, %spawn_ok ], [ 1, %spawn_err ], [ %failed, %match_slot_next ], [ %failed, %publish_parallel ], [ 1, %reap_fail ]
  br label %par_loop

par_finish:
  %par_ok = icmp eq i32 %failed, 0
  br i1 %par_ok, label %ret1_free, label %ret0_free
ret1_free:
  br label %cleanup
ret0_free:
  %lenp = getelementptr %struct.LmlStrList, ptr %temps, i64 0, i32 1
  %len = load i32, ptr %lenp
  br label %clean_loop
clean_loop:
  %n = phi i32 [ %len, %ret0_free ], [ %prev, %clean_file ]
  %done = icmp eq i32 %n, 0
  br i1 %done, label %cleanup, label %clean_file
clean_file:
  %prev = sub i32 %n, 1
  %path = call ptr @lml_str_list_get(ptr %temps, i32 %prev)
  %del = call i32 @cli_delete_file(ptr %path)
  br label %clean_loop
cleanup:
  %success = phi i32 [ 1, %ret1_free ], [ 0, %clean_loop ]
  call void @lml_buf_free(ptr %profile_hash)
  call void @lml_str_list_free(ptr %temps)
  call void @lml_str_list_free(ptr %todo_bcs)
  call void @lml_str_list_free(ptr %todo_srcs)
  ret i32 %success
}

; Both supported Linux ABIs use little-endian ELF64. Verify the entry is
; backed by file bytes in an executable PT_LOAD. Bound the complete table
; before indexing, and reject PT_INTERP even if the report omits a segment.
define internal i1 @valid_elf_entry(ptr %bytes) nounwind {
entry:
  %lp = getelementptr %struct.LmlByteBuf, ptr %bytes, i64 0, i32 1
  %len = load i32, ptr %lp
  %size = zext i32 %len to i64
  %header_ok = icmp sge i32 %len, 64
  br i1 %header_ok, label %header, label %fail
header:
  %data = load ptr, ptr %bytes
  %entry_ptr = getelementptr i8, ptr %data, i64 24
  %offset_ptr = getelementptr i8, ptr %data, i64 32
  %stride_ptr = getelementptr i8, ptr %data, i64 54
  %count_ptr = getelementptr i8, ptr %data, i64 56
  %addr = load i64, ptr %entry_ptr, align 1
  %offset = load i64, ptr %offset_ptr, align 1
  %stride = load i16, ptr %stride_ptr, align 1
  %count16 = load i16, ptr %count_ptr, align 1
  %count = zext i16 %count16 to i64
  %table_size = mul i64 %count, 56
  %has_entry = icmp ne i64 %addr, 0
  %stride_ok = icmp eq i16 %stride, 56
  %start_ok = icmp ult i64 %offset, %size
  %available = sub i64 %size, %offset
  %fits = icmp ule i64 %table_size, %available
  %range = and i1 %start_ok, %fits
  %layout = and i1 %stride_ok, %has_entry
  %valid = and i1 %range, %layout
  br i1 %valid, label %loop, label %fail
loop:
  %pos = phi i64 [ 0, %header ], [ %next, %segment ]
  %found = phi i1 [ false, %header ], [ %hit, %segment ]
  %done = icmp eq i64 %pos, %table_size
  br i1 %done, label %finish, label %read
read:
  %start = add i64 %offset, %pos
  %ph = getelementptr i8, ptr %data, i64 %start
  %type = load i32, ptr %ph, align 1
  %interp = icmp eq i32 %type, 3
  br i1 %interp, label %fail, label %segment
segment:
  %fp = getelementptr i8, ptr %ph, i64 4
  %op = getelementptr i8, ptr %ph, i64 8
  %vp = getelementptr i8, ptr %ph, i64 16
  %sp = getelementptr i8, ptr %ph, i64 32
  %mp = getelementptr i8, ptr %ph, i64 40
  %flags = load i32, ptr %fp, align 1
  %off = load i64, ptr %op, align 1
  %va = load i64, ptr %vp, align 1
  %filesz = load i64, ptr %sp, align 1
  %memsz = load i64, ptr %mp, align 1
  %loadable = icmp eq i32 %type, 1
  %executable = trunc i32 %flags to i1
  %code = and i1 %loadable, %executable
  %delta = sub i64 %addr, %va
  %inside = icmp ult i64 %delta, %filesz
  %mapped = icmp ule i64 %filesz, %memsz
  %in_code = and i1 %inside, %code
  %off_ok = icmp ult i64 %off, %size
  %remaining = sub i64 %size, %off
  %size_ok = icmp ule i64 %filesz, %remaining
  %on_disk = and i1 %off_ok, %size_ok
  %backed = and i1 %on_disk, %mapped
  %match = and i1 %in_code, %backed
  %hit = or i1 %found, %match
  %next = add i64 %pos, 56
  br label %loop
finish:
  ret i1 %found
fail:
  ret i1 false
}

; Parse stdout only. A checker diagnostic must never stand in for a report.
define internal i32 @verify_zero_crt(ptr %checker_exe, i32 %use_objdump_mac, ptr %bin_path, i32 %os_kind, i32 %has_libs) nounwind {
entry:
  %argv = alloca %struct.LmlStrList, align 8
  %image = alloca %struct.LmlByteBuf, align 8
  %cap = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  call void @lml_str_list_init(ptr %argv)
  call void @lml_buf_init(ptr %cap)
  %a0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %checker_exe)
  %check1 = icmp ne i32 %a0, 0
  br i1 %check1, label %entry_ok1, label %fail_args
entry_ok1:
  %is_l = icmp eq i32 %os_kind, 1
  %is_m = icmp eq i32 %os_kind, 2
  br i1 %is_l, label %push_elf, label %chk_m
chk_m:
  br i1 %is_m, label %push_mac, label %push_win
push_win:
  %aw = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_ro_coff)
  %check2 = icmp ne i32 %aw, 0
  br i1 %check2, label %push_bin, label %fail_args
push_elf:
  %fh = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_ro_file)
  %ph = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_ro_program)
  %ae = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_ro_need)
  %ok_ph = and i32 %fh, %ph
  %ok_ae = and i32 %ok_ph, %ae
  %check3 = icmp ne i32 %ok_ae, 0
  br i1 %check3, label %push_bin, label %fail_args
push_mac:
  %is_od = icmp ne i32 %use_objdump_mac, 0
  br i1 %is_od, label %push_od, label %push_ot
push_ot:
  %ao = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_otool_L)
  %check4 = icmp ne i32 %ao, 0
  br i1 %check4, label %push_bin, label %fail_args
push_od:
  %ad1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_od_macho)
  %ad2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_od_dylib)
  %ok_ad2 = and i32 %ad1, %ad2
  %check5 = icmp ne i32 %ok_ad2, 0
  br i1 %check5, label %push_bin, label %fail_args
push_bin:
  %ab = call i32 @lml_str_list_push_dup(ptr %argv, ptr %bin_path)
  %check6 = icmp ne i32 %ab, 0
  br i1 %check6, label %push_bin_ok6, label %fail_args
push_bin_ok6:
  %rp = call i32 @cli_run_argv_stdout(ptr %argv, ptr null, ptr %cap, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %ecv = load i32, ptr %ec, align 4
  %ok1 = icmp ne i32 %rp, 0
  %ok2 = icmp eq i32 %ecv, 0
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %parse_out, label %fail_run
fail_args:
  call void @lml_str_list_free(ptr %argv)
  br label %fail_run
fail_run:
  call void @cli_err(ptr @m_err_crt_run)
  call void @cli_err(ptr %checker_exe)
  call void @cli_err(ptr @m_nl)
  call void @lml_buf_free(ptr %cap)
  ret i32 0
parse_out:
  %dp = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %res = call i32 @cli_verify_zero_crt_output(ptr %data, i32 %len, i32 %os_kind, i32 %has_libs, i32 0)
  %parsed = icmp ne i32 %res, 0
  %check_headers = and i1 %parsed, %is_l
  br i1 %check_headers, label %elf_headers, label %finish
elf_headers:
  %fmt = call i32 @lml_str_find(ptr %data, ptr @s_elf_fmt)
  %typ = call i32 @lml_str_find(ptr %data, ptr @s_elf_type)
  %phdr = call i32 @lml_str_find(ptr %data, ptr @s_elf_ph)
  %load = call i32 @lml_str_find(ptr %data, ptr @s_elf_load)
  %file_fields = or i32 %fmt, %typ
  %program_fields = or i32 %phdr, %load
  %all_fields = or i32 %file_fields, %program_fields
  %complete = icmp sge i32 %all_fields, 0
  br i1 %complete, label %read_elf, label %bad_elf
read_elf:
  call void @lml_buf_init(ptr %image)
  %rd = call i32 @cli_read_file(ptr %bin_path, ptr %image)
  %read_ok = icmp ne i32 %rd, 0
  %valid_entry = call i1 @valid_elf_entry(ptr %image)
  call void @lml_buf_free(ptr %image)
  %valid = and i1 %read_ok, %valid_entry
  br i1 %valid, label %finish, label %bad_elf
bad_elf:
  call void @cli_err(ptr @m_bad_elf)
  call void @lml_buf_free(ptr %cap)
  ret i32 0
finish:
  call void @lml_buf_free(ptr %cap)
  ret i32 %res
}

; Finds tool %tool_name alongside %ref_exe first (matching toolchain version),
; then falls back to @cli_find_tool. Returns 1 if found, 0 otherwise.
define internal i32 @find_sibling_tool(ptr %ref_exe, ptr %tool_name, ptr %out_path, i32 %cap) nounwind {
entry:
  %dir = alloca [1024 x i8], align 1
  call void @cli_path_dirname(ptr %ref_exe, ptr %dir, i32 1024)
  %d0 = load i8, ptr %dir, align 1
  %has_d = icmp ne i8 %d0, 0
  br i1 %has_d, label %try_sib, label %fallback
try_sib:
  %jok = call i32 @cli_path_join(ptr %dir, ptr %tool_name, ptr %out_path, i32 %cap)
  %j_good = icmp ne i32 %jok, 0
  br i1 %j_good, label %chk_ex, label %fallback
chk_ex:
  %ex = call i32 @cli_file_exists(ptr %out_path)
  %is_ex = icmp ne i32 %ex, 0
  br i1 %is_ex, label %ret1, label %fallback
fallback:
  %ft = call i32 @cli_find_tool(ptr %tool_name, ptr %out_path, i32 %cap)
  ret i32 %ft
ret1:
  ret i32 1
}

; Check each directory before using it as a confinement root.
define internal i32 @confined_dir(ptr %dir, ptr %rel, ptr %out, i32 %cap) nounwind {
entry:
  %joined = call i32 @cli_join_confined(ptr %dir, ptr %rel, ptr %out, i32 %cap)
  %ok = icmp ne i32 %joined, 0
  br i1 %ok, label %check, label %fail
check:
  %kind = call i32 @cli_path_kind_nofollow(ptr %out)
  %missing = icmp eq i32 %kind, 0
  %directory = icmp eq i32 %kind, 2
  %valid = or i1 %missing, %directory
  %result = zext i1 %valid to i32
  ret i32 %result
fail:
  ret i32 0
}

; Only absent or regular files are valid generated file destinations.
define internal i32 @confined_file(ptr %dir, ptr %rel, ptr %out, i32 %cap) nounwind {
entry:
  %joined = call i32 @cli_join_confined(ptr %dir, ptr %rel, ptr %out, i32 %cap)
  %ok = icmp ne i32 %joined, 0
  br i1 %ok, label %check, label %fail
check:
  %kind = call i32 @cli_path_kind_nofollow(ptr %out)
  %valid = icmp ult i32 %kind, 2
  %result = zext i1 %valid to i32
  ret i32 %result
fail:
  ret i32 0
}

; All generated siblings use the already confined parent and a checked leaf.
define internal i32 @confined_sibling(ptr %path, ptr %suffix, ptr %out, i32 %cap, i1 %fresh) nounwind {
entry:
  %dir = alloca [1024 x i8], align 1
  %leaf = alloca [1088 x i8], align 1
  %digest = alloca %struct.LmlByteBuf, align 8
  call void @cli_path_dirname(ptr %path, ptr %dir, i32 1024)
  call void @cli_path_basename(ptr %path, ptr %leaf, i32 1088)
  %n = call i32 @lml_str_append(ptr %leaf, i32 1088, ptr %suffix)
  ; Reserve room below the 255-byte component limit for the linker's own
  ; temporary suffix. Only shorten generated names, never the destination.
  %long = icmp ugt i32 %n, 224
  br i1 %long, label %check_previous, label %validate
check_previous:
  ; Windows startup looks up the previous executable by its exact name.
  %prev = call i32 @lml_str_eq(ptr %suffix, ptr @s_previous_image)
  %fixed = icmp ne i32 %prev, 0
  br i1 %fixed, label %validate, label %compact
compact:
  %hash = call i64 @cli_hash64(ptr %leaf, i32 %n)
  call void @lml_buf_init(ptr %digest)
  %hex = call i32 @lml_buf_push_u64_hex16(ptr %digest, i64 %hash)
  %written = icmp ne i32 %hex, 0
  br i1 %written, label %short_name, label %fail
fail:
  call void @lml_buf_free(ptr %digest)
  ret i32 0
short_name:
  %digits = load ptr, ptr %digest, align 8
  call i32 @lml_str_copy(ptr %leaf, i32 1088, ptr @s_short_leaf)
  call i32 @lml_str_append(ptr %leaf, i32 1088, ptr %digits)
  call i32 @lml_str_append(ptr %leaf, i32 1088, ptr %suffix)
  call void @lml_buf_free(ptr %digest)
  br label %validate
validate:
  %ok = call i32 @confined_file(ptr %dir, ptr %leaf, ptr %out, i32 %cap)
  %valid = icmp ne i32 %ok, 0
  %check = and i1 %valid, %fresh
  br i1 %check, label %absent, label %done
absent:
  %kind = call i32 @cli_path_kind_nofollow(ptr %out)
  %free = icmp eq i32 %kind, 0
  %result = zext i1 %free to i32
  ret i32 %result
done:
  ret i32 %ok
}

; Construct an unused sibling named <base><suffix><pid>.<seq>[.exe].
define internal i32 @make_build_temp_path(ptr %base_path, ptr %mid_sfx, i32 %pid, i32 %seq, i32 %add_exe, ptr %out_buf, i32 %cap) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %cap_ok = icmp sgt i32 %cap, 1
  br i1 %cap_ok, label %build, label %ret0
build:
  call void @lml_buf_init(ptr %buf)
  %a2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr %mid_sfx)
  %a3 = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %pid)
  %a4 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @s_dot)
  %a5 = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %seq)
  %b1 = and i32 %a2, %a3
  %b2 = and i32 %a4, %a5
  %ok0 = and i32 %b1, %b2
  %want_exe = icmp ne i32 %add_exe, 0
  br i1 %want_exe, label %push_exe, label %chk_ok
push_exe:
  %a6 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @s_ext_exe)
  br label %chk_ok
chk_ok:
  %ok_e = phi i32 [ 1, %build ], [ %a6, %push_exe ]
  %ok = and i32 %ok0, %ok_e
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %chk_fit, label %fail_free
chk_fit:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %ds = load ptr, ptr %dp, align 8
  %blen = load i32, ptr %lp, align 4
  %nn = icmp ne ptr %ds, null
  %fits = icmp slt i32 %blen, %cap
  %can = and i1 %nn, %fits
  br i1 %can, label %copy_it, label %fail_free
copy_it:
  %cp = call i32 @confined_sibling(ptr %base_path, ptr %ds, ptr %out_buf, i32 %cap, i1 true)
  call void @lml_buf_free(ptr %buf)
  ret i32 %cp
fail_free:
  call void @lml_buf_free(ptr %buf)
  br label %ret0
ret0:
  ret i32 0
}

; Clang accepts model+crc+nofp. LLVM backends take model and +crc,-fp
; separately. The CPU validator bounds input to 63 bytes.
define internal i32 @push_lto_cpu(ptr %argv, ptr %arch, ptr %cpu, ptr %model_flag, ptr %attr_flag) nounwind {
entry:
  %model = alloca [64 x i8], align 1
  %attrs = alloca [128 x i8], align 1
  %arm = call i32 @lml_str_eq_ascii_icase(ptr %arch, ptr @s_arch_arm64)
  %is_arm = icmp ne i32 %arm, 0
  %pos = call i32 @lml_str_find(ptr %cpu, ptr @s_plus)
  %has = icmp sge i32 %pos, 0
  %split = and i1 %is_arm, %has
  br i1 %split, label %separate, label %plain
plain:
  %result = call i32 @push_prefixed_arg(ptr %argv, ptr %model_flag, ptr %cpu)
  ret i32 %result
separate:
  %cap = add i32 %pos, 1
  %copied = call i32 @lml_str_copy(ptr %model, i32 %cap, ptr %cpu)
  %p = call i32 @push_prefixed_arg(ptr %argv, ptr %model_flag, ptr %model)
  %ok = icmp ne i32 %p, 0
  %first = getelementptr i8, ptr %cpu, i32 %cap
  br i1 %ok, label %feature, label %fail
feature:
  %start = phi ptr [ %first, %separate ], [ %next, %comma ]
  %dst = phi ptr [ %attrs, %separate ], [ %after_comma, %comma ]
  %no = call i32 @lml_str_starts_with(ptr %start, ptr @s_no)
  %neg = icmp ne i32 %no, 0
  %sign = select i1 %neg, i8 45, i8 43
  store i8 %sign, ptr %dst
  %skip = select i1 %neg, i32 2, i32 0
  %src0 = getelementptr i8, ptr %start, i32 %skip
  %dst0 = getelementptr i8, ptr %dst, i64 1
  br label %copy
copy:
  %src = phi ptr [ %src0, %feature ], [ %next, %advance ]
  %out = phi ptr [ %dst0, %feature ], [ %inc, %advance ]
  %c = load i8, ptr %src
  %next = getelementptr i8, ptr %src, i64 1
  %inc = getelementptr i8, ptr %out, i64 1
  switch i8 %c, label %advance [ i8 0, label %finish
                                  i8 43, label %comma ]
advance:
  store i8 %c, ptr %out
  br label %copy
comma:
  store i8 44, ptr %out
  %after_comma = getelementptr i8, ptr %out, i64 1
  br label %feature
finish:
  store i8 0, ptr %out
  %a = call i32 @push_prefixed_arg(ptr %argv, ptr %attr_flag, ptr %attrs)
  ret i32 %a
fail:
  ret i32 0
}

; Keep the normal path for small builds. UTF-8 byte length bounds the UTF-16
; word count. The reserved margin covers argv[0], quotes and the terminator.
; Use the same escaping as CreateProcess, without putting argv[0] in the file.
define internal i32 @run_coff_link(ptr %argv, ptr %staged, ptr %ec) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %path = alloca [1024 x i8], align 1
  %short = alloca %struct.LmlStrList, align 8
  call void @lml_buf_init(ptr %buf)
  %items = load ptr, ptr %argv, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %argv, i64 0, i32 1
  %n = load i32, ptr %lp, align 4
  %args = getelementptr ptr, ptr %items, i64 1
  %count = sub i32 %n, 1
  %ok = call i32 @lml_cli_quote_windows(i32 %count, ptr %args, ptr %buf)
  %valid = icmp ne i32 %ok, 0
  br i1 %valid, label %measure, label %error
measure:
  %sizep = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %size = load i32, ptr %sizep, align 4
  %fits = icmp ult i32 %size, 30000
  br i1 %fits, label %direct, label %name
direct:
  call void @lml_buf_free(ptr %buf)
  %rc = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  ret i32 %rc
name:
  ; The output is a unique staged sibling, never a manifest-controlled .rsp.
  %safe = call i32 @confined_sibling(ptr %staged, ptr @s_response, ptr %path, i32 1024, i1 true)
  %unused = icmp ne i32 %safe, 0
  br i1 %unused, label %create, label %error
create:
  %data = load ptr, ptr %buf, align 8
  %written = call i32 @cli_write_file_excl(ptr %path, ptr %data, i32 %size)
  %created = icmp ne i32 %written, 0
  br i1 %created, label %prepare, label %error
prepare:
  call void @lml_str_list_init(ptr %short)
  %exe = load ptr, ptr %items, align 8
  %prog = call i32 @lml_str_list_push_dup(ptr %short, ptr %exe)
  %rsp = call i32 @push_prefixed_arg(ptr %short, ptr @s_at_sign, ptr %path)
  %both = and i32 %prog, %rsp
  %ready = icmp ne i32 %both, 0
  br i1 %ready, label %run, label %remove
run:
  %result = call i32 @cli_run_argv(ptr %short, ptr null, ptr null, ptr %ec)
  br label %remove
remove:
  %launched = phi i32 [ %result, %run ], [ 0, %prepare ]
  call void @lml_str_list_free(ptr %short)
  %deleted = call i32 @cli_delete_file(ptr %path)
  %clean = icmp ne i32 %deleted, 0
  br i1 %clean, label %done, label %error
done:
  call void @lml_buf_free(ptr %buf)
  ret i32 %launched
error:
  call void @lml_buf_free(ptr %buf)
  call void @cli_err(ptr @m_response)
  ret i32 0
}

; Links bcs via lld-link (Windows x64/arm64), ld.lld / clang (Linux), or
; llvm-link -> clang -c -<opt> -> clang -nostdlib (macOS Full LTO, LML-H4) / clang -flto=thin (macOS ThinLTO).
; opt_mode: 0=Oz, 1=O0, 2=O1, 3=O2, 4=O3.
; elf_mode (Linux only): 0=ld.lld static, 1=clang static, 2=clang dynamic, |4 => -fuse-ld=lld.
define internal i32 @link_binary(ptr %lld_exe, ptr %target_triple, ptr %target_arch, ptr %sdk_lib_dir, ptr %bcs, ptr %res_path, ptr %libs, ptr %out_path, i32 %os_kind, i32 %is_windows_sub, ptr %entry_sym, i32 %opt_mode, ptr %cpu_opt, i32 %elf_mode, i32 %lto_thin, ptr %thin_cache_dir, ptr %profile_path) nounwind {
entry:
  %argv = alloca %struct.LmlStrList, align 8
  %tmp = alloca [1088 x i8], align 1
  %sdk_env = alloca [1024 x i8], align 1
  %ll_exe = alloca [512 x i8], align 1
  %comb_bc = alloca [1088 x i8], align 1
  %comb_o = alloca [1088 x i8], align 1
  %mac_used_comb = alloca i32, align 4
  %ec = alloca i32, align 4
  store i32 0, ptr %mac_used_comb, align 4
  store i8 0, ptr %comb_o, align 1
  call void @lml_str_list_init(ptr %argv)
  %is_rel = icmp ne i32 %opt_mode, 1
  %thin_req = icmp ne i32 %lto_thin, 0
  %is_thin = and i1 %is_rel, %thin_req
  %cache_enabled = icmp ne ptr %thin_cache_dir, null
  %cache_thin = and i1 %is_thin, %cache_enabled
  %is_l = icmp eq i32 %os_kind, 1
  %is_m = icmp eq i32 %os_kind, 2
  br i1 %is_m, label %mac_pre_lto, label %push_linker_exe

mac_pre_lto:
  ; LML-H4: On macOS with Full LTO bitcode inputs (opt_mode != O0, !ThinLTO), merge .bc via llvm-link
  ; and compile the single combined module at -Oz/-O1/-O2/-O3 to native Mach-O .o.
  %m_blp = getelementptr %struct.LmlStrList, ptr %bcs, i64 0, i32 1
  %m_bcnt = load i32, ptr %m_blp, align 4
  %m_has_bc = icmp sgt i32 %m_bcnt, 0
  %not_thin = xor i1 %is_thin, true
  %try_ll0 = and i1 %is_rel, %m_has_bc
  %try_ll = and i1 %try_ll0, %not_thin
  br i1 %try_ll, label %find_ll, label %push_linker_exe
find_ll:
  %fll = call i32 @find_sibling_tool(ptr %lld_exe, ptr @t_llvm_link, ptr %ll_exe, i32 512)
  %has_ll = icmp ne i32 %fll, 0
  br i1 %has_ll, label %run_llvm_link, label %push_linker_exe
run_llvm_link:
  %cb = call i32 @confined_sibling(ptr %out_path, ptr @s_comb_bc, ptr %comb_bc, i32 1088, i1 true)
  %co = call i32 @confined_sibling(ptr %out_path, ptr @s_comb_o, ptr %comb_o, i32 1088, i1 true)
  %confined = and i32 %cb, %co
  %ready = icmp ne i32 %confined, 0
  br i1 %ready, label %ll_args, label %fail
ll_args:
  store i32 1, ptr %mac_used_comb
  %ll0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %ll_exe)
  %ll1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_o)
  %ll2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %comb_bc)
  %ok_ll1 = and i32 %ll0, %ll1
  %ok_ll2 = and i32 %ok_ll1, %ll2
  %check1 = icmp ne i32 %ok_ll2, 0
  br i1 %check1, label %ll_bloop, label %args_fail
ll_bloop:
  %lbi = phi i32 [ 0, %ll_args ], [ %lbi1, %ll_bloop_ok2 ]
  %lbp = call ptr @lml_str_list_get(ptr %bcs, i32 %lbi)
  %lb_p = call i32 @lml_str_list_push_dup(ptr %argv, ptr %lbp)
  %check2 = icmp ne i32 %lb_p, 0
  br i1 %check2, label %ll_bloop_ok2, label %args_fail
ll_bloop_ok2:
  %lbi1 = add i32 %lbi, 1
  %lb_more = icmp slt i32 %lbi1, %m_bcnt
  br i1 %lb_more, label %ll_bloop, label %ll_exec
ll_exec:
  %rp_ll = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  call void @lml_str_list_init(ptr %argv)
  %ec_ll = load i32, ptr %ec, align 4
  %ll_ok1 = icmp ne i32 %rp_ll, 0
  %ll_ok2 = icmp eq i32 %ec_ll, 0
  %ll_ok = and i1 %ll_ok1, %ll_ok2
  br i1 %ll_ok, label %run_comb_cc, label %ll_fail
ll_fail:
  %del_cb0 = call i32 @cli_delete_file(ptr %comb_bc)
  br label %fail
run_comb_cc:
  %mc_o1 = icmp eq i32 %opt_mode, 2
  %mc_o2 = icmp eq i32 %opt_mode, 3
  %mc_o3 = icmp eq i32 %opt_mode, 4
  %mc_f0 = select i1 %mc_o1, ptr @av_O1, ptr @av_Oz
  %mc_f1 = select i1 %mc_o2, ptr @av_O2, ptr %mc_f0
  %mc_of = select i1 %mc_o3, ptr @av_O3, ptr %mc_f1
  %cc0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %lld_exe)
  %cc1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_target)
  %cc2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %target_triple)
  %arg1 = call i32 @push_cpu_argv(ptr %argv, ptr %target_arch, ptr %cpu_opt)
  %cc3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %mc_of)
  %arg2 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_prof_use, ptr %profile_path)
  %cc4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_nosp)
  %cc5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wno)
  %cc6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_c)
  %cc7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %comb_bc)
  %cc8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_o)
  %cc9 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %comb_o)
  %ok_cc1 = and i32 %cc0, %cc1
  %ok_cc2 = and i32 %ok_cc1, %cc2
  %ok_arg1 = and i32 %ok_cc2, %arg1
  %ok_cc3 = and i32 %ok_arg1, %cc3
  %ok_arg2 = and i32 %ok_cc3, %arg2
  %ok_cc4 = and i32 %ok_arg2, %cc4
  %ok_cc5 = and i32 %ok_cc4, %cc5
  %ok_cc6 = and i32 %ok_cc5, %cc6
  %ok_cc7 = and i32 %ok_cc6, %cc7
  %ok_cc8 = and i32 %ok_cc7, %cc8
  %ok_cc9 = and i32 %ok_cc8, %cc9
  %check3 = icmp ne i32 %ok_cc9, 0
  br i1 %check3, label %run_comb_cc_ok3, label %args_fail
run_comb_cc_ok3:
  %rp_cc = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  call void @lml_str_list_init(ptr %argv)
  %del_cb1 = call i32 @cli_delete_file(ptr %comb_bc)
  %ec_cc = load i32, ptr %ec, align 4
  %cc_ok1 = icmp ne i32 %rp_cc, 0
  %cc_ok2 = icmp eq i32 %ec_cc, 0
  %cc_ok = and i1 %cc_ok1, %cc_ok2
  br i1 %cc_ok, label %mac_comb_ready, label %comb_cc_fail
comb_cc_fail:
  %del_co0 = call i32 @cli_delete_file(ptr %comb_o)
  br label %fail
mac_comb_ready:
  store i32 1, ptr %mac_used_comb, align 4
  br label %push_linker_exe

push_linker_exe:
  %a0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %lld_exe)
  %check4 = icmp ne i32 %a0, 0
  br i1 %check4, label %push_linker_exe_ok4, label %args_fail
push_linker_exe_ok4:
  br i1 %is_l, label %elf_dispatch, label %chk_mac_fl
chk_mac_fl:
  br i1 %is_m, label %mac_flags, label %win_flags

elf_dispatch:
  %is_elf_lld = icmp eq i32 %elf_mode, 0
  br i1 %is_elf_lld, label %elf_flags, label %elf_clang_flags

elf_flags:
  %fatal = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_fatal)
  %ef1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_static)
  %ok_ef1 = and i32 %fatal, %ef1
  %check5 = icmp ne i32 %ok_ef1, 0
  br i1 %check5, label %elf_flags_ok5, label %args_fail
elf_flags_ok5:
  br i1 %is_rel, label %elf_add_opt, label %elf_tail
elf_add_opt:
  %ef2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_gc_sec)
  %ef3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_icf_safe)
  %ef4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_strip_all)
  %ef5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_z)
  %ef6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_nosep)
  %ef7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_bid_none)
  %ok_ef3 = and i32 %ef2, %ef3
  %ok_ef4 = and i32 %ok_ef3, %ef4
  %ok_ef5 = and i32 %ok_ef4, %ef5
  %ok_ef6 = and i32 %ok_ef5, %ef6
  %ok_ef7 = and i32 %ok_ef6, %ef7
  %check6 = icmp ne i32 %ok_ef7, 0
  br i1 %check6, label %elf_add_opt_ok6, label %args_fail
elf_add_opt_ok6:
  %el_o3 = icmp eq i32 %opt_mode, 4
  br i1 %el_o3, label %elf_add_lto3, label %elf_chk_lto2
elf_add_lto3:
  %ef_l3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_lto_o3)
  %check7 = icmp ne i32 %ef_l3, 0
  br i1 %check7, label %elf_lto_extra, label %args_fail
elf_chk_lto2:
  %el_o2 = icmp eq i32 %opt_mode, 3
  br i1 %el_o2, label %elf_add_lto2, label %elf_chk_lto1
elf_add_lto2:
  %ef_l2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_lto_o2)
  %check8 = icmp ne i32 %ef_l2, 0
  br i1 %check8, label %elf_lto_extra, label %args_fail
elf_chk_lto1:
  ; LML-L2: Pass --lto-O1 for opt_mode == 2 (O1)
  %el_o1 = icmp eq i32 %opt_mode, 2
  br i1 %el_o1, label %elf_add_lto1, label %elf_lto_extra
elf_add_lto1:
  %ef_l1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_lto_o1)
  %check9 = icmp ne i32 %ef_l1, 0
  br i1 %check9, label %elf_lto_extra, label %args_fail
elf_lto_extra:
  ; Direct ld.lld LTO target CPU, ThinLTO cache dir, and Sample-PGO profile
  %arg3 = call i32 @push_lto_cpu(ptr %argv, ptr %target_arch, ptr %cpu_opt, ptr @av_po_mcpu, ptr @av_po_attr)
  %arg4 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_po_sprof, ptr %profile_path)
  %ok_arg4 = and i32 %arg3, %arg4
  %check10 = icmp ne i32 %ok_arg4, 0
  br i1 %check10, label %elf_lto_extra_ok10, label %args_fail
elf_lto_extra_ok10:
  br i1 %cache_thin, label %elf_add_tcache, label %elf_tail
elf_add_tcache:
  %arg5 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_thin_cache, ptr %thin_cache_dir)
  %check11 = icmp ne i32 %arg5, 0
  br i1 %check11, label %elf_tail, label %args_fail
elf_tail:
  %ef8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_e)
  %ef9 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %entry_sym)
  %ef10 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_o)
  %ef11 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %out_path)
  %ok_ef9 = and i32 %ef8, %ef9
  %ok_ef10 = and i32 %ok_ef9, %ef10
  %ok_ef11 = and i32 %ok_ef10, %ef11
  %check12 = icmp ne i32 %ok_ef11, 0
  br i1 %check12, label %add_bcs, label %args_fail

elf_clang_flags:
  %fatal_cl = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_fatal)
  %ecf1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_target)
  %ecf2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %target_triple)
  %arg6 = call i32 @push_cpu_argv(ptr %argv, ptr %target_arch, ptr %cpu_opt)
  %ok_ecf1 = and i32 %fatal_cl, %ecf1
  %ok_ecf2 = and i32 %ok_ecf1, %ecf2
  %ok_arg6 = and i32 %ok_ecf2, %arg6
  %check13 = icmp ne i32 %ok_arg6, 0
  br i1 %check13, label %elf_clang_flags_ok13, label %args_fail
elf_clang_flags_ok13:
  %em_kind = and i32 %elf_mode, 3
  %em_lld_bit = and i32 %elf_mode, 4
  %use_flld = icmp ne i32 %em_lld_bit, 0
  br i1 %use_flld, label %elf_cl_add_lld, label %elf_cl_base
elf_cl_add_lld:
  %ecf_lld = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_fuse_lld)
  %check14 = icmp ne i32 %ecf_lld, 0
  br i1 %check14, label %elf_cl_base, label %args_fail
elf_cl_base:
  %is_edyn = icmp eq i32 %em_kind, 2
  br i1 %is_edyn, label %elf_cl_lto_chk, label %elf_cl_st_flags
elf_cl_st_flags:
  %ecs1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_nostdlib)
  %ecs2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_static)
  %ok_ecs2 = and i32 %ecs1, %ecs2
  %check15 = icmp ne i32 %ok_ecs2, 0
  br i1 %check15, label %elf_cl_lto_chk, label %args_fail
elf_cl_lto_chk:
  br i1 %is_rel, label %elf_cl_add_opt, label %elf_cl_ent_chk
elf_cl_add_opt:
  %ec_lto_fl = select i1 %is_thin, ptr @av_flto_thin, ptr @av_flto
  %eclto = call i32 @lml_str_list_push_dup(ptr %argv, ptr %ec_lto_fl)
  %check16 = icmp ne i32 %eclto, 0
  br i1 %check16, label %elf_cl_add_opt_ok16, label %args_fail
elf_cl_add_opt_ok16:
  %ec_is_o1 = icmp eq i32 %opt_mode, 2
  %ec_is_o2 = icmp eq i32 %opt_mode, 3
  %ec_is_o3 = icmp eq i32 %opt_mode, 4
  %ec_of0 = select i1 %ec_is_o1, ptr @av_O1, ptr @av_Oz
  %ec_of1 = select i1 %ec_is_o2, ptr @av_O2, ptr %ec_of0
  %ec_of = select i1 %ec_is_o3, ptr @av_O3, ptr %ec_of1
  %ecf4a = call i32 @lml_str_list_push_dup(ptr %argv, ptr %ec_of)
  %arg7 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_prof_use, ptr %profile_path)
  %ecf4b = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_gc)
  %ecf4c = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_s)
  %ecf4d = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_nosep)
  %ecf4e = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_bid)
  %ok_arg7 = and i32 %ecf4a, %arg7
  %ok_ecf4b = and i32 %ok_arg7, %ecf4b
  %ok_ecf4c = and i32 %ok_ecf4b, %ecf4c
  %ok_ecf4d = and i32 %ok_ecf4c, %ecf4d
  %ok_ecf4e = and i32 %ok_ecf4d, %ecf4e
  %check17 = icmp ne i32 %ok_ecf4e, 0
  br i1 %check17, label %elf_cl_add_opt_ok17, label %args_fail
elf_cl_add_opt_ok17:
  br i1 %use_flld, label %elf_cl_lld_opts, label %elf_cl_chk_dyn
elf_cl_lld_opts:
  %ecf_icf = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_icf)
  %check18 = icmp ne i32 %ecf_icf, 0
  br i1 %check18, label %elf_cl_lld_opts_ok18, label %args_fail
elf_cl_lld_opts_ok18:
  br i1 %cache_thin, label %elf_cl_lld_tcache, label %elf_cl_chk_dyn
elf_cl_lld_tcache:
  %xl = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_xlinker)
  %arg8 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_thin_cache, ptr %thin_cache_dir)
  %ok_arg8 = and i32 %xl, %arg8
  %check19 = icmp ne i32 %ok_arg8, 0
  br i1 %check19, label %elf_cl_chk_dyn, label %args_fail
elf_cl_chk_dyn:
  br i1 %is_edyn, label %elf_cl_dyn_gc_add, label %elf_cl_ent_chk
elf_cl_dyn_gc_add:
  %ecf4f = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_asneed)
  %ecf4g = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_packrel)
  %ok_ecf4g = and i32 %ecf4f, %ecf4g
  %check20 = icmp ne i32 %ok_ecf4g, 0
  br i1 %check20, label %elf_cl_ent_chk, label %args_fail
elf_cl_ent_chk:
  br i1 %is_edyn, label %elf_cl_dyn_ent, label %elf_cl_add_ent
elf_cl_dyn_ent:
  %ent_is_main = call i32 @lml_str_eq(ptr %entry_sym, ptr @s_ent_mac)
  %skip_ent = icmp ne i32 %ent_is_main, 0
  br i1 %skip_ent, label %elf_cl_out, label %elf_cl_add_ent
elf_cl_add_ent:
  %ce1 = call i32 @lml_str_copy(ptr %tmp, i32 1088, ptr @av_wl_e)
  %ce2 = call i32 @lml_str_append(ptr %tmp, i32 1088, ptr %entry_sym)
  %ecf5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %tmp)
  %check21 = icmp ne i32 %ecf5, 0
  br i1 %check21, label %elf_cl_out, label %args_fail
elf_cl_out:
  %ecf7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_o)
  %ecf8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %out_path)
  %ok_ecf8 = and i32 %ecf7, %ecf8
  %check22 = icmp ne i32 %ok_ecf8, 0
  br i1 %check22, label %add_bcs, label %args_fail

mac_flags:
  %mf1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_target)
  %mf2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %target_triple)
  %arg9 = call i32 @push_cpu_argv(ptr %argv, ptr %target_arch, ptr %cpu_opt)
  %ok_mf2 = and i32 %mf1, %mf2
  %ok_arg9 = and i32 %ok_mf2, %arg9
  %check23 = icmp ne i32 %ok_arg9, 0
  br i1 %check23, label %mac_flags_ok23, label %args_fail
mac_flags_ok23:
  %sdk_len = call i32 @cli_get_env(ptr @s_env_sdkroot, ptr %sdk_env, i32 1024)
  %has_sdk = icmp sgt i32 %sdk_len, 0
  br i1 %has_sdk, label %mac_add_sdk, label %mac_nostdlib
mac_add_sdk:
  %mf_sr1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_isysroot)
  %mf_sr2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %sdk_env)
  %ok_mf_sr2 = and i32 %mf_sr1, %mf_sr2
  %check24 = icmp ne i32 %ok_mf_sr2, 0
  br i1 %check24, label %mac_nostdlib, label %args_fail
mac_nostdlib:
  %mf3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_nostdlib)
  %check25 = icmp ne i32 %mf3, 0
  br i1 %check25, label %mac_nostdlib_ok25, label %args_fail
mac_nostdlib_ok25:
  br i1 %is_rel, label %mac_add_opt, label %mac_tail
mac_add_opt:
  %mf4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_wl_dead)
  %check26 = icmp ne i32 %mf4, 0
  br i1 %check26, label %mac_add_opt_ok26, label %args_fail
mac_add_opt_ok26:
  %used_cb0 = load i32, ptr %mac_used_comb, align 4
  %is_cb0 = icmp ne i32 %used_cb0, 0
  br i1 %is_cb0, label %mac_tail, label %mac_fb_opt
mac_fb_opt:
  ; ThinLTO or llvm-link fallback: pass opt level, -flto=thin, -cache_path_lto, and sample profile
  br i1 %is_thin, label %mac_add_thin, label %mac_add_full
mac_add_full:
  %mf_full = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_flto)
  %check27 = icmp ne i32 %mf_full, 0
  br i1 %check27, label %mac_fb_lvl, label %args_fail
mac_add_thin:
  %mf_th = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_flto_thin)
  %check28 = icmp ne i32 %mf_th, 0
  br i1 %check28, label %mac_add_thin_ok28, label %args_fail
mac_add_thin_ok28:
  %m_has_tc = icmp ne ptr %thin_cache_dir, null
  br i1 %m_has_tc, label %mac_chk_tc0, label %mac_fb_lvl
mac_chk_tc0:
  %m_tc0 = load i8, ptr %thin_cache_dir, align 1
  %m_tc_ok = icmp ne i8 %m_tc0, 0
  br i1 %m_tc_ok, label %mac_push_tc, label %mac_fb_lvl
mac_push_tc:
  %mf_xl1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_xlinker)
  %mf_mc = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_mac_cache)
  %mf_xl2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_xlinker)
  %mf_tcd = call i32 @lml_str_list_push_dup(ptr %argv, ptr %thin_cache_dir)
  %ok_mf_mc = and i32 %mf_xl1, %mf_mc
  %ok_mf_xl2 = and i32 %ok_mf_mc, %mf_xl2
  %ok_mf_tcd = and i32 %ok_mf_xl2, %mf_tcd
  %check29 = icmp ne i32 %ok_mf_tcd, 0
  br i1 %check29, label %mac_fb_lvl, label %args_fail
mac_fb_lvl:
  %mf_o1 = icmp eq i32 %opt_mode, 2
  %mf_o2 = icmp eq i32 %opt_mode, 3
  %mf_o3 = icmp eq i32 %opt_mode, 4
  %mf_f0 = select i1 %mf_o1, ptr @av_O1, ptr @av_Oz
  %mf_f1 = select i1 %mf_o2, ptr @av_O2, ptr %mf_f0
  %mf_of = select i1 %mf_o3, ptr @av_O3, ptr %mf_f1
  %mf_op = call i32 @lml_str_list_push_dup(ptr %argv, ptr %mf_of)
  %arg10 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_prof_use, ptr %profile_path)
  %ok_arg10 = and i32 %mf_op, %arg10
  %check30 = icmp ne i32 %ok_arg10, 0
  br i1 %check30, label %mac_tail, label %args_fail
mac_tail:
  ; LML-L2: Mach-O ABI always prepends one leading '_' to LLVM IR symbol names (@_start -> __start, @main -> _main)
  %me1 = call i32 @lml_str_copy(ptr %tmp, i32 1088, ptr @av_wl_eu)
  %me2 = call i32 @lml_str_append(ptr %tmp, i32 1088, ptr %entry_sym)
  %mf5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %tmp)
  %mf7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_o)
  %mf8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %out_path)
  %ok_mf7 = and i32 %mf5, %mf7
  %ok_mf8 = and i32 %ok_mf7, %mf8
  %check31 = icmp ne i32 %ok_mf8, 0
  br i1 %check31, label %add_bcs, label %args_fail

win_flags:
  %wf0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_nologo)
  %check32 = icmp ne i32 %wf0, 0
  br i1 %check32, label %win_flags_ok32, label %args_fail
win_flags_ok32:
  %is_arm_i = call i32 @lml_str_eq_ascii_icase(ptr %target_arch, ptr @s_arch_arm64)
  %is_arm = icmp ne i32 %is_arm_i, 0
  %w_mach = select i1 %is_arm, ptr @av_w_arm64, ptr @av_w_x64
  %wf1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %w_mach)
  %wf2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_nodef)
  %ok_wf2 = and i32 %wf1, %wf2
  %check33 = icmp ne i32 %ok_wf2, 0
  br i1 %check33, label %win_flags_ok33, label %args_fail
win_flags_ok33:
  %wo1 = call i32 @lml_str_copy(ptr %tmp, i32 1088, ptr @av_w_out)
  %wo2 = call i32 @lml_str_append(ptr %tmp, i32 1088, ptr %out_path)
  %wf3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %tmp)
  %check34 = icmp ne i32 %wf3, 0
  br i1 %check34, label %win_flags_ok34, label %args_fail
win_flags_ok34:
  %win_b = icmp ne i32 %is_windows_sub, 0
  %sub_fl = select i1 %win_b, ptr @av_w_sub_w, ptr @av_w_sub_c
  %wf4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %sub_fl)
  %check35 = icmp ne i32 %wf4, 0
  br i1 %check35, label %win_flags_ok35, label %args_fail
win_flags_ok35:
  %we1 = call i32 @lml_str_copy(ptr %tmp, i32 1088, ptr @av_w_entry)
  %we2 = call i32 @lml_str_append(ptr %tmp, i32 1088, ptr %entry_sym)
  %wf5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %tmp)
  %check36 = icmp ne i32 %wf5, 0
  br i1 %check36, label %win_flags_ok36, label %args_fail
win_flags_ok36:
  br i1 %is_rel, label %win_add_opt, label %win_chk_cpu
win_add_opt:
  %wf6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_ref)
  %wf7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_icf)
  %wf8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_tm)
  %wf9 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_merge)
  %ok_wf7 = and i32 %wf6, %wf7
  %ok_wf8 = and i32 %ok_wf7, %wf8
  %ok_wf9 = and i32 %ok_wf8, %wf9
  %check37 = icmp ne i32 %ok_wf9, 0
  br i1 %check37, label %win_add_opt_ok37, label %args_fail
win_add_opt_ok37:
  %wl_o3 = icmp eq i32 %opt_mode, 4
  br i1 %wl_o3, label %win_add_lto3, label %win_chk_lto2
win_add_lto3:
  %wf10 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_lto3)
  %check38 = icmp ne i32 %wf10, 0
  br i1 %check38, label %win_lto_extra, label %args_fail
win_chk_lto2:
  %wl_o2 = icmp eq i32 %opt_mode, 3
  br i1 %wl_o2, label %win_add_lto2, label %win_chk_lto1
win_add_lto2:
  %wf10b = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_lto2)
  %check39 = icmp ne i32 %wf10b, 0
  br i1 %check39, label %win_lto_extra, label %args_fail
win_chk_lto1:
  %wl_o1 = icmp eq i32 %opt_mode, 2
  br i1 %wl_o1, label %win_add_lto1, label %win_lto_extra
win_add_lto1:
  %wf10c = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_w_lto1)
  %check40 = icmp ne i32 %wf10c, 0
  br i1 %check40, label %win_lto_extra, label %args_fail
win_lto_extra:
  %arg11 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_w_sprof, ptr %profile_path)
  %check41 = icmp ne i32 %arg11, 0
  br i1 %check41, label %win_lto_extra_ok41, label %args_fail
win_lto_extra_ok41:
  br i1 %cache_thin, label %win_add_tcache, label %win_chk_cpu
win_add_tcache:
  %arg12 = call i32 @push_prefixed_arg(ptr %argv, ptr @av_w_ltocache, ptr %thin_cache_dir)
  %check42 = icmp ne i32 %arg12, 0
  br i1 %check42, label %win_chk_cpu, label %args_fail
win_chk_cpu:
  ; H3: Propagate target CPU into Windows LTO codegen via /mllvm:-mcpu=<cpu>
  %arg13 = call i32 @push_lto_cpu(ptr %argv, ptr %target_arch, ptr %cpu_opt, ptr @av_w_mcpu, ptr @av_w_attr)
  %check43 = icmp ne i32 %arg13, 0
  br i1 %check43, label %win_chk_cpu_ok43, label %args_fail
win_chk_cpu_ok43:
  %wl1 = call i32 @lml_str_copy(ptr %tmp, i32 1088, ptr @av_w_libpath)
  %wl2 = call i32 @lml_str_append(ptr %tmp, i32 1088, ptr %sdk_lib_dir)
  %wf11 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %tmp)
  %check44 = icmp ne i32 %wf11, 0
  br i1 %check44, label %add_bcs, label %args_fail

add_bcs:
  %used_cb = load i32, ptr %mac_used_comb, align 4
  %is_cb = icmp ne i32 %used_cb, 0
  br i1 %is_cb, label %push_comb_o, label %add_bcs_list
push_comb_o:
  %pc_o = call i32 @lml_str_list_push_dup(ptr %argv, ptr %comb_o)
  %check45 = icmp ne i32 %pc_o, 0
  br i1 %check45, label %chk_res, label %args_fail
add_bcs_list:
  %blp = getelementptr %struct.LmlStrList, ptr %bcs, i64 0, i32 1
  %bcnt = load i32, ptr %blp, align 4
  %has_b = icmp sgt i32 %bcnt, 0
  br i1 %has_b, label %bloop, label %chk_res
bloop:
  %bi = phi i32 [ 0, %add_bcs_list ], [ %bi1, %bloop_ok46 ]
  %bp = call ptr @lml_str_list_get(ptr %bcs, i32 %bi)
  %b1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %bp)
  %check46 = icmp ne i32 %b1, 0
  br i1 %check46, label %bloop_ok46, label %args_fail
bloop_ok46:
  %bi1 = add i32 %bi, 1
  %bmore = icmp slt i32 %bi1, %bcnt
  br i1 %bmore, label %bloop, label %chk_res

chk_res:
  %has_res = icmp ne ptr %res_path, null
  br i1 %has_res, label %add_res, label %add_mac_sys
add_res:
  %r1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %res_path)
  %check47 = icmp ne i32 %r1, 0
  br i1 %check47, label %add_mac_sys, label %args_fail

add_mac_sys:
  br i1 %is_m, label %push_lsys, label %add_libs
push_lsys:
  %ms1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_lsys)
  %check48 = icmp ne i32 %ms1, 0
  br i1 %check48, label %add_libs, label %args_fail

add_libs:
  %llp = getelementptr %struct.LmlStrList, ptr %libs, i64 0, i32 1
  %lcnt = load i32, ptr %llp, align 4
  %has_l = icmp sgt i32 %lcnt, 0
  br i1 %has_l, label %lloop, label %chk_k32_def
chk_k32_def:
  %is_win = icmp eq i32 %os_kind, 0
  %has_kernel = call i32 @lml_str_list_index_of(ptr %libs, ptr @s_k32, i32 1)
  %missing_kernel = icmp slt i32 %has_kernel, 0
  %need_kernel = and i1 %is_win, %missing_kernel
  br i1 %need_kernel, label %add_k32_def, label %run_lld
add_k32_def:
  %k1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @s_k32)
  %check49 = icmp ne i32 %k1, 0
  br i1 %check49, label %run_lld, label %args_fail
lloop:
  %li = phi i32 [ 0, %add_libs ], [ %li1, %lloop_ok50 ]
  %lp_s = call ptr @lml_str_list_get(ptr %libs, i32 %li)
  %l1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %lp_s)
  %check50 = icmp ne i32 %l1, 0
  br i1 %check50, label %lloop_ok50, label %args_fail
lloop_ok50:
  %li1 = add i32 %li, 1
  %lmore = icmp slt i32 %li1, %lcnt
  br i1 %lmore, label %lloop, label %chk_k32_def

run_lld:
  store i32 -1, ptr %ec, align 4
  %windows = icmp eq i32 %os_kind, 0
  br i1 %windows, label %coff, label %direct
coff:
  %win_link = call i32 @run_coff_link(ptr %argv, ptr %out_path, ptr %ec)
  br label %linked
direct:
  %posix_link = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  br label %linked
linked:
  %rp = phi i32 [ %win_link, %coff ], [ %posix_link, %direct ]
  call void @lml_str_list_free(ptr %argv)
  %used_cb_d = load i32, ptr %mac_used_comb, align 4
  %do_del_co = icmp ne i32 %used_cb_d, 0
  br i1 %do_del_co, label %del_comb_o, label %chk_lld_res
del_comb_o:
  %del_co1 = call i32 @cli_delete_file(ptr %comb_o)
  br label %chk_lld_res
chk_lld_res:
  %ecv = load i32, ptr %ec, align 4
  %ok1 = icmp ne i32 %rp, 0
  %ok2 = icmp eq i32 %ecv, 0
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %ret1, label %fail
args_fail:
  call void @lml_str_list_free(ptr %argv)
  %using_comb = load i32, ptr %mac_used_comb
  %cleanup_comb = icmp ne i32 %using_comb, 0
  br i1 %cleanup_comb, label %drop_comb, label %fail
drop_comb:
  %drop_bc = call i32 @cli_delete_file(ptr %comb_bc)
  %drop_o = call i32 @cli_delete_file(ptr %comb_o)
  br label %fail
fail:
  call void @cli_err(ptr @m_err_link)
  ret i32 0
ret1:
  ret i32 1
}

; RC files may reference arbitrary icons and headers. Recompile on every
; invocation into a private resource file, retained only through linking.
define internal i32 @compile_rc_if_needed(ptr %cwd, ptr %obj_dir, ptr %rc_field, ptr %rc_exe, ptr %out_res_full, ptr %out_has_res) nounwind {
entry:
  %rc_full = alloca [1024 x i8], align 1
  %res_base = alloca [1024 x i8], align 1
  %argv = alloca %struct.LmlStrList, align 8
  %ec = alloca i32, align 4
  store i32 0, ptr %out_has_res, align 4
  %rc0 = load i8, ptr %rc_field, align 1
  %has_rc = icmp ne i8 %rc0, 0
  br i1 %has_rc, label %chk_exe, label %ret1
chk_exe:
  %rce0 = load i8, ptr %rc_exe, align 1
  %has_rce = icmp ne i8 %rce0, 0
  br i1 %has_rce, label %run_rc, label %err_rc
err_bad_rc:
  call void @cli_err(ptr @m_err_bad_rc)
  call void @cli_err(ptr %rc_field)
  call void @cli_err(ptr @m_nl)
  ret i32 0
err_rc:
  call void @cli_err(ptr @m_err_rc)
  call void @cli_err(ptr %rc_field)
  call void @cli_err(ptr @m_nl)
  ret i32 0
run_rc:
  %rc_ok_c = call i32 @cli_join_confined(ptr %cwd, ptr %rc_field, ptr %rc_full, i32 1024)
  %rc_safe = icmp ne i32 %rc_ok_c, 0
  br i1 %rc_safe, label %join_res_out, label %err_bad_rc
join_res_out:
  %jr = call i32 @confined_file(ptr %obj_dir, ptr @s_res_name, ptr %res_base, i32 1024)
  %jr_good = icmp ne i32 %jr, 0
  br i1 %jr_good, label %temp_res, label %err_rc
temp_res:
  %pid = call i32 @lml_os_pid()
  %made = call i32 @make_build_temp_path(ptr %res_base, ptr @s_tmp_dot, i32 %pid, i32 0, i32 0, ptr %out_res_full, i32 1024)
  %valid = icmp ne i32 %made, 0
  br i1 %valid, label %do_rc_exec, label %err_rc
do_rc_exec:
  %mkdir = call i32 @cli_mkdir_p(ptr %obj_dir)
  %created = icmp ne i32 %mkdir, 0
  br i1 %created, label %rc_args, label %err_rc
rc_args:
  call void @cli_out(ptr @m_rc_pfx)
  call void @cli_out(ptr %rc_full)
  call void @cli_out(ptr @m_nl)
  call void @lml_str_list_init(ptr %argv)
  %a0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %rc_exe)
  %a1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_rc_nologo)
  %a2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @av_rc_fo)
  %a3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %out_res_full)
  %a4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %rc_full)
  %ok_a1 = and i32 %a0, %a1
  %ok_a2 = and i32 %ok_a1, %a2
  %ok_a3 = and i32 %ok_a2, %a3
  %ok_a4 = and i32 %ok_a3, %a4
  %check1 = icmp ne i32 %ok_a4, 0
  br i1 %check1, label %do_rc_exec_ok1, label %args_fail
do_rc_exec_ok1:
  %rpr = call i32 @cli_run_argv(ptr %argv, ptr %cwd, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %ecr = load i32, ptr %ec, align 4
  %rok1 = icmp ne i32 %rpr, 0
  %rok2 = icmp eq i32 %ecr, 0
  %rok = and i1 %rok1, %rok2
  br i1 %rok, label %ok_res, label %failed_rc
failed_rc:
  %del = call i32 @cli_delete_file(ptr %out_res_full)
  br label %err_rc
args_fail:
  call void @lml_str_list_free(ptr %argv)
  br label %err_rc
ok_res:
  store i32 1, ptr %out_has_res, align 4
  ret i32 1
ret1:
  ret i32 1
}

; ============================================================================
; `lml build` (C2 / H2 / H3 / H8 / M6 / L2 / XR-2)
; ============================================================================

define internal i32 @check_binary(ptr %tmp_out, i32 %os_k, i32 %rl_cnt, i1 %skip) nounwind {
entry:
  %ro_exe = alloca [512 x i8], align 1
  %is_mac_t = icmp eq i32 %os_k, 2
  br i1 %skip, label %pass, label %find_verifier
pass:
  ret i32 1
find_verifier:
  br i1 %is_mac_t, label %find_mac_chk, label %find_ro
find_mac_chk:
  %fot = call i32 @cli_find_tool(ptr @t_otool, ptr %ro_exe, i32 512)
  %has_ot = icmp ne i32 %fot, 0
  br i1 %has_ot, label %do_crt_chk, label %try_od
try_od:
  %fod = call i32 @cli_find_tool(ptr @t_objdump, ptr %ro_exe, i32 512)
  %has_od = icmp ne i32 %fod, 0
  br i1 %has_od, label %do_crt_chk, label %fail_no_verifier
find_ro:
  %fro = call i32 @cli_find_tool(ptr @t_readobj, ptr %ro_exe, i32 512)
  %has_ro = icmp ne i32 %fro, 0
  br i1 %has_ro, label %do_crt_chk, label %fail_no_verifier

fail_no_verifier:
  ; H2: Fail closed when verification tool is missing!
  %need_tn = select i1 %is_mac_t, ptr @t_otool_or_od, ptr @t_readobj
  call void @cli_err(ptr @m_err_crt_tool1)
  call void @cli_err(ptr %need_tn)
  call void @cli_err(ptr @m_err_crt_tool2)
  ret i32 0

do_crt_chk:
  %use_od = phi i32 [ 0, %find_mac_chk ], [ 1, %try_od ], [ 0, %find_ro ]
  %zc = call i32 @verify_zero_crt(ptr %ro_exe, i32 %use_od, ptr %tmp_out, i32 %os_k, i32 %rl_cnt)
  ret i32 %zc
}

define internal void @drop_resource(ptr %path, ptr %has) nounwind {
entry:
  %made = load i32, ptr %has
  %exists = icmp ne i32 %made, 0
  br i1 %exists, label %remove, label %done
remove:
  %del = call i32 @cli_delete_file(ptr %path)
  br label %done
done:
  ret void
}

; Convert native Windows CLI separators to the manifest relative-path syntax.
define internal void @normalize_cli_out(ptr %path) nounwind {
entry:
  %host = call ptr @cli_host_os()
  %kind = call i32 @os_kind_from_name(ptr %host)
  %win = icmp eq i32 %kind, 0
  br i1 %win, label %loop, label %done
loop:
  %p = phi ptr [ %path, %entry ], [ %next, %loop ]
  %c = load i8, ptr %p
  %backslash = icmp eq i8 %c, 92
  %norm = select i1 %backslash, i8 47, i8 %c
  store i8 %norm, ptr %p
  %next = getelementptr i8, ptr %p, i64 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %done, label %loop
done:
  ret void
}

; Keep diagnostics here; cli/options.ll only returns the failing word.
define internal i1 @read_options(ptr %args, i32 %command, ptr %opts) nounwind {
entry:
  %problem = alloca ptr, align 8
  %rc = call i32 @cli_parse_options(ptr %args, i32 %command, ptr %opts, ptr %problem)
  %ok = icmp eq i32 %rc, 0
  br i1 %ok, label %done, label %error
error:
  %missing = icmp eq i32 %rc, -2
  %bad_path = icmp eq i32 %rc, -4
  %message = select i1 %missing, ptr @m_err_mval, ptr @m_err_opt
  %prefix = select i1 %bad_path, ptr @m_err_bad_out, ptr %message
  %word = load ptr, ptr %problem, align 8
  call void @cli_err(ptr %prefix)
  call void @cli_err(ptr %word)
  call void @cli_err(ptr @m_nl)
  br label %done
done:
  ret i1 %ok
}

; Install only after validation and hashing. If a locked Windows image must
; move aside, every subsequent rename is no-replace: a second builder can
; claim the output in the meantime. Keep the original on rollback failure.
define internal i1 @install_binary(ptr %tmp_out, ptr %out_path, i32 %bpid, i32 %bseq1, i1 %is_win_t, i1 %self) nounwind {
entry:
  %old_out = alloca [1024 x i8], align 1
  %mv1 = call i32 @cli_move_file_replace(ptr %tmp_out, ptr %out_path)
  %mv1_ok = icmp ne i32 %mv1, 0
  br i1 %mv1_ok, label %done_built, label %try_self_swap
try_self_swap:
  ; Only a Windows host can have a locked running .exe. Never move a
  ; directory, a reparse point, or an existing recovery copy out of the way.
  %host = call ptr @cli_host_os()
  %host_kind = call i32 @os_kind_from_name(ptr %host)
  %on_windows = icmp eq i32 %host_kind, 0
  %can_swap = and i1 %on_windows, %is_win_t
  br i1 %can_swap, label %reserve, label %fail_mv
reserve:
  br i1 %self, label %previous, label %backup
previous:
  %prev = call i32 @confined_sibling(ptr %out_path, ptr @s_previous_image, ptr %old_out, i32 1024, i1 true)
  br label %check_old
backup:
  %bak = call i32 @make_build_temp_path(ptr %out_path, ptr @s_old_dot, i32 %bpid, i32 %bseq1, i32 0, ptr %old_out, i32 1024)
  br label %check_old
check_old:
  %mk_old = phi i32 [ %prev, %previous ], [ %bak, %backup ]
  %old_free = icmp ne i32 %mk_old, 0
  %old_kind = call i32 @cli_path_kind_nofollow(ptr %out_path)
  %regular = icmp eq i32 %old_kind, 1
  %safe_swap = and i1 %old_free, %regular
  br i1 %safe_swap, label %move_old, label %fail_mv
move_old:
  %mv_old = call i32 @cli_move_dir_atomic(ptr %out_path, ptr %old_out)
  %moved_old = icmp ne i32 %mv_old, 0
  br i1 %moved_old, label %swap, label %fail_mv
swap:
  %mv2 = call i32 @cli_move_dir_atomic(ptr %tmp_out, ptr %out_path)
  %mv2_ok = icmp ne i32 %mv2, 0
  br i1 %mv2_ok, label %drop_old, label %do_rollback
drop_old:
  %del_old = call i32 @cli_delete_file(ptr %old_out)
  %removed = icmp ne i32 %del_old, 0
  br i1 %removed, label %done_built, label %retry_later
retry_later:
  br i1 %self, label %remember, label %old_kept
remember:
  %marked = call i1 @cli_mark_previous(ptr %old_out)
  br i1 %marked, label %done_built, label %old_kept
old_kept:
  call void @cli_err(ptr @m_old_kept)
  call void @cli_err(ptr %old_out)
  call void @cli_err(ptr @m_nl)
  br label %done_built
do_rollback:
  %rb_mv = call i32 @cli_move_dir_atomic(ptr %old_out, ptr %out_path)
  %restored = icmp ne i32 %rb_mv, 0
  br i1 %restored, label %fail_mv, label %rollback_error
rollback_error:
  call void @cli_err(ptr @m_rollback)
  call void @cli_err(ptr %old_out)
  call void @cli_err(ptr @m_nl)
  br label %fail_mv
fail_mv:
  call void @cli_err(ptr @m_err_mv)
  ret i1 false
done_built:
  ret i1 true
}

define internal i32 @cmd_build(ptr %args) nounwind {
entry:
  %options = alloca %struct.CliOptions, align 8
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %lock_path = alloca [1024 x i8], align 1
  %tgt_os = alloca [32 x i8], align 1
  %tgt_arch = alloca [32 x i8], align 1
  %tgt_triple = alloca [64 x i8], align 1
  %tgt_tag = alloca [192 x i8], align 1
  %cpu_san = alloca [64 x i8], align 1
  %eff_prof = alloca [1024 x i8], align 1
  %thin_cache_dir = alloca [1024 x i8], align 1
  %stamp_path = alloca [1088 x i8], align 1
  %stamp_buf = alloca %struct.LmlByteBuf, align 8
  %recompiled_v = alloca i32, align 4
  %bypass_cache = alloca i1, align 1
  %clang_exe = alloca [512 x i8], align 1
  %clang_ver = alloca [256 x i8], align 1
  %lld_exe = alloca [512 x i8], align 1
  %sdk_lib = alloca [512 x i8], align 1
  %rc_exe = alloca [512 x i8], align 1
  %build_dir = alloca [1024 x i8], align 1
  %obj_base = alloca [1024 x i8], align 1
  %obj_dir = alloca [1024 x i8], align 1
  %out_path = alloca [1024 x i8], align 1
  %staging = alloca i1
  %tmp_out = alloca [1024 x i8], align 1
  %out_dir = alloca [1024 x i8], align 1
  %src_full = alloca [1024 x i8], align 1
  %res_full = alloca [1024 x i8], align 1
  %has_res_v = alloca i32, align 4
  %has_lld_v = alloca i32, align 4
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %all_srcs = alloca %struct.LmlStrList, align 8
  %bcs = alloca %struct.LmlStrList, align 8

  store i1 false, ptr %staging
  store i8 0, ptr %sdk_lib, align 1
  store i8 0, ptr %rc_exe, align 1
  store i8 0, ptr %eff_prof, align 1
  store i8 0, ptr %thin_cache_dir, align 1
  store i8 0, ptr %lock_path, align 1
  store i32 0, ptr %has_res_v, align 4
  store i32 0, ptr %has_lld_v, align 4
  store i32 0, ptr %recompiled_v, align 4
  call void @lml_buf_init(ptr %stamp_buf)
  %parsed = call i1 @read_options(ptr %args, i32 0, ptr %options)
  br i1 %parsed, label %resolve_tgt, label %bad_options
bad_options:
  ret i32 1

resolve_tgt:
  %opts = load %struct.CliOptions, ptr %options, align 8
  %is_dbg = extractvalue %struct.CliOptions %opts, 1
  %is_reb = extractvalue %struct.CliOptions %opts, 2
  %no_chk = extractvalue %struct.CliOptions %opts, 3
  %tgt_arg = extractvalue %struct.CliOptions %opts, 0, 5
  %cli_out = extractvalue %struct.CliOptions %opts, 0, 6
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
  %cwd_ok = icmp sgt i32 %nc, 0
  br i1 %cwd_ok, label %have_cwd, label %bad_cwd
bad_cwd:
  call void @cli_err(ptr @m_input)
  ret i32 1
have_cwd:
  %jmb = call i32 @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %jmb_ok = icmp ne i32 %jmb, 0
  br i1 %jmb_ok, label %load_man_file, label %no_man
load_man_file:
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %tgt_os, ptr %tgt_arch, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %chk_plat, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1

chk_plat:
  ; M6: Enforce root manifest "platforms" constraint
  %psup = call i32 @cli_pkg_supports_target(ptr %m, ptr %tgt_os, ptr %tgt_arch)
  %psup_ok = icmp ne i32 %psup, 0
  br i1 %psup_ok, label %validate_early, label %err_plat
err_plat:
  call void @cli_err(ptr @m_err_plat)
  call void @cli_err(ptr %tgt_os)
  call void @cli_err(ptr @m_dash)
  call void @cli_err(ptr %tgt_arch)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1

validate_early:
  ; Validate optLevel, cpu, cross-arch --native, and entry before running tools (C2 / H3 / M6)
  %copt_p = extractvalue %struct.CliOptions %opts, 0, 0
  %has_copt = icmp ne ptr %copt_p, null
  %mopt_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 19
  %eff_opt_s = select i1 %has_copt, ptr %copt_p, ptr %mopt_p
  %parsed_mode = call i32 @cli_parse_opt_mode(ptr %eff_opt_s)
  %opt_bad = icmp slt i32 %parsed_mode, 0
  br i1 %opt_bad, label %err_bad_opt, label %val_cpu
err_bad_opt:
  call void @cli_err(ptr @m_err_bad_opt1)
  call void @cli_err(ptr %eff_opt_s)
  call void @cli_err(ptr @m_err_bad_opt2)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_cpu:
  %is_dbg_b = icmp ne i32 %is_dbg, 0
  %eff_mode = select i1 %is_dbg_b, i32 1, i32 %parsed_mode
  %ccpu_p = extractvalue %struct.CliOptions %opts, 0, 1
  %has_ccpu = icmp ne ptr %ccpu_p, null
  %mcpu_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 20
  %eff_cpu_s = select i1 %has_ccpu, ptr %ccpu_p, ptr %mcpu_p
  %cpu_v = call i32 @cli_validate_cpu_arg(ptr %eff_cpu_s)
  %cpu_ok = icmp ne i32 %cpu_v, 0
  br i1 %cpu_ok, label %val_nat, label %err_bad_cpu
err_bad_cpu:
  call void @cli_err(ptr @m_err_bad_cpu)
  call void @cli_err(ptr %eff_cpu_s)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_nat:
  %is_nat_i = call i32 @lml_str_eq_ascii_icase(ptr %eff_cpu_s, ptr @s_cpu_native)
  %is_nat = icmp ne i32 %is_nat_i, 0
  br i1 %is_nat, label %chk_nat_arch, label %val_ent
chk_nat_arch:
  %harch = call ptr @cli_host_arch()
  %same_a = call i32 @lml_str_eq_ascii_icase(ptr %tgt_arch, ptr %harch)
  %same_ab = icmp ne i32 %same_a, 0
  br i1 %same_ab, label %val_ent, label %err_nat_x
err_nat_x:
  call void @cli_err(ptr @m_err_nat_x)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_ent:
  %ent_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 2
  %ent_v = call i32 @cli_validate_entry_sym(ptr %ent_f)
  %ent_ok = icmp ne i32 %ent_v, 0
  br i1 %ent_ok, label %val_lto, label %err_bad_ent
err_bad_ent:
  call void @cli_err(ptr @m_err_bad_ent)
  call void @cli_err(ptr %ent_f)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_lto:
  %clto_p = extractvalue %struct.CliOptions %opts, 0, 2
  %has_clto = icmp ne ptr %clto_p, null
  %mlto_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 25
  %eff_lto_s = select i1 %has_clto, ptr %clto_p, ptr %mlto_p
  %parsed_lto = call i32 @cli_parse_lto_mode(ptr %eff_lto_s)
  %lto_bad = icmp slt i32 %parsed_lto, 0
  br i1 %lto_bad, label %err_bad_lto, label %val_jobs
err_bad_lto:
  call void @cli_err(ptr @m_err_bad_lto1)
  call void @cli_err(ptr %eff_lto_s)
  call void @cli_err(ptr @m_err_bad_lto2)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_jobs:
  %not_o0 = icmp ne i32 %eff_mode, 1
  %want_thin = icmp eq i32 %parsed_lto, 1
  %is_thin_b = and i1 %not_o0, %want_thin
  %eff_lto_thin = zext i1 %is_thin_b to i32
  %cjobs_p = extractvalue %struct.CliOptions %opts, 0, 4
  %has_cjobs = icmp ne ptr %cjobs_p, null
  br i1 %has_cjobs, label %val_jobs_cli, label %val_jobs_def
val_jobs_cli:
  %pj = call i32 @cli_parse_pos_int(ptr %cjobs_p)
  %pj_ok = icmp sgt i32 %pj, 0
  br i1 %pj_ok, label %val_prof, label %err_bad_jobs
err_bad_jobs:
  call void @cli_err(ptr @m_err_bad_jobs)
  call void @cli_err(ptr %cjobs_p)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_jobs_def:
  %dj = call i32 @default_jobs()
  br label %val_prof
val_prof:
  %eff_jobs = phi i32 [ %pj, %val_jobs_cli ], [ %dj, %val_jobs_def ]
  %cprof_p = extractvalue %struct.CliOptions %opts, 0, 3
  %mprof_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 26
  %prof_ok = call i32 @resolve_profile_path(ptr %cwd, ptr %cprof_p, ptr %mprof_p, ptr %eff_prof, i32 1024)
  %prof_good = icmp ne i32 %prof_ok, 0
  br i1 %prof_good, label %find_tools, label %err_prof_m
err_prof_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1

find_tools:
  %fc = call i32 @cli_find_tool(ptr @t_clang, ptr %clang_exe, i32 512)
  %ok_c = icmp ne i32 %fc, 0
  br i1 %ok_c, label %got_clang, label %no_clang
no_clang:
  call void @cli_err(ptr @m_err_tool)
  call void @cli_err(ptr @t_clang)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
got_clang:
  %version = call i32 @get_clang_version(ptr %clang_exe, ptr %tgt_arch, ptr %eff_cpu_s, i1 %is_mac_t, ptr %clang_ver)
  %version_ok = icmp ne i32 %version, 0
  br i1 %version_ok, label %have_version, label %no_clang
have_version:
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
  br i1 %rs_ok, label %val_libs, label %fail_m
fail_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1

val_libs:
  ; C2: Strictly validate all merged libs before compiling or linking
  %rlibs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %bad_li = call i32 @cli_validate_lib_entries(ptr %rlibs, i32 %os_k)
  %libs_ok = icmp slt i32 %bad_li, 0
  br i1 %libs_ok, label %gather_srcs, label %err_bad_lib
err_bad_lib:
  %bad_ls = call ptr @lml_str_list_get(ptr %rlibs, i32 %bad_li)
  call void @cli_err(ptr @m_err_bad_lib)
  call void @cli_err(ptr %bad_ls)
  call void @cli_err(ptr @m_nl)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 1

gather_srcs:
  %ic_fs = call i32 @cli_dir_is_case_insensitive(ptr %cwd)
  call void @lml_str_list_init(ptr %all_srcs)
  call void @lml_str_list_init(ptr %bcs)
  %rsrcs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %rslp = getelementptr %struct.LmlStrList, ptr %rsrcs, i64 0, i32 1
  %rslen = load i32, ptr %rslp, align 4
  %has_rs = icmp sgt i32 %rslen, 0
  br i1 %has_rs, label %rs_loop, label %add_proj_srcs
rs_loop:
  %ri = phi i32 [ 0, %gather_srcs ], [ %ri1, %rs_loop_ok1 ]
  %rp_s = call ptr @lml_str_list_get(ptr %rsrcs, i32 %ri)
  %pu1 = call i32 @lml_str_list_push_unique(ptr %all_srcs, ptr %rp_s, i32 %ic_fs)
  %check1 = icmp ne i32 %pu1, 0
  br i1 %check1, label %rs_loop_ok1, label %args_error
rs_loop_ok1:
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
  %mi = phi i32 [ 0, %add_proj_srcs ], [ %mi1, %ms_loop_next ]
  %mp_s = call ptr @lml_str_list_get(ptr %msrcs, i32 %mi)
  %jm_s = call i32 @cli_path_join(ptr %cwd, ptr %mp_s, ptr %src_full, i32 1024)
  %jm_s_ok = icmp ne i32 %jm_s, 0
  br i1 %jm_s_ok, label %ms_loop_push, label %fail_all
ms_loop_push:
  %pu2 = call i32 @lml_str_list_push_unique(ptr %all_srcs, ptr %src_full, i32 %ic_fs)
  %check2 = icmp ne i32 %pu2, 0
  br i1 %check2, label %ms_loop_next, label %args_error
ms_loop_next:
  %mi1 = add i32 %mi, 1
  %mmore = icmp slt i32 %mi1, %mslen
  br i1 %mmore, label %ms_loop, label %chk_any_src
scan_src_dir:
  %js_d = call i32 @cli_path_join(ptr %cwd, ptr @s_src_dir, ptr %src_full, i32 1024)
  %js_d_ok = icmp ne i32 %js_d, 0
  br i1 %js_d_ok, label %scan_src_go, label %fail_all
scan_src_go:
  %src_kind = call i32 @cli_path_kind_nofollow(ptr %src_full)
  switch i32 %src_kind, label %scan_error [
    i32 0, label %chk_any_src
    i32 2, label %scan_src_files
  ]
scan_src_files:
  %scan_result_all_srcs = call i32 @cli_scan_files_ext_checked(ptr %src_full, ptr @s_ext_ll, i32 1, ptr %all_srcs)
  %check3 = icmp ne i32 %scan_result_all_srcs, 0
  br i1 %check3, label %chk_any_src, label %scan_error

chk_any_src:
  %aslp = getelementptr %struct.LmlStrList, ptr %all_srcs, i64 0, i32 1
  %ascnt = load i32, ptr %aslp, align 4
  %has_any = icmp sgt i32 %ascnt, 0
  br i1 %has_any, label %do_compile, label %err_nosrc
err_nosrc:
  call void @cli_err(ptr @m_err_nosrc)
  br label %fail_all

do_compile:
  %has_cli_out = icmp ne ptr %cli_out, null
  br i1 %has_cli_out, label %canon_out, label %chk_man_out
chk_man_out:
  %mo_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 5
  %mo0 = load i8, ptr %mo_f, align 1
  %has_mo = icmp ne i8 %mo0, 0
  br i1 %has_mo, label %use_mo, label %def_out
use_mo:
  ; LML-H1: Confine manifest-sourced `out` strictly inside cwd (no traversal / symlink escape)
  %mo_ok = call i32 @confined_file(ptr %cwd, ptr %mo_f, ptr %out_path, i32 1024)
  %mo_good = icmp ne i32 %mo_ok, 0
  br i1 %mo_good, label %check_stamp, label %err_bad_mo
err_bad_mo:
  call void @cli_err(ptr @m_err_bad_out)
  call void @cli_err(ptr %mo_f)
  call void @cli_err(ptr @m_nl)
  br label %fail_all
def_out:
  ; LML-H1: Validate manifest.name with cli_validate_proj_name and confine build/<name> inside cwd
  %nm_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 0
  %nm_v = call i32 @cli_validate_proj_name(ptr %nm_f)
  %nm_ok = icmp ne i32 %nm_v, 0
  br i1 %nm_ok, label %def_out_build, label %err_bad_pnm
err_bad_pnm:
  call void @cli_err(ptr @m_err_pname)
  call void @cli_err(ptr %nm_f)
  call void @cli_err(ptr @m_nl)
  br label %fail_all
def_out_build:
  %do1 = call i32 @lml_str_copy(ptr %out_dir, i32 1024, ptr @s_build)
  %do2 = call i32 @lml_str_append(ptr %out_dir, i32 1024, ptr @m_sl)
  %do3 = call i32 @lml_str_append(ptr %out_dir, i32 1024, ptr %nm_f)
  br i1 %is_win_t, label %def_out_exe, label %def_out_join
def_out_exe:
  %do4 = call i32 @lml_str_append(ptr %out_dir, i32 1024, ptr @s_ext_exe)
  br label %def_out_join
def_out_join:
  %do_ok = call i32 @confined_file(ptr %cwd, ptr %out_dir, ptr %out_path, i32 1024)
  %do_good = icmp ne i32 %do_ok, 0
  br i1 %do_good, label %check_stamp, label %err_bad_def
err_bad_def:
  call void @cli_err(ptr @m_err_bad_out)
  call void @cli_err(ptr %out_dir)
  call void @cli_err(ptr @m_nl)
  br label %fail_all
canon_out:
  %co_tmp = call i32 @lml_str_copy(ptr %out_dir, i32 1024, ptr %cli_out)
  %co_len = call i32 @lml_str_len(ptr %cli_out)
  %co_fits = icmp ult i32 %co_len, 1024
  br i1 %co_fits, label %canon_out_norm, label %err_bad_def
canon_out_norm:
  call void @normalize_cli_out(ptr %out_dir)
  %co_ok = call i32 @confined_file(ptr %cwd, ptr %out_dir, ptr %out_path, i32 1024)
  %co_good = icmp ne i32 %co_ok, 0
  br i1 %co_good, label %check_stamp, label %err_bad_def
check_stamp:
  %self = call i1 @cli_running_file(ptr %out_path)
  br i1 %self, label %self_target, label %output_ready
self_target:
  %arch = call ptr @cli_host_arch()
  %equal = call i32 @lml_str_eq_ascii_icase(ptr %tgt_arch, ptr %arch)
  %matches = icmp ne i32 %equal, 0
  %compatible = and i1 %matches, %is_win_t
  br i1 %compatible, label %output_ready, label %foreign_image
foreign_image:
  call void @cli_err(ptr @m_self_target)
  br label %fail_all
output_ready:
  %stamp_safe = call i32 @confined_sibling(ptr %out_path, ptr @s_link_stamp, ptr %stamp_path, i32 1088, i1 false)
  %stamp_valid = icmp ne i32 %stamp_safe, 0
  br i1 %stamp_valid, label %startup, label %path_error
startup:
  ; XR-2 + H2: Combine root manifest allowCrt with propagated dependency allowCrt
  %rl_lp = getelementptr %struct.LmlStrList, ptr %rlibs, i64 0, i32 1
  %rl_cnt = load i32, ptr %rl_lp, align 4
  %ac_m_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 6
  %ac_m = load i32, ptr %ac_m_p, align 4
  %ac_r_p = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 4
  %ac_r = load i32, ptr %ac_r_p, align 4
  %ac_any_i = or i32 %ac_m, %ac_r
  %allow_crt_any = icmp ne i32 %ac_any_i, 0
  %dyn_l = icmp sgt i32 %rl_cnt, 0
  %dyn_any = or i1 %allow_crt_any, %dyn_l
  %is_lin_dyn = and i1 %is_lin_t, %dyn_any

  ; Always keep direct ld.lld on static Linux when ld.lld is available (even with cpu set)
  %hlld = load i32, ptr %has_lld_v, align 4
  %hlld_b = icmp ne i32 %hlld, 0
  %elf_st_mode = select i1 %hlld_b, i32 0, i32 1
  %elf_dyn_mode = select i1 %hlld_b, i32 6, i32 2
  %elf_mode = select i1 %is_lin_dyn, i32 %elf_dyn_mode, i32 %elf_st_mode
  %use_cl_lin = icmp ne i32 %elf_mode, 0
  %pick_cl = and i1 %is_lin_t, %use_cl_lin
  %use_lnk = select i1 %pick_cl, ptr %clang_exe, ptr %lld_exe

  %sub_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 3
  %is_w = call i32 @lml_str_eq_ascii_icase(ptr %sub_f, ptr @s_os_win)
  %e0 = load i8, ptr %ent_f, align 1
  %has_ent = icmp ne i8 %e0, 0
  %wb = icmp ne i32 %is_w, 0
  %def_win_ent = select i1 %wb, ptr @s_ent_win, ptr @s_ent_con
  %def_lin_ent = select i1 %is_lin_dyn, ptr @s_ent_mac, ptr @s_ent_elf
  %def_e1 = select i1 %is_lin_t, ptr %def_lin_ent, ptr %def_win_ent
  %def_ent = select i1 %is_mac_t, ptr @s_ent_mac, ptr %def_e1
  %use_ent = select i1 %has_ent, ptr %ent_f, ptr %def_ent

  %skip_nc = icmp ne i32 %no_chk, 0
  %skip_1 = or i1 %allow_crt_any, %skip_nc
  %skip_crt = or i1 %skip_1, %is_lin_dyn
  %skip_crt_i = zext i1 %skip_crt to i32

  %raw_start = call i32 @lml_str_eq(ptr %ent_f, ptr @s_ent_elf)
  %explicit_start = icmp ne i32 %raw_start, 0
  %conflict = and i1 %explicit_start, %is_lin_dyn
  br i1 %conflict, label %bad_start, label %object_paths
bad_start:
  call void @cli_err(ptr @m_dyn_start)
  br label %fail_all
object_paths:
  %root = call i32 @confined_dir(ptr %cwd, ptr @s_build, ptr %build_dir, i32 1024)
  %root_ok = icmp ne i32 %root, 0
  br i1 %root_ok, label %prepare_objects, label %path_error
prepare_objects:
  %cpu_c0 = load i8, ptr %eff_cpu_s, align 1
  %has_cpu = icmp ne i8 %cpu_c0, 0
  %job1 = call i32 @confined_dir(ptr %build_dir, ptr @s_obj_dir, ptr %obj_base, i32 1024)
  %job1_ok = icmp ne i32 %job1, 0
  br i1 %job1_ok, label %build_tgt_tag, label %path_error
build_tgt_tag:
  %tt1 = call i32 @lml_str_copy(ptr %tgt_tag, i32 192, ptr %tgt_os)
  %tt2 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt3 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr %tgt_arch)
  %non_def_opt = icmp ne i32 %eff_mode, 0
  br i1 %non_def_opt, label %tag_add_opt, label %tag_chk_cpu
tag_add_opt:
  %to_m1 = icmp eq i32 %eff_mode, 1
  %to_m2 = icmp eq i32 %eff_mode, 2
  %to_m3 = icmp eq i32 %eff_mode, 3
  %to_s0 = select i1 %to_m1, ptr @s_opt_o0, ptr @s_opt_o3
  %to_s1 = select i1 %to_m2, ptr @s_opt_o1, ptr %to_s0
  %to_s = select i1 %to_m3, ptr @s_opt_o2, ptr %to_s1
  %tt4 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt5 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr %to_s)
  br label %tag_chk_cpu
tag_chk_cpu:
  br i1 %has_cpu, label %tag_add_cpu, label %tag_chk_thin
tag_add_cpu:
  call void @cli_path_sanitize_id(ptr %eff_cpu_s, ptr %cpu_san, i32 64)
  %tt6 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt7 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr %cpu_san)
  br label %tag_chk_thin
tag_chk_thin:
  br i1 %is_thin_b, label %tag_add_thin, label %tag_chk_pgo
tag_add_thin:
  %tt8 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt9 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @s_thin)
  br label %tag_chk_pgo
tag_chk_pgo:
  %ep_c0 = load i8, ptr %eff_prof, align 1
  %has_pgo = icmp ne i8 %ep_c0, 0
  br i1 %has_pgo, label %tag_add_pgo, label %run_cc
tag_add_pgo:
  %tt10 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt11 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @s_pgo)
  br label %run_cc
run_cc:
  %job2 = call i32 @confined_dir(ptr %obj_base, ptr %tgt_tag, ptr %obj_dir, i32 1024)
  %job2_ok = icmp ne i32 %job2, 0
  br i1 %job2_ok, label %prep_tcache, label %path_error
prep_tcache:
  br i1 %is_thin_b, label %mk_tcache, label %chk_rc
mk_tcache:
  %jtc = call i32 @confined_dir(ptr %obj_dir, ptr @s_thin_cache, ptr %thin_cache_dir, i32 1024)
  %jtc_ok = icmp ne i32 %jtc, 0
  br i1 %jtc_ok, label %chk_rc, label %path_error
chk_rc:
  br i1 %is_win_t, label %do_rc, label %mkdirs
do_rc:
  %rc_field = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 4
  %rc_ok = call i32 @compile_rc_if_needed(ptr %cwd, ptr %obj_dir, ptr %rc_field, ptr %rc_exe, ptr %res_full, ptr %has_res_v)
  %rc_good = icmp ne i32 %rc_ok, 0
  br i1 %rc_good, label %mkdirs, label %fail_all

mkdirs:
  call void @cli_path_dirname(ptr %out_path, ptr %out_dir, i32 1024)
  %mkd = call i32 @cli_mkdir_p(ptr %out_dir)
  %mkd_ok = icmp ne i32 %mkd, 0
  br i1 %mkd_ok, label %check_thin, label %path_error
check_thin:
  br i1 %is_thin_b, label %mk_tcache_d, label %exec_cc
mk_tcache_d:
  %mktc = call i32 @cli_mkdir_p(ptr %thin_cache_dir)
  %cache_ok = icmp ne i32 %mktc, 0
  br i1 %cache_ok, label %exec_cc, label %path_error
exec_cc:
  %cc_ok = call i32 @compile_sources(ptr %clang_exe, ptr %clang_ver, ptr %tgt_triple, ptr %tgt_arch, ptr %all_srcs, ptr %obj_dir, i32 %eff_mode, ptr %eff_cpu_s, i32 %eff_lto_thin, ptr %eff_prof, i32 %eff_jobs, i32 %is_reb, ptr %bcs, ptr %recompiled_v, ptr %bypass_cache)
  %cc_good = icmp ne i32 %cc_ok, 0
  br i1 %cc_good, label %prep_link, label %fail_all

prep_link:
  %hrv = load i32, ptr %has_res_v, align 4
  %hrb = icmp ne i32 %hrv, 0
  %use_res = select i1 %hrb, ptr %res_full, ptr null
  ; Build link stamp and check no-op relink skip (never skip on --rebuild)
  %jlk = call i32 @cli_path_join(ptr %cwd, ptr @s_lml_lock, ptr %lock_path, i32 1024)
  %lock_ok = icmp ne i32 %jlk, 0
  br i1 %lock_ok, label %make_stamp, label %path_error
make_stamp:
  %arg1 = call i32 @build_link_stamp(ptr %stamp_buf, ptr %clang_ver, ptr %use_lnk, ptr %tgt_triple, ptr %tgt_arch, i32 %os_k, i32 %eff_mode, i32 %eff_lto_thin, i32 %elf_mode, i32 %is_w, i32 %skip_crt_i, ptr %eff_cpu_s, ptr %eff_prof, ptr %use_ent, ptr %sdk_lib, ptr %use_res, ptr %out_path, ptr %bcs, ptr %rlibs)
  %check4 = icmp ne i32 %arg1, 0
  br i1 %check4, label %make_stamp_ok4, label %args_error
make_stamp_ok4:
  %recomp_n = load i32, ptr %recompiled_v, align 4
  %no_reb = icmp eq i32 %is_reb, 0
  %no_recomp = icmp eq i32 %recomp_n, 0
  %unchanged = and i1 %no_reb, %no_recomp
  %no_rc = xor i1 %hrb, true
  %try_skip_lk = and i1 %unchanged, %no_rc
  br i1 %try_skip_lk, label %chk_skip_link, label %prep_stage
chk_skip_link:
  %can_sk = call i32 @can_skip_link(ptr %out_path, ptr %stamp_path, ptr %stamp_buf, ptr %man_path, ptr %lock_path, ptr %bcs, ptr %use_res, ptr %eff_prof)
  switch i32 %can_sk, label %path_error [
    i32 0, label %prep_stage
    i32 1, label %up_to_date
  ]

up_to_date:
  %usz = call i64 @cli_file_size(ptr %out_path)
  call void @cli_out(ptr @m_uptodate1)
  call void @cli_out(ptr %out_path)
  call void @cli_out(ptr @m_built2)
  call void @cli_out_u64(i64 %usz)
  call void @cli_out(ptr @m_built3_raw)
  call void @drop_resource(ptr %res_full, ptr %has_res_v)
  call void @lml_buf_free(ptr %stamp_buf)
  call void @lml_str_list_free(ptr %bcs)
  call void @lml_str_list_free(ptr %all_srcs)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 0

prep_stage:
  ; LML-L3: Use unique pid.seq staging filenames to prevent concurrent build races
  %bpid = call i32 @lml_os_pid()
  %bseq0 = load i32, ptr @g_build_seq, align 4
  %bseq1 = add i32 %bseq0, 1
  store i32 %bseq1, ptr @g_build_seq, align 4
  %is_win_i = zext i1 %is_win_t to i32
  %mk_t1 = call i32 @make_build_temp_path(ptr %out_path, ptr @s_tmp_dot, i32 %bpid, i32 %bseq1, i32 %is_win_i, ptr %tmp_out, i32 1024)
  %stage_ready = icmp ne i32 %mk_t1, 0
  br i1 %stage_ready, label %link_stage, label %path_error
link_stage:
  store i1 true, ptr %staging
  call void @cli_out(ptr @m_link_pfx)
  call void @cli_out(ptr %out_path)
  call void @cli_out(ptr @m_nl)
  %bypass = load i1, ptr %bypass_cache
  %cache_path = select i1 %bypass, ptr null, ptr %thin_cache_dir
  %lk_ok = call i32 @link_binary(ptr %use_lnk, ptr %tgt_triple, ptr %tgt_arch, ptr %sdk_lib, ptr %bcs, ptr %use_res, ptr %rlibs, ptr %tmp_out, i32 %os_k, i32 %is_w, ptr %use_ent, i32 %eff_mode, ptr %eff_cpu_s, i32 %elf_mode, i32 %eff_lto_thin, ptr %cache_path, ptr %eff_prof)
  %lk_good = icmp ne i32 %lk_ok, 0
  br i1 %lk_good, label %chk_crt, label %fail_all

chk_crt:
  %verified = call i32 @check_binary(ptr %tmp_out, i32 %os_k, i32 %rl_cnt, i1 %skip_crt)
  %verified_ok = icmp ne i32 %verified, 0
  br i1 %verified_ok, label %digest_stage, label %fail_all
digest_stage:
  %hash = call i32 @append_file_hash(ptr %stamp_buf, ptr %tmp_out)
  %hashed = icmp ne i32 %hash, 0
  br i1 %hashed, label %install_bin, label %fail_all
install_bin:
  %installed = call i1 @install_binary(ptr %tmp_out, ptr %out_path, i32 %bpid, i32 %bseq1, i1 %is_win_t, i1 %self)
  br i1 %installed, label %done_built, label %fail_all

done_built:
  store i1 false, ptr %staging
  %st_dp = getelementptr %struct.LmlByteBuf, ptr %stamp_buf, i64 0, i32 0
  %st_lp = getelementptr %struct.LmlByteBuf, ptr %stamp_buf, i64 0, i32 1
  %st_d = load ptr, ptr %st_dp, align 8
  %st_l = load i32, ptr %st_lp, align 4
  %wr_st = call i32 @cli_write_file(ptr %stamp_path, ptr %st_d, i32 %st_l)
  %stamp_ok = icmp ne i32 %wr_st, 0
  br i1 %stamp_ok, label %report, label %invalidate
invalidate:
  %drop_stamp = call i32 @cli_delete_file(ptr %stamp_path)
  call void @cli_err(ptr @m_err_write)
  br label %fail_all
report:
  %sz = call i64 @cli_file_size(ptr %out_path)
  call void @cli_out(ptr @m_built1)
  call void @cli_out(ptr %out_path)
  call void @cli_out(ptr @m_built2)
  call void @cli_out_u64(i64 %sz)
  %is_zc = xor i1 %skip_crt, true
  %sfx = select i1 %is_zc, ptr @m_built3_crt, ptr @m_built3_raw
  call void @cli_out(ptr %sfx)
  call void @drop_resource(ptr %res_full, ptr %has_res_v)
  call void @lml_buf_free(ptr %stamp_buf)
  call void @lml_str_list_free(ptr %bcs)
  call void @lml_str_list_free(ptr %all_srcs)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 0

path_error:
  call void @cli_err(ptr @m_err_path)
  br label %fail_all
scan_error:
  call void @cli_err(ptr @m_err_scan)
  br label %fail_all
args_error:
  call void @cli_err(ptr @m_oom)
  br label %fail_all
fail_all:
  %started = load i1, ptr %staging
  br i1 %started, label %drop_stage, label %cleanup
drop_stage:
  %del_tmp = call i32 @cli_delete_file(ptr %tmp_out)
  br label %cleanup
cleanup:
  call void @drop_resource(ptr %res_full, ptr %has_res_v)
  call void @lml_buf_free(ptr %stamp_buf)
  call void @lml_str_list_free(ptr %bcs)
  call void @lml_str_list_free(ptr %all_srcs)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
}

; ============================================================================
; `lml test` (M4 / M6 / C2 / H8 / XR-2)
; ============================================================================

define internal i32 @is_excluded_src(ptr %cwd, ptr %src_full, ptr %excl_list) nounwind {
entry:
  %efull = alloca [1024 x i8], align 1
  %ic_fs = call i32 @cli_dir_is_case_insensitive(ptr %cwd)
  %lp = getelementptr %struct.LmlStrList, ptr %excl_list, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %ret0
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %ex = call ptr @lml_str_list_get(ptr %excl_list, i32 %i)
  %jex = call i32 @cli_path_join(ptr %cwd, ptr %ex, ptr %efull, i32 1024)
  %jex_ok = icmp ne i32 %jex, 0
  br i1 %jex_ok, label %chk_ic, label %next
chk_ic:
  %use_ic = icmp ne i32 %ic_fs, 0
  br i1 %use_ic, label %cmp_ic, label %cmp_cs
cmp_ic:
  %eq1 = call i32 @lml_str_eq_ascii_icase(ptr %src_full, ptr %efull)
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

define internal i32 @cmd_test(ptr %args) nounwind {
entry:
  %options = alloca %struct.CliOptions, align 8
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %tgt_tag = alloca [192 x i8], align 1
  %cpu_san = alloca [64 x i8], align 1
  %eff_prof = alloca [1024 x i8], align 1
  %thin_cache_dir = alloca [1024 x i8], align 1
  %recompiled_v = alloca i32, align 4
  %bypass_cache = alloca i1, align 1
  %clang_exe = alloca [512 x i8], align 1
  %clang_ver = alloca [256 x i8], align 1
  %lld_exe = alloca [512 x i8], align 1
  %sdk_lib = alloca [512 x i8], align 1
  %rc_exe = alloca [512 x i8], align 1
  %res_full = alloca [1024 x i8], align 1
  %has_res_v = alloca i32, align 4
  %has_lld_v = alloca i32, align 4
  %build_dir = alloca [1024 x i8], align 1
  %tobj_base = alloca [1024 x i8], align 1
  %tobj_dir = alloca [1024 x i8], align 1
  %linking = alloca i1
  %runner_base = alloca [1024 x i8], align 1
  %texe = alloca [1024 x i8], align 1
  %src_full = alloca [1024 x i8], align 1
  %run_argv = alloca %struct.LmlStrList, align 8
  %ec = alloca i32, align 4
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %test_only = alloca %struct.LmlStrList, align 8
  %scanned_srcs = alloca %struct.LmlStrList, align 8
  %all_srcs = alloca %struct.LmlStrList, align 8
  %bcs = alloca %struct.LmlStrList, align 8

  store i8 0, ptr %sdk_lib, align 1
  store i8 0, ptr %rc_exe, align 1
  store i8 0, ptr %eff_prof, align 1
  store i8 0, ptr %thin_cache_dir, align 1
  store i1 false, ptr %linking
  store i32 0, ptr %has_res_v, align 4
  store i32 0, ptr %has_lld_v, align 4
  store i32 0, ptr %recompiled_v, align 4
  %parsed = call i1 @read_options(ptr %args, i32 1, ptr %options)
  br i1 %parsed, label %load_man, label %bad_options
bad_options:
  ret i32 1

load_man:
  %opts = load %struct.CliOptions, ptr %options, align 8
  %is_dbg = extractvalue %struct.CliOptions %opts, 1
  %is_reb = extractvalue %struct.CliOptions %opts, 2
  %ho = call ptr @cli_host_os()
  %ha = call ptr @cli_host_arch()
  %ht = call ptr @cli_host_triple()
  %os_k = call i32 @os_kind_from_name(ptr %ho)
  %is_win = icmp eq i32 %os_k, 0
  %is_lin = icmp eq i32 %os_k, 1
  %is_mac = icmp eq i32 %os_k, 2
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cwd_ok = icmp sgt i32 %nc, 0
  br i1 %cwd_ok, label %have_cwd, label %bad_cwd
bad_cwd:
  call void @cli_err(ptr @m_input)
  ret i32 1
have_cwd:
  %ic_fs = call i32 @cli_dir_is_case_insensitive(ptr %cwd)
  %jmt = call i32 @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %jmt_ok = icmp ne i32 %jmt, 0
  br i1 %jmt_ok, label %load_tman, label %no_man
load_tman:
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %ho, ptr %ha, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %chk_plat, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1

chk_plat:
  %psup = call i32 @cli_pkg_supports_target(ptr %m, ptr %ho, ptr %ha)
  %psup_ok = icmp ne i32 %psup, 0
  br i1 %psup_ok, label %val_opts, label %err_plat
err_plat:
  call void @cli_err(ptr @m_err_plat)
  call void @cli_err(ptr %ho)
  call void @cli_err(ptr @m_dash)
  call void @cli_err(ptr %ha)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1

val_opts:
  ; M4: Honor --opt / manifest optLevel (default O1 for tests) and --cpu / --native / manifest cpu
  %copt_p = extractvalue %struct.CliOptions %opts, 0, 0
  %has_copt = icmp ne ptr %copt_p, null
  %mopt_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 19
  %mopt0 = load i8, ptr %mopt_p, align 1
  %has_mopt = icmp ne i8 %mopt0, 0
  %def_or_mopt = select i1 %has_mopt, ptr %mopt_p, ptr @s_opt_o1
  %eff_opt_s = select i1 %has_copt, ptr %copt_p, ptr %def_or_mopt
  %parsed_mode = call i32 @cli_parse_opt_mode(ptr %eff_opt_s)
  %opt_bad = icmp slt i32 %parsed_mode, 0
  br i1 %opt_bad, label %err_bad_opt, label %val_cpu
err_bad_opt:
  call void @cli_err(ptr @m_err_bad_opt1)
  call void @cli_err(ptr %eff_opt_s)
  call void @cli_err(ptr @m_err_bad_opt2)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_cpu:
  %is_dbg_b = icmp ne i32 %is_dbg, 0
  %eff_mode = select i1 %is_dbg_b, i32 1, i32 %parsed_mode
  %ccpu_p = extractvalue %struct.CliOptions %opts, 0, 1
  %has_ccpu = icmp ne ptr %ccpu_p, null
  %mcpu_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 20
  %eff_cpu_s = select i1 %has_ccpu, ptr %ccpu_p, ptr %mcpu_p
  %cpu_v = call i32 @cli_validate_cpu_arg(ptr %eff_cpu_s)
  %cpu_ok = icmp ne i32 %cpu_v, 0
  br i1 %cpu_ok, label %val_lto, label %err_bad_cpu
err_bad_cpu:
  call void @cli_err(ptr @m_err_bad_cpu)
  call void @cli_err(ptr %eff_cpu_s)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_lto:
  %clto_p = extractvalue %struct.CliOptions %opts, 0, 2
  %has_clto = icmp ne ptr %clto_p, null
  %mlto_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 25
  %eff_lto_s = select i1 %has_clto, ptr %clto_p, ptr %mlto_p
  %parsed_lto = call i32 @cli_parse_lto_mode(ptr %eff_lto_s)
  %lto_bad = icmp slt i32 %parsed_lto, 0
  br i1 %lto_bad, label %err_bad_lto, label %val_jobs
err_bad_lto:
  call void @cli_err(ptr @m_err_bad_lto1)
  call void @cli_err(ptr %eff_lto_s)
  call void @cli_err(ptr @m_err_bad_lto2)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_jobs:
  %not_o0 = icmp ne i32 %eff_mode, 1
  %want_thin = icmp eq i32 %parsed_lto, 1
  %is_thin_b = and i1 %not_o0, %want_thin
  %eff_lto_thin = zext i1 %is_thin_b to i32
  %cjobs_p = extractvalue %struct.CliOptions %opts, 0, 4
  %has_cjobs = icmp ne ptr %cjobs_p, null
  br i1 %has_cjobs, label %val_jobs_cli, label %val_jobs_def
val_jobs_cli:
  %pj = call i32 @cli_parse_pos_int(ptr %cjobs_p)
  %pj_ok = icmp sgt i32 %pj, 0
  br i1 %pj_ok, label %val_prof, label %err_bad_jobs
err_bad_jobs:
  call void @cli_err(ptr @m_err_bad_jobs)
  call void @cli_err(ptr %cjobs_p)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
val_jobs_def:
  %dj = call i32 @default_jobs()
  br label %val_prof
val_prof:
  %eff_jobs = phi i32 [ %pj, %val_jobs_cli ], [ %dj, %val_jobs_def ]
  %cprof_p = extractvalue %struct.CliOptions %opts, 0, 3
  %mprof_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 26
  %prof_ok = call i32 @resolve_profile_path(ptr %cwd, ptr %cprof_p, ptr %mprof_p, ptr %eff_prof, i32 1024)
  %prof_good = icmp ne i32 %prof_ok, 0
  br i1 %prof_good, label %tools, label %err_prof_m
err_prof_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1

tools:
  %fc = call i32 @cli_find_tool(ptr @t_clang, ptr %clang_exe, i32 512)
  %ok_c = icmp ne i32 %fc, 0
  br i1 %ok_c, label %got_clang, label %no_clang
no_clang:
  call void @cli_err(ptr @m_err_tool)
  call void @cli_err(ptr @t_clang)
  call void @cli_err(ptr @m_nl)
  call void @cli_manifest_free(ptr %m)
  ret i32 1
got_clang:
  %version = call i32 @get_clang_version(ptr %clang_exe, ptr %ha, ptr %eff_cpu_s, i1 %is_mac, ptr %clang_ver)
  %version_ok = icmp ne i32 %version, 0
  br i1 %version_ok, label %have_version, label %no_clang
have_version:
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
  br i1 %rs_ok, label %val_libs, label %fail_m
fail_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1

val_libs:
  %rlibs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %bad_li = call i32 @cli_validate_lib_entries(ptr %rlibs, i32 %os_k)
  %libs_ok = icmp slt i32 %bad_li, 0
  br i1 %libs_ok, label %gather, label %err_bad_lib
err_bad_lib:
  %bad_ls = call ptr @lml_str_list_get(ptr %rlibs, i32 %bad_li)
  call void @cli_err(ptr @m_err_bad_lib)
  call void @cli_err(ptr %bad_ls)
  call void @cli_err(ptr @m_nl)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 1

gather:
  call void @lml_str_list_init(ptr %test_only)
  call void @lml_str_list_init(ptr %scanned_srcs)
  call void @lml_str_list_init(ptr %all_srcs)
  call void @lml_str_list_init(ptr %bcs)

  ; M4: Collect test sources first and verify at least one test source exists!
  %tsrcs = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 9
  %tslp = getelementptr %struct.LmlStrList, ptr %tsrcs, i64 0, i32 1
  %tslen = load i32, ptr %tslp, align 4
  %has_ts = icmp sgt i32 %tslen, 0
  br i1 %has_ts, label %ts_loop, label %scan_tests
ts_loop:
  %ti = phi i32 [ 0, %gather ], [ %ti1, %ts_next ]
  %tps = call ptr @lml_str_list_get(ptr %tsrcs, i32 %ti)
  %jt_s = call i32 @cli_path_join(ptr %cwd, ptr %tps, ptr %src_full, i32 1024)
  %jt_s_ok = icmp ne i32 %jt_s, 0
  br i1 %jt_s_ok, label %ts_push, label %fail_all
ts_push:
  %pu_t = call i32 @lml_str_list_push_unique(ptr %test_only, ptr %src_full, i32 %ic_fs)
  %check1 = icmp ne i32 %pu_t, 0
  br i1 %check1, label %ts_next, label %args_error
ts_next:
  %ti1 = add i32 %ti, 1
  %tm = icmp slt i32 %ti1, %tslen
  br i1 %tm, label %ts_loop, label %chk_has_tests
scan_tests:
  %jst = call i32 @cli_path_join(ptr %cwd, ptr @s_tests_dir, ptr %src_full, i32 1024)
  %jst_ok = icmp ne i32 %jst, 0
  br i1 %jst_ok, label %scan_tests_go, label %fail_all
scan_tests_go:
  %tests_kind = call i32 @cli_path_kind_nofollow(ptr %src_full)
  switch i32 %tests_kind, label %scan_error [
    i32 0, label %chk_has_tests
    i32 2, label %scan_test_files
  ]
scan_test_files:
  %scan_result_test_only = call i32 @cli_scan_files_ext_checked(ptr %src_full, ptr @s_ext_ll, i32 1, ptr %test_only)
  %check2 = icmp ne i32 %scan_result_test_only, 0
  br i1 %check2, label %chk_has_tests, label %scan_error

chk_has_tests:
  %tolp = getelementptr %struct.LmlStrList, ptr %test_only, i64 0, i32 1
  %tocnt = load i32, ptr %tolp, align 4
  %has_any_t = icmp sgt i32 %tocnt, 0
  br i1 %has_any_t, label %gather_deps, label %err_notst
err_notst:
  call void @cli_err(ptr @m_err_notst)
  br label %fail_all

gather_deps:
  %rsrcs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %rslp = getelementptr %struct.LmlStrList, ptr %rsrcs, i64 0, i32 1
  %rslen = load i32, ptr %rslp, align 4
  %has_rs = icmp sgt i32 %rslen, 0
  br i1 %has_rs, label %rs_loop, label %proj_srcs
rs_loop:
  %ri = phi i32 [ 0, %gather_deps ], [ %ri1, %rs_loop_ok3 ]
  %rps = call ptr @lml_str_list_get(ptr %rsrcs, i32 %ri)
  %pu1 = call i32 @lml_str_list_push_unique(ptr %all_srcs, ptr %rps, i32 %ic_fs)
  %check3 = icmp ne i32 %pu1, 0
  br i1 %check3, label %rs_loop_ok3, label %args_error
rs_loop_ok3:
  %ri1 = add i32 %ri, 1
  %rm = icmp slt i32 %ri1, %rslen
  br i1 %rm, label %rs_loop, label %proj_srcs

proj_srcs:
  %msrcs = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 8
  %excl = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 10
  %mslp = getelementptr %struct.LmlStrList, ptr %msrcs, i64 0, i32 1
  %mslen = load i32, ptr %mslp, align 4
  %has_ms = icmp sgt i32 %mslen, 0
  br i1 %has_ms, label %ms_loop, label %scan_proj_srcs
ms_loop:
  %mi = phi i32 [ 0, %proj_srcs ], [ %mi1, %ms_next ]
  %mps = call ptr @lml_str_list_get(ptr %msrcs, i32 %mi)
  %jms = call i32 @cli_path_join(ptr %cwd, ptr %mps, ptr %src_full, i32 1024)
  %jms_ok = icmp ne i32 %jms, 0
  br i1 %jms_ok, label %ms_chk_ex, label %fail_all
ms_chk_ex:
  %isex = call i32 @is_excluded_src(ptr %cwd, ptr %src_full, ptr %excl)
  %skip = icmp ne i32 %isex, 0
  br i1 %skip, label %ms_next, label %ms_add
ms_add:
  %pu2 = call i32 @lml_str_list_push_unique(ptr %all_srcs, ptr %src_full, i32 %ic_fs)
  %check4 = icmp ne i32 %pu2, 0
  br i1 %check4, label %ms_next, label %args_error
ms_next:
  %mi1 = add i32 %mi, 1
  %mm = icmp slt i32 %mi1, %mslen
  br i1 %mm, label %ms_loop, label %merge_tests

scan_proj_srcs:
  ; LML-M6: When manifest.sources is empty, scan src/ and filter via testExclude (matching cmd_build)
  %jsp = call i32 @cli_path_join(ptr %cwd, ptr @s_src_dir, ptr %src_full, i32 1024)
  %jsp_ok = icmp ne i32 %jsp, 0
  br i1 %jsp_ok, label %scan_proj_go, label %fail_all
scan_proj_go:
  %src_kind = call i32 @cli_path_kind_nofollow(ptr %src_full)
  switch i32 %src_kind, label %scan_error [
    i32 0, label %merge_tests
    i32 2, label %scan_proj_files
  ]
scan_proj_files:
  %scan_result_scanned_srcs = call i32 @cli_scan_files_ext_checked(ptr %src_full, ptr @s_ext_ll, i32 1, ptr %scanned_srcs)
  %check5 = icmp ne i32 %scan_result_scanned_srcs, 0
  br i1 %check5, label %scan_proj_go_ok5, label %scan_error
scan_proj_go_ok5:
  %sslp = getelementptr %struct.LmlStrList, ptr %scanned_srcs, i64 0, i32 1
  %sslen = load i32, ptr %sslp, align 4
  %has_ss = icmp sgt i32 %sslen, 0
  br i1 %has_ss, label %ss_loop, label %merge_tests
ss_loop:
  %ssi = phi i32 [ 0, %scan_proj_go_ok5 ], [ %ssi1, %ss_next ]
  %ss_p = call ptr @lml_str_list_get(ptr %scanned_srcs, i32 %ssi)
  %ss_ex = call i32 @is_excluded_src(ptr %cwd, ptr %ss_p, ptr %excl)
  %ss_skip = icmp ne i32 %ss_ex, 0
  br i1 %ss_skip, label %ss_next, label %ss_add
ss_add:
  %pu_ss = call i32 @lml_str_list_push_unique(ptr %all_srcs, ptr %ss_p, i32 %ic_fs)
  %check6 = icmp ne i32 %pu_ss, 0
  br i1 %check6, label %ss_next, label %args_error
ss_next:
  %ssi1 = add i32 %ssi, 1
  %ssm = icmp slt i32 %ssi1, %sslen
  br i1 %ssm, label %ss_loop, label %merge_tests

merge_tests:
  %mti = phi i32 [ 0, %ms_next ], [ 0, %scan_proj_go ], [ 0, %scan_proj_go_ok5 ], [ 0, %ss_next ], [ %mti1, %merge_tests_ok7 ]
  %mts = call ptr @lml_str_list_get(ptr %test_only, i32 %mti)
  %pu3 = call i32 @lml_str_list_push_unique(ptr %all_srcs, ptr %mts, i32 %ic_fs)
  %check7 = icmp ne i32 %pu3, 0
  br i1 %check7, label %merge_tests_ok7, label %args_error
merge_tests_ok7:
  %mti1 = add i32 %mti, 1
  %mtm = icmp slt i32 %mti1, %tocnt
  br i1 %mtm, label %merge_tests, label %cc_test

cc_test:
  %root = call i32 @confined_dir(ptr %cwd, ptr @s_build, ptr %build_dir, i32 1024)
  %root_ok = icmp ne i32 %root, 0
  br i1 %root_ok, label %prepare_objects, label %path_error
prepare_objects:
  %cpu_c0 = load i8, ptr %eff_cpu_s, align 1
  %has_cpu = icmp ne i8 %cpu_c0, 0
  %jtb = call i32 @confined_dir(ptr %build_dir, ptr @s_tobj_dir, ptr %tobj_base, i32 1024)
  %jtb_ok = icmp ne i32 %jtb, 0
  br i1 %jtb_ok, label %build_ttag, label %path_error
build_ttag:
  %tt1 = call i32 @lml_str_copy(ptr %tgt_tag, i32 192, ptr %ho)
  %tt2 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt3 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr %ha)
  %to_m0 = icmp eq i32 %eff_mode, 0
  %to_m1 = icmp eq i32 %eff_mode, 1
  %to_m2 = icmp eq i32 %eff_mode, 2
  %to_m3 = icmp eq i32 %eff_mode, 3
  %to_s0 = select i1 %to_m0, ptr @s_opt_oz, ptr @s_opt_o3
  %to_s1 = select i1 %to_m1, ptr @s_opt_o0, ptr %to_s0
  %to_s2 = select i1 %to_m2, ptr @s_opt_o1, ptr %to_s1
  %to_s = select i1 %to_m3, ptr @s_opt_o2, ptr %to_s2
  %tt4 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt5 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr %to_s)
  br i1 %has_cpu, label %tag_add_cpu, label %tag_chk_thin
tag_add_cpu:
  call void @cli_path_sanitize_id(ptr %eff_cpu_s, ptr %cpu_san, i32 64)
  %tt6 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt7 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr %cpu_san)
  br label %tag_chk_thin
tag_chk_thin:
  br i1 %is_thin_b, label %tag_add_thin, label %tag_chk_pgo
tag_add_thin:
  %tt8 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt9 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @s_thin)
  br label %tag_chk_pgo
tag_chk_pgo:
  %tep_c0 = load i8, ptr %eff_prof, align 1
  %thas_pgo = icmp ne i8 %tep_c0, 0
  br i1 %thas_pgo, label %tag_add_pgo, label %run_cc
tag_add_pgo:
  %tt10 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @m_dash)
  %tt11 = call i32 @lml_str_append(ptr %tgt_tag, i32 192, ptr @s_pgo)
  br label %run_cc
run_cc:
  %jtd = call i32 @confined_dir(ptr %tobj_base, ptr %tgt_tag, ptr %tobj_dir, i32 1024)
  %base_ok = call i32 @cli_join_confined(ptr %build_dir, ptr @s_test_exe_u, ptr %runner_base, i32 1024)
  %paths = and i32 %jtd, %base_ok
  %valid = icmp ne i32 %paths, 0
  br i1 %valid, label %runner_path, label %path_error
runner_path:
  %pid = call i32 @lml_os_pid()
  %win_ext = zext i1 %is_win to i32
  %jtd_e = call i32 @make_build_temp_path(ptr %runner_base, ptr @m_us, i32 %eff_mode, i32 %pid, i32 %win_ext, ptr %texe, i32 1024)
  %jtd_ok = icmp ne i32 %jtd_e, 0
  br i1 %jtd_ok, label %prep_ttcache, label %path_error
prep_ttcache:
  br i1 %is_thin_b, label %mk_ttcache, label %lk_test
mk_ttcache:
  %tjtc = call i32 @confined_dir(ptr %tobj_dir, ptr @s_thin_cache, ptr %thin_cache_dir, i32 1024)
  %tjtc_ok = icmp ne i32 %tjtc, 0
  br i1 %tjtc_ok, label %lk_test, label %path_error
lk_test:
  br i1 %is_win, label %do_trc, label %mkdirs
do_trc:
  %trc_f = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 4
  %trc_ok = call i32 @compile_rc_if_needed(ptr %cwd, ptr %tobj_dir, ptr %trc_f, ptr %rc_exe, ptr %res_full, ptr %has_res_v)
  %trc_g = icmp ne i32 %trc_ok, 0
  br i1 %trc_g, label %mkdirs, label %fail_all
mkdirs:
  br i1 %is_thin_b, label %mk_ttcache_d, label %exec_cc_t
mk_ttcache_d:
  %tmktc = call i32 @cli_mkdir_p(ptr %thin_cache_dir)
  %cache_ok = icmp ne i32 %tmktc, 0
  br i1 %cache_ok, label %exec_cc_t, label %path_error
exec_cc_t:
  %cc_ok = call i32 @compile_sources(ptr %clang_exe, ptr %clang_ver, ptr %ht, ptr %ha, ptr %all_srcs, ptr %tobj_dir, i32 %eff_mode, ptr %eff_cpu_s, i32 %eff_lto_thin, ptr %eff_prof, i32 %eff_jobs, i32 %is_reb, ptr %bcs, ptr %recompiled_v, ptr %bypass_cache)
  %cc_g = icmp ne i32 %cc_ok, 0
  br i1 %cc_g, label %do_lk_test, label %fail_all

do_lk_test:
  %thrv = load i32, ptr %has_res_v, align 4
  %thrb = icmp ne i32 %thrv, 0
  %tuse_res = select i1 %thrb, ptr %res_full, ptr null
  %trl_lp = getelementptr %struct.LmlStrList, ptr %rlibs, i64 0, i32 1
  %trl_cnt = load i32, ptr %trl_lp, align 4
  %tac_m_p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 6
  %tac_m = load i32, ptr %tac_m_p, align 4
  %tac_r_p = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 4
  %tac_r = load i32, ptr %tac_r_p, align 4
  %tac_any = or i32 %tac_m, %tac_r
  %tdyn_a = icmp ne i32 %tac_any, 0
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

  %skip_crt = or i1 %tdyn_a, %tis_lin_dyn
  store i1 true, ptr %linking
  %bypass = load i1, ptr %bypass_cache
  %cache_path = select i1 %bypass, ptr null, ptr %thin_cache_dir
  %lk_ok = call i32 @link_binary(ptr %tuse_lnk, ptr %ht, ptr %ha, ptr %sdk_lib, ptr %bcs, ptr %tuse_res, ptr %rlibs, ptr %texe, i32 %os_k, i32 0, ptr %tent, i32 %eff_mode, ptr %eff_cpu_s, i32 %telf_mode, i32 %eff_lto_thin, ptr %cache_path, ptr %eff_prof)
  %lk_g = icmp ne i32 %lk_ok, 0
  br i1 %lk_g, label %verify_test, label %fail_all
verify_test:
  %verified = call i32 @check_binary(ptr %texe, i32 %os_k, i32 %trl_cnt, i1 %skip_crt)
  %verified_ok = icmp ne i32 %verified, 0
  br i1 %verified_ok, label %run_test, label %fail_all
run_test:
  call void @lml_str_list_init(ptr %run_argv)
  %rt0 = call i32 @lml_str_list_push_dup(ptr %run_argv, ptr %texe)
  %check8 = icmp ne i32 %rt0, 0
  br i1 %check8, label %run_test_ok8, label %fail_run_args
run_test_ok8:
  %rp = call i32 @cli_run_argv(ptr %run_argv, ptr %cwd, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %run_argv)
  %ecv = load i32, ptr %ec, align 4
  %ran = icmp ne i32 %rp, 0
  %ret_code = select i1 %ran, i32 %ecv, i32 1
  br label %cleanup
fail_run_args:
  call void @lml_str_list_free(ptr %run_argv)
  br label %fail_all
path_error:
  call void @cli_err(ptr @m_err_path)
  br label %fail_all
scan_error:
  call void @cli_err(ptr @m_err_scan)
  br label %fail_all
args_error:
  call void @cli_err(ptr @m_oom)
  br label %fail_all
fail_all:
  br label %cleanup
cleanup:
  %result = phi i32 [ %ret_code, %run_test_ok8 ], [ 1, %fail_all ]
  call void @drop_resource(ptr %res_full, ptr %has_res_v)
  %started = load i1, ptr %linking
  br i1 %started, label %remove_runner, label %free_lists
remove_runner:
  %del = call i32 @cli_delete_file(ptr %texe)
  br label %free_lists
free_lists:
  call void @lml_str_list_free(ptr %bcs)
  call void @lml_str_list_free(ptr %all_srcs)
  call void @lml_str_list_free(ptr %scanned_srcs)
  call void @lml_str_list_free(ptr %test_only)
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 %result
}

; ============================================================================
; `lml decls|doc [-o <file>] [--dev] [--target <os-arch>]` & `lml clean` (M6)
; ============================================================================

; A borrowed argument slice hides the lint mode from the existing target/dev parser.
define internal i32 @cmd_decls(ptr %args, i1 %doc, i32 %mode) nounwind {
entry:
  %view = alloca %struct.LmlStrList, align 8
  %options = alloca %struct.CliOptions, align 8
  %cwd = alloca [1024 x i8], align 1
  %man_path = alloca [1024 x i8], align 1
  %tgt_os = alloca [32 x i8], align 1
  %tgt_arch = alloca [32 x i8], align 1
  %tgt_triple = alloca [64 x i8], align 1
  %m = alloca %struct.LmlManifest, align 8
  %res = alloca %struct.LmlResolved, align 8
  %analyze = icmp ne i32 %mode, 0
  %raw = load %struct.LmlStrList, ptr %args
  %base = extractvalue %struct.LmlStrList %raw, 0
  %len = extractvalue %struct.LmlStrList %raw, 1
  %rest = getelementptr ptr, ptr %base, i32 1
  %count = sub i32 %len, 1
  %v0 = insertvalue %struct.LmlStrList %raw, ptr %rest, 0
  %v1 = insertvalue %struct.LmlStrList %v0, i32 %count, 1
  store %struct.LmlStrList %v1, ptr %view
  %input = select i1 %analyze, ptr %view, ptr %args
  %parsed = call i1 @read_options(ptr %input, i32 2, ptr %options)
  br i1 %parsed, label %run, label %bad_options
bad_options:
  ret i32 1

run:
  %opts = load %struct.CliOptions, ptr %options, align 8
  %inc_dev = extractvalue %struct.CliOptions %opts, 4
  %tgt_arg = extractvalue %struct.CliOptions %opts, 0, 5
  %out_f = extractvalue %struct.CliOptions %opts, 0, 6
  %out_set = icmp ne ptr %out_f, null
  %bad_mode = and i1 %analyze, %out_set
  br i1 %bad_mode, label %bad_output, label %target
bad_output:
  call void @cli_err(ptr @m_analysis)
  ret i32 1
target:
  %tok = call i32 @resolve_target(ptr %tgt_arg, ptr %tgt_os, i32 32, ptr %tgt_arch, i32 32, ptr %tgt_triple, i32 64)
  %tok_b = icmp ne i32 %tok, 0
  br i1 %tok_b, label %do_load, label %ret1_early
ret1_early:
  ret i32 1
do_load:
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cwd_ok = icmp sgt i32 %nc, 0
  br i1 %cwd_ok, label %have_cwd, label %bad_cwd
bad_cwd:
  call void @cli_err(ptr @m_input)
  ret i32 1
have_cwd:
  %jmd = call i32 @cli_path_join(ptr %cwd, ptr @s_lml_json, ptr %man_path, i32 1024)
  %jmd_ok = icmp ne i32 %jmd, 0
  br i1 %jmd_ok, label %load_dman, label %no_man
load_dman:
  %ld = call i32 @cli_manifest_load(ptr %man_path, ptr %tgt_os, ptr %tgt_arch, ptr %m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %resolve, label %no_man
no_man:
  call void @cli_err(ptr @m_err_man)
  ret i32 1
resolve:
  %supported = call i32 @cli_pkg_supports_target(ptr %m, ptr %tgt_os, ptr %tgt_arch)
  %compatible = icmp ne i32 %supported, 0
  br i1 %compatible, label %resolve_deps, label %unsupported
unsupported:
  call void @cli_err(ptr @m_err_plat)
  call void @cli_err(ptr %tgt_os)
  call void @cli_err(ptr @m_dash)
  call void @cli_err(ptr %tgt_arch)
  call void @cli_err(ptr @m_nl)
  br label %fail_m
resolve_deps:
  %rs = call i32 @cli_resolve_all(ptr %cwd, ptr %m, ptr %tgt_os, ptr %tgt_arch, i32 %inc_dev, i32 0, ptr %res)
  %rs_ok = icmp ne i32 %rs, 0
  br i1 %rs_ok, label %emit, label %fail_m
fail_m:
  call void @cli_manifest_free(ptr %m)
  ret i32 1
emit:
  %rsrcs = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  br i1 %analyze, label %collect, label %publish
publish:
  %normal = call i32 @cli_cmd_decls(ptr %rsrcs, ptr %out_f, i1 %doc)
  br label %release
collect:
  ; Resolver owns rsrcs. Append copies of the project's target-selected sources.
  %app = getelementptr %struct.LmlManifest, ptr %m, i32 0, i32 8
  %app_len = getelementptr %struct.LmlStrList, ptr %app, i32 0, i32 1
  %napp = load i32, ptr %app_len
  %implicit = icmp eq i32 %napp, 0
  br i1 %implicit, label %check_src, label %choose
check_src:
  ; An existing src/ takes precedence even with --dev. A scan error
  ; must not silently switch analysis to the test files.
  %kind = call i32 @cli_path_kind_nofollow(ptr @s_src_dir)
  %missing = icmp eq i32 %kind, 0
  br i1 %missing, label %check_tests, label %scan
check_tests:
  %tests = getelementptr %struct.LmlManifest, ptr %m, i32 0, i32 9
  %tests_len = getelementptr %struct.LmlStrList, ptr %tests, i32 0, i32 1
  %ntests = load i32, ptr %tests_len
  %has_tests = icmp ne i32 %ntests, 0
  %dev = icmp ne i32 %inc_dev, 0
  %use_tests = and i1 %has_tests, %dev
  %missing_msg = select i1 %has_tests, ptr @m_lint_dev, ptr @m_err_nosrc
  br i1 %use_tests, label %choose, label %failure
choose:
  %own = phi ptr [ %app, %collect ], [ %tests, %check_tests ]
  %size = phi i32 [ %napp, %collect ], [ %ntests, %check_tests ]
  br label %append
scan:
  %found = call i32 @cli_scan_files_ext_checked(ptr @s_src_dir, ptr @s_ext_ll, i32 1, ptr %rsrcs)
  %scanned = icmp ne i32 %found, 0
  br i1 %scanned, label %inspect, label %failure
append:
  %idx = phi i32 [ 0, %choose ], [ %next, %more ]
  %name = call ptr @lml_str_list_get(ptr %own, i32 %idx)
  %ok = call i32 @lml_str_list_push_unique(ptr %rsrcs, ptr %name, i32 0)
  %copied = icmp ne i32 %ok, 0
  br i1 %copied, label %more, label %failure
more:
  %next = add i32 %idx, 1
  %done = icmp eq i32 %next, %size
  br i1 %done, label %inspect, label %append
failure:
  %error = phi ptr [ %missing_msg, %check_tests ], [ @m_err_scan, %scan ], [ @m_lint_copy, %append ]
  call void @cli_err(ptr %error)
  br label %release
inspect:
  %result = call i32 @cli_analyze(ptr %rsrcs, i32 %mode)
  br label %release
release:
  %rc = phi i32 [ %result, %inspect ], [ %normal, %publish ], [ 1, %failure ]
  call void @cli_resolved_free(ptr %res)
  call void @cli_manifest_free(ptr %m)
  ret i32 %rc
}

define internal i32 @cmd_clean(ptr %args) nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %extra = icmp sgt i32 %argc, 2
  br i1 %extra, label %err_extra, label %do_clean
err_extra:
  %ea = call ptr @lml_str_list_get(ptr %args, i32 2)
  call void @cli_err(ptr @m_err_xarg)
  call void @cli_err(ptr %ea)
  call void @cli_err(ptr @m_nl)
  ret i32 1
do_clean:
  %kind = call i32 @cli_path_kind_nofollow(ptr @s_build)
  %missing = icmp eq i32 %kind, 0
  br i1 %missing, label %done_ok, label %rm_dir
rm_dir:
  %r = call i32 @cli_remove_rel_dir_in_cwd(ptr @s_build)
  %r_ok = icmp ne i32 %r, 0
  br i1 %r_ok, label %done_ok, label %err_rm
err_rm:
  call void @cli_err(ptr @m_err_clean)
  ret i32 1
done_ok:
  call void @cli_out(ptr @m_cleaned)
  ret i32 0
}

; ============================================================================
; Portable Entry Point (invoked by cli/os_win/linux/macos.ll)
; ============================================================================

define dso_local i32 @lml_entry() nounwind {
entry:
  %args = alloca %struct.LmlStrList, align 8
  %cwd = alloca [1024 x i8], align 1
  %parsed = call i32 @cli_get_args_checked(ptr %args)
  %parsed_ok = icmp ne i32 %parsed, 0
  br i1 %parsed_ok, label %read_args, label %input_failure
input_failure:
  call void @cli_err(ptr @m_input)
  ret i32 1
read_args:
  %lp = getelementptr %struct.LmlStrList, ptr %args, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %no_cmd = icmp slt i32 %argc, 2
  br i1 %no_cmd, label %do_help, label %dispatch

dispatch:
  %cmd = call ptr @lml_str_list_get(ptr %args, i32 1)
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
  %flagged = icmp sge i32 %argc, 3
  br i1 %flagged, label %lint_mode, label %lint_plain
lint_mode:
  %flag = call ptr @lml_str_list_get(ptr %args, i32 2)
  %abi = call i32 @lml_str_eq(ptr %flag, ptr @f_abi)
  %dup = call i32 @lml_str_eq(ptr %flag, ptr @f_dups)
  %twice = shl i32 %dup, 1
  %mode = or i32 %abi, %twice
  %analysis = icmp ne i32 %mode, 0
  br i1 %analysis, label %lint_project, label %lint_plain
lint_project:
  %report = call i32 @cmd_decls(ptr %args, i1 false, i32 %mode)
  br label %exit_app
lint_plain:
  %lint_extra = icmp sgt i32 %argc, 3
  br i1 %lint_extra, label %lint_err_extra, label %lint_chk_arg
lint_err_extra:
  %lea = call ptr @lml_str_list_get(ptr %args, i32 3)
  call void @cli_err(ptr @m_err_xarg)
  call void @cli_err(ptr %lea)
  call void @cli_err(ptr @m_nl)
  br label %exit_app
lint_chk_arg:
  %has_tgt = icmp eq i32 %argc, 3
  br i1 %has_tgt, label %lint_arg_chk, label %lint_cwd
lint_arg_chk:
  %ltgt = call ptr @lml_str_list_get(ptr %args, i32 2)
  %lc0 = load i8, ptr %ltgt, align 1
  %is_lfl = icmp eq i8 %lc0, 45
  br i1 %is_lfl, label %lint_err_opt, label %lint_arg
lint_err_opt:
  call void @cli_err(ptr @m_err_opt)
  call void @cli_err(ptr %ltgt)
  call void @cli_err(ptr @m_nl)
  br label %exit_app
lint_arg:
  %rl1 = call i32 @cli_cmd_lint(ptr %ltgt)
  br label %exit_app
lint_cwd:
  %nc = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cwd_ok = icmp sgt i32 %nc, 0
  br i1 %cwd_ok, label %have_cwd, label %bad_cwd
bad_cwd:
  call void @lml_str_list_free(ptr %args)
  call void @cli_err(ptr @m_input)
  ret i32 1
have_cwd:
  %rl2 = call i32 @cli_cmd_lint(ptr %cwd)
  br label %exit_app

chk_decls:
  %e_d = call i32 @lml_str_eq(ptr %cmd, ptr @c_decls)
  %is_d = icmp ne i32 %e_d, 0
  %e_doc = call i32 @lml_str_eq(ptr %cmd, ptr @c_doc)
  %doc = icmp ne i32 %e_doc, 0
  %api = or i1 %is_d, %doc
  br i1 %api, label %do_decls, label %chk_clean
do_decls:
  %arg2 = icmp sge i32 %argc, 3
  %maybe_shared = and i1 %is_d, %arg2
  br i1 %maybe_shared, label %decls_mode, label %decls_plain
decls_mode:
  %option = call ptr @lml_str_list_get(ptr %args, i32 2)
  %check = call i32 @lml_str_eq(ptr %option, ptr @f_check)
  %sync = call i32 @lml_str_eq(ptr %option, ptr @f_sync)
  %either = or i32 %sync, %check
  %manage = icmp ne i32 %either, 0
  br i1 %manage, label %shared_opts, label %decls_plain
shared_opts:
  %too_many = icmp sgt i32 %argc, 4
  br i1 %too_many, label %bad_shared, label %shared_arg
shared_arg:
  %path_set = icmp eq i32 %argc, 4
  br i1 %path_set, label %shared_path, label %shared_run
shared_path:
  %where = call ptr @lml_str_list_get(ptr %args, i32 3)
  %byte = load i8, ptr %where
  %opt = icmp eq i8 %byte, 45
  br i1 %opt, label %bad_shared, label %shared_run
bad_shared:
  call void @cli_err(ptr @m_analysis)
  br label %exit_app
shared_run:
  %path = phi ptr [ @here, %shared_arg ], [ %where, %shared_path ]
  %write = icmp ne i32 %sync, 0
  %shared_rc = call i32 @cli_shared(ptr %path, i1 %write)
  br label %exit_app
decls_plain:
  %rd = call i32 @cmd_decls(ptr %args, i1 %doc, i32 0)
  br label %exit_app

chk_clean:
  %e_cl = call i32 @lml_str_eq(ptr %cmd, ptr @c_clean)
  %is_cl = icmp ne i32 %e_cl, 0
  br i1 %is_cl, label %do_clean, label %unknown
do_clean:
  %rcl = call i32 @cmd_clean(ptr %args)
  br label %exit_app

unknown:
  call void @cli_err(ptr @m_err_cmd)
  call void @cli_err(ptr %cmd)
  call void @cli_err(ptr @m_nl)
  br label %exit_app

exit_app:
  %code = phi i32 [ %rh, %do_help ], [ %rv, %do_ver ], [ %ri, %do_init ],
                  [ %ra, %do_add ], [ %rr, %do_rm ], [ %rin, %do_inst ],
                  [ %rb, %do_build ], [ %rt, %do_test ], [ 1, %lint_err_extra ],
                  [ 1, %lint_err_opt ], [ %rl1, %lint_arg ], [ %rl2, %have_cwd ],
                  [ %report, %lint_project ], [ %shared_rc, %shared_run ], [ 1, %bad_shared ],
                  [ %rd, %decls_plain ], [ %rcl, %do_clean ], [ 1, %unknown ]
  call void @lml_str_list_free(ptr %args)
  ret i32 %code
}
