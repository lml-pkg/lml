; cli/manifest_lock.ll -- Manifest (lml.json / lml-pkg.json), lockfile (lml.lock),
; and target-aware recursive dependency resolver (path:, github:, git:) using lml/json.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlJsonCursor = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; Dependency key/spec pair (640 bytes)
%struct.LmlDep = type { [128 x i8], [512 x i8] }

; Project or package manifest
; 0: name, 1: version, 2: entry, 3: subsystem, 4: rc, 5: out,
; 6: allow_crt, 7: is_pkg,
; 8: sources, 9: test_sources, 10: test_exclude, 11: libs,
; 12: deps, 13: dep_len, 14: dep_cap,
; 15: dev_deps, 16: dev_dep_len, 17: dev_dep_cap,
; 18: platforms, 19: opt_level, 20: cpu,
; 21: win_libs, 22: raw_targets (ptr), 23: extra_keys, 24: extra_vals,
; 25: lto, 26: profile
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

; Lockfile entry: 0: name, 1: spec, 2: path, 3: commit
%struct.LmlLockEntry = type { [128 x i8], [512 x i8], [512 x i8], [68 x i8] }
%struct.LmlLockFile = type { ptr, i32, i32 }

; Resolved dependency graph output
; 0: pkg_names, 1: sources, 2: libs, 3: lock, 4: allow_crt
%struct.LmlResolved = type { %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList, %struct.LmlLockFile, i32 }

; Monotonic staging counter for unique temporary directories
@g_stage_seq = internal global i32 0, align 4

; lml/core & lml/json imports
declare ptr @memset(ptr, i32, i64)
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @memmove(ptr, ptr, i64)
declare ptr @lml_alloc_zero(i64)
declare ptr @lml_realloc(ptr, i64)
declare void @lml_free(ptr)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_u8(ptr, i8)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
declare i32 @lml_buf_push_cstr(ptr, ptr)
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare i32 @lml_buf_push_u64_hex16(ptr, i64)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr captures(address_is_null), ptr captures(address_is_null)) nounwind memory(read)
declare i32 @lml_str_eq_ascii_icase(ptr, ptr)
declare i32 @lml_str_starts_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare void @lml_str_trim_inplace(ptr)

declare i32 @lml_json_append_escaped_string(ptr, ptr, i32)
declare void @lml_json_init(ptr, ptr, i32)
declare i32 @lml_json_peek_byte(ptr)
declare void @lml_json_skip_ws(ptr)
declare i32 @lml_json_consume_if_byte(ptr, i32)
declare i32 @lml_json_parse_string_cstr(ptr, ptr, i32)
declare i32 @lml_json_parse_bool(ptr, ptr)
declare i32 @lml_json_skip_value(ptr, i32)

; cli/os_* imports
declare void @lml_str_list_init(ptr)
declare void @lml_str_list_free(ptr)
declare i32 @lml_str_list_push_dup(ptr, ptr)
declare ptr @lml_str_list_get(ptr, i32)
declare i32 @lml_str_list_index_of(ptr, ptr, i32)
declare i32 @lml_str_list_push_unique(ptr, ptr, i32)
declare i64 @cli_hash_cstr(ptr captures(address_is_null)) nounwind memory(read)
declare void @cli_out(ptr)
declare void @cli_err(ptr)
declare i32 @cli_dir_is_case_insensitive(ptr)
declare i32 @cli_path_kind_nofollow(ptr)
declare i32 @cli_run_argv_stdout(ptr, ptr, ptr, ptr)
declare i32 @cli_validate_lib_entries(ptr, i32)
declare i32 @cli_get_home(ptr, i32)
declare i32 @lml_os_pid()
declare void @cli_path_dirname(ptr, ptr, i32)
declare i32 @cli_path_join(ptr, ptr, ptr, i32)
declare void @cli_path_sanitize_id(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare hidden i1 @cli_mkdir_exclusive(ptr)
declare hidden i64 @cli_lock_cache(ptr)
declare hidden void @cli_unlock_cache(i64)
declare i32 @cli_move_dir_atomic(ptr, ptr)
declare i32 @cli_remove_dir_recursive(ptr)
declare i32 @cli_run_argv(ptr, ptr, ptr, ptr)
declare i32 @cli_find_tool(ptr, ptr, i32)

; JSON field keys
@k_name = private unnamed_addr constant [5 x i8] c"name\00", align 1
@k_version = private unnamed_addr constant [8 x i8] c"version\00", align 1
@k_entry = private unnamed_addr constant [6 x i8] c"entry\00", align 1
@k_subsystem = private unnamed_addr constant [10 x i8] c"subsystem\00", align 1
@k_rc = private unnamed_addr constant [3 x i8] c"rc\00", align 1
@k_out = private unnamed_addr constant [4 x i8] c"out\00", align 1
@k_opt_level = private unnamed_addr constant [9 x i8] c"optLevel\00", align 1
@k_cpu = private unnamed_addr constant [4 x i8] c"cpu\00", align 1
@k_lto = private unnamed_addr constant [4 x i8] c"lto\00", align 1
@k_profile = private unnamed_addr constant [8 x i8] c"profile\00", align 1
@k_allow_crt = private unnamed_addr constant [9 x i8] c"allowCrt\00", align 1
@k_sources = private unnamed_addr constant [8 x i8] c"sources\00", align 1
@k_test_sources = private unnamed_addr constant [12 x i8] c"testSources\00", align 1
@k_test_exclude = private unnamed_addr constant [12 x i8] c"testExclude\00", align 1
@k_win_libs = private unnamed_addr constant [8 x i8] c"winLibs\00", align 1
@k_libs = private unnamed_addr constant [5 x i8] c"libs\00", align 1
@k_platforms = private unnamed_addr constant [10 x i8] c"platforms\00", align 1
@k_targets = private unnamed_addr constant [8 x i8] c"targets\00", align 1
@k_deps = private unnamed_addr constant [13 x i8] c"dependencies\00", align 1
@k_dev_deps = private unnamed_addr constant [16 x i8] c"devDependencies\00", align 1
@k_test_deps = private unnamed_addr constant [17 x i8] c"testDependencies\00", align 1
@k_packages = private unnamed_addr constant [9 x i8] c"packages\00", align 1
@k_spec = private unnamed_addr constant [5 x i8] c"spec\00", align 1
@k_commit = private unnamed_addr constant [7 x i8] c"commit\00", align 1
@k_path = private unnamed_addr constant [5 x i8] c"path\00", align 1

; Spec prefixes, schemes & paths
@s_pfx_path = private unnamed_addr constant [6 x i8] c"path:\00", align 1
@s_pfx_gh = private unnamed_addr constant [8 x i8] c"github:\00", align 1
@s_pfx_git = private unnamed_addr constant [5 x i8] c"git:\00", align 1
@s_sch_https = private unnamed_addr constant [9 x i8] c"https://\00", align 1
@s_sch_http = private unnamed_addr constant [8 x i8] c"http://\00", align 1
@s_sch_ssh = private unnamed_addr constant [7 x i8] c"ssh://\00", align 1
@s_sch_git = private unnamed_addr constant [7 x i8] c"git://\00", align 1
@s_gh_url = private unnamed_addr constant [20 x i8] c"https://github.com/\00", align 1
@s_dot_lock = private unnamed_addr constant [6 x i8] c".lock\00", align 1
@s_dot_git = private unnamed_addr constant [5 x i8] c".git\00", align 1
@s_head = private unnamed_addr constant [5 x i8] c"HEAD\00", align 1
@s_pkg_json = private unnamed_addr constant [13 x i8] c"lml-pkg.json\00", align 1
@s_lock_json = private unnamed_addr constant [9 x i8] c"lml.lock\00", align 1
@s_lml_cache_rel = private unnamed_addr constant [11 x i8] c".lml/cache\00", align 1
@s_lml_locks_rel = private unnamed_addr constant [11 x i8] c".lml/locks\00", align 1
@s_lml_store_rel = private unnamed_addr constant [11 x i8] c".lml/store\00", align 1
@s_git_tool = private unnamed_addr constant [4 x i8] c"git\00", align 1
@s_win_os = private unnamed_addr constant [8 x i8] c"windows\00", align 1
@s_mac_os = private unnamed_addr constant [6 x i8] c"macos\00", align 1
@s_framework = private unnamed_addr constant [11 x i8] c"-framework\00", align 1
@s_arch_x86_64 = private unnamed_addr constant [7 x i8] c"x86_64\00", align 1
@s_arch_aarch64 = private unnamed_addr constant [8 x i8] c"aarch64\00", align 1
@s_arch_x64 = private unnamed_addr constant [4 x i8] c"x64\00", align 1
@s_arch_arm64 = private unnamed_addr constant [6 x i8] c"arm64\00", align 1
@s_dash = private unnamed_addr constant [2 x i8] c"-\00", align 1
@s_us = private unnamed_addr constant [2 x i8] c"_\00", align 1
@s_tmp_dot = private unnamed_addr constant [6 x i8] c".tmp.\00", align 1
@s_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@s_dotdot = private unnamed_addr constant [3 x i8] c"..\00", align 1

; JSON formatting pieces
@j_open = private unnamed_addr constant [3 x i8] c"{\0A\00", align 1
@j_close = private unnamed_addr constant [3 x i8] c"}\0A\00", align 1
@j_nl = private unnamed_addr constant [2 x i8] c"\0A\00", align 1
@j_comma_nl = private unnamed_addr constant [3 x i8] c",\0A\00", align 1
@j_ind2 = private unnamed_addr constant [3 x i8] c"  \00", align 1
@j_ind4 = private unnamed_addr constant [5 x i8] c"    \00", align 1
@j_ind6 = private unnamed_addr constant [7 x i8] c"      \00", align 1
@j_colon = private unnamed_addr constant [3 x i8] c": \00", align 1
@j_true = private unnamed_addr constant [5 x i8] c"true\00", align 1
@j_lock_hdr = private unnamed_addr constant [35 x i8] c"{\0A  \22version\22: 1,\0A  \22packages\22: {\0A\00", align 1
@j_lock_ftr = private unnamed_addr constant [7 x i8] c"  }\0A}\0A\00", align 1

; Git argv token constants (no shell quoting!)
@ga_clone = private unnamed_addr constant [6 x i8] c"clone\00", align 1
@ga_bare = private unnamed_addr constant [7 x i8] c"--bare\00", align 1
@ga_c = private unnamed_addr constant [3 x i8] c"-c\00", align 1
@ga_no_ext = private unnamed_addr constant [25 x i8] c"protocol.ext.allow=never\00", align 1
@ga_no_sym = private unnamed_addr constant [20 x i8] c"core.symlinks=false\00", align 1
@ga_no_hooks = private unnamed_addr constant [25 x i8] c"core.hooksPath=/dev/null\00", align 1
@ga_dashdash = private unnamed_addr constant [3 x i8] c"--\00", align 1
@ga_C = private unnamed_addr constant [3 x i8] c"-C\00", align 1
@ga_fetch = private unnamed_addr constant [6 x i8] c"fetch\00", align 1
@ga_origin = private unnamed_addr constant [7 x i8] c"origin\00", align 1
@ga_ref_heads = private unnamed_addr constant [27 x i8] c"+refs/heads/*:refs/heads/*\00", align 1
@ga_ref_tags = private unnamed_addr constant [25 x i8] c"+refs/tags/*:refs/tags/*\00", align 1
@ga_q = private unnamed_addr constant [3 x i8] c"-q\00", align 1
@ga_revp = private unnamed_addr constant [10 x i8] c"rev-parse\00", align 1
@ga_verify = private unnamed_addr constant [9 x i8] c"--verify\00", align 1
@ga_eoo = private unnamed_addr constant [17 x i8] c"--end-of-options\00", align 1
@ga_commit_sfx = private unnamed_addr constant [10 x i8] c"^{commit}\00", align 1
@ga_gitdir_pfx = private unnamed_addr constant [11 x i8] c"--git-dir=\00", align 1
@ga_wt_pfx = private unnamed_addr constant [13 x i8] c"--work-tree=\00", align 1
@ga_restore = private unnamed_addr constant [8 x i8] c"restore\00", align 1
@ga_source = private unnamed_addr constant [9 x i8] c"--source\00", align 1
@ga_worktree = private unnamed_addr constant [11 x i8] c"--worktree\00", align 1
@ga_default = private unnamed_addr constant [17 x i8] c"refs/lml/default\00", align 1
@ga_fetch_default = private unnamed_addr constant [23 x i8] c"+HEAD:refs/lml/default\00", align 1

; Error / status messages
@e_no_pkg = private unnamed_addr constant [32 x i8] c"lml: missing package manifest: \00", align 1
@e_bad_spec = private unnamed_addr constant [31 x i8] c"lml: unsupported dep spec for \00", align 1
@e_bad_url = private unnamed_addr constant [30 x i8] c"lml: invalid git URL/ref for \00", align 1
@e_bad_sha = private unnamed_addr constant [39 x i8] c"lml: invalid commit hash in lml.lock: \00", align 1
@e_bad_lock = private unnamed_addr constant [36 x i8] c"lml: invalid or corrupted lml.lock\0A\00", align 1
@e_depth = private unnamed_addr constant [35 x i8] c"lml: dependency depth exceeds 64: \00", align 1
@e_lib = private unnamed_addr constant [26 x i8] c"lml: invalid library list\00", align 1
@e_oom = private unnamed_addr constant [20 x i8] c"lml: out of memory\0A\00", align 1
@e_stage = private unnamed_addr constant [46 x i8] c"lml: cannot create Git staging directory for \00", align 1
@e_cache_lock = private unnamed_addr constant [32 x i8] c"lml: cannot lock Git cache for \00", align 1
@e_home = private unnamed_addr constant [45 x i8] c"lml: home directory missing or too long for \00", align 1
@e_bad_path = private unnamed_addr constant [31 x i8] c"lml: path traversal rejected: \00", align 1
@e_conflict = private unnamed_addr constant [35 x i8] c"lml: dependency spec conflict for \00", align 1
@e_no_git = private unnamed_addr constant [41 x i8] c"lml: git not found in PATH for git dep: \00", align 1
@e_git_fail = private unnamed_addr constant [26 x i8] c"lml: git command failed: \00", align 1
@e_bad_plat1 = private unnamed_addr constant [14 x i8] c"lml: package \00", align 1
@e_bad_plat2 = private unnamed_addr constant [26 x i8] c" does not support target \00", align 1
@m_fetching = private unnamed_addr constant [15 x i8] c"  [git] fetch \00", align 1
@s_colon_sp = private unnamed_addr constant [3 x i8] c": \00", align 1

; ============================================================================
; Security & Spec Validators (C1, C3, H7)
; ============================================================================

define internal i32 @is_ascii_alnum(i8 %c) nounwind memory(none) {
entry:
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %is_d = and i1 %d1, %d2
  %u1 = icmp uge i8 %c, 65
  %u2 = icmp ule i8 %c, 90
  %is_u = and i1 %u1, %u2
  %l1 = icmp uge i8 %c, 97
  %l2 = icmp ule i8 %c, 122
  %is_l = and i1 %l1, %l2
  %a1 = or i1 %is_d, %is_u
  %a2 = or i1 %a1, %is_l
  %r = zext i1 %a2 to i32
  ret i32 %r
}

; Validates 40-char (SHA-1) or 64-char (SHA-256) hex commit hash.
define dso_local i32 @cli_is_valid_hex_sha(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ret0, label %chk_len
chk_len:
  %len = call i32 @lml_str_len(ptr %s)
  %l40 = icmp eq i32 %len, 40
  %l64 = icmp eq i32 %len, 64
  %ok_len = or i1 %l40, %l64
  br i1 %ok_len, label %loop, label %ret0
loop:
  %i = phi i32 [ 0, %chk_len ], [ %i1, %step ]
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %is_d = and i1 %d1, %d2
  %u1 = icmp uge i8 %c, 65
  %u2 = icmp ule i8 %c, 70
  %is_u = and i1 %u1, %u2
  %l1 = icmp uge i8 %c, 97
  %l2 = icmp ule i8 %c, 102
  %is_l = and i1 %l1, %l2
  %h1 = or i1 %is_d, %is_u
  %is_hex = or i1 %h1, %is_l
  br i1 %is_hex, label %step, label %ret0
step:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %ret1
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Validates github: owner/repo matches ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$,
; neither segment is "." or "..", and neither starts with '-'.
define dso_local i32 @cli_validate_github_base(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ret0, label %prep
prep:
  %len = call i32 @lml_str_len(ptr %s)
  %ok_len = icmp sge i32 %len, 3
  br i1 %ok_len, label %loop, label %ret0
loop:
  %i = phi i32 [ 0, %prep ], [ %i1, %step ]
  %sl_pos = phi i32 [ -1, %prep ], [ %sl_next, %step ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %check_parts, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %is_sl = icmp eq i8 %c, 47 ; '/'
  br i1 %is_sl, label %on_sl, label %chk_ch
on_sl:
  %already = icmp sge i32 %sl_pos, 0
  br i1 %already, label %ret0, label %step
chk_ch:
  %an = call i32 @is_ascii_alnum(i8 %c)
  %is_an = icmp ne i32 %an, 0
  %is_dot = icmp eq i8 %c, 46
  %is_us = icmp eq i8 %c, 95
  %is_ds = icmp eq i8 %c, 45
  %a1 = or i1 %is_an, %is_dot
  %a2 = or i1 %is_us, %is_ds
  %ok_c = or i1 %a1, %a2
  br i1 %ok_c, label %step, label %ret0
step:
  %sl_next = phi i32 [ %i, %on_sl ], [ %sl_pos, %chk_ch ]
  %i1 = add i32 %i, 1
  br label %loop
check_parts:
  %has_sl = icmp sgt i32 %sl_pos, 0
  %r_start = add i32 %sl_pos, 1
  %r_len = sub i32 %len, %r_start
  %has_repo = icmp sgt i32 %r_len, 0
  %both = and i1 %has_sl, %has_repo
  br i1 %both, label %chk_segs, label %ret0
chk_segs:
  %c0 = load i8, ptr %s, align 1
  %o_dash = icmp eq i8 %c0, 45
  br i1 %o_dash, label %ret0, label %chk_o_dots
chk_o_dots:
  %o_d1 = icmp eq i32 %sl_pos, 1
  %o_dot0 = icmp eq i8 %c0, 46
  %o_is_dot = and i1 %o_d1, %o_dot0
  br i1 %o_is_dot, label %ret0, label %chk_o_dd
chk_o_dd:
  %o_d2 = icmp eq i32 %sl_pos, 2
  br i1 %o_d2, label %chk_o_dd2, label %chk_r
chk_o_dd2:
  %p1 = getelementptr i8, ptr %s, i64 1
  %c1 = load i8, ptr %p1, align 1
  %o_dot1 = icmp eq i8 %c1, 46
  %o_dd = and i1 %o_dot0, %o_dot1
  br i1 %o_dd, label %ret0, label %chk_r
chk_r:
  %rs64 = zext i32 %r_start to i64
  %rp = getelementptr i8, ptr %s, i64 %rs64
  %rc0 = load i8, ptr %rp, align 1
  %r_dash = icmp eq i8 %rc0, 45
  br i1 %r_dash, label %ret0, label %chk_r_dots
chk_r_dots:
  %r_d1 = icmp eq i32 %r_len, 1
  %r_dot0 = icmp eq i8 %rc0, 46
  %r_is_dot = and i1 %r_d1, %r_dot0
  br i1 %r_is_dot, label %ret0, label %chk_r_dd
chk_r_dd:
  %r_d2 = icmp eq i32 %r_len, 2
  br i1 %r_d2, label %chk_r_dd2, label %ret1
chk_r_dd2:
  %rp1 = getelementptr i8, ptr %rp, i64 1
  %rc1 = load i8, ptr %rp1, align 1
  %r_dot1 = icmp eq i8 %rc1, 46
  %r_dd = and i1 %r_dot0, %r_dot1
  br i1 %r_dd, label %ret0, label %ret1
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Validate a dotted decimal tail of an IPv6 address, up to the closing bracket.
define internal i1 @ipv4_tail(ptr %start, ptr %end) nounwind memory(read) {
entry:
  br label %loop
loop:
  %p = phi ptr [ %start, %entry ], [ %next, %step ]
  %dots = phi i32 [ 0, %entry ], [ %count, %step ]
  %value = phi i32 [ 0, %entry ], [ %new_value, %step ]
  %digits = phi i32 [ 0, %entry ], [ %new_digits, %step ]
  %done = icmp eq ptr %p, %end
  %nonempty = icmp ne i32 %digits, 0
  br i1 %done, label %finish, label %read
read:
  %c = load i8, ptr %p
  %dot = icmp eq i8 %c, 46
  br i1 %dot, label %separator, label %digit
separator:
  br i1 %nonempty, label %step, label %fail
digit:
  %d = sub i8 %c, 48
  %decimal = icmp ult i8 %d, 10
  %d32 = zext i8 %d to i32
  %tens = mul i32 %value, 10
  %v = add i32 %tens, %d32
  %fits = icmp ult i32 %v, 256
  %zero = icmp eq i32 %value, 0
  %leading_zero = and i1 %zero, %nonempty
  %valid = and i1 %decimal, %fits
  %ok = select i1 %leading_zero, i1 false, i1 %valid
  br i1 %ok, label %step, label %fail
step:
  %new_value = phi i32 [ 0, %separator ], [ %v, %digit ]
  %more = zext i1 %dot to i32
  %count = add i32 %dots, %more
  %inc = add i32 %digits, 1
  %new_digits = select i1 %dot, i32 0, i32 %inc
  %next = getelementptr i8, ptr %p, i64 1
  br label %loop
finish:
  %three = icmp eq i32 %dots, 3
  %complete = and i1 %three, %nonempty
  ret i1 %complete
fail:
  ret i1 false
}

; Exactly eight 16-bit groups, or fewer with one "::". An IPv4 tail counts as two.
define internal i1 @ipv6_literal(ptr %start, ptr %end) nounwind memory(read) {
entry:
  %first = load i8, ptr %start
  %leading = icmp eq i8 %first, 58
  br i1 %leading, label %colon, label %group
colon:
  %sep = phi ptr [ %start, %entry ], [ %p, %complete ]
  %before = phi i32 [ 0, %entry ], [ %plus, %complete ]
  %used = phi i1 [ false, %entry ], [ %compressed, %complete ]
  %after = getelementptr i8, ptr %sep, i64 1
  %second = load i8, ptr %after
  %double = icmp eq i8 %second, 58
  %at_start = icmp eq ptr %sep, %start
  %invalid = select i1 %double, i1 %used, i1 %at_start
  br i1 %invalid, label %fail, label %advance
advance:
  %skip = zext i1 %double to i64
  %from = getelementptr i8, ptr %after, i64 %skip
  %now = or i1 %used, %double
  %last = icmp eq ptr %from, %end
  %trailing = and i1 %last, %double
  br i1 %trailing, label %finish, label %group
group:
  %g = phi ptr [ %start, %entry ], [ %from, %advance ]
  %groups = phi i32 [ 0, %entry ], [ %before, %advance ]
  %compressed = phi i1 [ false, %entry ], [ %now, %advance ]
  br label %scan
scan:
  %p = phi ptr [ %g, %group ], [ %next, %digit ]
  %n = phi i32 [ 0, %group ], [ %inc, %digit ]
  %c = load i8, ptr %p
  switch i8 %c, label %digit [ i8 58, label %boundary
                               i8 93, label %boundary
                               i8 46, label %ipv4 ]
digit:
  %d = sub i8 %c, 48
  %num = icmp ult i8 %d, 10
  %lc = or i8 %c, 32
  %a = sub i8 %lc, 97
  %letter = icmp ult i8 %a, 6
  %hex = or i1 %num, %letter
  %room = icmp ult i32 %n, 4
  %ok = and i1 %hex, %room
  %inc = add i32 %n, 1
  %next = getelementptr i8, ptr %p, i64 1
  br i1 %ok, label %scan, label %fail
boundary:
  %some = icmp ne i32 %n, 0
  br i1 %some, label %complete, label %fail
complete:
  %plus = add i32 %groups, 1
  %done = icmp eq ptr %p, %end
  br i1 %done, label %finish, label %colon
ipv4:
  %tail = call i1 @ipv4_tail(ptr %g, ptr %end)
  %two = add i32 %groups, 2
  br i1 %tail, label %finish, label %fail
finish:
  %total = phi i32 [ %before, %advance ], [ %plus, %complete ], [ %two, %ipv4 ]
  %short = phi i1 [ true, %advance ], [ %compressed, %complete ], [ %compressed, %ipv4 ]
  %few = icmp ult i32 %total, 8
  %full = icmp eq i32 %total, 8
  %valid = select i1 %short, i1 %few, i1 %full
  ret i1 %valid
fail:
  ret i1 false
}

; Validates git URL: rejects control/whitespace/quote/shell chars, leading '-',
; ext::/file://, and allows only https://, http://, ssh://, git:// (with strict authority
; validation of [userinfo@]host[:port]), or SCP user@host:path.
define dso_local i32 @cli_validate_git_url(ptr captures(address_is_null) %url) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %url, null
  br i1 %is_null, label %ret0, label %chk_len
chk_len:
  %len = call i32 @lml_str_len(ptr %url)
  %ok_len = icmp sge i32 %len, 5
  br i1 %ok_len, label %chk_first, label %ret0
chk_first:
  %c0 = load i8, ptr %url, align 1
  %lead_dash = icmp eq i8 %c0, 45
  br i1 %lead_dash, label %ret0, label %scan_chars
scan_chars:
  %i = phi i32 [ 0, %chk_first ], [ %i1, %scan_step ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %chk_scheme, label %scan_rd
scan_rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %url, i64 %i64
  %c = load i8, ptr %p, align 1
  %lo = icmp ule i8 %c, 32
  %hi = icmp uge i8 %c, 127
  %b_dq = icmp eq i8 %c, 34 ; '"'
  %b_sq = icmp eq i8 %c, 39 ; '''
  %b_bt = icmp eq i8 %c, 96 ; '`'
  %b_sc = icmp eq i8 %c, 59 ; ';'
  %b_dl = icmp eq i8 %c, 36 ; '$'
  %b_bs = icmp eq i8 %c, 92 ; '\'
  %x1 = or i1 %lo, %hi
  %x2 = or i1 %b_dq, %b_sq
  %x3 = or i1 %b_bt, %b_sc
  %x4 = or i1 %b_dl, %b_bs
  %y1 = or i1 %x1, %x2
  %y2 = or i1 %x3, %x4
  %bad = or i1 %y1, %y2
  br i1 %bad, label %ret0, label %scan_step
scan_step:
  %i1 = add i32 %i, 1
  br label %scan_chars

chk_scheme:
  %s1 = call i32 @lml_str_starts_with(ptr %url, ptr @s_sch_https)
  %b1 = icmp ne i32 %s1, 0
  br i1 %b1, label %auth_8, label %chk_http
auth_8:
  br label %parse_auth

chk_http:
  %sh = call i32 @lml_str_starts_with(ptr %url, ptr @s_sch_http)
  %bh = icmp ne i32 %sh, 0
  br i1 %bh, label %auth_7, label %chk_ssh
auth_7:
  br label %parse_auth

chk_ssh:
  %s2 = call i32 @lml_str_starts_with(ptr %url, ptr @s_sch_ssh)
  %s3 = call i32 @lml_str_starts_with(ptr %url, ptr @s_sch_git)
  %s23 = or i32 %s2, %s3
  %b23 = icmp ne i32 %s23, 0
  br i1 %b23, label %auth_6, label %chk_scp
auth_6:
  br label %parse_auth

parse_auth:
  %auth_start = phi i32 [ 8, %auth_8 ], [ 7, %auth_7 ], [ 6, %auth_6 ]
  br label %find_ae
find_ae:
  %ai = phi i32 [ %auth_start, %parse_auth ], [ %ai1, %find_ae_step ]
  %ae_at_end = icmp sge i32 %ai, %len
  br i1 %ae_at_end, label %have_ae, label %find_ae_rd
find_ae_rd:
  %ai64 = zext i32 %ai to i64
  %ap = getelementptr i8, ptr %url, i64 %ai64
  %ac = load i8, ptr %ap, align 1
  %a_sl = icmp eq i8 %ac, 47 ; '/'
  %a_q = icmp eq i8 %ac, 63  ; '?'
  %a_h = icmp eq i8 %ac, 35  ; '#'
  %a_d1 = or i1 %a_sl, %a_q
  %a_done = or i1 %a_d1, %a_h
  br i1 %a_done, label %have_ae, label %find_ae_step
find_ae_step:
  %ai1 = add i32 %ai, 1
  br label %find_ae

have_ae:
  %auth_end = phi i32 [ %len, %find_ae ], [ %ai, %find_ae_rd ]
  %auth_ne = icmp sgt i32 %auth_end, %auth_start
  br i1 %auth_ne, label %scan_at, label %ret0

scan_at:
  %ati = phi i32 [ %auth_start, %have_ae ], [ %ati1, %scan_at_next ]
  %at_found = phi i32 [ -1, %have_ae ], [ %at_upd, %scan_at_next ]
  %at_done = icmp sge i32 %ati, %auth_end
  br i1 %at_done, label %chk_userinfo, label %scan_at_rd
scan_at_rd:
  %ati64 = zext i32 %ati to i64
  %atp = getelementptr i8, ptr %url, i64 %ati64
  %atc = load i8, ptr %atp, align 1
  %is_at_a = icmp eq i8 %atc, 64 ; '@'
  br i1 %is_at_a, label %on_at_a, label %scan_at_next
on_at_a:
  %dup_at = icmp sge i32 %at_found, 0
  br i1 %dup_at, label %ret0, label %scan_at_next
scan_at_next:
  %at_upd = phi i32 [ %at_found, %scan_at_rd ], [ %ati, %on_at_a ]
  %ati1 = add i32 %ati, 1
  br label %scan_at

chk_userinfo:
  %has_ui = icmp sge i32 %at_found, 0
  br i1 %has_ui, label %val_ui, label %val_host
val_ui:
  %ui_ne = icmp sgt i32 %at_found, %auth_start
  br i1 %ui_ne, label %val_ui_c0, label %ret0
val_ui_c0:
  %as64 = zext i32 %auth_start to i64
  %uip = getelementptr i8, ptr %url, i64 %as64
  %uic0 = load i8, ptr %uip, align 1
  %ui_dash = icmp eq i8 %uic0, 45
  br i1 %ui_dash, label %ret0, label %val_host_after_ui
val_host_after_ui:
  %hs_ui = add i32 %at_found, 1
  br label %val_host

val_host:
  %host_start = phi i32 [ %auth_start, %chk_userinfo ], [ %hs_ui, %val_host_after_ui ]
  %host_ne = icmp slt i32 %host_start, %auth_end
  br i1 %host_ne, label %chk_host_c0, label %ret0
chk_host_c0:
  %hs64 = zext i32 %host_start to i64
  %hsp = getelementptr i8, ptr %url, i64 %hs64
  %hc0 = load i8, ptr %hsp, align 1
  %is_lb = icmp eq i8 %hc0, 91 ; '['
  br i1 %is_lb, label %val_ipv6, label %val_reg_host_c0

val_ipv6:
  %v6_0 = add i32 %host_start, 1
  br label %v6_loop
v6_loop:
  %vi = phi i32 [ %v6_0, %val_ipv6 ], [ %vi1, %v6_step ]
  %v_end = icmp sge i32 %vi, %auth_end
  br i1 %v_end, label %ret0, label %v6_rd
v6_rd:
  %vi64 = zext i32 %vi to i64
  %vp = getelementptr i8, ptr %url, i64 %vi64
  %vc = load i8, ptr %vp, align 1
  %is_rb = icmp eq i8 %vc, 93 ; ']'
  br i1 %is_rb, label %v6_close, label %v6_step
v6_step:
  %vi1 = add i32 %vi, 1
  br label %v6_loop
v6_close:
  %addr = getelementptr i8, ptr %hsp, i64 1
  %v6_ne = call i1 @ipv6_literal(ptr %addr, ptr %vp)
  br i1 %v6_ne, label %v6_after, label %ret0
v6_after:
  %after_rb = add i32 %vi, 1
  %v6_done = icmp eq i32 %after_rb, %auth_end
  br i1 %v6_done, label %ret1, label %v6_chk_port
v6_chk_port:
  %arb64 = zext i32 %after_rb to i64
  %arbp = getelementptr i8, ptr %url, i64 %arb64
  %arbc = load i8, ptr %arbp, align 1
  %is_pcol = icmp eq i8 %arbc, 58
  br i1 %is_pcol, label %val_port_start, label %ret0
val_port_start:
  %p_start0 = add i32 %after_rb, 1
  br label %val_port

val_reg_host_c0:
  %hc_dash = icmp eq i8 %hc0, 45 ; '-'
  %hc_dot = icmp eq i8 %hc0, 46  ; '.'
  %hc_col = icmp eq i8 %hc0, 58  ; ':'
  %hc_bad1 = or i1 %hc_dash, %hc_dot
  %hc_bad = or i1 %hc_bad1, %hc_col
  br i1 %hc_bad, label %ret0, label %reg_host_loop
reg_host_loop:
  %hidx = phi i32 [ %host_start, %val_reg_host_c0 ], [ %hidx1, %reg_host_step ]
  %h_end = icmp sge i32 %hidx, %auth_end
  br i1 %h_end, label %ret1, label %reg_host_rd
reg_host_rd:
  %hidx64 = zext i32 %hidx to i64
  %hp_r = getelementptr i8, ptr %url, i64 %hidx64
  %hc_r = load i8, ptr %hp_r, align 1
  %h_is_col = icmp eq i8 %hc_r, 58
  br i1 %h_is_col, label %reg_port_start, label %reg_host_chk
reg_port_start:
  %p_start1 = add i32 %hidx, 1
  br label %val_port
reg_host_chk:
  %han = call i32 @is_ascii_alnum(i8 %hc_r)
  %h_an = icmp ne i32 %han, 0
  %h_dot = icmp eq i8 %hc_r, 46
  %h_ds = icmp eq i8 %hc_r, 45
  %h_us = icmp eq i8 %hc_r, 95
  %hx1 = or i1 %h_an, %h_dot
  %hx2 = or i1 %h_ds, %h_us
  %hok = or i1 %hx1, %hx2
  br i1 %hok, label %reg_host_step, label %ret0
reg_host_step:
  %hidx1 = add i32 %hidx, 1
  br label %reg_host_loop

val_port:
  %port_start = phi i32 [ %p_start0, %val_port_start ], [ %p_start1, %reg_port_start ]
  %port_ne = icmp slt i32 %port_start, %auth_end
  br i1 %port_ne, label %port_loop, label %ret0
port_loop:
  %port = phi i32 [ 0, %val_port ], [ %value, %port_step ]
  %pi = phi i32 [ %port_start, %val_port ], [ %pi1, %port_step ]
  %p_end = icmp sge i32 %pi, %auth_end
  br i1 %p_end, label %port_done, label %port_rd
port_done:
  %positive = icmp ne i32 %port, 0
  br i1 %positive, label %ret1, label %ret0
port_rd:
  %pi64 = zext i32 %pi to i64
  %pp_r = getelementptr i8, ptr %url, i64 %pi64
  %pc_r = load i8, ptr %pp_r, align 1
  %pd1 = icmp uge i8 %pc_r, 48
  %pd2 = icmp ule i8 %pc_r, 57
  %pd_ok = and i1 %pd1, %pd2
  %digit = sub i8 %pc_r, 48
  %d32 = zext i8 %digit to i32
  %tens = mul i32 %port, 10
  %value = add i32 %tens, %d32
  %in_range = icmp ule i32 %value, 65535
  %valid_digit = and i1 %pd_ok, %in_range
  br i1 %valid_digit, label %port_step, label %ret0
port_step:
  %pi1 = add i32 %pi, 1
  br label %port_loop

chk_scp:
  ; Allow SCP-style user@host:path (e.g. git@github.com:org/repo.git)
  ; Reject anything containing "://" or "::" (e.g. file://, ext::)
  br label %scp_scan
scp_scan:
  %si = phi i32 [ 0, %chk_scp ], [ %si1, %scp_next ]
  %at_pos = phi i32 [ -1, %chk_scp ], [ %at_n, %scp_next ]
  %col_pos = phi i32 [ -1, %chk_scp ], [ %col_n, %scp_next ]
  %send = icmp sge i32 %si, %len
  br i1 %send, label %scp_eval, label %scp_rd
scp_rd:
  %si64 = zext i32 %si to i64
  %sp = getelementptr i8, ptr %url, i64 %si64
  %sc = load i8, ptr %sp, align 1
  %is_at = icmp eq i8 %sc, 64 ; '@'
  %is_col = icmp eq i8 %sc, 58 ; ':'
  %no_at = icmp slt i32 %at_pos, 0
  %no_col = icmp slt i32 %col_pos, 0
  %take_at = and i1 %is_at, %no_at
  %take_col = and i1 %is_col, %no_col
  %at_n = select i1 %take_at, i32 %si, i32 %at_pos
  %col_n = select i1 %take_col, i32 %si, i32 %col_pos
  ; Reject "::" anywhere
  br i1 %is_col, label %chk_col2, label %scp_next
chk_col2:
  %sip1 = add i32 %si, 1
  %has_n = icmp slt i32 %sip1, %len
  br i1 %has_n, label %rd_col2, label %scp_next
rd_col2:
  %sip1_64 = zext i32 %sip1 to i64
  %sp2 = getelementptr i8, ptr %url, i64 %sip1_64
  %sc2 = load i8, ptr %sp2, align 1
  %is_dbl_col = icmp eq i8 %sc2, 58
  br i1 %is_dbl_col, label %ret0, label %scp_next
scp_next:
  %si1 = add i32 %si, 1
  br label %scp_scan

scp_eval:
  ; Require at_pos > 0, col_pos > at_pos + 1, col_pos + 1 < len
  %ok_at = icmp sgt i32 %at_pos, 0
  %at_p1 = add i32 %at_pos, 1
  %ok_host = icmp sgt i32 %col_pos, %at_p1
  %col_p1 = add i32 %col_pos, 1
  %ok_path = icmp slt i32 %col_p1, %len
  %ok_a = and i1 %ok_at, %ok_host
  %ok_b = and i1 %ok_a, %ok_path
  br i1 %ok_b, label %scp_chk_parts, label %ret0
scp_chk_parts:
  ; Host must not start with '-', '.', or '/', path must not start with '-' or '/'
  %ap1_64 = zext i32 %at_p1 to i64
  %hp = getelementptr i8, ptr %url, i64 %ap1_64
  %hc = load i8, ptr %hp, align 1
  %hb1 = icmp eq i8 %hc, 45
  %hb2 = icmp eq i8 %hc, 47
  %hb3 = icmp eq i8 %hc, 46
  %hbad1 = or i1 %hb1, %hb2
  %hbad = or i1 %hbad1, %hb3
  %cp1_64 = zext i32 %col_p1 to i64
  %pp = getelementptr i8, ptr %url, i64 %cp1_64
  %pc = load i8, ptr %pp, align 1
  %pb1 = icmp eq i8 %pc, 45
  %pb2 = icmp eq i8 %pc, 47
  %pbad = or i1 %pb1, %pb2
  %any_bad = or i1 %hbad, %pbad
  br i1 %any_bad, label %ret0, label %scp_chk_user_sl
scp_chk_user_sl:
  ; User portion must not contain '/'
  br label %usl_loop
usl_loop:
  %ui = phi i32 [ 0, %scp_chk_user_sl ], [ %ui1, %usl_step ]
  %udone = icmp sge i32 %ui, %at_pos
  br i1 %udone, label %scp_chk_host, label %usl_rd
usl_rd:
  %ui64 = zext i32 %ui to i64
  %up = getelementptr i8, ptr %url, i64 %ui64
  %uc = load i8, ptr %up, align 1
  %is_usl = icmp eq i8 %uc, 47
  br i1 %is_usl, label %ret0, label %usl_step
usl_step:
  %ui1 = add i32 %ui, 1
  br label %usl_loop
scp_chk_host:
  ; Host portion must consist strictly of [A-Za-z0-9._-]
  br label %scp_host_loop
scp_host_loop:
  %shi = phi i32 [ %at_p1, %scp_chk_host ], [ %shi1, %scp_host_step ]
  %hdone = icmp sge i32 %shi, %col_pos
  br i1 %hdone, label %ret1, label %scp_host_rd
scp_host_rd:
  %shi64 = zext i32 %shi to i64
  %shp = getelementptr i8, ptr %url, i64 %shi64
  %shc = load i8, ptr %shp, align 1
  %shan = call i32 @is_ascii_alnum(i8 %shc)
  %sh_an = icmp ne i32 %shan, 0
  %sh_dot = icmp eq i8 %shc, 46
  %sh_ds = icmp eq i8 %shc, 45
  %sh_us = icmp eq i8 %shc, 95
  %shx1 = or i1 %sh_an, %sh_dot
  %shx2 = or i1 %sh_ds, %sh_us
  %shok = or i1 %shx1, %shx2
  br i1 %shok, label %scp_host_step, label %ret0
scp_host_step:
  %shi1 = add i32 %shi, 1
  br label %scp_host_loop
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Validates git ref (branch, tag, or commit): [A-Za-z0-9._/+-], no leading '-'/'/'/'.',
; no trailing '/'/'.', no "..".
define dso_local i32 @cli_validate_git_ref(ptr captures(address_is_null) %ref) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %ref, null
  br i1 %is_null, label %ret0, label %chk_len
chk_len:
  %len = call i32 @lml_str_len(ptr %ref)
  %ok1 = icmp sgt i32 %len, 0
  %ok2 = icmp sle i32 %len, 127
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %chk_ends, label %ret0
chk_ends:
  %c0 = load i8, ptr %ref, align 1
  %b0 = icmp eq i8 %c0, 45
  %b1 = icmp eq i8 %c0, 47
  %b2 = icmp eq i8 %c0, 46
  %lm1 = sub i32 %len, 1
  %lm64 = zext i32 %lm1 to i64
  %lp = getelementptr i8, ptr %ref, i64 %lm64
  %cl = load i8, ptr %lp, align 1
  %b3 = icmp eq i8 %cl, 47
  %b4 = icmp eq i8 %cl, 46
  %ba = or i1 %b0, %b1
  %bb = or i1 %b2, %b3
  %bc = or i1 %ba, %bb
  %bd = or i1 %bc, %b4
  br i1 %bd, label %ret0, label %loop
loop:
  %i = phi i32 [ 0, %chk_ends ], [ %i1, %step ]
  %prev_sl = phi i1 [ false, %chk_ends ], [ %is_sl, %step ]
  %prev_dot = phi i32 [ 0, %chk_ends ], [ %cur_dot, %step ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %ret1, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %ref, i64 %i64
  %c = load i8, ptr %p, align 1
  %an = call i32 @is_ascii_alnum(i8 %c)
  %is_an = icmp ne i32 %an, 0
  %is_dot = icmp eq i8 %c, 46
  %is_us = icmp eq i8 %c, 95
  %is_sl = icmp eq i8 %c, 47
  %is_ds = icmp eq i8 %c, 45
  %is_pl = icmp eq i8 %c, 43
  %x1 = or i1 %is_an, %is_dot
  %x2 = or i1 %is_us, %is_sl
  %x3 = or i1 %is_ds, %is_pl
  %y1 = or i1 %x1, %x2
  %ok_c = or i1 %y1, %x3
  br i1 %ok_c, label %chk_dd, label %ret0
chk_dd:
  %was_dot = icmp ne i32 %prev_dot, 0
  %dbl_dot = and i1 %was_dot, %is_dot
  %bad_first = or i1 %is_sl, %is_dot
  %bad_part = and i1 %prev_sl, %bad_first
  %reject = or i1 %dbl_dot, %bad_part
  br i1 %reject, label %ret0, label %suffix
suffix:
  %last = icmp eq i32 %i, %lm1
  %boundary = or i1 %is_sl, %last
  %extra = zext i1 %last to i32
  %end_pos = add i32 %i, %extra
  %long = icmp uge i32 %end_pos, 5
  %check = and i1 %boundary, %long
  br i1 %check, label %check_lock, label %step
check_lock:
  %idx = sub i32 %end_pos, 5
  %suffix_p = getelementptr i8, ptr %ref, i32 %idx
  %lock = call i32 @lml_str_starts_with(ptr %suffix_p, ptr @s_dot_lock)
  %bad_lock = icmp ne i32 %lock, 0
  br i1 %bad_lock, label %ret0, label %step
step:
  %cur_dot = zext i1 %is_dot to i32
  %i1 = add i32 %i, 1
  br label %loop
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Validates a relative subpath/source entry: non-empty, not absolute, no ':',
; no '\', no control chars, and no ".." segment.
define dso_local i32 @cli_is_safe_rel_subpath(ptr captures(address_is_null) %rel) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %rel, null
  br i1 %is_null, label %ret0, label %chk_len
chk_len:
  %len = call i32 @lml_str_len(ptr %rel)
  %ok_len = icmp sgt i32 %len, 0
  br i1 %ok_len, label %chk_first, label %ret0
chk_first:
  %c0 = load i8, ptr %rel, align 1
  %is_sl0 = icmp eq i8 %c0, 47
  %is_bs0 = icmp eq i8 %c0, 92
  %abs0 = or i1 %is_sl0, %is_bs0
  br i1 %abs0, label %ret0, label %scan
scan:
  %i = phi i32 [ 0, %chk_first ], [ %i1, %step ]
  %seg_start = phi i32 [ 0, %chk_first ], [ %ss_n, %step ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %chk_last_seg, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %rel, i64 %i64
  %c = load i8, ptr %p, align 1
  %is_ctrl = icmp ult i8 %c, 32
  %is_del = icmp eq i8 %c, 127
  %is_col = icmp eq i8 %c, 58 ; ':'
  %is_bs = icmp eq i8 %c, 92  ; '\'
  %b1 = or i1 %is_ctrl, %is_del
  %b2 = or i1 %is_col, %is_bs
  %bad = or i1 %b1, %b2
  br i1 %bad, label %ret0, label %chk_sep
chk_sep:
  %is_sl = icmp eq i8 %c, 47
  br i1 %is_sl, label %eval_seg, label %step
eval_seg:
  %slen = sub i32 %i, %seg_start
  %is_2 = icmp eq i32 %slen, 2
  br i1 %is_2, label %chk_dd, label %next_seg
chk_dd:
  %ss64 = zext i32 %seg_start to i64
  %sp0 = getelementptr i8, ptr %rel, i64 %ss64
  %sp1 = getelementptr i8, ptr %sp0, i64 1
  %sc0 = load i8, ptr %sp0, align 1
  %sc1 = load i8, ptr %sp1, align 1
  %d0 = icmp eq i8 %sc0, 46
  %d1 = icmp eq i8 %sc1, 46
  %dd = and i1 %d0, %d1
  br i1 %dd, label %ret0, label %next_seg
next_seg:
  %ss_after = add i32 %i, 1
  br label %step
step:
  %ss_n = phi i32 [ %seg_start, %chk_sep ], [ %ss_after, %next_seg ]
  %i1 = add i32 %i, 1
  br label %scan
chk_last_seg:
  %llen = sub i32 %len, %seg_start
  %l2 = icmp eq i32 %llen, 2
  br i1 %l2, label %chk_ldd, label %ret1
chk_ldd:
  %lss64 = zext i32 %seg_start to i64
  %lp0 = getelementptr i8, ptr %rel, i64 %lss64
  %lp1 = getelementptr i8, ptr %lp0, i64 1
  %lc0 = load i8, ptr %lp0, align 1
  %lc1 = load i8, ptr %lp1, align 1
  %ld0 = icmp eq i8 %lc0, 46
  %ld1 = icmp eq i8 %lc1, 46
  %ldd = and i1 %ld0, %ld1
  br i1 %ldd, label %ret0, label %ret1
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Validates a relative path: spec used inside a confined remote package:
; non-empty, not absolute, no ':', no '\', no control chars (permits ".." segments
; so sibling packages within the same checkout remain allowed if confined).
define internal i32 @is_safe_confined_rel_path(ptr captures(address_is_null) %rel) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %rel, null
  br i1 %is_null, label %ret0, label %chk_len
chk_len:
  %len = call i32 @lml_str_len(ptr %rel)
  %ok_len = icmp sgt i32 %len, 0
  br i1 %ok_len, label %chk_first, label %ret0
chk_first:
  %c0 = load i8, ptr %rel, align 1
  %is_sl0 = icmp eq i8 %c0, 47
  %is_bs0 = icmp eq i8 %c0, 92
  %abs0 = or i1 %is_sl0, %is_bs0
  br i1 %abs0, label %ret0, label %scan
scan:
  %i = phi i32 [ 0, %chk_first ], [ %i1, %step ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %ret1, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %rel, i64 %i64
  %c = load i8, ptr %p, align 1
  %is_ctrl = icmp ult i8 %c, 32
  %is_del = icmp eq i8 %c, 127
  %is_col = icmp eq i8 %c, 58 ; ':'
  %is_bs = icmp eq i8 %c, 92  ; '\'
  %b1 = or i1 %is_ctrl, %is_del
  %b2 = or i1 %is_col, %is_bs
  %bad = or i1 %b1, %b2
  br i1 %bad, label %ret0, label %step
step:
  %i1 = add i32 %i, 1
  br label %scan
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; A directory controls lookup of its children, not lookup of its own name.
; Accept a case-only difference in the leaf only under the same exact parent
; and only when the OS has confirmed that parent's case policy.
define internal i1 @same_package_path(ptr %a, ptr %b) nounwind noinline {
entry:
  %parent_a = alloca [1024 x i8], align 1
  %parent_b = alloca [1024 x i8], align 1
  %eq = call i32 @lml_str_eq(ptr %a, ptr %b)
  %same = icmp ne i32 %eq, 0
  br i1 %same, label %yes, label %fold
fold:
  %ic = call i32 @lml_str_eq_ascii_icase(ptr %a, ptr %b)
  %case_only = icmp ne i32 %ic, 0
  br i1 %case_only, label %parents, label %no
parents:
  call void @cli_path_dirname(ptr %a, ptr %parent_a, i32 1024)
  call void @cli_path_dirname(ptr %b, ptr %parent_b, i32 1024)
  %match = call i32 @lml_str_eq(ptr %parent_a, ptr %parent_b)
  %exact = icmp ne i32 %match, 0
  br i1 %exact, label %policy, label %no
policy:
  %policy_val = call i32 @cli_dir_is_case_insensitive(ptr %parent_a)
  %confirmed = icmp eq i32 %policy_val, 1
  ret i1 %confirmed
yes:
  ret i1 true
no:
  ret i1 false
}

; Verifies canonical %target_path is lexically contained inside %base_dir
; (handling trailing separators on %base_dir) and traverses no symlinks strictly below %base_dir.
define internal i32 @cli_check_confined_path(ptr %base_dir, ptr %target_path) nounwind {
entry:
  %cbase = alloca [1024 x i8], align 1
  %prefix = alloca [1024 x i8], align 1
  %jb = call i32 @cli_path_join(ptr %base_dir, ptr @s_dot, ptr %cbase, i32 1024)
  %jb_ok = icmp ne i32 %jb, 0
  br i1 %jb_ok, label %chk_lens, label %ret0
chk_lens:
  %blen = call i32 @lml_str_len(ptr %cbase)
  %olen = call i32 @lml_str_len(ptr %target_path)
  %b_pos = icmp sgt i32 %blen, 0
  %b_lt = icmp slt i32 %blen, 1024
  %o_lt = icmp slt i32 %olen, 1024
  %ge_b = icmp sge i32 %olen, %blen
  %ok1 = and i1 %b_pos, %b_lt
  %ok2 = and i1 %o_lt, %ge_b
  %ok_l = and i1 %ok1, %ok2
  br i1 %ok_l, label %cmp_pfx, label %ret0
cmp_pfx:
  %kind = call i32 @cli_path_kind_nofollow(ptr %cbase)
  %base_ok = icmp ule i32 %kind, 2
  br i1 %base_ok, label %check_prefix, label %ret0
check_prefix:
  %c_cp = call i32 @lml_str_copy(ptr %prefix, i32 1024, ptr %target_path)
  %bl64 = zext i32 %blen to i64
  %term_p = getelementptr i8, ptr %prefix, i64 %bl64
  store i8 0, ptr %term_p, align 1
  %pok = call i1 @same_package_path(ptr %prefix, ptr %cbase)
  br i1 %pok, label %chk_end_sep, label %ret0
chk_end_sep:
  %blm1 = sub i32 %blen, 1
  %blm64 = zext i32 %blm1 to i64
  %lastp = getelementptr i8, ptr %cbase, i64 %blm64
  %lastc = load i8, ptr %lastp, align 1
  %end_fs = icmp eq i8 %lastc, 47
  %end_bs = icmp eq i8 %lastc, 92
  %base_ends_sep = or i1 %end_fs, %end_bs
  br i1 %base_ends_sep, label %walk_from_blen, label %chk_bound
chk_bound:
  %bp = getelementptr i8, ptr %target_path, i64 %bl64
  %bc = load i8, ptr %bp, align 1
  %b_z = icmp eq i8 %bc, 0
  %b_fs = icmp eq i8 %bc, 47
  %b_bs = icmp eq i8 %bc, 92
  %b1 = or i1 %b_z, %b_fs
  %b_ok = or i1 %b1, %b_bs
  br i1 %b_ok, label %walk_from_p1, label %ret0
walk_from_blen:
  br label %walk_sym_init
walk_from_p1:
  %blp1 = add i32 %blen, 1
  br label %walk_sym_init
walk_sym_init:
  %start_i = phi i32 [ %blen, %walk_from_blen ], [ %blp1, %walk_from_p1 ]
  %w_cp = call i32 @lml_str_copy(ptr %prefix, i32 1024, ptr %target_path)
  br label %walk_sym
walk_sym:
  %wi = phi i32 [ %start_i, %walk_sym_init ], [ %wi1, %walk_next ]
  %wdone = icmp sgt i32 %wi, %olen
  br i1 %wdone, label %ret1, label %walk_rd
walk_rd:
  %wi64 = zext i32 %wi to i64
  %wp = getelementptr i8, ptr %prefix, i64 %wi64
  %wc = load i8, ptr %wp, align 1
  %w_fs = icmp eq i8 %wc, 47
  %w_bs = icmp eq i8 %wc, 92
  %w_z = icmp eq i8 %wc, 0
  %w1 = or i1 %w_fs, %w_bs
  %at_b = or i1 %w1, %w_z
  br i1 %at_b, label %chk_sym, label %walk_next
chk_sym:
  store i8 0, ptr %wp, align 1
  %part_kind = call i32 @cli_path_kind_nofollow(ptr %prefix)
  store i8 %wc, ptr %wp, align 1
  %sym_bad = icmp ugt i32 %part_kind, 2
  br i1 %sym_bad, label %ret0, label %walk_next
walk_next:
  %wi1 = add i32 %wi, 1
  br label %walk_sym
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Joins %base_dir + %rel and enforces lexical + symlink containment inside %base_dir.
; Returns 1 on success, 0 on path traversal, truncation, or symlink escape.
define dso_local i32 @cli_join_confined(ptr %base_dir, ptr %rel, ptr %out, i32 %cap) nounwind {
entry:
  %safe = call i32 @cli_is_safe_rel_subpath(ptr %rel)
  %is_safe = icmp ne i32 %safe, 0
  br i1 %is_safe, label %do_join, label %ret0
do_join:
  %jok = call i32 @cli_path_join(ptr %base_dir, ptr %rel, ptr %out, i32 %cap)
  %is_jok = icmp ne i32 %jok, 0
  br i1 %is_jok, label %do_chk, label %ret0
do_chk:
  %chk = call i32 @cli_check_confined_path(ptr %base_dir, ptr %out)
  ret i32 %chk
ret0:
  ret i32 0
}

; ============================================================================
; Manifest Lifecycle & Dependency Mutators
; ============================================================================

define dso_local void @cli_manifest_init(ptr %m) nounwind {
entry:
  %z = call ptr @memset(ptr %m, i32 0, i64 ptrtoint (ptr getelementptr (%struct.LmlManifest, ptr null, i64 1) to i64))
  ret void
}

define dso_local void @cli_manifest_free(ptr %m) nounwind {
entry:
  %p8 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 8
  %p9 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 9
  %p10 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 10
  %p11 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 11
  %p12 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 12
  %p15 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 15
  %p18 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 18
  %p21 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 21
  %p22 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 22
  %p23 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 23
  %p24 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 24
  call void @lml_str_list_free(ptr %p8)
  call void @lml_str_list_free(ptr %p9)
  call void @lml_str_list_free(ptr %p10)
  call void @lml_str_list_free(ptr %p11)
  call void @lml_str_list_free(ptr %p18)
  call void @lml_str_list_free(ptr %p21)
  call void @lml_str_list_free(ptr %p23)
  call void @lml_str_list_free(ptr %p24)
  %d1 = load ptr, ptr %p12, align 8
  %d2 = load ptr, ptr %p15, align 8
  %rt = load ptr, ptr %p22, align 8
  call void @lml_free(ptr %d1)
  call void @lml_free(ptr %d2)
  call void @lml_free(ptr %rt)
  call void @cli_manifest_init(ptr %m)
  ret void
}

define internal i1 @dep_fits(ptr %name, ptr %spec) nounwind memory(read) {
entry:
  %nl = call i32 @lml_str_len(ptr %name)
  %sl = call i32 @lml_str_len(ptr %spec)
  %n = sub i32 %nl, 1
  %s = sub i32 %sl, 1
  %name_ok = icmp ult i32 %n, 127
  %spec_ok = icmp ult i32 %s, 511
  %ok = and i1 %name_ok, %spec_ok
  ret i1 %ok
}

; Probe a half-full table of one-based record indices. The first key and
; byte stride describe the same field in each record, even after realloc.
define internal ptr @key_slot(ptr captures(address_is_null) %key, ptr captures(address_is_null) %base, i64 %stride, ptr %slots, i64 %cap) nounwind memory(read) alwaysinline {
entry:
  %hash = call i64 @cli_hash_cstr(ptr %key)
  %first = urem i64 %hash, %cap
  br label %probe
probe:
  %pos = phi i64 [ %first, %entry ], [ %next, %collision ]
  %slot = getelementptr i32, ptr %slots, i64 %pos
  %old = load i32, ptr %slot, align 4
  %empty = icmp eq i32 %old, 0
  br i1 %empty, label %done, label %compare
compare:
  %prior = sub i32 %old, 1
  %index = zext i32 %prior to i64
  %offset = mul i64 %index, %stride
  %candidate = getelementptr i8, ptr %base, i64 %offset
  %eq = call i32 @lml_str_eq(ptr %candidate, ptr %key)
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %done, label %collision
collision:
  %inc = add i64 %pos, 1
  %wrap = icmp eq i64 %inc, %cap
  %next = select i1 %wrap, i64 0, i64 %inc
  br label %probe
done:
  ret ptr %slot
}

; Each dependency object owns an optional scratch index. Build lazily from
; the current manifest, which may already contain base or target entries.
%DepIndex = type { ptr, i32 }

define internal ptr @dep_slot(ptr captures(none) %index, ptr captures(address_is_null) %arr, i32 %len, i32 %cap, ptr captures(address_is_null) %name) nounwind {
entry:
  %sizep = getelementptr %DepIndex, ptr %index, i32 0, i32 1
  %size = load i32, ptr %sizep, align 4
  %old = load ptr, ptr %index, align 8
  %enough = icmp uge i32 %size, %cap
  br i1 %enough, label %lookup, label %allocate
allocate:
  ; Reserve space for the imminent array growth at a full capacity.
  %full = icmp eq i32 %len, %cap
  %twice = shl i32 %cap, 1
  %newsize = select i1 %full, i32 %twice, i32 %cap
  %wide = zext i32 %newsize to i64
  %count = shl i64 %wide, 1
  %bytes = shl i64 %count, 2
  %new = call ptr @lml_alloc_zero(i64 %bytes)
  %failed = icmp eq ptr %new, null
  br i1 %failed, label %fail, label %rebuild
rebuild:
  call void @lml_free(ptr %old)
  store ptr %new, ptr %index, align 8
  store i32 %newsize, ptr %sizep, align 4
  br label %insert
insert:
  %i = phi i32 [ 0, %rebuild ], [ %next, %insert ]
  %key = getelementptr %struct.LmlDep, ptr %arr, i32 %i
  %at = call ptr @key_slot(ptr %key, ptr %arr, i64 ptrtoint (ptr getelementptr (%struct.LmlDep, ptr null, i64 1) to i64), ptr %new, i64 %count)
  %next = add i32 %i, 1
  store i32 %next, ptr %at, align 4
  %more = icmp ult i32 %next, %len
  br i1 %more, label %insert, label %lookup
lookup:
  %table = phi ptr [ %old, %entry ], [ %new, %insert ]
  %limit = phi i32 [ %size, %entry ], [ %newsize, %insert ]
  %n = zext i32 %limit to i64
  %capacity = shl i64 %n, 1
  %slot = call ptr @key_slot(ptr %name, ptr %arr, i64 ptrtoint (ptr getelementptr (%struct.LmlDep, ptr null, i64 1) to i64), ptr %table, i64 %capacity)
  ret ptr %slot
fail:
  ret ptr null
}

define dso_local i32 @cli_manifest_add_dep(ptr %m, ptr %name, ptr %spec, i32 %is_dev) nounwind {
entry:
  %ok = call i32 @manifest_put_dep(ptr %m, ptr %name, ptr %spec, i32 %is_dev, ptr null)
  ret i32 %ok
}

define internal i32 @manifest_put_dep(ptr %m, ptr %name, ptr %spec, i32 %is_dev, ptr captures(address_is_null) %index) nounwind {
entry:
  %fits = call i1 @dep_fits(ptr %name, ptr %spec)
  br i1 %fits, label %choose, label %fail
choose:
  %dev = icmp ne i32 %is_dev, 0
  br i1 %dev, label %ptr_dev, label %ptr_dep
ptr_dev:
  %dp_dev = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 15
  %lp_dev = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 16
  %cp_dev = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 17
  br label %have_ptrs
ptr_dep:
  %dp_reg = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 12
  %lp_reg = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 13
  %cp_reg = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 14
  br label %have_ptrs
have_ptrs:
  %dp = phi ptr [ %dp_dev, %ptr_dev ], [ %dp_reg, %ptr_dep ]
  %lp = phi ptr [ %lp_dev, %ptr_dev ], [ %lp_reg, %ptr_dep ]
  %cp = phi ptr [ %cp_dev, %ptr_dev ], [ %cp_reg, %ptr_dep ]
  %arr = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %cap = load i32, ptr %cp, align 4
  ; Small objects and one-off edits avoid building an index.
  %batch = icmp ne ptr %index, null
  %large = icmp uge i32 %len, 16
  %indexed = and i1 %batch, %large
  br i1 %indexed, label %lookup, label %linear
lookup:
  %slot = call ptr @dep_slot(ptr %index, ptr %arr, i32 %len, i32 %cap, ptr %name)
  %oom = icmp eq ptr %slot, null
  br i1 %oom, label %fail, label %check_slot
check_slot:
  %old = load i32, ptr %slot, align 4
  %missing = icmp eq i32 %old, 0
  br i1 %missing, label %append, label %found
found:
  %idx = sub i32 %old, 1
  %prior = getelementptr %struct.LmlDep, ptr %arr, i32 %idx
  br label %update
linear:
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %scan, label %append
scan:
  %i = phi i32 [ 0, %linear ], [ %i1, %scan_next ]
  %i64 = zext i32 %i to i64
  %current = getelementptr %struct.LmlDep, ptr %arr, i64 %i64
  %en = getelementptr %struct.LmlDep, ptr %current, i64 0, i32 0
  %eq = call i32 @lml_str_eq(ptr %en, ptr %name)
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %update, label %scan_next
update:
  %el = phi ptr [ %prior, %found ], [ %current, %scan ]
  %es = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 1
  %cs = call i32 @lml_str_copy(ptr %es, i32 512, ptr %spec)
  %updated = icmp sgt i32 %cs, 0
  %rc = zext i1 %updated to i32
  ret i32 %rc
scan_next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %scan, label %append
append:
  %publish_at = phi ptr [ null, %linear ], [ null, %scan_next ], [ %slot, %check_slot ]
  %full = icmp sge i32 %len, %cap
  br i1 %full, label %grow, label %store
grow:
  %cap_ov = icmp sge i32 %cap, 16777216
  br i1 %cap_ov, label %fail, label %grow_ok
grow_ok:
  %hc = icmp sgt i32 %cap, 0
  %c2 = shl i32 %cap, 1
  %ncap = select i1 %hc, i32 %c2, i32 8
  %nc64 = zext i32 %ncap to i64
  %bytes = mul i64 %nc64, 640
  %narr = call ptr @lml_realloc(ptr %arr, i64 %bytes)
  %ok = icmp ne ptr %narr, null
  br i1 %ok, label %save_grow, label %fail
save_grow:
  store ptr %narr, ptr %dp, align 8
  store i32 %ncap, ptr %cp, align 4
  br label %store
store:
  %use_arr = phi ptr [ %arr, %append ], [ %narr, %save_grow ]
  %l64 = zext i32 %len to i64
  %dst = getelementptr %struct.LmlDep, ptr %use_arr, i64 %l64
  %dn = getelementptr %struct.LmlDep, ptr %dst, i64 0, i32 0
  %ds = getelementptr %struct.LmlDep, ptr %dst, i64 0, i32 1
  %c1 = call i32 @lml_str_copy(ptr %dn, i32 128, ptr %name)
  %c2_s = call i32 @lml_str_copy(ptr %ds, i32 512, ptr %spec)
  %n_ok = icmp sgt i32 %c1, 0
  %s_ok = icmp sgt i32 %c2_s, 0
  %copied = and i1 %n_ok, %s_ok
  br i1 %copied, label %publish, label %fail
publish:
  %len1 = add i32 %len, 1
  store i32 %len1, ptr %lp, align 4
  %remember = icmp ne ptr %publish_at, null
  br i1 %remember, label %record, label %done
record:
  store i32 %len1, ptr %publish_at, align 4
  br label %done
done:
  ret i32 1
fail:
  ret i32 0
}

define dso_local i32 @cli_manifest_remove_dep(ptr %m, ptr %name, i32 %is_dev) nounwind {
entry:
  %dev = icmp ne i32 %is_dev, 0
  br i1 %dev, label %ptr_dev, label %ptr_dep
ptr_dev:
  %dp_dev = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 15
  %lp_dev = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 16
  br label %have_ptrs
ptr_dep:
  %dp_reg = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 12
  %lp_reg = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 13
  br label %have_ptrs
have_ptrs:
  %dp = phi ptr [ %dp_dev, %ptr_dev ], [ %dp_reg, %ptr_dep ]
  %lp = phi ptr [ %lp_dev, %ptr_dev ], [ %lp_reg, %ptr_dep ]
  %arr = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %scan, label %ret0
scan:
  %i = phi i32 [ 0, %have_ptrs ], [ %i1, %next ]
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlDep, ptr %arr, i64 %i64
  %en = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 0
  %eq = call i32 @lml_str_eq(ptr %en, ptr %name)
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %remove, label %next
remove:
  %rem = sub i32 %len, %i
  %tail = sub i32 %rem, 1
  %has_tail = icmp sgt i32 %tail, 0
  br i1 %has_tail, label %shift, label %dec
shift:
  %ni = add i32 %i, 1
  %ni64 = zext i32 %ni to i64
  %src = getelementptr %struct.LmlDep, ptr %arr, i64 %ni64
  %t64 = zext i32 %tail to i64
  %bytes = mul i64 %t64, 640
  %mm = call ptr @memmove(ptr %el, ptr %src, i64 %bytes)
  br label %dec
dec:
  %len1 = sub i32 %len, 1
  store i32 %len1, ptr %lp, align 4
  ret i32 1
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %scan, label %ret0
ret0:
  ret i32 0
}

; ============================================================================
; JSON Parsing Helpers for Manifests & Lockfiles
; ============================================================================

define internal i32 @parse_string_array(ptr %jc, ptr %slist) nounwind {
entry:
  %item = alloca [512 x i8], align 1
  %ok0 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 91) ; '['
  %c0 = icmp eq i32 %ok0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek_byte(ptr %jc)
  %is_end = icmp eq i32 %pk, 93 ; ']'
  br i1 %is_end, label %close, label %loop
loop:
  %ok_s = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %item, i32 512)
  %cs = icmp eq i32 %ok_s, 0
  br i1 %cs, label %fail, label %push
push:
  %ps = call i32 @lml_str_list_push_dup(ptr %slist, ptr %item)
  %ps_bad = icmp eq i32 %ps, 0
  br i1 %ps_bad, label %fail, label %push_ok
push_ok:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek_byte(ptr %jc)
  %is_comma = icmp eq i32 %pk2, 44 ; ','
  br i1 %is_comma, label %eat_comma, label %close
eat_comma:
  %ec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_consume_if_byte(ptr %jc, i32 93)
  ret i32 %ok_e
fail:
  ret i32 0
}

define internal i32 @parse_dep_object(ptr %jc, ptr %m, i32 %is_dev) nounwind {
entry:
  %index = alloca %DepIndex, align 8
  %key = alloca [128 x i8], align 1
  %val = alloca [512 x i8], align 1
  store %DepIndex zeroinitializer, ptr %index, align 8
  %ok0 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 123) ; '{'
  %c0 = icmp eq i32 %ok0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek_byte(ptr %jc)
  %is_end = icmp eq i32 %pk, 125 ; '}'
  br i1 %is_end, label %close, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %key, i32 128)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %colon
colon:
  %ok_c = call i32 @lml_json_consume_if_byte(ptr %jc, i32 58) ; ':'
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %read_v
read_v:
  %ok_v = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %val, i32 512)
  %cv = icmp eq i32 %ok_v, 0
  br i1 %cv, label %fail, label %add
add:
  %ad = call i32 @manifest_put_dep(ptr %m, ptr %key, ptr %val, i32 %is_dev, ptr %index)
  %ad_bad = icmp eq i32 %ad, 0
  br i1 %ad_bad, label %fail, label %add_ok
add_ok:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek_byte(ptr %jc)
  %is_comma = icmp eq i32 %pk2, 44
  br i1 %is_comma, label %eat_comma, label %close
eat_comma:
  %ec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_consume_if_byte(ptr %jc, i32 125)
  br label %finish
fail:
  br label %finish
finish:
  %result = phi i32 [ %ok_e, %close ], [ 0, %fail ]
  %slots = load ptr, ptr %index, align 8
  call void @lml_free(ptr %slots)
  ret i32 %result
}

; Captures raw JSON value slice from %jc into heap-allocated NUL-terminated string.
; Advances %jc past the JSON value. Returns ptr or null on syntax error / OOM.
define internal ptr @capture_raw_json_value(ptr %jc) nounwind {
entry:
  call void @lml_json_skip_ws(ptr %jc)
  %dp = getelementptr %struct.LmlJsonCursor, ptr %jc, i64 0, i32 0
  %pp = getelementptr %struct.LmlJsonCursor, ptr %jc, i64 0, i32 2
  %start = load i32, ptr %pp, align 4
  %ok = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  %bad = icmp eq i32 %ok, 0
  br i1 %bad, label %ret_null, label %slice
slice:
  %end = load i32, ptr %pp, align 4
  %n = sub i32 %end, %start
  %npos = icmp sgt i32 %n, 0
  br i1 %npos, label %alloc_s, label %ret_null
alloc_s:
  %n1 = add i32 %n, 1
  %n1_64 = zext i32 %n1 to i64
  %buf = call ptr @lml_alloc_zero(i64 %n1_64)
  %bok = icmp ne ptr %buf, null
  br i1 %bok, label %copy_s, label %ret_null
copy_s:
  %data = load ptr, ptr %dp, align 8
  %s64 = zext i32 %start to i64
  %n64 = zext i32 %n to i64
  %src = getelementptr i8, ptr %data, i64 %s64
  %mc = call ptr @memcpy(ptr %buf, ptr %src, i64 %n64)
  ret ptr %buf
ret_null:
  ret ptr null
}

; Maps canonical arch ("x86_64" / "aarch64") to shorthand alias ("x64" / "arm64"), or null.
define internal ptr @arch_short_alias(ptr %target_arch) nounwind {
entry:
  %is_null = icmp eq ptr %target_arch, null
  br i1 %is_null, label %ret_null, label %chk_x64
chk_x64:
  %ex = call i32 @lml_str_eq_ascii_icase(ptr %target_arch, ptr @s_arch_x86_64)
  %bx = icmp ne i32 %ex, 0
  br i1 %bx, label %ret_x64, label %chk_arm
chk_arm:
  %ea = call i32 @lml_str_eq_ascii_icase(ptr %target_arch, ptr @s_arch_aarch64)
  %ba = icmp ne i32 %ea, 0
  br i1 %ba, label %ret_arm, label %ret_null
ret_x64:
  ret ptr @s_arch_x64
ret_arm:
  ret ptr @s_arch_arm64
ret_null:
  ret ptr null
}

; Matches key in "targets": pass_mode == 1 -> OS only ("linux");
; pass_mode == 2 -> OS-arch ("linux-x86_64" or shorthand "linux-x64"). Enforces deterministic precedence (M3).
define internal i32 @target_key_matches_pass(ptr %key, ptr %target_os, ptr %target_arch, i32 %pass_mode) nounwind {
entry:
  %pair = alloca [64 x i8], align 1
  %has_os = icmp ne ptr %target_os, null
  br i1 %has_os, label %dispatch, label %ret0
dispatch:
  %is_p1 = icmp eq i32 %pass_mode, 1
  br i1 %is_p1, label %chk_os, label %chk_arch
chk_os:
  %e1 = call i32 @lml_str_eq_ascii_icase(ptr %key, ptr %target_os)
  %m1 = icmp ne i32 %e1, 0
  br i1 %m1, label %ret1, label %ret0
chk_arch:
  %has_ar = icmp ne ptr %target_arch, null
  br i1 %has_ar, label %build_pair, label %ret0
build_pair:
  %c1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %c2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %c3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %target_arch)
  %e2 = call i32 @lml_str_eq_ascii_icase(ptr %key, ptr %pair)
  %m2 = icmp ne i32 %e2, 0
  br i1 %m2, label %ret1, label %chk_short
chk_short:
  %sh = call ptr @arch_short_alias(ptr %target_arch)
  %has_sh = icmp ne ptr %sh, null
  br i1 %has_sh, label %build_short, label %ret0
build_short:
  %cs1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %cs2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %cs3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %sh)
  %e3 = call i32 @lml_str_eq_ascii_icase(ptr %key, ptr %pair)
  %m3 = icmp ne i32 %e3, 0
  br i1 %m3, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define internal void @canonical_target_key(ptr %key) nounwind {
entry:
  br label %loop
loop:
  %p = phi ptr [ %key, %entry ], [ %next, %step ]
  %c = load i8, ptr %p
  %next = getelementptr i8, ptr %p, i64 1
  switch i8 %c, label %step [ i8 0, label %done
                              i8 45, label %suffix ]
suffix:
  %short = call ptr @arch_short_alias(ptr %next)
  %known = icmp ne ptr %short, null
  br i1 %known, label %replace, label %step
replace:
  %len = call i32 @lml_str_len(ptr %next)
  %cap = add i32 %len, 1
  %cp = call i32 @lml_str_copy(ptr %next, i32 %cap, ptr %short)
  br label %done
step:
  br label %loop
done:
  ret void
}

define internal i32 @parse_targets_pass(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 %pass_mode) nounwind {
entry:
  %tkey = alloca [64 x i8], align 1
  %keys = alloca %struct.LmlStrList, align 8
  %inactive = alloca %struct.LmlManifest, align 8
  call void @lml_str_list_init(ptr %keys)
  %first_pass = icmp eq i32 %pass_mode, 1
  %o0 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 123) ; '{'
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek_byte(ptr %jc)
  %is_e = icmp eq i32 %pk, 125 ; '}'
  br i1 %is_e, label %close, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %tkey, i32 64)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %colon
colon:
  %ok_c = call i32 @lml_json_consume_if_byte(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %match_chk
match_chk:
  call void @canonical_target_key(ptr %tkey)
  br i1 %first_pass, label %unique, label %match
unique:
  %dup = call i32 @lml_str_list_index_of(ptr %keys, ptr %tkey, i32 1)
  %seen = icmp sge i32 %dup, 0
  br i1 %seen, label %fail, label %remember
remember:
  %push = call i32 @lml_str_list_push_dup(ptr %keys, ptr %tkey)
  %saved = icmp ne i32 %push, 0
  br i1 %saved, label %match, label %fail
match:
  %mt = call i32 @target_key_matches_pass(ptr %tkey, ptr %target_os, ptr %target_arch, i32 %pass_mode)
  %is_m = icmp ne i32 %mt, 0
  br i1 %is_m, label %do_merge, label %unmatched
unmatched:
  br i1 %first_pass, label %validate, label %do_skip
validate:
  ; Reject invalid overrides even on a base-only load or an inactive target.
  call void @cli_manifest_init(ptr %inactive)
  %valid = call i32 @parse_manifest_object(ptr %jc, ptr %inactive, ptr null, ptr null, i32 0)
  call void @cli_manifest_free(ptr %inactive)
  br label %after_v
do_merge:
  %rm = call i32 @parse_manifest_object(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 0)
  br label %after_v
do_skip:
  %rs = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after_v
after_v:
  %vok = phi i32 [ %rm, %do_merge ], [ %rs, %do_skip ], [ %valid, %validate ]
  %bad = icmp eq i32 %vok, 0
  br i1 %bad, label %fail, label %comma
comma:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek_byte(ptr %jc)
  %is_cm = icmp eq i32 %pk2, 44
  br i1 %is_cm, label %eat_cm, label %close
eat_cm:
  %ec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_consume_if_byte(ptr %jc, i32 125)
  call void @lml_str_list_free(ptr %keys)
  ret i32 %ok_e
fail:
  call void @lml_str_list_free(ptr %keys)
  ret i32 0
}

define internal i32 @parse_manifest_object(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 %allow_targets) nounwind {
entry:
  %key = alloca [64 x i8], align 1
  %bval = alloca i32, align 4
  %top = icmp ne i32 %allow_targets, 0
  %tjc = alloca %struct.LmlJsonCursor, align 8
  %o0 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 123) ; '{'
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek_byte(ptr %jc)
  %is_e = icmp eq i32 %pk, 125
  br i1 %is_e, label %close_obj, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %key, i32 64)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %colon
colon:
  %ok_c = call i32 @lml_json_consume_if_byte(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %dispatch
dispatch:
  %m_name = call i32 @lml_str_eq(ptr %key, ptr @k_name)
  %is_name = icmp ne i32 %m_name, 0
  br i1 %is_name, label %do_name, label %chk_ver
do_name:
  br i1 %top, label %read_name, label %fail
read_name:
  %f0 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 0
  %r0 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f0, i32 128)
  br label %after_val
chk_ver:
  %m_ver = call i32 @lml_str_eq(ptr %key, ptr @k_version)
  %is_ver = icmp ne i32 %m_ver, 0
  br i1 %is_ver, label %do_ver, label %chk_ent
do_ver:
  br i1 %top, label %read_ver, label %fail
read_ver:
  %f1 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 1
  %r1 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f1, i32 64)
  br label %after_val
chk_ent:
  %m_ent = call i32 @lml_str_eq(ptr %key, ptr @k_entry)
  %is_ent = icmp ne i32 %m_ent, 0
  br i1 %is_ent, label %do_ent, label %chk_sub
do_ent:
  %f2 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 2
  %r2 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f2, i32 64)
  br label %after_val
chk_sub:
  %m_sub = call i32 @lml_str_eq(ptr %key, ptr @k_subsystem)
  %is_sub = icmp ne i32 %m_sub, 0
  br i1 %is_sub, label %do_sub, label %chk_rc
do_sub:
  %f3 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 3
  %r3 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f3, i32 32)
  br label %after_val
chk_rc:
  %m_rc = call i32 @lml_str_eq(ptr %key, ptr @k_rc)
  %is_rc = icmp ne i32 %m_rc, 0
  br i1 %is_rc, label %do_rc, label %chk_out
do_rc:
  %f4 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 4
  %r4 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f4, i32 260)
  br label %after_val
chk_out:
  %m_out = call i32 @lml_str_eq(ptr %key, ptr @k_out)
  %is_out = icmp ne i32 %m_out, 0
  br i1 %is_out, label %do_out, label %chk_opt
do_out:
  %f5 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 5
  %r5 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f5, i32 260)
  br label %after_val
chk_opt:
  %m_opt = call i32 @lml_str_eq(ptr %key, ptr @k_opt_level)
  %is_opt = icmp ne i32 %m_opt, 0
  br i1 %is_opt, label %do_opt, label %chk_cpu
do_opt:
  %f19 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 19
  %r19 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f19, i32 16)
  br label %after_val
chk_cpu:
  %m_cpu = call i32 @lml_str_eq(ptr %key, ptr @k_cpu)
  %is_cpu = icmp ne i32 %m_cpu, 0
  br i1 %is_cpu, label %do_cpu, label %chk_lto
do_cpu:
  %f20 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 20
  %r20 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f20, i32 64)
  br label %after_val
chk_lto:
  %m_lto = call i32 @lml_str_eq(ptr %key, ptr @k_lto)
  %is_lto = icmp ne i32 %m_lto, 0
  br i1 %is_lto, label %do_lto, label %chk_prof
do_lto:
  %f25 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 25
  %r25 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f25, i32 16)
  br label %after_val
chk_prof:
  %m_prof = call i32 @lml_str_eq(ptr %key, ptr @k_profile)
  %is_prof = icmp ne i32 %m_prof, 0
  br i1 %is_prof, label %do_prof, label %chk_crt
do_prof:
  %f26 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 26
  %r26 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f26, i32 260)
  br label %after_val
chk_crt:
  %m_crt = call i32 @lml_str_eq(ptr %key, ptr @k_allow_crt)
  %is_crt = icmp ne i32 %m_crt, 0
  br i1 %is_crt, label %do_crt, label %chk_src
do_crt:
  store i32 0, ptr %bval, align 4
  %r6 = call i32 @lml_json_parse_bool(ptr %jc, ptr %bval)
  %bv = load i32, ptr %bval, align 4
  %f6 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 6
  store i32 %bv, ptr %f6, align 4
  br label %after_val
chk_src:
  %m_src = call i32 @lml_str_eq(ptr %key, ptr @k_sources)
  %is_src = icmp ne i32 %m_src, 0
  br i1 %is_src, label %do_src, label %chk_tsrc
do_src:
  %f8 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 8
  %r8 = call i32 @parse_string_array(ptr %jc, ptr %f8)
  br label %after_val
chk_tsrc:
  %m_tsrc = call i32 @lml_str_eq(ptr %key, ptr @k_test_sources)
  %is_tsrc = icmp ne i32 %m_tsrc, 0
  br i1 %is_tsrc, label %do_tsrc, label %chk_texc
do_tsrc:
  %f9 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 9
  %r9 = call i32 @parse_string_array(ptr %jc, ptr %f9)
  br label %after_val
chk_texc:
  %m_texc = call i32 @lml_str_eq(ptr %key, ptr @k_test_exclude)
  %is_texc = icmp ne i32 %m_texc, 0
  br i1 %is_texc, label %do_texc, label %chk_libs
do_texc:
  %f10 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 10
  %r10 = call i32 @parse_string_array(ptr %jc, ptr %f10)
  br label %after_val
chk_libs:
  %m_lib = call i32 @lml_str_eq(ptr %key, ptr @k_libs)
  %is_lib = icmp ne i32 %m_lib, 0
  br i1 %is_lib, label %do_libs, label %chk_wlibs
do_libs:
  %f11 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 11
  %r11 = call i32 @parse_string_array(ptr %jc, ptr %f11)
  br label %after_val
chk_wlibs:
  %m_wlib = call i32 @lml_str_eq(ptr %key, ptr @k_win_libs)
  %is_wlib = icmp ne i32 %m_wlib, 0
  br i1 %is_wlib, label %do_wlibs, label %chk_plats
do_wlibs:
  %f21 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 21
  %r21 = call i32 @parse_string_array(ptr %jc, ptr %f21)
  br label %after_val
chk_plats:
  %m_pl = call i32 @lml_str_eq(ptr %key, ptr @k_platforms)
  %is_pl = icmp ne i32 %m_pl, 0
  br i1 %is_pl, label %do_plats, label %chk_tgts
do_plats:
  br i1 %top, label %read_plats, label %fail
read_plats:
  %f18 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 18
  %r18 = call i32 @parse_string_array(ptr %jc, ptr %f18)
  br label %after_val
chk_tgts:
  %m_tg = call i32 @lml_str_eq(ptr %key, ptr @k_targets)
  %is_tg = icmp ne i32 %m_tg, 0
  br i1 %is_tg, label %guard_targets, label %chk_deps
guard_targets:
  br i1 %top, label %do_tgts, label %fail
do_tgts:
  ; Capture raw "targets" JSON object for both C4 preservation and deferred M3 2-pass merge
  call void @lml_json_skip_ws(ptr %jc)
  %tpk = call i32 @lml_json_peek_byte(ptr %jc)
  %t_is_obj = icmp eq i32 %tpk, 123 ; '{'
  br i1 %t_is_obj, label %cap_tgts, label %fail
cap_tgts:
  %raw_t = call ptr @capture_raw_json_value(ptr %jc)
  %rt_ok = icmp ne ptr %raw_t, null
  br i1 %rt_ok, label %save_rt, label %fail
save_rt:
  %f22 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 22
  %old_rt = load ptr, ptr %f22, align 8
  %duplicate = icmp ne ptr %old_rt, null
  br i1 %duplicate, label %dup_targets, label %store_rt
dup_targets:
  call void @lml_free(ptr %raw_t)
  br label %fail
store_rt:
  store ptr %raw_t, ptr %f22, align 8
  br label %after_val
chk_deps:
  %m_deps = call i32 @lml_str_eq(ptr %key, ptr @k_deps)
  %is_deps = icmp ne i32 %m_deps, 0
  br i1 %is_deps, label %do_deps, label %chk_ddeps
do_deps:
  %r12 = call i32 @parse_dep_object(ptr %jc, ptr %out_m, i32 0)
  br label %after_val
chk_ddeps:
  %m_dd1 = call i32 @lml_str_eq(ptr %key, ptr @k_dev_deps)
  %m_dd2 = call i32 @lml_str_eq(ptr %key, ptr @k_test_deps)
  ; testDependencies is a legacy top-level spelling only.
  %legacy = select i1 %top, i32 %m_dd2, i32 0
  %m_dd = or i32 %m_dd1, %legacy
  %is_dd = icmp ne i32 %m_dd, 0
  br i1 %is_dd, label %do_ddeps, label %do_skip
do_ddeps:
  %r15 = call i32 @parse_dep_object(ptr %jc, ptr %out_m, i32 1)
  br label %after_val
do_skip:
  %save_ex = icmp ne i32 %allow_targets, 0
  br i1 %save_ex, label %cap_extra, label %plain_skip
cap_extra:
  %ev_s = call ptr @capture_raw_json_value(ptr %jc)
  %ev_ok = icmp ne ptr %ev_s, null
  br i1 %ev_ok, label %store_extra, label %fail
store_extra:
  %f23 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 23
  %f24 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 24
  %pk_e = call i32 @lml_str_list_push_dup(ptr %f23, ptr %key)
  %pv_e = call i32 @lml_str_list_push_dup(ptr %f24, ptr %ev_s)
  call void @lml_free(ptr %ev_s)
  %both_e = and i32 %pk_e, %pv_e
  br label %after_val
plain_skip:
  %rs = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after_val
after_val:
  %vok = phi i32 [ %r0, %read_name ], [ %r1, %read_ver ], [ %r2, %do_ent ], [ %r3, %do_sub ],
                 [ %r4, %do_rc ], [ %r5, %do_out ], [ %r19, %do_opt ], [ %r20, %do_cpu ],
                 [ %r25, %do_lto ], [ %r26, %do_prof ],
                 [ %r6, %do_crt ], [ %r8, %do_src ],
                 [ %r9, %do_tsrc ], [ %r10, %do_texc ], [ %r11, %do_libs ], [ %r21, %do_wlibs ],
                 [ %r18, %read_plats ], [ 1, %store_rt ], [ %r12, %do_deps ], [ %r15, %do_ddeps ],
                 [ %both_e, %store_extra ], [ %rs, %plain_skip ]
  %bad_v = icmp eq i32 %vok, 0
  br i1 %bad_v, label %fail, label %chk_comma
chk_comma:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek_byte(ptr %jc)
  %is_cm = icmp eq i32 %pk2, 44
  br i1 %is_cm, label %eat_cm, label %close_obj
eat_cm:
  %ec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %loop
close_obj:
  %ok_e = call i32 @lml_json_consume_if_byte(ptr %jc, i32 125)
  %end_bad = icmp eq i32 %ok_e, 0
  br i1 %end_bad, label %fail, label %apply_targets_chk
apply_targets_chk:
  br i1 %top, label %chk_raw_t, label %ret1
chk_raw_t:
  %rtp = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 22
  %rt_str = load ptr, ptr %rtp, align 8
  %has_rt = icmp ne ptr %rt_str, null
  br i1 %has_rt, label %apply_p1, label %ret1
apply_p1:
  ; Pass 1: apply OS-level overrides (e.g. "linux") AFTER all top-level fields
  %rt_len = call i32 @lml_str_len(ptr %rt_str)
  call void @lml_json_init(ptr %tjc, ptr %rt_str, i32 %rt_len)
  %p1_ok = call i32 @parse_targets_pass(ptr %tjc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 1)
  %p1_bad = icmp eq i32 %p1_ok, 0
  br i1 %p1_bad, label %fail, label %apply_p2_chk
apply_p2_chk:
  %has_ar = icmp ne ptr %target_arch, null
  br i1 %has_ar, label %apply_p2, label %ret1
apply_p2:
  ; Pass 2: apply OS-arch overrides (e.g. "linux-x86_64") AFTER OS-level overrides
  call void @lml_json_init(ptr %tjc, ptr %rt_str, i32 %rt_len)
  %p2_ok = call i32 @parse_targets_pass(ptr %tjc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 2)
  %p2_bad = icmp eq i32 %p2_ok, 0
  br i1 %p2_bad, label %fail, label %ret1
ret1:
  ret i32 1
fail:
  ret i32 0
}

define dso_local i32 @cli_manifest_load(ptr %path_u8, ptr %target_os, ptr %target_arch, ptr %out_m) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @cli_manifest_init(ptr %out_m)
  call void @lml_buf_init(ptr %buf)
  %rd = call i32 @cli_read_file(ptr %path_u8, ptr %buf)
  %rd_ok = icmp ne i32 %rd, 0
  br i1 %rd_ok, label %parse, label %fail_free
parse:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %rc = call i32 @cli_manifest_load_buf(ptr %data, i32 %len, ptr %target_os, ptr %target_arch, ptr %out_m)
  call void @lml_buf_free(ptr %buf)
  ret i32 %rc
fail_free:
  call void @lml_buf_free(ptr %buf)
  ret i32 0
}

define dso_local i32 @cli_manifest_load_buf(ptr %json_ptr, i32 %json_len, ptr %os_opt, ptr %arch_opt, ptr %out_m) nounwind {
entry:
  %jc = alloca %struct.LmlJsonCursor, align 8
  call void @cli_manifest_init(ptr %out_m)
  %has = icmp ne ptr %json_ptr, null
  %positive = icmp sgt i32 %json_len, 0
  %input = and i1 %has, %positive
  br i1 %input, label %parse, label %fail_m
parse:
  call void @lml_json_init(ptr %jc, ptr %json_ptr, i32 %json_len)
  %ok = call i32 @parse_manifest_object(ptr %jc, ptr %out_m, ptr %os_opt, ptr %arch_opt, i32 1)
  %good = icmp ne i32 %ok, 0
  br i1 %good, label %chk_eof, label %fail_m
chk_eof:
  call void @lml_json_skip_ws(ptr %jc)
  %eof_pk = call i32 @lml_json_peek_byte(ptr %jc)
  %at_eof = icmp slt i32 %eof_pk, 0
  br i1 %at_eof, label %ret1, label %fail_m
ret1:
  ret i32 1
fail_m:
  call void @cli_manifest_free(ptr %out_m)
  ret i32 0
}

; ============================================================================
; Manifest Pretty-Printer (lml.json) -- Preserves "targets", "winLibs", extras
; ============================================================================

define internal i32 @emit_j_str(ptr %buf, ptr %s) nounwind {
entry:
  %n = call i32 @lml_str_len(ptr %s)
  %r = call i32 @lml_json_append_escaped_string(ptr %buf, ptr %s, i32 %n)
  ret i32 %r
}

define internal i32 @emit_j_kv_str(ptr %buf, ptr %first_p, ptr %key, ptr %val) nounwind {
entry:
  %c0 = load i8, ptr %val, align 1
  %empty = icmp eq i8 %c0, 0
  br i1 %empty, label %ret1, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  %ok0 = phi i32 [ 1, %emit ], [ %cm, %add_cm ]
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  %s1 = call i32 @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %s2 = call i32 @emit_j_str(ptr %buf, ptr %val)
  %a1 = and i32 %ok0, %i1
  %a2 = and i32 %s1, %c1
  %a3 = and i32 %a1, %a2
  %ok = and i32 %a3, %s2
  ret i32 %ok
ret1:
  ret i32 1
}

define internal i32 @emit_j_kv_raw(ptr %buf, ptr %first_p, ptr %key, ptr %raw_val) nounwind {
entry:
  %is_null = icmp eq ptr %raw_val, null
  br i1 %is_null, label %ret1, label %chk_emp
chk_emp:
  %c0 = load i8, ptr %raw_val, align 1
  %empty = icmp eq i8 %c0, 0
  br i1 %empty, label %ret1, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  %ok0 = phi i32 [ 1, %emit ], [ %cm, %add_cm ]
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  %s1 = call i32 @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %v1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr %raw_val)
  %a1 = and i32 %ok0, %i1
  %a2 = and i32 %s1, %c1
  %a3 = and i32 %a1, %a2
  %ok = and i32 %a3, %v1
  ret i32 %ok
ret1:
  ret i32 1
}

define internal i32 @emit_j_kv_slist(ptr %buf, ptr %first_p, ptr %key, ptr %slist) nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %slist, i64 0, i32 1
  %len = load i32, ptr %lp, align 4
  %empty = icmp sle i32 %len, 0
  br i1 %empty, label %ret1, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  %ok0 = phi i32 [ 1, %emit ], [ %cm, %add_cm ]
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  %s1 = call i32 @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %b1 = call i32 @lml_buf_push_u8(ptr %buf, i8 91) ; '['
  %h1 = and i32 %ok0, %i1
  %h2 = and i32 %s1, %c1
  %h3 = and i32 %h1, %h2
  %hok = and i32 %h3, %b1
  br label %loop
loop:
  %i = phi i32 [ 0, %no_cm ], [ %i1_n, %item ]
  %acc = phi i32 [ %hok, %no_cm ], [ %acc_n, %item ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %sep, label %item
sep:
  %sp1 = call i32 @lml_buf_push_u8(ptr %buf, i8 44)
  %sp2 = call i32 @lml_buf_push_u8(ptr %buf, i8 32)
  %sp_ok = and i32 %sp1, %sp2
  br label %item
item:
  %sep_ok = phi i32 [ 1, %loop ], [ %sp_ok, %sep ]
  %s = call ptr @lml_str_list_get(ptr %slist, i32 %i)
  %es = call i32 @emit_j_str(ptr %buf, ptr %s)
  %t1 = and i32 %acc, %sep_ok
  %acc_n = and i32 %t1, %es
  %i1_n = add i32 %i, 1
  %more = icmp slt i32 %i1_n, %len
  br i1 %more, label %loop, label %close
close:
  %b2 = call i32 @lml_buf_push_u8(ptr %buf, i8 93) ; ']'
  %fin = and i32 %acc_n, %b2
  ret i32 %fin
ret1:
  ret i32 1
}

define internal i32 @emit_j_kv_deps(ptr %buf, ptr %first_p, ptr %key, ptr %arr, i32 %len, i32 %force_empty) nounwind {
entry:
  %empty = icmp sle i32 %len, 0
  %skip_empty = icmp eq i32 %force_empty, 0
  %skip = and i1 %empty, %skip_empty
  br i1 %skip, label %ret1, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  %ok0 = phi i32 [ 1, %emit ], [ %cm, %add_cm ]
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  %s1 = call i32 @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %h1 = and i32 %ok0, %i1
  %h2 = and i32 %s1, %c1
  %hok = and i32 %h1, %h2
  br i1 %empty, label %emit_empty, label %open_obj
emit_empty:
  %e1 = call i32 @lml_buf_push_u8(ptr %buf, i8 123)
  %e2 = call i32 @lml_buf_push_u8(ptr %buf, i8 125)
  %e12 = and i32 %e1, %e2
  %eok = and i32 %hok, %e12
  ret i32 %eok
open_obj:
  %o1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_open)
  %ook = and i32 %hok, %o1
  br label %loop
loop:
  %i = phi i32 [ 0, %open_obj ], [ %i1_n, %item ]
  %acc = phi i32 [ %ook, %open_obj ], [ %acc_n, %item ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %sep, label %item
sep:
  %sc = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %item
item:
  %sep_ok = phi i32 [ 1, %loop ], [ %sc, %sep ]
  %i4 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind4)
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlDep, ptr %arr, i64 %i64
  %en = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 0
  %es = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 1
  %sn = call i32 @emit_j_str(ptr %buf, ptr %en)
  %cl = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %ss = call i32 @emit_j_str(ptr %buf, ptr %es)
  %t1 = and i32 %acc, %sep_ok
  %t2 = and i32 %i4, %sn
  %t3 = and i32 %cl, %ss
  %t4 = and i32 %t1, %t2
  %acc_n = and i32 %t4, %t3
  %i1_n = add i32 %i, 1
  %more = icmp slt i32 %i1_n, %len
  br i1 %more, label %loop, label %close
close:
  %nl = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_nl)
  %i2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  %b2 = call i32 @lml_buf_push_u8(ptr %buf, i8 125)
  %c12 = and i32 %nl, %i2
  %c3 = and i32 %c12, %b2
  %fin = and i32 %acc_n, %c3
  ret i32 %fin
ret1:
  ret i32 1
}

define dso_local i32 @cli_manifest_save(ptr %path_u8, ptr %m) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %rc = call i32 @cli_manifest_serialize(ptr %m, ptr %buf)
  %ok = icmp ne i32 %rc, 0
  br i1 %ok, label %do_write, label %fail
fail:
  ret i32 0
do_write:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %wr = call i32 @cli_write_file(ptr %path_u8, ptr %data, i32 %len)
  call void @lml_buf_free(ptr %buf)
  ret i32 %wr
}

; Transfers a newly initialized buffer to the caller on success.
define dso_local i32 @cli_manifest_serialize(ptr %m, ptr %out_buf) nounwind {
entry:
  %first = alloca i32, align 4
  call void @lml_buf_init(ptr %out_buf)
  store i32 1, ptr %first, align 4
  %o = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_open)
  %f0 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 0
  %f1 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 1
  %f2 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 2
  %f3 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 3
  %f4 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 4
  %f5 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 5
  %f19 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 19
  %f20 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 20
  %f25 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 25
  %f26 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 26
  %f6p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 6
  %f8 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 8
  %f9 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 9
  %f10 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 10
  %f11 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 11
  %f21 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 21
  %f12p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 12
  %f13p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 13
  %f15p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 15
  %f16p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 16

  %e0 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_name, ptr %f0)
  %e1 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_version, ptr %f1)
  %e2 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_subsystem, ptr %f3)
  %e3 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_entry, ptr %f2)
  %e4 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_rc, ptr %f4)
  %e5 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_out, ptr %f5)
  %e6 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_opt_level, ptr %f19)
  %e7 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_cpu, ptr %f20)
  %e8 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_lto, ptr %f25)
  %e9 = call i32 @emit_j_kv_str(ptr %out_buf, ptr %first, ptr @k_profile, ptr %f26)
  %s01 = and i32 %o, %e0
  %s02 = and i32 %e1, %e2
  %s03 = and i32 %e3, %e4
  %s04 = and i32 %e5, %e6
  %s05 = and i32 %s01, %s02
  %s06 = and i32 %s03, %s04
  %s07 = and i32 %s05, %s06
  %s08 = and i32 %e7, %e8
  %s09 = and i32 %s07, %s08
  %ok_a = and i32 %s09, %e9

  %ac = load i32, ptr %f6p, align 4
  %has_ac = icmp ne i32 %ac, 0
  br i1 %has_ac, label %emit_ac, label %after_ac
emit_ac:
  %eac = call i32 @emit_j_kv_raw(ptr %out_buf, ptr %first, ptr @k_allow_crt, ptr @j_true)
  br label %after_ac
after_ac:
  %ac_ok = phi i32 [ 1, %entry ], [ %eac, %emit_ac ]
  %ok_b = and i32 %ok_a, %ac_ok
  %f18 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 18
  %l0 = call i32 @emit_j_kv_slist(ptr %out_buf, ptr %first, ptr @k_platforms, ptr %f18)
  %l1 = call i32 @emit_j_kv_slist(ptr %out_buf, ptr %first, ptr @k_sources, ptr %f8)
  %l2 = call i32 @emit_j_kv_slist(ptr %out_buf, ptr %first, ptr @k_test_sources, ptr %f9)
  %l3 = call i32 @emit_j_kv_slist(ptr %out_buf, ptr %first, ptr @k_test_exclude, ptr %f10)
  %l4 = call i32 @emit_j_kv_slist(ptr %out_buf, ptr %first, ptr @k_libs, ptr %f11)
  %l5 = call i32 @emit_j_kv_slist(ptr %out_buf, ptr %first, ptr @k_win_libs, ptr %f21)

  %deps = load ptr, ptr %f12p, align 8
  %dlen = load i32, ptr %f13p, align 4
  %l6 = call i32 @emit_j_kv_deps(ptr %out_buf, ptr %first, ptr @k_deps, ptr %deps, i32 %dlen, i32 1)

  %ddeps = load ptr, ptr %f15p, align 8
  %ddlen = load i32, ptr %f16p, align 4
  %l7 = call i32 @emit_j_kv_deps(ptr %out_buf, ptr %first, ptr @k_dev_deps, ptr %ddeps, i32 %ddlen, i32 0)

  ; Preserve "targets" verbatim (C4)
  %f22p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 22
  %rt_s = load ptr, ptr %f22p, align 8
  %l8 = call i32 @emit_j_kv_raw(ptr %out_buf, ptr %first, ptr @k_targets, ptr %rt_s)
  %m01 = and i32 %ok_b, %l0
  %m02 = and i32 %l1, %l2
  %m03 = and i32 %l3, %l4
  %m04 = and i32 %l5, %l6
  %m05 = and i32 %l7, %l8
  %m06 = and i32 %m01, %m02
  %m07 = and i32 %m03, %m04
  %m08 = and i32 %m06, %m07
  %ok_c = and i32 %m08, %m05

  ; Preserve unknown top-level keys verbatim (C4)
  %f23 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 23
  %f24 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 24
  %ex_lp = getelementptr %struct.LmlStrList, ptr %f23, i64 0, i32 1
  %ex_cnt = load i32, ptr %ex_lp, align 4
  %has_ex = icmp sgt i32 %ex_cnt, 0
  br i1 %has_ex, label %ex_loop, label %finish
ex_loop:
  %ei = phi i32 [ 0, %after_ac ], [ %ei1, %ex_loop ]
  %ok_ex = phi i32 [ %ok_c, %after_ac ], [ %ok_ex_n, %ex_loop ]
  %ek = call ptr @lml_str_list_get(ptr %f23, i32 %ei)
  %ev = call ptr @lml_str_list_get(ptr %f24, i32 %ei)
  %er = call i32 @emit_j_kv_raw(ptr %out_buf, ptr %first, ptr %ek, ptr %ev)
  %ok_ex_n = and i32 %ok_ex, %er
  %ei1 = add i32 %ei, 1
  %emore = icmp slt i32 %ei1, %ex_cnt
  br i1 %emore, label %ex_loop, label %finish

finish:
  %ok_d = phi i32 [ %ok_c, %after_ac ], [ %ok_ex_n, %ex_loop ]
  %nl = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_nl)
  %cl = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_close)
  %nc1 = and i32 %nl, %cl
  %all_ok = and i32 %ok_d, %nc1
  %ok = icmp ne i32 %all_ok, 0
  br i1 %ok, label %success, label %oom_fail
success:
  ret i32 1
oom_fail:
  call void @lml_buf_free(ptr %out_buf)
  ret i32 0
}

; ============================================================================
; Lockfile (lml.lock)
; ============================================================================

define dso_local void @cli_lock_init(ptr %lf) nounwind {
entry:
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %p1 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %p2 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 2
  store ptr null, ptr %p0, align 8
  store i32 0, ptr %p1, align 4
  store i32 0, ptr %p2, align 4
  ret void
}

define dso_local void @cli_lock_free(ptr %lf) nounwind {
entry:
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %arr = load ptr, ptr %p0, align 8
  call void @lml_free(ptr %arr)
  call void @cli_lock_init(ptr %lf)
  ret void
}

define dso_local ptr @cli_lock_find(ptr %lf, ptr %name) nounwind {
entry:
  %found = call ptr @lock_find_name_spec(ptr %lf, ptr %name, ptr null)
  ret ptr %found
}

; A null spec selects the first (active) variant for legacy callers.
define internal ptr @lock_find_name_spec(ptr %lf, ptr %name, ptr %spec) nounwind {
entry:
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %p1 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %arr = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %loop, label %ret_null
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlLockEntry, ptr %arr, i64 %i64
  %en = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 0
  %eq = call i32 @lml_str_eq(ptr %en, ptr %name)
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %check_spec, label %next
check_spec:
  %any_spec = icmp eq ptr %spec, null
  br i1 %any_spec, label %found, label %compare
compare:
  %es = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 1
  %same = call i32 @lml_str_eq(ptr %es, ptr %spec)
  %match = icmp ne i32 %same, 0
  br i1 %match, label %found, label %next
found:
  ret ptr %el
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %ret_null
ret_null:
  ret ptr null
}

; Input is empty or validated hexadecimal.
define internal void @lower_sha(ptr %sha) nounwind memory(argmem: readwrite) {
entry:
  br label %loop
loop:
  %p = phi ptr [ %sha, %entry ], [ %next, %step ]
  %c = load i8, ptr %p
  %end = icmp eq i8 %c, 0
  br i1 %end, label %done, label %step
step:
  %lower = or i8 %c, 32
  store i8 %lower, ptr %p
  %next = getelementptr i8, ptr %p, i64 1
  br label %loop
done:
  ret void
}

define dso_local i32 @cli_lock_upsert(ptr %lf, ptr %name, ptr %spec, ptr %commit, ptr %path) nounwind {
entry:
  %ok = call i32 @lock_put(ptr %lf, ptr %name, ptr %spec, ptr %commit, ptr %path, i1 false)
  ret i32 %ok
}

; The reader checks uniqueness in batches. All paths share the same field
; validation, growth, copying and SHA normalization.
define internal i32 @lock_put(ptr %lf, ptr %name, ptr %spec, ptr %commit, ptr %path, i1 %append_only) nounwind {
entry:
  %fits = call i1 @dep_fits(ptr %name, ptr %spec)
  %plen = call i32 @lml_str_len(ptr %path)
  %path_ok = icmp ult i32 %plen, 512
  %valid = and i1 %fits, %path_ok
  br i1 %valid, label %check_commit, label %fail
check_commit:
  %gh = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_gh)
  %git = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_git)
  %remote = or i32 %gh, %git
  %local = icmp eq i32 %remote, 0
  %clen = call i32 @lml_str_len(ptr %commit)
  %empty = icmp eq i32 %clen, 0
  %optional = and i1 %local, %empty
  br i1 %optional, label %find, label %require_sha
require_sha:
  %hex = call i32 @cli_is_valid_hex_sha(ptr %commit)
  %hex_ok = icmp ne i32 %hex, 0
  br i1 %hex_ok, label %find, label %fail
find:
  br i1 %append_only, label %append, label %lookup
lookup:
  %ex = call ptr @lock_find_name_spec(ptr %lf, ptr %name, ptr %spec)
  %has = icmp ne ptr %ex, null
  br i1 %has, label %fill, label %append
append:
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %p1 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %p2 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 2
  %arr = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %cap = load i32, ptr %p2, align 4
  %full = icmp sge i32 %len, %cap
  br i1 %full, label %grow, label %alloc_slot
grow:
  %cap_ov = icmp sge i32 %cap, 16777216
  br i1 %cap_ov, label %fail, label %grow_ok
grow_ok:
  %hc = icmp sgt i32 %cap, 0
  %c2 = shl i32 %cap, 1
  %ncap = select i1 %hc, i32 %c2, i32 8
  %nc64 = zext i32 %ncap to i64
  %bytes = mul i64 %nc64, ptrtoint (ptr getelementptr (%struct.LmlLockEntry, ptr null, i64 1) to i64)
  %narr = call ptr @lml_realloc(ptr %arr, i64 %bytes)
  %ok = icmp ne ptr %narr, null
  br i1 %ok, label %save_grow, label %fail
save_grow:
  store ptr %narr, ptr %p0, align 8
  store i32 %ncap, ptr %p2, align 4
  br label %alloc_slot
alloc_slot:
  %uarr = phi ptr [ %arr, %append ], [ %narr, %save_grow ]
  %l64 = zext i32 %len to i64
  %dst = getelementptr %struct.LmlLockEntry, ptr %uarr, i64 %l64
  %len1 = add i32 %len, 1
  store i32 %len1, ptr %p1, align 4
  br label %fill
fill:
  %slot = phi ptr [ %ex, %lookup ], [ %dst, %alloc_slot ]
  %f0 = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 0
  %f1 = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 1
  %commit_field = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 3
  %path_field = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 2
  %c0 = call i32 @lml_str_copy(ptr %f0, i32 128, ptr %name)
  %c1 = call i32 @lml_str_copy(ptr %f1, i32 512, ptr %spec)
  %c2_s = call i32 @lml_str_copy(ptr %commit_field, i32 68, ptr %commit)
  call void @lower_sha(ptr %commit_field)
  %c3 = call i32 @lml_str_copy(ptr %path_field, i32 512, ptr %path)
  ret i32 1
fail:
  ret i32 0
}

; Reader and writer use half-full tables of one-based indices. Probe by
; name across packages, or by spec within a single variant array.
define internal ptr @lock_slot(ptr captures(address_is_null) %arr, ptr %slots, i64 %cap, i32 %i, i1 %by_spec) nounwind memory(read) alwaysinline {
entry:
  %spec = getelementptr %struct.LmlLockEntry, ptr %arr, i32 0, i32 1
  %base = select i1 %by_spec, ptr %spec, ptr %arr
  %key = getelementptr %struct.LmlLockEntry, ptr %base, i32 %i
  %slot = call ptr @key_slot(ptr %key, ptr %base, i64 ptrtoint (ptr getelementptr (%struct.LmlLockEntry, ptr null, i64 1) to i64), ptr %slots, i64 %cap)
  ret ptr %slot
}

; Count distinct keys in [begin, len) without moving any entries. An
; allocation failure returns -1, never a valid count.
define internal i32 @lock_distinct(ptr captures(none) %lf, i32 %begin, i1 %by_spec) nounwind {
entry:
  %lp = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %len = load i32, ptr %lp, align 4
  %n = sub i32 %len, %begin
  %small = icmp ult i32 %n, 2
  br i1 %small, label %trivial, label %alloc
trivial:
  ret i32 %n
alloc:
  %count = zext i32 %n to i64
  %cap = mul i64 %count, 2
  %bytes = mul i64 %cap, 4
  %slots = call ptr @lml_alloc_zero(i64 %bytes)
  %failed = icmp eq ptr %slots, null
  br i1 %failed, label %fail, label %init
init:
  %arr = load ptr, ptr %lf, align 8
  br label %loop
loop:
  %i = phi i32 [ %begin, %init ], [ %next, %loop ]
  %total = phi i32 [ 0, %init ], [ %sum, %loop ]
  %slot = call ptr @lock_slot(ptr %arr, ptr %slots, i64 %cap, i32 %i, i1 %by_spec)
  %old = load i32, ptr %slot, align 4
  %empty = icmp eq i32 %old, 0
  %delta = zext i1 %empty to i32
  %sum = add i32 %total, %delta
  %next = add i32 %i, 1
  store i32 %next, ptr %slot, align 4
  %more = icmp ult i32 %next, %len
  br i1 %more, label %loop, label %done
done:
  call void @lml_free(ptr %slots)
  ret i32 %sum
fail:
  ret i32 -1
}

define internal i32 @parse_lock_entry(ptr %jc, ptr %name, ptr %lf) nounwind {
entry:
  %seen = alloca i8, align 1
  %k = alloca [32 x i8], align 1
  %spec = alloca [512 x i8], align 1
  %commit = alloca [68 x i8], align 1
  %path = alloca [512 x i8], align 1
  store i8 0, ptr %seen
  store i8 0, ptr %spec, align 1
  store i8 0, ptr %commit, align 1
  store i8 0, ptr %path, align 1
  %o0 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 123)
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail, label %chk_e
chk_e:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek_byte(ptr %jc)
  %is_e = icmp eq i32 %pk, 125
  br i1 %is_e, label %close, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %k, i32 32)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %col
col:
  %ok_c = call i32 @lml_json_consume_if_byte(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %disp
disp:
  %ms = call i32 @lml_str_eq(ptr %k, ptr @k_spec)
  %is_s = icmp ne i32 %ms, 0
  br i1 %is_s, label %guard_s, label %chk_cm
guard_s:
  %old_s = load i8, ptr %seen
  %bits_s = or i8 %old_s, 1
  %unique_s = icmp ne i8 %old_s, %bits_s
  store i8 %bits_s, ptr %seen
  br i1 %unique_s, label %do_s, label %fail
do_s:
  %rs = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %spec, i32 512)
  br label %after
chk_cm:
  %mc = call i32 @lml_str_eq(ptr %k, ptr @k_commit)
  %is_c = icmp ne i32 %mc, 0
  br i1 %is_c, label %guard_c, label %chk_p
guard_c:
  %old_c = load i8, ptr %seen
  %bits_c = or i8 %old_c, 2
  %unique_c = icmp ne i8 %old_c, %bits_c
  store i8 %bits_c, ptr %seen
  br i1 %unique_c, label %do_c, label %fail
do_c:
  %rc = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %commit, i32 68)
  br label %after
chk_p:
  %mp = call i32 @lml_str_eq(ptr %k, ptr @k_path)
  %is_p = icmp ne i32 %mp, 0
  br i1 %is_p, label %guard_p, label %do_sk
guard_p:
  %old_p = load i8, ptr %seen
  %bits_p = or i8 %old_p, 4
  %unique_p = icmp ne i8 %old_p, %bits_p
  store i8 %bits_p, ptr %seen
  br i1 %unique_p, label %do_p, label %fail
do_p:
  %rp = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %path, i32 512)
  br label %after
do_sk:
  %rsk = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after
after:
  %vok = phi i32 [ %rs, %do_s ], [ %rc, %do_c ], [ %rp, %do_p ], [ %rsk, %do_sk ]
  %bad = icmp eq i32 %vok, 0
  br i1 %bad, label %fail, label %comma
comma:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek_byte(ptr %jc)
  %is_cm = icmp eq i32 %pk2, 44
  br i1 %is_cm, label %eat_cm, label %close
eat_cm:
  %ec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_consume_if_byte(ptr %jc, i32 125)
  %e_bad = icmp eq i32 %ok_e, 0
  br i1 %e_bad, label %fail, label %insert
insert:
  %ok = call i32 @lock_put(ptr %lf, ptr %name, ptr %spec, ptr %commit, ptr %path, i1 true)
  ret i32 %ok
fail:
  ret i32 0
}

define dso_local i32 @cli_lock_load(ptr %path_u8, ptr %lf) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %jc = alloca %struct.LmlJsonCursor, align 8
  %k = alloca [64 x i8], align 1
  %pk_name = alloca [128 x i8], align 1
  %had_version = alloca i1
  %had_packages = alloca i1
  store i1 false, ptr %had_version
  store i1 false, ptr %had_packages
  call void @cli_lock_init(ptr %lf)
  call void @lml_buf_init(ptr %buf)
  %rd = call i32 @cli_read_file(ptr %path_u8, ptr %buf)
  %rd_ok = icmp ne i32 %rd, 0
  br i1 %rd_ok, label %parse, label %fail_free
parse:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  call void @lml_json_init(ptr %jc, ptr %data, i32 %len)
  %o0 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 123)
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail_free, label %chk_e
chk_e:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek_byte(ptr %jc)
  %is_e = icmp eq i32 %pk, 125
  br i1 %is_e, label %ok_done, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %k, i32 64)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail_free, label %col
col:
  %ok_c = call i32 @lml_json_consume_if_byte(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail_free, label %disp
disp:
  %mp = call i32 @lml_str_eq(ptr %k, ptr @k_packages)
  %is_p = icmp ne i32 %mp, 0
  br i1 %is_p, label %check_pkgs, label %check_version
check_version:
  %ev = call i32 @lml_str_eq(ptr %k, ptr @k_version)
  %is_v = icmp ne i32 %ev, 0
  br i1 %is_v, label %version, label %do_sk
version:
  %dup_v = load i1, ptr %had_version
  store i1 true, ptr %had_version
  br i1 %dup_v, label %fail_free, label %read_v
read_v:
  ; Require the literal 1. top_cm and ok_done enforce the token boundary.
  %v1 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 49)
  br label %after_top
check_pkgs:
  %dup_p = load i1, ptr %had_packages
  store i1 true, ptr %had_packages
  br i1 %dup_p, label %fail_free, label %do_pkgs
do_pkgs:
  %op = call i32 @lml_json_consume_if_byte(ptr %jc, i32 123)
  %cop = icmp eq i32 %op, 0
  br i1 %cop, label %fail_free, label %pk_chk
pk_chk:
  call void @lml_json_skip_ws(ptr %jc)
  %ppk = call i32 @lml_json_peek_byte(ptr %jc)
  %pe = icmp eq i32 %ppk, 125
  br i1 %pe, label %pk_close, label %pk_loop
pk_loop:
  %previous = phi i32 [ 0, %pk_chk ], [ %keys, %pk_eat ]
  %keys = add i32 %previous, 1
  %ok_pn = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %pk_name, i32 128)
  %cpn = icmp eq i32 %ok_pn, 0
  br i1 %cpn, label %fail_free, label %pk_col
pk_col:
  %ok_pc = call i32 @lml_json_consume_if_byte(ptr %jc, i32 58)
  %cpc = icmp eq i32 %ok_pc, 0
  br i1 %cpc, label %fail_free, label %pk_val
pk_val:
  ; v1 uses a single object. Multiple specs share one key with an array of objects.
  call void @lml_json_skip_ws(ptr %jc)
  %lead = call i32 @lml_json_peek_byte(ptr %jc)
  %variants = icmp eq i32 %lead, 91
  ; Keep an index across appends, since the underlying array may move.
  %len_ptr = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %begin = load i32, ptr %len_ptr, align 4
  br i1 %variants, label %open_array, label %variant
open_array:
  %open = call i32 @lml_json_consume_if_byte(ptr %jc, i32 91)
  br label %variant
variant:
  %ok_pv = call i32 @parse_lock_entry(ptr %jc, ptr %pk_name, ptr %lf)
  %cpv = icmp eq i32 %ok_pv, 0
  br i1 %cpv, label %fail_free, label %end_variant
end_variant:
  br i1 %variants, label %array_sep, label %pk_cm
array_sep:
  call void @lml_json_skip_ws(ptr %jc)
  %ch = call i32 @lml_json_peek_byte(ptr %jc)
  switch i32 %ch, label %fail_free [ i32 44, label %more_variants
                                     i32 93, label %close_array ]
more_variants:
  %comma = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %variant
close_array:
  %close = call i32 @lml_json_consume_if_byte(ptr %jc, i32 93)
  %end = load i32, ptr %len_ptr, align 4
  %num_specs = sub i32 %end, %begin
  %specs = call i32 @lock_distinct(ptr %lf, i32 %begin, i1 true)
  %unique = icmp eq i32 %specs, %num_specs
  br i1 %unique, label %pk_cm, label %fail_free
pk_cm:
  call void @lml_json_skip_ws(ptr %jc)
  %ppk2 = call i32 @lml_json_peek_byte(ptr %jc)
  %pcm = icmp eq i32 %ppk2, 44
  br i1 %pcm, label %pk_eat, label %pk_close
pk_eat:
  %pec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %pk_loop
pk_close:
  ; Each key contributes at least one entry. A repeated key reduces the
  ; distinct name count even when its variants have disjoint specs.
  %num_keys = phi i32 [ 0, %pk_chk ], [ %keys, %pk_cm ]
  %pce = call i32 @lml_json_consume_if_byte(ptr %jc, i32 125)
  %names = call i32 @lock_distinct(ptr %lf, i32 0, i1 false)
  %distinct = icmp eq i32 %names, %num_keys
  br i1 %distinct, label %after_top, label %fail_free
do_sk:
  %rsk = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after_top
after_top:
  %vok = phi i32 [ %pce, %pk_close ], [ %rsk, %do_sk ], [ %v1, %read_v ]
  %bad = icmp eq i32 %vok, 0
  br i1 %bad, label %fail_free, label %top_cm
top_cm:
  call void @lml_json_skip_ws(ptr %jc)
  %tpk = call i32 @lml_json_peek_byte(ptr %jc)
  %tcm = icmp eq i32 %tpk, 44
  br i1 %tcm, label %top_eat, label %ok_done
top_eat:
  %tec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %loop
ok_done:
  %ok_e = call i32 @lml_json_consume_if_byte(ptr %jc, i32 125)
  %e_ok = icmp ne i32 %ok_e, 0
  br i1 %e_ok, label %chk_eof, label %fail_free
chk_eof:
  call void @lml_json_skip_ws(ptr %jc)
  %eof_pk = call i32 @lml_json_peek_byte(ptr %jc)
  %at_eof = icmp slt i32 %eof_pk, 0
  %got_v = load i1, ptr %had_version
  %got_p = load i1, ptr %had_packages
  %has_req = and i1 %got_v, %got_p
  %all_ok = and i1 %at_eof, %has_req
  br i1 %all_ok, label %ret_ok, label %fail_free
ret_ok:
  call void @lml_buf_free(ptr %buf)
  ret i32 1
fail_free:
  call void @lml_buf_free(ptr %buf)
  call void @cli_lock_free(ptr %lf)
  ret i32 0
}

define dso_local i32 @cli_lock_save(ptr %path_u8, ptr %lf) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %rc = call i32 @cli_lock_serialize(ptr %lf, ptr %buf)
  %ok = icmp ne i32 %rc, 0
  br i1 %ok, label %do_write, label %fail
fail:
  ret i32 0
do_write:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %blen = load i32, ptr %lp, align 4
  %wr = call i32 @cli_write_file(ptr %path_u8, ptr %data, i32 %blen)
  call void @lml_buf_free(ptr %buf)
  ret i32 %wr
}

define internal i32 @emit_lock_entry(ptr %out_buf, ptr %el, i32 %acc) nounwind {
entry:
  %f1 = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 1
  %commit_field = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 3
  %path_field = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 2
  %a3 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_open)

  %b1 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_ind6)
  %s1 = call i32 @emit_j_str(ptr %out_buf, ptr @k_spec)
  %b2 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_colon)
  %s2 = call i32 @emit_j_str(ptr %out_buf, ptr %f1)
  %q3 = and i32 %acc, %a3
  %q4 = and i32 %b1, %s1
  %q5 = and i32 %b2, %s2
  %q7 = and i32 %q3, %q4
  %ok_i1 = and i32 %q7, %q5

  %c0 = load i8, ptr %commit_field, align 1
  %has_cm = icmp ne i8 %c0, 0
  br i1 %has_cm, label %emit_cm, label %chk_path
emit_cm:
  %cm1 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_comma_nl)
  %cm2 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_ind6)
  %cm_k = call i32 @emit_j_str(ptr %out_buf, ptr @k_commit)
  %cm3 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_colon)
  %cm_v = call i32 @emit_j_str(ptr %out_buf, ptr %commit_field)
  %cm_a = and i32 %cm1, %cm2
  %cm_b = and i32 %cm_k, %cm3
  %cm_c = and i32 %cm_a, %cm_b
  %cm_ok = and i32 %cm_c, %cm_v
  br label %chk_path
chk_path:
  %ok_cm = phi i32 [ 1, %entry ], [ %cm_ok, %emit_cm ]
  %ok_i2 = and i32 %ok_i1, %ok_cm
  %p0c = load i8, ptr %path_field, align 1
  %has_p = icmp ne i8 %p0c, 0
  br i1 %has_p, label %emit_p, label %close_el
emit_p:
  %pm1 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_comma_nl)
  %pm2 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_ind6)
  %pm_k = call i32 @emit_j_str(ptr %out_buf, ptr @k_path)
  %pm3 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_colon)
  %pm_v = call i32 @emit_j_str(ptr %out_buf, ptr %path_field)
  %pm_a = and i32 %pm1, %pm2
  %pm_b = and i32 %pm_k, %pm3
  %pm_c = and i32 %pm_a, %pm_b
  %pm_ok = and i32 %pm_c, %pm_v
  br label %close_el
close_el:
  %ok_p = phi i32 [ 1, %chk_path ], [ %pm_ok, %emit_p ]
  %ce1 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_nl)
  %ce2 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_ind4)
  %ce3 = call i32 @lml_buf_push_u8(ptr %out_buf, i8 125)
  %ce_a = and i32 %ok_i2, %ok_p
  %ce_b = and i32 %ce1, %ce2
  %ce_c = and i32 %ce_a, %ce_b
  %acc_n = and i32 %ce_c, %ce3
  ret i32 %acc_n
}

; Each entry links to the next variant (len if last). Only the first
; occurrence of each name has its "is variant" flag clear.
%LockLink = type { i32, i1 }

; Walk backwards so prepending each entry preserves the active spec and
; original variant order. A half-full table of one-based head indices
; follows the links in the same allocation. Zero denotes an empty slot.
define internal ptr @lock_links(ptr %arr, i32 %len) nounwind {
entry:
  %count = zext i32 %len to i64
  %cap = mul i64 %count, 2
  %link_bytes = mul i64 %count, ptrtoint (ptr getelementptr (%LockLink, ptr null, i64 1) to i64)
  %slot_bytes = mul i64 %cap, 4
  %bytes = add i64 %link_bytes, %slot_bytes
  %links = call ptr @lml_alloc_zero(i64 %bytes)
  %failed = icmp eq ptr %links, null
  br i1 %failed, label %done, label %init
init:
  %slots = getelementptr %LockLink, ptr %links, i64 %count
  br label %loop
loop:
  %head = phi i32 [ %len, %init ], [ %i, %insert ]
  %i = sub i32 %head, 1
  %slot = call ptr @lock_slot(ptr %arr, ptr %slots, i64 %cap, i32 %i, i1 false)
  %old = load i32, ptr %slot, align 4
  %empty = icmp eq i32 %old, 0
  br i1 %empty, label %insert, label %variant
variant:
  %prior = sub i32 %old, 1
  %flag = getelementptr %LockLink, ptr %links, i32 %prior, i32 1
  store i1 true, ptr %flag
  br label %insert
insert:
  %successor = phi i32 [ %len, %loop ], [ %prior, %variant ]
  %link = getelementptr %LockLink, ptr %links, i32 %i
  store i32 %successor, ptr %link, align 4
  store i32 %head, ptr %slot, align 4
  %end = icmp eq i32 %i, 0
  br i1 %end, label %done, label %loop
done:
  ret ptr %links
}

; Transfers a newly initialized buffer to the caller on success.
define dso_local i32 @cli_lock_serialize(ptr %lf, ptr %out_buf) nounwind {
entry:
  call void @lml_buf_init(ptr %out_buf)
  %h = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_lock_hdr)
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %p1 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %arr = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %index, label %finish
index:
  %links = call ptr @lock_links(ptr %arr, i32 %len)
  %failed = icmp eq ptr %links, null
  br i1 %failed, label %oom_fail, label %loop
loop:
  %i = phi i32 [ 0, %index ], [ %i1, %next ]
  %acc = phi i32 [ %h, %index ], [ %acc_n, %next ]
  %flag = getelementptr %LockLink, ptr %links, i32 %i, i32 1
  %variant = load i1, ptr %flag
  br i1 %variant, label %next, label %check_sep
check_sep:
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %sep, label %item
sep:
  %sc = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_comma_nl)
  br label %item
item:
  %sep_ok = phi i32 [ 1, %check_sep ], [ %sc, %sep ]
  %el = getelementptr %struct.LmlLockEntry, ptr %arr, i32 %i
  %a1 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_ind4)
  %s0 = call i32 @emit_j_str(ptr %out_buf, ptr %el)
  %a2 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_colon)
  %a = and i32 %acc, %sep_ok
  %b = and i32 %a1, %s0
  %c = and i32 %a, %b
  %prefix = and i32 %c, %a2
  %link = getelementptr %LockLink, ptr %links, i32 %i
  %second = load i32, ptr %link, align 4
  %single = icmp eq i32 %second, %len
  br i1 %single, label %object, label %array
object:
  %one = call i32 @emit_lock_entry(ptr %out_buf, ptr %el, i32 %prefix)
  br label %next
array:
  %op = call i32 @lml_buf_push_u8(ptr %out_buf, i8 91)
  %start = and i32 %prefix, %op
  %head = call i32 @emit_lock_entry(ptr %out_buf, ptr %el, i32 %start)
  br label %variants
variants:
  %v = phi i32 [ %second, %array ], [ %vn, %variants ]
  %prior = phi i32 [ %head, %array ], [ %wrote, %variants ]
  %comma = call i32 @lml_buf_push_u8(ptr %out_buf, i8 44)
  %sofar = and i32 %prior, %comma
  %record = getelementptr %struct.LmlLockEntry, ptr %arr, i32 %v
  %wrote = call i32 @emit_lock_entry(ptr %out_buf, ptr %record, i32 %sofar)
  %following = getelementptr %LockLink, ptr %links, i32 %v
  %vn = load i32, ptr %following, align 4
  %last = icmp eq i32 %vn, %len
  br i1 %last, label %close_array, label %variants
close_array:
  %cl = call i32 @lml_buf_push_u8(ptr %out_buf, i8 93)
  %many = and i32 %wrote, %cl
  br label %next
next:
  %acc_n = phi i32 [ %acc, %loop ], [ %one, %object ], [ %many, %close_array ]
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %end_nl
end_nl:
  call void @lml_free(ptr %links)
  %en1 = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_nl)
  %en_ok = and i32 %acc_n, %en1
  br label %finish
finish:
  %ok_fin = phi i32 [ %h, %entry ], [ %en_ok, %end_nl ]
  %ft = call i32 @lml_buf_push_cstr(ptr %out_buf, ptr @j_lock_ftr)
  %all_ok = and i32 %ok_fin, %ft
  %ok = icmp ne i32 %all_ok, 0
  br i1 %ok, label %success, label %oom_fail
success:
  ret i32 1
oom_fail:
  call void @lml_buf_free(ptr %out_buf)
  ret i32 0
}

; ============================================================================
; Recursive Dependency Resolver (path:, github:, git:)
; ============================================================================

define dso_local void @cli_resolved_init(ptr %res) nounwind {
entry:
  %p0 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 0
  %p1 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %p2 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %p3 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %p4 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 4
  call void @lml_str_list_init(ptr %p0)
  call void @lml_str_list_init(ptr %p1)
  call void @lml_str_list_init(ptr %p2)
  call void @cli_lock_init(ptr %p3)
  store i32 0, ptr %p4, align 4
  ret void
}

define dso_local void @cli_resolved_free(ptr %res) nounwind {
entry:
  %p0 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 0
  %p1 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %p2 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %p3 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %p4 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 4
  call void @lml_str_list_free(ptr %p0)
  call void @lml_str_list_free(ptr %p1)
  call void @lml_str_list_free(ptr %p2)
  call void @cli_lock_free(ptr %p3)
  store i32 0, ptr %p4, align 4
  ret void
}

; Splits "<base>[@<ref>][#<subpath>]" into url/base, ref (default "HEAD"), and subpath (default "").
; Respects URL authority userinfo (https://user:pass@host/...) and SCP user@host:repo (H7).
define dso_local i32 @cli_split_git_spec(ptr %body, ptr %out_base, i32 %base_cap, ptr %out_ref, i32 %ref_cap, ptr %out_sub, i32 %sub_cap) nounwind {
entry:
  ; Max base + @ref + #subpath + NUL. Publish outputs only after every check.
  %tmp = alloca [896 x i8], align 1
  %len = call i32 @lml_str_len(ptr %body)
  %lm1 = sub i32 %len, 1
  %fits = icmp ult i32 %lm1, 895
  br i1 %fits, label %prepare, label %fail
prepare:
  %c0 = call i32 @lml_str_copy(ptr %tmp, i32 896, ptr %body)
  br label %find_hash
find_hash:
  %i = phi i64 [ 0, %prepare ], [ %i1, %fh_next ]
  %p = getelementptr i8, ptr %tmp, i64 %i
  %c = load i8, ptr %p, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %find_min_at, label %fh_chk
fh_chk:
  %is_h = icmp eq i8 %c, 35 ; '#'
  br i1 %is_h, label %cut_hash, label %fh_next
cut_hash:
  store i8 0, ptr %p, align 1
  %sp = getelementptr i8, ptr %p, i64 1
  %first = load i8, ptr %sp
  %empty = icmp eq i8 %first, 0
  br i1 %empty, label %fail, label %has_sub
has_sub:
  br label %find_min_at
fh_next:
  %i1 = add nuw i64 %i, 1
  br label %find_hash

find_min_at:
  %sub = phi ptr [ %p, %find_hash ], [ %sp, %has_sub ]
  %tlen = call i32 @lml_str_len(ptr %tmp)
  ; Scan for "://" (scheme authority) or ":" (SCP user@host:path)
  br label %sch_loop
sch_loop:
  %si = phi i32 [ 0, %find_min_at ], [ %si1, %sch_next ]
  %first_col = phi i32 [ -1, %find_min_at ], [ %fc_n, %sch_next ]
  %send = icmp sge i32 %si, %tlen
  br i1 %send, label %chk_scp_col, label %sch_rd
sch_rd:
  %si64 = zext i32 %si to i64
  %scp = getelementptr i8, ptr %tmp, i64 %si64
  %sc = load i8, ptr %scp, align 1
  %is_col = icmp eq i8 %sc, 58 ; ':'
  br i1 %is_col, label %on_col, label %sch_next
on_col:
  %no_fc = icmp slt i32 %first_col, 0
  %fc_upd = select i1 %no_fc, i32 %si, i32 %first_col
  %rem3 = sub i32 %tlen, %si
  %ge3 = icmp sge i32 %rem3, 3
  br i1 %ge3, label %chk_sl2, label %sch_next
chk_sl2:
  %sp1 = getelementptr i8, ptr %scp, i64 1
  %sp2 = getelementptr i8, ptr %scp, i64 2
  %c1 = load i8, ptr %sp1, align 1
  %c2 = load i8, ptr %sp2, align 1
  %is_s1 = icmp eq i8 %c1, 47
  %is_s2 = icmp eq i8 %c2, 47
  %is_sch = and i1 %is_s1, %is_s2
  br i1 %is_sch, label %find_auth_end, label %sch_next
sch_next:
  %fc_n = phi i32 [ %first_col, %sch_rd ], [ %fc_upd, %on_col ], [ %fc_upd, %chk_sl2 ]
  %si1 = add i32 %si, 1
  br label %sch_loop

find_auth_end:
  ; Find first '/' after "://" so userinfo@host is never split
  %ae0 = add i32 %si, 3
  br label %ae_loop
ae_loop:
  %ai = phi i32 [ %ae0, %find_auth_end ], [ %ai1, %ae_step ]
  %aend = icmp sge i32 %ai, %tlen
  br i1 %aend, label %copy_base, label %ae_rd
ae_rd:
  %ai64 = zext i32 %ai to i64
  %aep = getelementptr i8, ptr %tmp, i64 %ai64
  %aec = load i8, ptr %aep, align 1
  %is_asl = icmp eq i8 %aec, 47
  br i1 %is_asl, label %set_min_auth, label %ae_step
ae_step:
  %ai1 = add i32 %ai, 1
  br label %ae_loop
set_min_auth:
  %min_auth = add i32 %ai, 1
  br label %find_at_start

chk_scp_col:
  %has_fc = icmp sge i32 %first_col, 0
  %fc_p1 = add i32 %first_col, 1
  %no_col = xor i1 %has_fc, true
  %min_scp = select i1 %has_fc, i32 %fc_p1, i32 1
  br label %find_at_start

find_at_start:
  %github = phi i1 [ false, %set_min_auth ], [ %no_col, %chk_scp_col ]
  %min_at = phi i32 [ %min_auth, %set_min_auth ], [ %min_scp, %chk_scp_col ]
  br label %find_at
find_at:
  %k = phi i32 [ %tlen, %find_at_start ], [ %km1, %fa_chk ], [ %km1, %fa_chk_prev ]
  %gt_m = icmp sgt i32 %k, %min_at
  br i1 %gt_m, label %fa_chk, label %copy_base
fa_chk:
  %km1 = sub i32 %k, 1
  %k64 = zext i32 %km1 to i64
  %ap = getelementptr i8, ptr %tmp, i64 %k64
  %ac = load i8, ptr %ap, align 1
  %is_at = icmp eq i8 %ac, 64 ; '@'
  br i1 %is_at, label %fa_chk_prev, label %find_at
fa_chk_prev:
  ; Do not treat "/@scope" or ":@..." as ref separator
  %pm1 = sub i32 %km1, 1
  %pm64 = zext i32 %pm1 to i64
  %pp = getelementptr i8, ptr %tmp, i64 %pm64
  %pc = load i8, ptr %pp, align 1
  %p_sl = icmp eq i8 %pc, 47
  %p_cl = icmp eq i8 %pc, 58
  %p_bad = or i1 %p_sl, %p_cl
  br i1 %p_bad, label %find_at, label %cut_at
cut_at:
  store i8 0, ptr %ap, align 1
  %rp = getelementptr i8, ptr %ap, i64 1
  br label %copy_base
copy_base:
  %ref = phi ptr [ @s_head, %ae_loop ], [ @s_head, %find_at ], [ %rp, %cut_at ]
  %gh = phi i1 [ false, %ae_loop ], [ %github, %find_at ], [ %github, %cut_at ]
  ; No colon means owner/repo. Reserve https://github.com/ and .git.
  %limit = select i1 %gh, i32 488, i32 511
  %bl = call i32 @lml_str_len(ptr %tmp)
  %rl = call i32 @lml_str_len(ptr %ref)
  %sl = call i32 @lml_str_len(ptr %sub)
  %bm = sub i32 %bl, 1
  %rm = sub i32 %rl, 1
  %bok = icmp ult i32 %bm, %limit
  %rok = icmp ult i32 %rm, 127
  %sok = icmp ule i32 %sl, 255
  %bf = icmp slt i32 %bl, %base_cap
  %rf = icmp slt i32 %rl, %ref_cap
  %sf = icmp slt i32 %sl, %sub_cap
  %b = and i1 %bok, %bf
  %r = and i1 %rok, %rf
  %s = and i1 %sok, %sf
  %br = and i1 %b, %r
  %valid = and i1 %br, %s
  br i1 %valid, label %validate_base, label %fail
validate_base:
  br i1 %gh, label %owner_repo, label %url
owner_repo:
  %gh_ok = call i32 @cli_validate_github_base(ptr %tmp)
  br label %check_ref
url:
  %url_ok = call i32 @cli_validate_git_url(ptr %tmp)
  br label %check_ref
check_ref:
  %base_ok = phi i32 [ %gh_ok, %owner_repo ], [ %url_ok, %url ]
  %ref_ok = call i32 @cli_validate_git_ref(ptr %ref)
  %both = and i32 %base_ok, %ref_ok
  %parsed = icmp ne i32 %both, 0
  br i1 %parsed, label %check_sub, label %fail
check_sub:
  %omitted = icmp eq i32 %sl, 0
  br i1 %omitted, label %publish, label %validate_sub
validate_sub:
  %safe = call i32 @cli_is_safe_rel_subpath(ptr %sub)
  %safe_sub = icmp ne i32 %safe, 0
  br i1 %safe_sub, label %publish, label %fail
publish:
  %cb = call i32 @lml_str_copy(ptr %out_base, i32 %base_cap, ptr %tmp)
  %cr = call i32 @lml_str_copy(ptr %out_ref, i32 %ref_cap, ptr %ref)
  %cs = call i32 @lml_str_copy(ptr %out_sub, i32 %sub_cap, ptr %sub)
  ret i32 1
fail:
  ret i32 0
}

; Reserve <target_dir>.tmp.<pid>.<seq> before writing or cleaning it.
; PIDs are reusable. Leave occupied paths intact and try a bounded set of names.
define internal i32 @make_stage_dir(ptr %target_dir, ptr %out_stage, i32 %cap) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %cap_ok = icmp sgt i32 %cap, 1
  br i1 %cap_ok, label %build, label %ret0
build:
  %attempt = phi i32 [ 1, %entry ], [ %next, %retry ]
  call void @lml_buf_init(ptr %buf)
  %pid = call i32 @lml_os_pid()
  %seq0 = load i32, ptr @g_stage_seq, align 4
  %seq1 = add i32 %seq0, 1
  store i32 %seq1, ptr @g_stage_seq, align 4
  %a1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr %target_dir)
  %a2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @s_tmp_dot)
  %a3 = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %pid)
  %a4 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @s_dot)
  %a5 = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %seq1)
  %b1 = and i32 %a1, %a2
  %b2 = and i32 %a3, %a4
  %b3 = and i32 %b1, %b2
  %ok = and i32 %b3, %a5
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %chk_fit, label %fail_free
chk_fit:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %ds = load ptr, ptr %dp, align 8
  %blen = load i32, ptr %lp, align 4
  %has_ds = icmp ne ptr %ds, null
  %fits = icmp slt i32 %blen, %cap
  %can_cp = and i1 %has_ds, %fits
  br i1 %can_cp, label %do_copy, label %fail_free
do_copy:
  %cp = call i32 @lml_str_copy(ptr %out_stage, i32 %cap, ptr %ds)
  call void @lml_buf_free(ptr %buf)
  %created = call i1 @cli_mkdir_exclusive(ptr %out_stage)
  br i1 %created, label %done, label %retry
retry:
  %kind = call i32 @cli_path_kind_nofollow(ptr %out_stage)
  %occupied = icmp sgt i32 %kind, 0
  %more = icmp ult i32 %attempt, 64
  %again = and i1 %occupied, %more
  %next = add nuw nsw i32 %attempt, 1
  br i1 %again, label %build, label %ret0
done:
  ret i32 1
fail_free:
  call void @lml_buf_free(ptr %buf)
  br label %ret0
ret0:
  ret i32 0
}

; Runs `git -C <cache_dir> rev-parse --verify --end-of-options <ref>^{commit}` via argv array.
; Writes validated 40/64-char hex commit into %out_sha. Returns 1 on success, 0 on failure.
define internal i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %ref_or_sha, ptr %out_sha, i32 %sha_cap) nounwind {
entry:
  %argv = alloca %struct.LmlStrList, align 8
  %ref_arg = alloca [256 x i8], align 1
  %cap = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  call void @lml_str_list_init(ptr %argv)
  call void @lml_buf_init(ptr %cap)
  %c1 = call i32 @lml_str_copy(ptr %ref_arg, i32 256, ptr %ref_or_sha)
  %c2 = call i32 @lml_str_append(ptr %ref_arg, i32 256, ptr @ga_commit_sfx)
  %p0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %git_exe)
  %p1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_C)
  %p2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %cache_dir)
  %p3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_revp)
  %p4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_verify)
  %p5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_eoo)
  %p6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %ref_arg)
  %a1 = and i32 %p0, %p1
  %a2 = and i32 %p2, %p3
  %a3 = and i32 %p4, %p5
  %a4 = and i32 %a1, %a2
  %a5 = and i32 %a3, %p6
  %a_ok = and i32 %a4, %a5
  %args_ok = icmp ne i32 %a_ok, 0
  br i1 %args_ok, label %do_run, label %fail_argv
fail_argv:
  call void @lml_str_list_free(ptr %argv)
  br label %fail
do_run:
  %rp = call i32 @cli_run_argv_stdout(ptr %argv, ptr null, ptr %cap, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %ecv = load i32, ptr %ec, align 4
  %ok1 = icmp ne i32 %rp, 0
  %ok2 = icmp eq i32 %ecv, 0
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %extract, label %fail
extract:
  %dp = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 0
  %raw = load ptr, ptr %dp, align 8
  %has = icmp ne ptr %raw, null
  br i1 %has, label %trim, label %fail
trim:
  call void @lml_str_trim_inplace(ptr %raw)
  %valid = call i32 @cli_is_valid_hex_sha(ptr %raw)
  %is_v = icmp ne i32 %valid, 0
  %n = call i32 @lml_str_len(ptr %raw)
  %fits = icmp slt i32 %n, %sha_cap
  %can_copy = and i1 %is_v, %fits
  br i1 %can_copy, label %copy_out, label %fail
copy_out:
  call void @lower_sha(ptr %raw)
  %cp = call i32 @lml_str_copy(ptr %out_sha, i32 %sha_cap, ptr %raw)
  call void @lml_buf_free(ptr %cap)
  ret i32 1
fail:
  call void @lml_buf_free(ptr %cap)
  ret i32 0
}

; Never reuse a staging path after a failed lookup or incomplete removal.
define internal i1 @clear_stage(ptr %stage) nounwind {
entry:
  %kind = call i32 @cli_path_kind_nofollow(ptr %stage)
  switch i32 %kind, label %fail [ i32 0, label %done
                                 i32 2, label %remove ]
remove:
  %rm = call i32 @cli_remove_dir_recursive(ptr %stage)
  %ok = icmp ne i32 %rm, 0
  br i1 %ok, label %verify, label %fail
verify:
  %after = call i32 @cli_path_kind_nofollow(ptr %stage)
  %gone = icmp eq i32 %after, 0
  ret i1 %gone
done:
  ret i1 true
fail:
  ret i1 false
}

define internal i32 @resolve_git_dep(ptr %name, ptr %spec, ptr %url, ptr %ref, ptr %subpath, ptr %existing_lock, i32 %update_lock, ptr %out_root, i32 %root_cap, ptr %out_commit, i32 %commit_cap, ptr %out_store_dir, i32 %store_cap) nounwind {
entry:
  %prof = alloca [512 x i8], align 1
  %san = alloca [64 x i8], align 1
  %cache_key_buf = alloca %struct.LmlByteBuf, align 8
  %lock_base = alloca [768 x i8], align 1
  %lock_path = alloca [1024 x i8], align 1
  %guard = alloca i64, align 8
  %cache_base = alloca [768 x i8], align 1
  %store_base = alloca [768 x i8], align 1
  %cache_dir = alloca [1024 x i8], align 1
  %stage_dir = alloca [1024 x i8], align 1
  %store_dir = alloca [1024 x i8], align 1
  %pinned_cm = alloca [68 x i8], align 1
  %git_exe = alloca [512 x i8], align 1
  %gitdir_arg = alloca [1088 x i8], align 1
  %wt_arg = alloca [1088 x i8], align 1
  %argv = alloca %struct.LmlStrList, align 8
  %ec = alloca i32, align 4

  store i64 -1, ptr %guard, align 8
  %commit_fits = icmp sge i32 %commit_cap, 65
  br i1 %commit_fits, label %init, label %fail
init:
  store i8 0, ptr %out_commit, align 1
  store i8 0, ptr %pinned_cm, align 1

  ; The splitter validates ref and subpath. Require a transport URL here
  ; even for a git: body that happens to look like a GitHub owner/repo.
  %u_ok = call i32 @cli_validate_git_url(ptr %url)
  %is_url = icmp ne i32 %u_ok, 0
  br i1 %is_url, label %get_home, label %err_bad_url
err_bad_url:
  call void @cli_err(ptr @e_bad_url)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @j_nl)
  br label %fail

get_home:
  %pn = call i32 @cli_get_home(ptr %prof, i32 512)
  %pn1 = sub i32 %pn, 1
  %has_p = icmp ult i32 %pn1, 511
  br i1 %has_p, label %init_bases, label %err_home
err_home:
  call void @cli_err(ptr @e_home)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @j_nl)
  br label %fail
init_bases:
  %jb1 = call i32 @cli_path_join(ptr %prof, ptr @s_lml_cache_rel, ptr %cache_base, i32 768)
  %jb2 = call i32 @cli_path_join(ptr %prof, ptr @s_lml_store_rel, ptr %store_base, i32 768)
  %jb3 = call i32 @cli_path_join(ptr %prof, ptr @s_lml_locks_rel, ptr %lock_base, i32 768)
  %jb12 = and i32 %jb1, %jb2
  %jb_ok = and i32 %jb12, %jb3
  %has_jb = icmp ne i32 %jb_ok, 0
  br i1 %has_jb, label %chk_lock, label %err_home

chk_lock:
  %use_lk = icmp eq i32 %update_lock, 0
  %has_lk = icmp ne ptr %existing_lock, null
  %try_lk = and i1 %use_lk, %has_lk
  br i1 %try_lk, label %find_lk, label %need_git
find_lk:
  %le = call ptr @lock_find_name_spec(ptr %existing_lock, ptr %name, ptr %spec)
  %has_le = icmp ne ptr %le, null
  br i1 %has_le, label %val_le_sha, label %need_git
val_le_sha:
  %le_cm = getelementptr %struct.LmlLockEntry, ptr %le, i64 0, i32 3
  ; Reject non-hex commit in lml.lock (C3 commit path traversal prevention)
  %sha_v = call i32 @cli_is_valid_hex_sha(ptr %le_cm)
  %sha_ok = icmp ne i32 %sha_v, 0
  br i1 %sha_ok, label %save_pinned, label %err_bad_sha
err_bad_sha:
  call void @cli_err(ptr @e_bad_sha)
  call void @cli_err(ptr %le_cm)
  call void @cli_err(ptr @j_nl)
  br label %fail
save_pinned:
  %cp_pin = call i32 @lml_str_copy(ptr %pinned_cm, i32 68, ptr %le_cm)
  call void @lower_sha(ptr %pinned_cm)
  %jp_st = call i32 @cli_path_join(ptr %store_base, ptr %pinned_cm, ptr %store_dir, i32 1024)
  %jp_st_ok = icmp ne i32 %jp_st, 0
  br i1 %jp_st_ok, label %chk_pin_sym, label %fail
chk_pin_sym:
  %st_sym = call i32 @cli_path_kind_nofollow(ptr %store_dir)
  %st_sym_bad = and i32 %st_sym, -3
  %st_sym_reject = icmp ne i32 %st_sym_bad, 0 ; allow absent or directory
  br i1 %st_sym_reject, label %err_store_sym, label %chk_pin_ex
chk_pin_ex:
  %st_ok = icmp eq i32 %st_sym, 2
  br i1 %st_ok, label %offline_hit, label %need_git
offline_hit:
  %oc1 = call i32 @lml_str_copy(ptr %out_commit, i32 %commit_cap, ptr %pinned_cm)
  br label %finish_root

need_git:
  %has_pinned = phi i32 [ 0, %chk_lock ], [ 0, %find_lk ], [ 1, %chk_pin_ex ]
  %gf = call i32 @cli_find_tool(ptr @s_git_tool, ptr %git_exe, i32 512)
  %has_g = icmp ne i32 %gf, 0
  br i1 %has_g, label %prep_cache, label %err_nogit
err_nogit:
  call void @cli_err(ptr @e_no_git)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @j_nl)
  br label %fail
prep_cache:
  call void @cli_out(ptr @m_fetching)
  call void @cli_out(ptr %name)
  call void @cli_out(ptr @j_nl)
  ; H5: collision-resistant bare cache key = <sanitized_prefix_48>_<hash64_hex16>
  call void @cli_path_sanitize_id(ptr %url, ptr %san, i32 49)
  %uhash = call i64 @cli_hash_cstr(ptr %url)
  call void @lml_buf_init(ptr %cache_key_buf)
  %ck1 = call i32 @lml_buf_push_cstr(ptr %cache_key_buf, ptr %san)
  %ck2 = call i32 @lml_buf_push_cstr(ptr %cache_key_buf, ptr @s_us)
  %ck3 = call i32 @lml_buf_push_u64_hex16(ptr %cache_key_buf, i64 %uhash)
  %ck12 = and i32 %ck1, %ck2
  %ck_ok = and i32 %ck12, %ck3
  %ckdp = getelementptr %struct.LmlByteBuf, ptr %cache_key_buf, i64 0, i32 0
  %ck_str = load ptr, ptr %ckdp, align 8
  %ck_good = icmp ne i32 %ck_ok, 0
  %ck_nn = icmp ne ptr %ck_str, null
  %ck_both = and i1 %ck_good, %ck_nn
  br i1 %ck_both, label %join_cache, label %prep_cache_oom
prep_cache_oom:
  call void @lml_buf_free(ptr %cache_key_buf)
  br label %fail
join_cache:
  %mkc = call i32 @cli_mkdir_p(ptr %cache_base)
  %jc_ok = call i32 @cli_path_join(ptr %cache_base, ptr %ck_str, ptr %cache_dir, i32 1024)
  %mkl = call i32 @cli_mkdir_p(ptr %lock_base)
  %jl_ok = call i32 @cli_path_join(ptr %lock_base, ptr %ck_str, ptr %lock_path, i32 1024)
  call void @lml_buf_free(ptr %cache_key_buf)
  %jc_ready = and i32 %jc_ok, %mkc
  %jl_ready = and i32 %jl_ok, %mkl
  %ready = and i32 %jc_ready, %jl_ready
  %jc_good = icmp ne i32 %ready, 0
  br i1 %jc_good, label %check_lock_path, label %err_cache_lock
check_lock_path:
  %parent_kind = call i32 @cli_path_kind_nofollow(ptr %lock_base)
  %dir_ok = icmp eq i32 %parent_kind, 2
  %file_kind = call i32 @cli_path_kind_nofollow(ptr %lock_path)
  %file_ok = icmp ult i32 %file_kind, 2 ; absent or regular
  %lock_ok = and i1 %dir_ok, %file_ok
  br i1 %lock_ok, label %acquire, label %err_cache_lock
acquire:
  ; One stable file per bare cache, independent of ref and project. Never
  ; unlink it: waiters must keep locking the same file after we close it.
  %handle = call i64 @cli_lock_cache(ptr %lock_path)
  %locked = icmp ne i64 %handle, -1
  br i1 %locked, label %acquired, label %err_cache_lock
err_cache_lock:
  call void @cli_err(ptr @e_cache_lock)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @j_nl)
  br label %fail
acquired:
  store i64 %handle, ptr %guard, align 8
  %pinned = icmp ne i32 %has_pinned, 0
  br i1 %pinned, label %recheck_pin, label %chk_cache_sym
recheck_pin:
  ; Another installer may have published this pin while we waited.
  %now = call i32 @cli_path_kind_nofollow(ptr %store_dir)
  %published = icmp eq i32 %now, 2
  br i1 %published, label %offline_hit, label %chk_cache_sym
chk_cache_sym:
  %csym = call i32 @cli_path_kind_nofollow(ptr %cache_dir)
  %csym_bad = and i32 %csym, -3
  %csym_reject = icmp ne i32 %csym_bad, 0 ; allow absent or directory
  br i1 %csym_reject, label %err_cache_sym, label %chk_cache_ex
err_cache_sym:
  call void @cli_err(ptr @e_bad_path)
  call void @cli_err(ptr %cache_dir)
  call void @cli_err(ptr @j_nl)
  br label %fail
chk_cache_ex:
  %has_cache = icmp eq i32 %csym, 2
  br i1 %has_cache, label %chk_pinned_in_cache, label %do_clone

chk_pinned_in_cache:
  ; If pinned commit already exists in local bare cache, skip network fetch!
  %is_pin0 = icmp ne i32 %has_pinned, 0
  br i1 %is_pin0, label %try_pin_local, label %do_fetch
try_pin_local:
  %loc_ok = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %pinned_cm, ptr %out_commit, i32 %commit_cap)
  %loc_hit = icmp ne i32 %loc_ok, 0
  br i1 %loc_hit, label %match_pin, label %do_fetch

do_clone:
  ; H6: atomic staging clone into <cache_dir>.tmp.<pid>.<seq> -> rename
  %ms_cl = call i32 @make_stage_dir(ptr %cache_dir, ptr %stage_dir, i32 1024)
  %ms_cl_ok = icmp ne i32 %ms_cl, 0
  br i1 %ms_cl_ok, label %run_clone, label %err_stage
run_clone:
  call void @lml_str_list_init(ptr %argv)
  %cl0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %git_exe)
  %cl1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_clone)
  %cl2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_bare)
  %cl3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_c)
  %cl4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_no_ext)
  %cl5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_dashdash)
  %cl6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %url)
  %cl7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %stage_dir)
  %cla1 = and i32 %cl0, %cl1
  %cla2 = and i32 %cl2, %cl3
  %cla3 = and i32 %cl4, %cl5
  %cla4 = and i32 %cl6, %cl7
  %cla5 = and i32 %cla1, %cla2
  %cla6 = and i32 %cla3, %cla4
  %cla_ok = and i32 %cla5, %cla6
  %cl_aok = icmp ne i32 %cla_ok, 0
  br i1 %cl_aok, label %exec_clone, label %clone_oom
clone_oom:
  call void @lml_str_list_free(ptr %argv)
  call i1 @clear_stage(ptr %stage_dir)
  br label %fail
exec_clone:
  %rp_cl = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %ec_cl = load i32, ptr %ec, align 4
  %cl_ok1 = icmp ne i32 %rp_cl, 0
  %cl_ok2 = icmp eq i32 %ec_cl, 0
  %cl_ok = and i1 %cl_ok1, %cl_ok2
  br i1 %cl_ok, label %promote_cache, label %clone_fail
clone_fail:
  call i1 @clear_stage(ptr %stage_dir)
  br label %err_git
promote_cache:
  %mv_c = call i32 @cli_move_dir_atomic(ptr %stage_dir, ptr %cache_dir)
  %mv_c_ok = icmp ne i32 %mv_c, 0
  br i1 %mv_c_ok, label %resolve_sha, label %chk_cache_race
chk_cache_race:
  %rm_cr = call i1 @clear_stage(ptr %stage_dir)
  %kind_cr = call i32 @cli_path_kind_nofollow(ptr %cache_dir)
  %dir_cr = icmp eq i32 %kind_cr, 2
  %race_cr = and i1 %rm_cr, %dir_cr
  br i1 %race_cr, label %do_fetch, label %err_git

do_fetch:
  call void @lml_str_list_init(ptr %argv)
  %ft0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %git_exe)
  %ft1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_C)
  %ft2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %cache_dir)
  %ft3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_c)
  %ft4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_no_ext)
  %ft5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_fetch)
  %ft6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_origin)
  %ft7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_ref_heads)
  %ft8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_ref_tags)
  ; A legacy bare cache may have a detached HEAD. Fetch the remote HEAD
  ; explicitly for default-ref requests, including after a branch rename.
  %head = call i32 @lml_str_eq(ptr %ref, ptr @s_head)
  %default_ref = icmp ne i32 %head, 0
  %unlocked = icmp eq i32 %has_pinned, 0
  %want_default = and i1 %default_ref, %unlocked
  %ft9 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_q)
  br i1 %want_default, label %fetch_default, label %check_fetch
fetch_default:
  %ft10 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_fetch_default)
  br label %check_fetch
check_fetch:
  %ft_extra = phi i32 [ 1, %do_fetch ], [ %ft10, %fetch_default ]
  %fta1 = and i32 %ft0, %ft1
  %fta2 = and i32 %ft2, %ft3
  %fta3 = and i32 %ft4, %ft5
  %fta4 = and i32 %ft6, %ft7
  %fta5 = and i32 %ft8, %ft9
  %fta6 = and i32 %fta1, %fta2
  %fta7 = and i32 %fta3, %fta4
  %fta8 = and i32 %fta6, %fta7
  %fta9 = and i32 %fta8, %fta5
  %fta_ok = and i32 %fta9, %ft_extra
  %ft_aok = icmp ne i32 %fta_ok, 0
  br i1 %ft_aok, label %exec_fetch, label %fetch_oom
fetch_oom:
  call void @lml_str_list_free(ptr %argv)
  br label %fail
exec_fetch:
  %rp_ft = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %ec_ft = load i32, ptr %ec, align 4
  %ft_ok1 = icmp ne i32 %rp_ft, 0
  %ft_ok2 = icmp eq i32 %ec_ft, 0
  %ft_ok = and i1 %ft_ok1, %ft_ok2
  br i1 %ft_ok, label %resolve_sha, label %err_git

resolve_sha:
  ; Only a fresh clone can rely on its local HEAD.
  %fetched = phi i1 [ false, %promote_cache ], [ %want_default, %exec_fetch ]
  ; C3: When update_lock == 0 and lockfile had a valid pinned commit, NEVER re-resolve %ref!
  %is_pin = icmp ne i32 %has_pinned, 0
  br i1 %is_pin, label %verify_pinned, label %chk_direct_sha
chk_direct_sha:
  ; Direct 40/64-char hex commit SHAs in the manifest use the exact-pin path
  ; so unadvertised/non-tip commits fall back to fetch_exact_pin and match_pin.
  %revision = select i1 %fetched, ptr @ga_default, ptr %ref
  %direct_sha = call i32 @cli_is_valid_hex_sha(ptr %revision)
  %is_direct_sha = icmp ne i32 %direct_sha, 0
  br i1 %is_direct_sha, label %copy_direct_sha, label %revparse_ref
copy_direct_sha:
  %cp_dsha = call i32 @lml_str_copy(ptr %pinned_cm, i32 68, ptr %revision)
  call void @lower_sha(ptr %pinned_cm)
  br label %verify_pinned
verify_pinned:
  %vp1 = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %pinned_cm, ptr %out_commit, i32 %commit_cap)
  %vp1_ok = icmp ne i32 %vp1, 0
  br i1 %vp1_ok, label %match_pin, label %fetch_exact_pin
fetch_exact_pin:
  ; Fallback: try fetching the exact commit SHA directly from origin
  call void @lml_str_list_init(ptr %argv)
  %fp0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %git_exe)
  %fp1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_C)
  %fp2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %cache_dir)
  %fp3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_c)
  %fp4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_no_ext)
  %fp5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_fetch)
  %fp6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_origin)
  %fp7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %pinned_cm)
  %fp8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_q)
  %fpa1 = and i32 %fp0, %fp1
  %fpa2 = and i32 %fp2, %fp3
  %fpa3 = and i32 %fp4, %fp5
  %fpa4 = and i32 %fp6, %fp7
  %fpa5 = and i32 %fpa1, %fpa2
  %fpa6 = and i32 %fpa3, %fpa4
  %fpa7 = and i32 %fpa5, %fpa6
  %fpa_ok = and i32 %fpa7, %fp8
  %fp_aok = icmp ne i32 %fpa_ok, 0
  br i1 %fp_aok, label %exec_fpin, label %fpin_oom
fpin_oom:
  call void @lml_str_list_free(ptr %argv)
  br label %fail
exec_fpin:
  %rp_fp = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %fpin_ec = load i32, ptr %ec
  %ran = icmp ne i32 %rp_fp, 0
  %success = icmp eq i32 %fpin_ec, 0
  %got_pin = and i1 %ran, %success
  br i1 %got_pin, label %retry_pin, label %err_git
retry_pin:
  %vp2 = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %pinned_cm, ptr %out_commit, i32 %commit_cap)
  %vp2_ok = icmp ne i32 %vp2, 0
  br i1 %vp2_ok, label %match_pin, label %err_git
revparse_ref:
  %rv = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %revision, ptr %out_commit, i32 %commit_cap)
  %rv_ok = icmp ne i32 %rv, 0
  br i1 %rv_ok, label %have_sha, label %err_git

match_pin:
  ; Peeling an annotated tag is valid for refs, never for a pinned object ID.
  %eq_pin = call i32 @lml_str_eq(ptr %out_commit, ptr %pinned_cm)
  %same_pin = icmp ne i32 %eq_pin, 0
  br i1 %same_pin, label %have_sha, label %err_git
have_sha:
  %mks_base = call i32 @cli_mkdir_p(ptr %store_base)
  %js_ok = call i32 @cli_path_join(ptr %store_base, ptr %out_commit, ptr %store_dir, i32 1024)
  %js_ready = and i32 %js_ok, %mks_base
  %js_good = icmp ne i32 %js_ready, 0
  br i1 %js_good, label %chk_have_sym, label %fail
chk_have_sym:
  %hs_sym = call i32 @cli_path_kind_nofollow(ptr %store_dir)
  %hs_sym_bad = and i32 %hs_sym, -3
  %hs_sym_reject = icmp ne i32 %hs_sym_bad, 0 ; allow absent or directory
  br i1 %hs_sym_reject, label %err_store_sym, label %chk_have_ex
err_store_sym:
  call void @cli_err(ptr @e_bad_path)
  call void @cli_err(ptr %store_dir)
  call void @cli_err(ptr @j_nl)
  br label %fail
chk_have_ex:
  %has_st = icmp eq i32 %hs_sym, 2
  br i1 %has_st, label %finish_root, label %do_checkout

do_checkout:
  ; H6: atomic checkout into staging temp dir -> rename to final store_dir
  %ms_co = call i32 @make_stage_dir(ptr %store_dir, ptr %stage_dir, i32 1024)
  %ms_co_ok = icmp ne i32 %ms_co, 0
  br i1 %ms_co_ok, label %run_co, label %err_stage
err_stage:
  call void @cli_err(ptr @e_stage)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @j_nl)
  br label %fail
run_co:
  ; Even worktree-only restore takes the bare repository's index.lock.
  %g1 = call i32 @lml_str_copy(ptr %gitdir_arg, i32 1088, ptr @ga_gitdir_pfx)
  %g2 = call i32 @lml_str_append(ptr %gitdir_arg, i32 1088, ptr %cache_dir)
  %w1 = call i32 @lml_str_copy(ptr %wt_arg, i32 1088, ptr @ga_wt_pfx)
  %w2 = call i32 @lml_str_append(ptr %wt_arg, i32 1088, ptr %stage_dir)
  call void @lml_str_list_init(ptr %argv)
  %k0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %git_exe)
  %k1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %gitdir_arg)
  %k2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %wt_arg)
  %kc0 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_c)
  %kc1 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_no_sym)
  %kc2 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_c)
  %kc3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_no_hooks)
  %kc4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_c)
  %kc5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_no_ext)
  %k3 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_restore)
  %k4 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_source)
  %k5 = call i32 @lml_str_list_push_dup(ptr %argv, ptr %out_commit)
  %k6 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_worktree)
  %k7 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @ga_dashdash)
  %k8 = call i32 @lml_str_list_push_dup(ptr %argv, ptr @s_dot)
  %ka1 = and i32 %k0, %k1
  %ka2 = and i32 %k2, %k3
  %ka3 = and i32 %k4, %k5
  %ka4 = and i32 %k6, %k7
  %kb1 = and i32 %kc0, %kc1
  %kb2 = and i32 %kc2, %kc3
  %kb3 = and i32 %kc4, %kc5
  %kb4 = and i32 %kb1, %kb2
  %kb_ok = and i32 %kb4, %kb3
  %ka5 = and i32 %ka1, %ka2
  %ka6 = and i32 %ka3, %ka4
  %ka7 = and i32 %ka5, %ka6
  %ka8 = and i32 %ka7, %k8
  %ka_ok = and i32 %ka8, %kb_ok
  %k_aok = icmp ne i32 %ka_ok, 0
  br i1 %k_aok, label %exec_co, label %co_oom
co_oom:
  call void @lml_str_list_free(ptr %argv)
  call i1 @clear_stage(ptr %stage_dir)
  br label %fail
exec_co:
  %rp2 = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @lml_str_list_free(ptr %argv)
  %ec2 = load i32, ptr %ec, align 4
  %ok_r2 = icmp ne i32 %rp2, 0
  %ok_e2 = icmp eq i32 %ec2, 0
  %ok_co = and i1 %ok_r2, %ok_e2
  br i1 %ok_co, label %promote_store, label %co_fail
co_fail:
  call i1 @clear_stage(ptr %stage_dir)
  br label %err_git
promote_store:
  %mv_s = call i32 @cli_move_dir_atomic(ptr %stage_dir, ptr %store_dir)
  %mv_s_ok = icmp ne i32 %mv_s, 0
  br i1 %mv_s_ok, label %finish_root, label %chk_store_race
chk_store_race:
  %rm_sr = call i1 @clear_stage(ptr %stage_dir)
  %kind_sr = call i32 @cli_path_kind_nofollow(ptr %store_dir)
  %dir_sr = icmp eq i32 %kind_sr, 2
  %race_sr = and i1 %rm_sr, %dir_sr
  br i1 %race_sr, label %finish_root, label %err_git

finish_root:
  %has_out_st = icmp ne ptr %out_store_dir, null
  br i1 %has_out_st, label %save_store_out, label %chk_sub_out
save_store_out:
  %st_len = call i32 @lml_str_len(ptr %store_dir)
  %st_fits = icmp slt i32 %st_len, %store_cap
  br i1 %st_fits, label %copy_st_out, label %fail
copy_st_out:
  %cs_st = call i32 @lml_str_copy(ptr %out_store_dir, i32 %store_cap, ptr %store_dir)
  br label %chk_sub_out
chk_sub_out:
  %sub0 = load i8, ptr %subpath, align 1
  %has_sub = icmp ne i8 %sub0, 0
  br i1 %has_sub, label %join_sub, label %copy_st
join_sub:
  ; C3: enforce strict path & symlink containment of #subpath inside store_dir
  %cj = call i32 @cli_join_confined(ptr %store_dir, ptr %subpath, ptr %out_root, i32 %root_cap)
  %cj_ok = icmp ne i32 %cj, 0
  br i1 %cj_ok, label %ret1, label %err_sub_esc
err_sub_esc:
  call void @cli_err(ptr @e_bad_path)
  call void @cli_err(ptr %subpath)
  call void @cli_err(ptr @j_nl)
  br label %fail
copy_st:
  %sr_len = call i32 @lml_str_len(ptr %store_dir)
  %sr_fits = icmp slt i32 %sr_len, %root_cap
  br i1 %sr_fits, label %do_copy_st, label %fail
do_copy_st:
  %cs_r = call i32 @lml_str_copy(ptr %out_root, i32 %root_cap, ptr %store_dir)
  br label %ret1
ret1:
  br label %cleanup
err_git:
  call void @cli_err(ptr @e_git_fail)
  call void @cli_err(ptr %url)
  call void @cli_err(ptr @j_nl)
  br label %fail
fail:
  br label %cleanup
cleanup:
  %result = phi i32 [ 1, %ret1 ], [ 0, %fail ]
  %held = load i64, ptr %guard, align 8
  %release = icmp ne i64 %held, -1
  br i1 %release, label %unlock, label %done
unlock:
  call void @cli_unlock_cache(i64 %held)
  br label %done
done:
  ret i32 %result
}

define dso_local i32 @cli_pkg_supports_target(ptr %pkg_m, ptr %target_os, ptr %target_arch) nounwind {
entry:
  %pair = alloca [64 x i8], align 1
  %pl_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 18
  %lp = getelementptr %struct.LmlStrList, ptr %pl_p, i64 0, i32 1
  %len = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %len, 0
  %has_os = icmp ne ptr %target_os, null
  %chk = and i1 %any, %has_os
  br i1 %chk, label %chk_os, label %ret1
chk_os:
  %h1 = call i32 @lml_str_list_index_of(ptr %pl_p, ptr %target_os, i32 1)
  %ok1 = icmp sge i32 %h1, 0
  br i1 %ok1, label %ret1, label %chk_pair
chk_pair:
  %has_ar = icmp ne ptr %target_arch, null
  br i1 %has_ar, label %do_pair, label %ret0
do_pair:
  %c1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %c2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %c3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %target_arch)
  %h2 = call i32 @lml_str_list_index_of(ptr %pl_p, ptr %pair, i32 1)
  %ok2 = icmp sge i32 %h2, 0
  br i1 %ok2, label %ret1, label %chk_short
chk_short:
  %sh = call ptr @arch_short_alias(ptr %target_arch)
  %has_sh = icmp ne ptr %sh, null
  br i1 %has_sh, label %do_short, label %ret0
do_short:
  %cs1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %cs2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %cs3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %sh)
  %h3 = call i32 @lml_str_list_index_of(ptr %pl_p, ptr %pair, i32 1)
  %ok3 = icmp sge i32 %h3, 0
  br i1 %ok3, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Merges library flags from %src_libs into %dst_libs. Returns 0 on invalid input or OOM.
; On macOS, deduplicates adjacent ("-framework", "<Name>") pairs as a unit so multi-framework
; manifests never lose subsequent "-framework" flags.
; Case-insensitive dedup is used ONLY on Windows; Linux/macOS stay case-sensitive.
define internal i32 @merge_libs_into(ptr %src_libs, ptr %dst_libs, ptr %target_os) nounwind {
entry:
  %has_tos = icmp ne ptr %target_os, null
  br i1 %has_tos, label %chk_os, label %set_flags0
chk_os:
  %iw = call i32 @lml_str_eq_ascii_icase(ptr %target_os, ptr @s_win_os)
  %im = call i32 @lml_str_eq_ascii_icase(ptr %target_os, ptr @s_mac_os)
  %bw = icmp ne i32 %iw, 0
  %bm = icmp ne i32 %im, 0
  %ic_v = zext i1 %bw to i32
  %mac_v = zext i1 %bm to i32
  br label %prep
set_flags0:
  br label %prep
prep:
  %lib_ic = phi i32 [ %ic_v, %chk_os ], [ 0, %set_flags0 ]
  %is_mac = phi i32 [ %mac_v, %chk_os ], [ 0, %set_flags0 ]
  %is_mac_b = icmp ne i32 %is_mac, 0
  br i1 %is_mac_b, label %validate, label %begin
validate:
  ; Validate complete framework pairs before any token can be deduplicated.
  %bad_idx = call i32 @cli_validate_lib_entries(ptr %src_libs, i32 2)
  %valid = icmp eq i32 %bad_idx, -1
  br i1 %valid, label %begin, label %invalid
invalid:
  call void @cli_err(ptr @e_lib)
  call void @cli_err(ptr @j_nl)
  ret i32 0
begin:
  %slp = getelementptr %struct.LmlStrList, ptr %src_libs, i64 0, i32 1
  %slen = load i32, ptr %slp, align 4
  %dlp = getelementptr %struct.LmlStrList, ptr %dst_libs, i64 0, i32 1
  br label %loop
loop:
  %i = phi i32 [ 0, %begin ], [ %i_next, %step ]
  %done = icmp sge i32 %i, %slen
  br i1 %done, label %ret1, label %rd
rd:
  %item = call ptr @lml_str_list_get(ptr %src_libs, i32 %i)
  %ip1 = add i32 %i, 1
  %has_next = icmp slt i32 %ip1, %slen
  %try_fw = and i1 %is_mac_b, %has_next
  %efw = call i32 @lml_str_eq(ptr %item, ptr @s_framework)
  %is_fw = icmp ne i32 %efw, 0
  br i1 %is_fw, label %require_pair, label %push_single
require_pair:
  br i1 %try_fw, label %do_fw_pair, label %invalid
do_fw_pair:
  %fw_name = call ptr @lml_str_list_get(ptr %src_libs, i32 %ip1)
  %dlen = load i32, ptr %dlp, align 4
  %dlim = sub i32 %dlen, 1
  br label %fw_scan
fw_scan:
  %j = phi i32 [ 0, %do_fw_pair ], [ %j1, %fw_next ]
  %fend = icmp sge i32 %j, %dlim
  br i1 %fend, label %fw_push, label %fw_chk
fw_chk:
  %dj = call ptr @lml_str_list_get(ptr %dst_libs, i32 %j)
  %e_dj = call i32 @lml_str_eq(ptr %dj, ptr @s_framework)
  %b_dj = icmp ne i32 %e_dj, 0
  br i1 %b_dj, label %fw_chk2, label %fw_next
fw_chk2:
  %jp1 = add i32 %j, 1
  %dj1 = call ptr @lml_str_list_get(ptr %dst_libs, i32 %jp1)
  %e_nm = call i32 @lml_str_eq(ptr %dj1, ptr %fw_name)
  %b_nm = icmp ne i32 %e_nm, 0
  br i1 %b_nm, label %fw_done, label %fw_next
fw_next:
  %j1 = add i32 %j, 1
  br label %fw_scan
fw_push:
  %pf1 = call i32 @lml_str_list_push_dup(ptr %dst_libs, ptr %item)
  %pf2 = call i32 @lml_str_list_push_dup(ptr %dst_libs, ptr %fw_name)
  %pf_ok = and i32 %pf1, %pf2
  %pf_bad = icmp eq i32 %pf_ok, 0
  br i1 %pf_bad, label %oom, label %fw_done
fw_done:
  %i_fw = add i32 %i, 2
  br label %step
push_single:
  %ps = call i32 @lml_str_list_push_unique(ptr %dst_libs, ptr %item, i32 %lib_ic)
  %ps_bad = icmp eq i32 %ps, 0
  br i1 %ps_bad, label %oom, label %step
step:
  %i_next = phi i32 [ %i_fw, %fw_done ], [ %ip1, %push_single ]
  br label %loop
ret1:
  ret i32 1
oom:
  call void @cli_err(ptr @e_oom)
  ret i32 0
}

%struct.ResolveFrame = type {
  [1024 x i8], [1024 x i8], [1024 x i8], [68 x i8],
  [512 x i8], [512 x i8], [128 x i8], [256 x i8],
  [1024 x i8], %struct.LmlManifest
}

define internal i32 @resolve_one_dep(ptr %decl_dir, ptr %confinement_root, ptr %dep_name, ptr %spec, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res, i32 %depth, ptr %keep_inactive) nounwind {
entry:
  %allowed = icmp ule i32 %depth, 64
  br i1 %allowed, label %allocate, label %too_deep
too_deep:
  call void @cli_err(ptr @e_depth)
  call void @cli_err(ptr %dep_name)
  call void @cli_err(ptr @j_nl)
  ret i32 0
allocate:
  %frame = call ptr @lml_alloc_zero(i64 ptrtoint (ptr getelementptr (%struct.ResolveFrame, ptr null, i64 1) to i64))
  %ok = icmp ne ptr %frame, null
  br i1 %ok, label %resolve, label %oom
oom:
  call void @cli_err(ptr @e_oom)
  ret i32 0
resolve:
  %result = call i32 @resolve_frame(ptr %decl_dir, ptr %confinement_root, ptr %dep_name, ptr %spec, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res, i32 %depth, ptr %keep_inactive, ptr %frame)
  call void @lml_free(ptr %frame)
  ret i32 %result
}

define internal i32 @resolve_frame(ptr %decl_dir, ptr %confinement_root, ptr %dep_name, ptr %spec, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res, i32 %depth, ptr %keep_inactive, ptr %frame) nounwind {
entry:
  %pkg_root = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 0
  %git_store_dir = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 1
  %pkg_man_path = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 2
  %commit = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 3
  %git_base = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 4
  %git_url = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 5
  %git_ref = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 6
  %git_sub = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 7
  %src_full = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 8
  %pkg_m = getelementptr %struct.ResolveFrame, ptr %frame, i64 0, i32 9

  %lk_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 3
  %empty_p = getelementptr [2 x i8], ptr @j_nl, i64 0, i64 1
  ; Fast path if already resolved with identical raw spec (NEVER for path:, since relative
  ; path: specs depend on declaring manifest's directory and must compare canonical pkg_root
  ; AND enforce confinement_root!)
  %is_p0 = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_path)
  %bp0 = icmp ne i32 %is_p0, 0
  %names_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 0
  %seen_idx = call i32 @lml_str_list_index_of(ptr %names_p, ptr %dep_name, i32 0)
  %is_seen = icmp sge i32 %seen_idx, 0
  %not_p0 = xor i1 %bp0, true
  %can_fast = and i1 %is_seen, %not_p0
  br i1 %can_fast, label %chk_fast_spec, label %parse_spec
chk_fast_spec:
  %prev_le = call ptr @lock_find_name_spec(ptr %lk_p, ptr %dep_name, ptr %spec)
  %has_ple = icmp ne ptr %prev_le, null
  br i1 %has_ple, label %ret1, label %parse_spec

parse_spec:
  store i8 0, ptr %commit, align 1
  br i1 %bp0, label %do_path, label %chk_gh
do_path:
  %rel0 = getelementptr i8, ptr %spec, i64 5
  %first = load i8, ptr %rel0
  %empty = icmp eq i8 %first, 0
  br i1 %empty, label %err_spec, label %check_path
check_path:
  %is_confined = icmp ne ptr %confinement_root, null
  br i1 %is_confined, label %do_path_confined, label %do_path_local
do_path_confined:
  %safe_cp = call i32 @is_safe_confined_rel_path(ptr %rel0)
  %is_safe_cp = icmp ne i32 %safe_cp, 0
  br i1 %is_safe_cp, label %do_path_c_join, label %err_path_esc
do_path_c_join:
  %jpc = call i32 @cli_path_join(ptr %decl_dir, ptr %rel0, ptr %pkg_root, i32 1024)
  %jpc_ok = icmp ne i32 %jpc, 0
  br i1 %jpc_ok, label %do_path_c_chk, label %err_path_esc
do_path_c_chk:
  %cp_ok = call i32 @cli_check_confined_path(ptr %confinement_root, ptr %pkg_root)
  %cp_good = icmp ne i32 %cp_ok, 0
  br i1 %cp_good, label %after_resolve, label %err_path_esc
do_path_local:
  %jpl = call i32 @cli_path_join(ptr %decl_dir, ptr %rel0, ptr %pkg_root, i32 1024)
  %jpl_ok = icmp ne i32 %jpl, 0
  br i1 %jpl_ok, label %after_resolve, label %err_path_esc
err_path_esc:
  call void @cli_err(ptr @e_bad_path)
  call void @cli_err(ptr %rel0)
  call void @cli_err(ptr @j_nl)
  ret i32 0

chk_gh:
  %is_gh = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_gh)
  %b_gh = icmp ne i32 %is_gh, 0
  br i1 %b_gh, label %do_gh, label %chk_git
do_gh:
  %gh_body = getelementptr i8, ptr %spec, i64 7
  %split_gh = call i32 @cli_split_git_spec(ptr %gh_body, ptr %git_base, i32 489, ptr %git_ref, i32 128, ptr %git_sub, i32 256)
  %valid_gh = icmp ne i32 %split_gh, 0
  br i1 %valid_gh, label %use_gh, label %err_spec
use_gh:
  %gh_ok = call i32 @cli_validate_github_base(ptr %git_base)
  %is_gh_ok = icmp ne i32 %gh_ok, 0
  br i1 %is_gh_ok, label %gh_build_url, label %err_spec
gh_build_url:
  %u1 = call i32 @lml_str_copy(ptr %git_url, i32 512, ptr @s_gh_url)
  %u2 = call i32 @lml_str_append(ptr %git_url, i32 512, ptr %git_base)
  %u3 = call i32 @lml_str_append(ptr %git_url, i32 512, ptr @s_dot_git)
  %rg1 = call i32 @resolve_git_dep(ptr %dep_name, ptr %spec, ptr %git_url, ptr %git_ref, ptr %git_sub, ptr %existing_lock, i32 %update_lock, ptr %pkg_root, i32 1024, ptr %commit, i32 68, ptr %git_store_dir, i32 1024)
  %ok_g1 = icmp ne i32 %rg1, 0
  br i1 %ok_g1, label %after_resolve, label %ret0
chk_git:
  %is_git = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_git)
  %b_git = icmp ne i32 %is_git, 0
  br i1 %b_git, label %do_git, label %err_spec
do_git:
  %git_body = getelementptr i8, ptr %spec, i64 4
  %split_git = call i32 @cli_split_git_spec(ptr %git_body, ptr %git_url, i32 512, ptr %git_ref, i32 128, ptr %git_sub, i32 256)
  %valid_git = icmp ne i32 %split_git, 0
  br i1 %valid_git, label %use_git, label %err_spec
use_git:
  %rg2 = call i32 @resolve_git_dep(ptr %dep_name, ptr %spec, ptr %git_url, ptr %git_ref, ptr %git_sub, ptr %existing_lock, i32 %update_lock, ptr %pkg_root, i32 1024, ptr %commit, i32 68, ptr %git_store_dir, i32 1024)
  %ok_g2 = icmp ne i32 %rg2, 0
  br i1 %ok_g2, label %after_resolve, label %ret0
err_spec:
  call void @cli_err(ptr @e_bad_spec)
  call void @cli_err(ptr %dep_name)
  call void @cli_err(ptr @s_colon_sp)
  call void @cli_err(ptr %spec)
  call void @cli_err(ptr @j_nl)
  ret i32 0

after_resolve:
  %next_conf = phi ptr [ %confinement_root, %do_path_c_chk ], [ %confinement_root, %do_path_local ], [ %git_store_dir, %gh_build_url ], [ %git_store_dir, %use_git ]
  ; M7: If already seen, compare canonical resolved pkg_root (allows monorepo github: + path:../ sibling)
  br i1 %is_seen, label %chk_conflict, label %load_pkg
chk_conflict:
  %prev_root = call ptr @lml_str_list_get(ptr %seen_keys, i32 %seen_idx)
  %same_root = call i1 @same_package_path(ptr %prev_root, ptr %pkg_root)
  br i1 %same_root, label %revisit, label %err_conflict
revisit:
  ; A sibling path never displaces a verified Git pin. Upgrade a path in
  ; place so the name-only lookup also sees the pin, including in cycles.
  br i1 %bp0, label %ret1, label %merge_git
merge_git:
  %prior = call ptr @cli_lock_find(ptr %lk_p, ptr %dep_name)
  %prior_spec = getelementptr %struct.LmlLockEntry, ptr %prior, i64 0, i32 1
  %was_path = call i32 @lml_str_starts_with(ptr %prior_spec, ptr @s_pfx_path)
  %upgrade = icmp ne i32 %was_path, 0
  br i1 %upgrade, label %replace_path, label %add_variant
replace_path:
  %prior_sha = getelementptr %struct.LmlLockEntry, ptr %prior, i64 0, i32 3
  %new_spec = call i32 @lml_str_copy(ptr %prior_spec, i32 512, ptr %spec)
  %new_sha = call i32 @lml_str_copy(ptr %prior_sha, i32 68, ptr %commit)
  ret i32 1
add_variant:
  %added = call i32 @cli_lock_upsert(ptr %lk_p, ptr %dep_name, ptr %spec, ptr %commit, ptr %empty_p)
  ret i32 %added
err_conflict:
  call void @cli_err(ptr @e_conflict)
  call void @cli_err(ptr %dep_name)
  call void @cli_err(ptr @j_nl)
  ret i32 0

load_pkg:
  %jm1 = call i32 @cli_path_join(ptr %pkg_root, ptr @s_pkg_json, ptr %pkg_man_path, i32 1024)
  %jm1_ok = icmp ne i32 %jm1, 0
  br i1 %jm1_ok, label %chk_man1_conf, label %err_man_esc
chk_man1_conf:
  %has_nc1 = icmp ne ptr %next_conf, null
  br i1 %has_nc1, label %val_man1_conf, label %chk_man1_ex
val_man1_conf:
  %m1_cf = call i32 @cli_check_confined_path(ptr %next_conf, ptr %pkg_man_path)
  %m1_cfok = icmp ne i32 %m1_cf, 0
  br i1 %m1_cfok, label %chk_man1_ex, label %err_man_esc
chk_man1_ex:
  %ex1 = call i32 @cli_file_exists(ptr %pkg_man_path)
  %ok1 = icmp ne i32 %ex1, 0
  br i1 %ok1, label %do_load, label %err_nopkg
err_man_esc:
  call void @cli_err(ptr @e_bad_path)
  call void @cli_err(ptr %pkg_man_path)
  call void @cli_err(ptr @j_nl)
  ret i32 0
err_nopkg:
  call void @cli_err(ptr @e_no_pkg)
  call void @cli_err(ptr %pkg_root)
  call void @cli_err(ptr @j_nl)
  ret i32 0

do_load:
  %ld = call i32 @cli_manifest_load(ptr %pkg_man_path, ptr %target_os, ptr %target_arch, ptr %pkg_m)
  %ld_ok = icmp ne i32 %ld, 0
  br i1 %ld_ok, label %chk_plat, label %err_nopkg
chk_plat:
  %psup = call i32 @cli_pkg_supports_target(ptr %pkg_m, ptr %target_os, ptr %target_arch)
  %sup_ok = icmp ne i32 %psup, 0
  br i1 %sup_ok, label %mark_seen, label %err_plat
err_plat:
  call void @cli_err(ptr @e_bad_plat1)
  call void @cli_err(ptr %dep_name)
  call void @cli_err(ptr @e_bad_plat2)
  call void @cli_err(ptr %target_os)
  %has_ta = icmp ne ptr %target_arch, null
  br i1 %has_ta, label %err_plat_ar, label %err_plat_nl
err_plat_ar:
  call void @cli_err(ptr @s_dash)
  call void @cli_err(ptr %target_arch)
  br label %err_plat_nl
err_plat_nl:
  call void @cli_err(ptr @j_nl)
  br label %fail_pkg
mark_seen:
  ; Mark visited + canonical resolved pkg_root before recursing to prevent cycles & catch conflicts
  %ps_n = call i32 @lml_str_list_push_dup(ptr %names_p, ptr %dep_name)
  %ps_k = call i32 @lml_str_list_push_dup(ptr %seen_keys, ptr %pkg_root)
  %ms_ok = and i32 %ps_n, %ps_k
  %ms_bad = icmp eq i32 %ms_ok, 0
  br i1 %ms_bad, label %fail_pkg_oom, label %record
record:
  ; Publish before recursion. A cycle can upgrade this entry before we return.
  %up = call i32 @cli_lock_upsert(ptr %lk_p, ptr %dep_name, ptr %spec, ptr %commit, ptr %empty_p)
  %up_bad = icmp eq i32 %up, 0
  br i1 %up_bad, label %fail_pkg_oom, label %check_targets
check_targets:
  %checked = call i1 @note_target_deps(ptr %pkg_m, ptr %keep_inactive)
  br i1 %checked, label %chk_prop_crt, label %fail_pkg
chk_prop_crt:
  ; XR-2: propagate allowCrt from resolved package manifest
  %pkg_ac_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 6
  %pkg_ac = load i32, ptr %pkg_ac_p, align 4
  %has_pac = icmp ne i32 %pkg_ac, 0
  br i1 %has_pac, label %prop_crt, label %do_trans_deps
prop_crt:
  %res_ac_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 4
  store i32 1, ptr %res_ac_p, align 4
  br label %do_trans_deps
do_trans_deps:
  %dp = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 12
  %dlp = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 13
  %deps = load ptr, ptr %dp, align 8
  %dlen = load i32, ptr %dlp, align 4
  %has_d = icmp sgt i32 %dlen, 0
  br i1 %has_d, label %dep_loop, label %collect_srcs
dep_loop:
  %di = phi i32 [ 0, %do_trans_deps ], [ %di1, %dep_next ]
  %di64 = zext i32 %di to i64
  %del = getelementptr %struct.LmlDep, ptr %deps, i64 %di64
  %dn = getelementptr %struct.LmlDep, ptr %del, i64 0, i32 0
  %ds = getelementptr %struct.LmlDep, ptr %del, i64 0, i32 1
  %child_depth = add i32 %depth, 1
  %rok = call i32 @resolve_one_dep(ptr %pkg_root, ptr %next_conf, ptr %dn, ptr %ds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res, i32 %child_depth, ptr %keep_inactive)
  %rbad = icmp eq i32 %rok, 0
  br i1 %rbad, label %fail_pkg, label %dep_next
dep_next:
  %di1 = add i32 %di, 1
  %dmore = icmp slt i32 %di1, %dlen
  br i1 %dmore, label %dep_loop, label %collect_srcs

collect_srcs:
  %src_policy = call i32 @cli_dir_is_case_insensitive(ptr %pkg_root)
  %fold_src = icmp eq i32 %src_policy, 1
  %ic_fs = zext i1 %fold_src to i32
  %src_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 8
  %slp = getelementptr %struct.LmlStrList, ptr %src_p, i64 0, i32 1
  %slen = load i32, ptr %slp, align 4
  %res_srcs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 1
  %has_s = icmp sgt i32 %slen, 0
  br i1 %has_s, label %src_loop, label %collect_libs
src_loop:
  %si = phi i32 [ 0, %collect_srcs ], [ %si1, %src_next ]
  %srel = call ptr @lml_str_list_get(ptr %src_p, i32 %si)
  ; C3: confine package sources strictly inside pkg_root
  %sj_ok = call i32 @cli_join_confined(ptr %pkg_root, ptr %srel, ptr %src_full, i32 1024)
  %is_sj = icmp ne i32 %sj_ok, 0
  br i1 %is_sj, label %src_push, label %err_bad_src
err_bad_src:
  call void @cli_err(ptr @e_bad_path)
  call void @cli_err(ptr %srel)
  call void @cli_err(ptr @j_nl)
  br label %fail_pkg
src_push:
  %ps_s = call i32 @lml_str_list_push_unique(ptr %res_srcs, ptr %src_full, i32 %ic_fs)
  %ps_s_bad = icmp eq i32 %ps_s, 0
  br i1 %ps_s_bad, label %fail_pkg_oom, label %src_next
src_next:
  %si1 = add i32 %si, 1
  %smore = icmp slt i32 %si1, %slen
  br i1 %smore, label %src_loop, label %collect_libs

collect_libs:
  %lib_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 11
  %res_libs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 2
  %ml1 = call i32 @merge_libs_into(ptr %lib_p, ptr %res_libs, ptr %target_os)
  %ml1_bad = icmp eq i32 %ml1, 0
  br i1 %ml1_bad, label %fail_pkg, label %chk_win_t_pre
chk_win_t_pre:
  %has_tos = icmp ne ptr %target_os, null
  br i1 %has_tos, label %chk_win_t, label %done_pkg
chk_win_t:
  %iw = call i32 @lml_str_eq_ascii_icase(ptr %target_os, ptr @s_win_os)
  %is_wt = icmp ne i32 %iw, 0
  br i1 %is_wt, label %do_wlibs_c, label %done_pkg
do_wlibs_c:
  %wlib_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 21
  %ml2 = call i32 @merge_libs_into(ptr %wlib_p, ptr %res_libs, ptr %target_os)
  %ml2_bad = icmp eq i32 %ml2, 0
  br i1 %ml2_bad, label %fail_pkg, label %done_pkg

done_pkg:
  call void @cli_manifest_free(ptr %pkg_m)
  ret i32 1
fail_pkg_oom:
  call void @cli_err(ptr @e_oom)
  br label %fail_pkg
fail_pkg:
  call void @cli_manifest_free(ptr %pkg_m)
  br label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; A v1 lock contains no edges. When some dependency graphs are inactive,
; keep their possible transitive pins without overwriting any active pair.
define internal i32 @preserve_unresolved(ptr %existing_lock, ptr %out_lock) nounwind {
entry:
  %ep0 = getelementptr %struct.LmlLockFile, ptr %existing_lock, i64 0, i32 0
  %ep1 = getelementptr %struct.LmlLockFile, ptr %existing_lock, i64 0, i32 1
  %earr = load ptr, ptr %ep0, align 8
  %elen = load i32, ptr %ep1, align 4
  %any = icmp sgt i32 %elen, 0
  br i1 %any, label %loop, label %ret1
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlLockEntry, ptr %earr, i64 %i64
  %en = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 0
  %es = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 1
  %ec = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 3
  %ep = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 2
  %already = call ptr @lock_find_name_spec(ptr %out_lock, ptr %en, ptr %es)
  %has_alr = icmp ne ptr %already, null
  br i1 %has_alr, label %next, label %do_up
do_up:
  %up = call i32 @cli_lock_upsert(ptr %out_lock, ptr %en, ptr %es, ptr %ec, ptr %ep)
  %up_bad = icmp eq i32 %up, 0
  br i1 %up_bad, label %err_oom, label %next
err_oom:
  call void @cli_err(ptr @e_oom)
  ret i32 0
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %elen
  br i1 %more, label %loop, label %ret1
ret1:
  ret i32 1
}

; An override can hide a base declaration, even when the override itself
; is active. Check package targets too, not just the project targets.
define internal i1 @note_target_deps(ptr %m, ptr %keep) nounwind noinline {
entry:
  %jc = alloca %struct.LmlJsonCursor, align 8
  %tkey = alloca [64 x i8], align 1
  %tm = alloca %struct.LmlManifest, align 8
  %rtp = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 22
  %rt_str = load ptr, ptr %rtp
  %known = load i1, ptr %keep
  br i1 %known, label %ret1, label %check
check:
  %is_null = icmp eq ptr %rt_str, null
  br i1 %is_null, label %ret1, label %init_jc
init_jc:
  %len = call i32 @lml_str_len(ptr %rt_str)
  call void @lml_json_init(ptr %jc, ptr %rt_str, i32 %len)
  %o0 = call i32 @lml_json_consume_if_byte(ptr %jc, i32 123) ; '{'
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %ret0, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek_byte(ptr %jc)
  %is_e = icmp eq i32 %pk, 125 ; '}'
  br i1 %is_e, label %close, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %tkey, i32 64)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %ret0, label %colon
colon:
  %ok_c = call i32 @lml_json_consume_if_byte(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %ret0, label %parse_obj
parse_obj:
  call void @cli_manifest_init(ptr %tm)
  %pm = call i32 @parse_manifest_object(ptr %jc, ptr %tm, ptr null, ptr null, i32 0)
  %pm_ok = icmp ne i32 %pm, 0
  br i1 %pm_ok, label %do_pres, label %fail_tm
do_pres:
  %dp = getelementptr %struct.LmlManifest, ptr %tm, i64 0, i32 13
  %ddp = getelementptr %struct.LmlManifest, ptr %tm, i64 0, i32 16
  %d = load i32, ptr %dp
  %dd = load i32, ptr %ddp
  %either = or i32 %d, %dd
  %has = icmp ne i32 %either, 0
  call void @cli_manifest_free(ptr %tm)
  store i1 %has, ptr %keep
  br i1 %has, label %ret1, label %comma
fail_tm:
  call void @cli_manifest_free(ptr %tm)
  br label %ret0
comma:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek_byte(ptr %jc)
  %is_cm = icmp eq i32 %pk2, 44
  br i1 %is_cm, label %eat_cm, label %close
eat_cm:
  %ec = call i32 @lml_json_consume_if_byte(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_consume_if_byte(ptr %jc, i32 125)
  %end = icmp ne i32 %ok_e, 0
  ret i1 %end
ret1:
  ret i1 true
ret0:
  ret i1 false
}

define dso_local i32 @cli_resolve_all(ptr %project_dir, ptr %manifest, ptr %target_os, ptr %target_arch, i32 %include_dev, i32 %update_lock, ptr %out_res) nounwind {
entry:
  %lock_path = alloca [1024 x i8], align 1
  %existing_lock = alloca %struct.LmlLockFile, align 8
  %seen_keys = alloca %struct.LmlStrList, align 8
  %keep_inactive = alloca i1
  call void @cli_resolved_init(ptr %out_res)
  call void @cli_lock_init(ptr %existing_lock)
  call void @lml_str_list_init(ptr %seen_keys)

  ; cli_pkg_supports_target also permits target-independent loads (null OS).
  %supports = call i32 @cli_pkg_supports_target(ptr %manifest, ptr %target_os, ptr %target_arch)
  %supported = icmp ne i32 %supports, 0
  br i1 %supported, label %init_root, label %unsupported
unsupported:
  call void @cli_err(ptr @e_bad_plat1)
  call void @cli_err(ptr %manifest)
  call void @cli_err(ptr @e_bad_plat2)
  call void @cli_err(ptr %target_os)
  %has_ta = icmp ne ptr %target_arch, null
  br i1 %has_ta, label %unsupported_arch, label %unsupported_nl
unsupported_arch:
  call void @cli_err(ptr @s_dash)
  call void @cli_err(ptr %target_arch)
  br label %unsupported_nl
unsupported_nl:
  call void @cli_err(ptr @j_nl)
  br label %fail
init_root:
  %dev_lp = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 16
  %dev_len = load i32, ptr %dev_lp
  %dev_deps = icmp ne i32 %dev_len, 0
  %no_dev = icmp eq i32 %include_dev, 0
  %skip_dev = and i1 %dev_deps, %no_dev
  store i1 %skip_dev, ptr %keep_inactive

  ; Propagate root manifest allowCrt into out_res
  %mac_p = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 6
  %mac = load i32, ptr %mac_p, align 4
  %has_mac = icmp ne i32 %mac, 0
  br i1 %has_mac, label %set_root_ac, label %chk_lock_file
set_root_ac:
  %rac_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 4
  store i32 1, ptr %rac_p, align 4
  br label %chk_lock_file

chk_lock_file:
  %jlk = call i32 @cli_path_join(ptr %project_dir, ptr @s_lock_json, ptr %lock_path, i32 1024)
  %jlk_ok = icmp ne i32 %jlk, 0
  br i1 %jlk_ok, label %chk_lock_ex, label %fail
chk_lock_ex:
  %ex = call i32 @cli_file_exists(ptr %lock_path)
  %has_lk = icmp ne i32 %ex, 0
  br i1 %has_lk, label %load_lk, label %do_deps
load_lk:
  %ll = call i32 @cli_lock_load(ptr %lock_path, ptr %existing_lock)
  %ll_ok = icmp ne i32 %ll, 0
  br i1 %ll_ok, label %do_deps, label %err_bad_lock
err_bad_lock:
  call void @cli_err(ptr @e_bad_lock)
  br label %fail

do_deps:
  %dp = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 12
  %dlp = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 13
  %deps = load ptr, ptr %dp, align 8
  %dlen = load i32, ptr %dlp, align 4
  %has_d = icmp sgt i32 %dlen, 0
  br i1 %has_d, label %dloop, label %chk_dev
dloop:
  %i = phi i32 [ 0, %do_deps ], [ %i1, %dnext ]
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlDep, ptr %deps, i64 %i64
  %dn = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 0
  %ds = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 1
  %ok = call i32 @resolve_one_dep(ptr %project_dir, ptr null, ptr %dn, ptr %ds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res, i32 1, ptr %keep_inactive)
  %bad = icmp eq i32 %ok, 0
  br i1 %bad, label %fail, label %dnext
dnext:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %dlen
  br i1 %more, label %dloop, label %chk_dev

chk_dev:
  %inc_dev = icmp ne i32 %include_dev, 0
  br i1 %inc_dev, label %do_dev, label %add_own_libs
do_dev:
  %ddp = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 15
  %ddlp = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 16
  %ddeps = load ptr, ptr %ddp, align 8
  %ddlen = load i32, ptr %ddlp, align 4
  %has_dd = icmp sgt i32 %ddlen, 0
  br i1 %has_dd, label %ddloop, label %add_own_libs
ddloop:
  %j = phi i32 [ 0, %do_dev ], [ %j1, %ddnext ]
  %j64 = zext i32 %j to i64
  %del = getelementptr %struct.LmlDep, ptr %ddeps, i64 %j64
  %ddn = getelementptr %struct.LmlDep, ptr %del, i64 0, i32 0
  %dds = getelementptr %struct.LmlDep, ptr %del, i64 0, i32 1
  %ok2 = call i32 @resolve_one_dep(ptr %project_dir, ptr null, ptr %ddn, ptr %dds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res, i32 1, ptr %keep_inactive)
  %bad2 = icmp eq i32 %ok2, 0
  br i1 %bad2, label %fail, label %ddnext
ddnext:
  %j1 = add i32 %j, 1
  %more2 = icmp slt i32 %j1, %ddlen
  br i1 %more2, label %ddloop, label %add_own_libs

add_own_libs:
  %mlib_p = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 11
  %res_libs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 2
  %ml1 = call i32 @merge_libs_into(ptr %mlib_p, ptr %res_libs, ptr %target_os)
  %ml1_bad = icmp eq i32 %ml1, 0
  br i1 %ml1_bad, label %fail, label %chk_own_tos
chk_own_tos:
  %has_tos = icmp ne ptr %target_os, null
  br i1 %has_tos, label %chk_own_win, label %preserve_other_locks
chk_own_win:
  %ow = call i32 @lml_str_eq_ascii_icase(ptr %target_os, ptr @s_win_os)
  %is_ow = icmp ne i32 %ow, 0
  br i1 %is_ow, label %do_own_wlibs, label %preserve_other_locks
do_own_wlibs:
  %mwlib_p = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 21
  %ml2 = call i32 @merge_libs_into(ptr %mwlib_p, ptr %res_libs, ptr %target_os)
  %ml2_bad = icmp eq i32 %ml2, 0
  br i1 %ml2_bad, label %fail, label %preserve_other_locks

preserve_other_locks:
  %checked = call i1 @note_target_deps(ptr %manifest, ptr %keep_inactive)
  br i1 %checked, label %check_inactive, label %fail
check_inactive:
  %keep = load i1, ptr %keep_inactive
  br i1 %keep, label %preserve, label %done_ok
preserve:
  %out_lk_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 3
  %pr = call i32 @preserve_unresolved(ptr %existing_lock, ptr %out_lk_p)
  %ok_pr = icmp ne i32 %pr, 0
  br i1 %ok_pr, label %done_ok, label %fail
done_ok:
  call void @lml_str_list_free(ptr %seen_keys)
  call void @cli_lock_free(ptr %existing_lock)
  ret i32 1
fail:
  call void @lml_str_list_free(ptr %seen_keys)
  call void @cli_lock_free(ptr %existing_lock)
  call void @cli_resolved_free(ptr %out_res)
  ret i32 0
}
