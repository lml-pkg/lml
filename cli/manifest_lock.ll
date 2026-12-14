; cli/manifest_lock.ll -- Manifest (lml.json / lml-pkg.json), lockfile (lml.lock),
; and target-aware recursive dependency resolver (path:, github:, git:) using lml/json.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlJsonCursor = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; Dependency key/spec pair (640 bytes)
%struct.LmlDep = type { [128 x i8], [512 x i8] }

; Project or package manifest (1064 bytes)
; 0: name, 1: version, 2: entry, 3: subsystem, 4: rc, 5: out,
; 6: allow_crt, 7: is_pkg,
; 8: sources, 9: test_sources, 10: test_exclude, 11: libs,
; 12: deps, 13: dep_len, 14: dep_cap,
; 15: dev_deps, 16: dev_dep_len, 17: dev_dep_cap,
; 18: platforms, 19: opt_level, 20: cpu,
; 21: win_libs, 22: raw_targets (ptr), 23: extra_keys, 24: extra_vals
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
  %struct.LmlStrList, %struct.LmlStrList
}

; Lockfile entry (1216 bytes): 0: name, 1: spec, 2: commit, 3: path
%struct.LmlLockEntry = type { [128 x i8], [512 x i8], [64 x i8], [512 x i8] }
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
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_icase(ptr, ptr)
declare i32 @lml_str_starts_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare void @lml_str_trim_inplace(ptr)

declare i32 @lml_json_append_escaped_string(ptr, ptr, i32)
declare void @lml_json_init(ptr, ptr, i32)
declare i32 @lml_json_peek(ptr)
declare void @lml_json_skip_ws(ptr)
declare i32 @lml_json_expect_char(ptr, i32)
declare i32 @lml_json_parse_string_cstr(ptr, ptr, i32)
declare i32 @lml_json_parse_bool(ptr, ptr)
declare i32 @lml_json_skip_value(ptr, i32)

; cli/os_* imports
declare void @cli_slist_init(ptr)
declare void @cli_slist_free(ptr)
declare i32 @cli_slist_push(ptr, ptr)
declare ptr @cli_slist_get(ptr, i32)
declare i32 @cli_slist_contains(ptr, ptr, i32)
declare i32 @cli_slist_push_unique(ptr, ptr, i32)
declare i64 @cli_hash_cstr(ptr)
declare void @cli_out(ptr)
declare void @cli_err(ptr)
declare i32 @cli_is_case_insensitive_fs()
declare i32 @cli_get_home(ptr, i32)
declare i32 @cli_get_pid()
declare void @cli_path_join(ptr, ptr, ptr, i32)
declare void @cli_path_sanitize_id(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_dir_exists(ptr)
declare i32 @cli_is_symlink(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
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
@s_dot_git = private unnamed_addr constant [5 x i8] c".git\00", align 1
@s_head = private unnamed_addr constant [5 x i8] c"HEAD\00", align 1
@s_pkg_json = private unnamed_addr constant [13 x i8] c"lml-pkg.json\00", align 1
@s_lml_json = private unnamed_addr constant [9 x i8] c"lml.json\00", align 1
@s_lock_json = private unnamed_addr constant [9 x i8] c"lml.lock\00", align 1
@s_lml_cache_rel = private unnamed_addr constant [11 x i8] c".lml/cache\00", align 1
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
@ga_checkout = private unnamed_addr constant [9 x i8] c"checkout\00", align 1
@ga_f = private unnamed_addr constant [3 x i8] c"-f\00", align 1

; Error / status messages
@e_no_pkg = private unnamed_addr constant [32 x i8] c"lml: missing package manifest: \00", align 1
@e_bad_spec = private unnamed_addr constant [31 x i8] c"lml: unsupported dep spec for \00", align 1
@e_bad_url = private unnamed_addr constant [30 x i8] c"lml: invalid git URL/ref for \00", align 1
@e_bad_sha = private unnamed_addr constant [39 x i8] c"lml: invalid commit hash in lml.lock: \00", align 1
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

define internal i32 @is_ascii_alnum(i8 %c) minsize optsize nounwind memory(none) {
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
define dso_local i32 @cli_is_valid_hex_sha(ptr captures(none) %s) minsize optsize nounwind memory(read) {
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
define dso_local i32 @cli_validate_github_base(ptr captures(none) %s) minsize optsize nounwind memory(read) {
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

; Validates git URL: rejects control/whitespace/quote/shell chars, leading '-',
; ext::/file://, and allows only https://, ssh://, git://, or SCP user@host:path.
define dso_local i32 @cli_validate_git_url(ptr captures(none) %url) minsize optsize nounwind memory(read) {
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
  br i1 %b1, label %chk_https_body, label %chk_http
chk_https_body:
  %hl = icmp sgt i32 %len, 8
  br i1 %hl, label %chk_after_sch8, label %ret0
chk_after_sch8:
  %h8p = getelementptr i8, ptr %url, i64 8
  %h8c = load i8, ptr %h8p, align 1
  %h8_bad1 = icmp eq i8 %h8c, 47
  %h8_bad2 = icmp eq i8 %h8c, 45
  %h8_bad = or i1 %h8_bad1, %h8_bad2
  br i1 %h8_bad, label %ret0, label %ret1

chk_http:
  %sh = call i32 @lml_str_starts_with(ptr %url, ptr @s_sch_http)
  %bh = icmp ne i32 %sh, 0
  br i1 %bh, label %chk_http_body, label %chk_ssh
chk_http_body:
  %hl7 = icmp sgt i32 %len, 7
  br i1 %hl7, label %chk_after_sch7, label %ret0
chk_after_sch7:
  %h7p = getelementptr i8, ptr %url, i64 7
  %h7c = load i8, ptr %h7p, align 1
  %h7_bad1 = icmp eq i8 %h7c, 47
  %h7_bad2 = icmp eq i8 %h7c, 45
  %h7_bad = or i1 %h7_bad1, %h7_bad2
  br i1 %h7_bad, label %ret0, label %ret1

chk_ssh:
  %s2 = call i32 @lml_str_starts_with(ptr %url, ptr @s_sch_ssh)
  %s3 = call i32 @lml_str_starts_with(ptr %url, ptr @s_sch_git)
  %s23 = or i32 %s2, %s3
  %b23 = icmp ne i32 %s23, 0
  br i1 %b23, label %chk_sch6_body, label %chk_scp
chk_sch6_body:
  %l6 = icmp sgt i32 %len, 6
  br i1 %l6, label %chk_after_sch6, label %ret0
chk_after_sch6:
  %h6p = getelementptr i8, ptr %url, i64 6
  %h6c = load i8, ptr %h6p, align 1
  %h6_bad1 = icmp eq i8 %h6c, 47
  %h6_bad2 = icmp eq i8 %h6c, 45
  %h6_bad = or i1 %h6_bad1, %h6_bad2
  br i1 %h6_bad, label %ret0, label %ret1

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
  ; Host must not start with '-' or '/', path must not start with '-' or '/'
  %ap1_64 = zext i32 %at_p1 to i64
  %hp = getelementptr i8, ptr %url, i64 %ap1_64
  %hc = load i8, ptr %hp, align 1
  %hb1 = icmp eq i8 %hc, 45
  %hb2 = icmp eq i8 %hc, 47
  %hbad = or i1 %hb1, %hb2
  %cp1_64 = zext i32 %col_p1 to i64
  %pp = getelementptr i8, ptr %url, i64 %cp1_64
  %pc = load i8, ptr %pp, align 1
  %pb1 = icmp eq i8 %pc, 45
  %pb2 = icmp eq i8 %pc, 47
  %pbad = or i1 %pb1, %pb2
  %any_bad = or i1 %hbad, %pbad
  br i1 %any_bad, label %ret0, label %scp_chk_user_sl
scp_chk_user_sl:
  ; User and host portions must not contain '/'
  br label %usl_loop
usl_loop:
  %ui = phi i32 [ 0, %scp_chk_user_sl ], [ %ui1, %usl_step ]
  %udone = icmp sge i32 %ui, %col_pos
  br i1 %udone, label %ret1, label %usl_rd
usl_rd:
  %ui64 = zext i32 %ui to i64
  %up = getelementptr i8, ptr %url, i64 %ui64
  %uc = load i8, ptr %up, align 1
  %is_usl = icmp eq i8 %uc, 47
  br i1 %is_usl, label %ret0, label %usl_step
usl_step:
  %ui1 = add i32 %ui, 1
  br label %usl_loop
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Validates git ref (branch, tag, or commit): [A-Za-z0-9._/+-], no leading '-'/'/'/'.',
; no trailing '/'/'.', no "..".
define dso_local i32 @cli_validate_git_ref(ptr captures(none) %ref) minsize optsize nounwind memory(read) {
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
  br i1 %dbl_dot, label %ret0, label %step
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
define dso_local i32 @cli_is_safe_rel_subpath(ptr captures(none) %rel) minsize optsize nounwind memory(read) {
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

; Joins %base_dir + %rel and enforces lexical + symlink containment inside %base_dir.
; Returns 1 on success, 0 on path traversal or symlink escape.
define dso_local i32 @cli_join_confined(ptr %base_dir, ptr %rel, ptr %out, i32 %cap) minsize optsize nounwind {
entry:
  %prefix = alloca [1024 x i8], align 1
  %safe = call i32 @cli_is_safe_rel_subpath(ptr %rel)
  %is_safe = icmp ne i32 %safe, 0
  br i1 %is_safe, label %do_join, label %ret0
do_join:
  call void @cli_path_join(ptr %base_dir, ptr %rel, ptr %out, i32 %cap)
  %blen = call i32 @lml_str_len(ptr %base_dir)
  %olen = call i32 @lml_str_len(ptr %out)
  %ge_b = icmp sge i32 %olen, %blen
  br i1 %ge_b, label %cmp_pfx, label %ret0
cmp_pfx:
  %ic = call i32 @cli_is_case_insensitive_fs()
  %c_cp = call i32 @lml_str_copy(ptr %prefix, i32 1024, ptr %out)
  %bl64 = zext i32 %blen to i64
  %term_p = getelementptr i8, ptr %prefix, i64 %bl64
  store i8 0, ptr %term_p, align 1
  %use_ic = icmp ne i32 %ic, 0
  br i1 %use_ic, label %pfx_ic, label %pfx_cs
pfx_ic:
  %eq1 = call i32 @lml_str_eq_icase(ptr %prefix, ptr %base_dir)
  br label %pfx_chk
pfx_cs:
  %eq2 = call i32 @lml_str_eq(ptr %prefix, ptr %base_dir)
  br label %pfx_chk
pfx_chk:
  %peq = phi i32 [ %eq1, %pfx_ic ], [ %eq2, %pfx_cs ]
  %pok = icmp ne i32 %peq, 0
  br i1 %pok, label %chk_bound, label %ret0
chk_bound:
  %bp = getelementptr i8, ptr %out, i64 %bl64
  %bc = load i8, ptr %bp, align 1
  %b_z = icmp eq i8 %bc, 0
  %b_fs = icmp eq i8 %bc, 47
  %b_bs = icmp eq i8 %bc, 92
  %b1 = or i1 %b_z, %b_fs
  %b_ok = or i1 %b1, %b_bs
  br i1 %b_ok, label %walk_sym_init, label %ret0
walk_sym_init:
  %w_cp = call i32 @lml_str_copy(ptr %prefix, i32 1024, ptr %out)
  %start_i = add i32 %blen, 1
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
  %is_sym = call i32 @cli_is_symlink(ptr %prefix)
  store i8 %wc, ptr %wp, align 1
  %sym_bad = icmp ne i32 %is_sym, 0
  br i1 %sym_bad, label %ret0, label %walk_next
walk_next:
  %wi1 = add i32 %wi, 1
  br label %walk_sym
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; ============================================================================
; Manifest Lifecycle & Dependency Mutators
; ============================================================================

define dso_local void @cli_manifest_init(ptr %m) minsize optsize nounwind {
entry:
  %z = call ptr @memset(ptr %m, i32 0, i64 ptrtoint (ptr getelementptr (%struct.LmlManifest, ptr null, i64 1) to i64))
  ret void
}

define dso_local void @cli_manifest_free(ptr %m) minsize optsize nounwind {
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
  call void @cli_slist_free(ptr %p8)
  call void @cli_slist_free(ptr %p9)
  call void @cli_slist_free(ptr %p10)
  call void @cli_slist_free(ptr %p11)
  call void @cli_slist_free(ptr %p18)
  call void @cli_slist_free(ptr %p21)
  call void @cli_slist_free(ptr %p23)
  call void @cli_slist_free(ptr %p24)
  %d1 = load ptr, ptr %p12, align 8
  %d2 = load ptr, ptr %p15, align 8
  %rt = load ptr, ptr %p22, align 8
  call void @lml_free(ptr %d1)
  call void @lml_free(ptr %d2)
  call void @lml_free(ptr %rt)
  call void @cli_manifest_init(ptr %m)
  ret void
}

define dso_local i32 @cli_manifest_add_dep(ptr %m, ptr %name, ptr %spec, i32 %is_dev) minsize optsize nounwind {
entry:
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
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %scan, label %append
scan:
  %i = phi i32 [ 0, %have_ptrs ], [ %i1, %scan_next ]
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlDep, ptr %arr, i64 %i64
  %en = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 0
  %eq = call i32 @lml_str_eq(ptr %en, ptr %name)
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %update, label %scan_next
update:
  %es = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 1
  %cs = call i32 @lml_str_copy(ptr %es, i32 512, ptr %spec)
  ret i32 1
scan_next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %scan, label %append
append:
  %full = icmp sge i32 %len, %cap
  br i1 %full, label %grow, label %store
grow:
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
  %len1 = add i32 %len, 1
  store i32 %len1, ptr %lp, align 4
  ret i32 1
fail:
  ret i32 0
}

define dso_local i32 @cli_manifest_remove_dep(ptr %m, ptr %name, i32 %is_dev) minsize optsize nounwind {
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

define internal i32 @parse_string_array(ptr %jc, ptr %slist) minsize optsize nounwind {
entry:
  %item = alloca [512 x i8], align 1
  %ok0 = call i32 @lml_json_expect_char(ptr %jc, i32 91) ; '['
  %c0 = icmp eq i32 %ok0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek(ptr %jc)
  %is_end = icmp eq i32 %pk, 93 ; ']'
  br i1 %is_end, label %close, label %loop
loop:
  %ok_s = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %item, i32 512)
  %cs = icmp eq i32 %ok_s, 0
  br i1 %cs, label %fail, label %push
push:
  %ps = call i32 @cli_slist_push(ptr %slist, ptr %item)
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek(ptr %jc)
  %is_comma = icmp eq i32 %pk2, 44 ; ','
  br i1 %is_comma, label %eat_comma, label %close
eat_comma:
  %ec = call i32 @lml_json_expect_char(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_expect_char(ptr %jc, i32 93)
  ret i32 %ok_e
fail:
  ret i32 0
}

define internal i32 @parse_dep_object(ptr %jc, ptr %m, i32 %is_dev) minsize optsize nounwind {
entry:
  %key = alloca [128 x i8], align 1
  %val = alloca [512 x i8], align 1
  %ok0 = call i32 @lml_json_expect_char(ptr %jc, i32 123) ; '{'
  %c0 = icmp eq i32 %ok0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek(ptr %jc)
  %is_end = icmp eq i32 %pk, 125 ; '}'
  br i1 %is_end, label %close, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %key, i32 128)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %colon
colon:
  %ok_c = call i32 @lml_json_expect_char(ptr %jc, i32 58) ; ':'
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %read_v
read_v:
  %ok_v = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %val, i32 512)
  %cv = icmp eq i32 %ok_v, 0
  br i1 %cv, label %fail, label %add
add:
  %ad = call i32 @cli_manifest_add_dep(ptr %m, ptr %key, ptr %val, i32 %is_dev)
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek(ptr %jc)
  %is_comma = icmp eq i32 %pk2, 44
  br i1 %is_comma, label %eat_comma, label %close
eat_comma:
  %ec = call i32 @lml_json_expect_char(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_expect_char(ptr %jc, i32 125)
  ret i32 %ok_e
fail:
  ret i32 0
}

; Captures raw JSON value slice from %jc into heap-allocated NUL-terminated string.
; Advances %jc past the JSON value. Returns ptr or null on syntax error / OOM.
define internal ptr @capture_raw_json_value(ptr %jc) minsize optsize nounwind {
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
define internal ptr @arch_short_alias(ptr %target_arch) minsize optsize nounwind {
entry:
  %is_null = icmp eq ptr %target_arch, null
  br i1 %is_null, label %ret_null, label %chk_x64
chk_x64:
  %ex = call i32 @lml_str_eq_icase(ptr %target_arch, ptr @s_arch_x86_64)
  %bx = icmp ne i32 %ex, 0
  br i1 %bx, label %ret_x64, label %chk_arm
chk_arm:
  %ea = call i32 @lml_str_eq_icase(ptr %target_arch, ptr @s_arch_aarch64)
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
define internal i32 @target_key_matches_pass(ptr %key, ptr %target_os, ptr %target_arch, i32 %pass_mode) minsize optsize nounwind {
entry:
  %pair = alloca [64 x i8], align 1
  %has_os = icmp ne ptr %target_os, null
  br i1 %has_os, label %dispatch, label %ret0
dispatch:
  %is_p1 = icmp eq i32 %pass_mode, 1
  br i1 %is_p1, label %chk_os, label %chk_arch
chk_os:
  %e1 = call i32 @lml_str_eq_icase(ptr %key, ptr %target_os)
  %m1 = icmp ne i32 %e1, 0
  br i1 %m1, label %ret1, label %ret0
chk_arch:
  %has_ar = icmp ne ptr %target_arch, null
  br i1 %has_ar, label %build_pair, label %ret0
build_pair:
  %c1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %c2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %c3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %target_arch)
  %e2 = call i32 @lml_str_eq_icase(ptr %key, ptr %pair)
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
  %e3 = call i32 @lml_str_eq_icase(ptr %key, ptr %pair)
  %m3 = icmp ne i32 %e3, 0
  br i1 %m3, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define internal i32 @parse_targets_pass(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 %pass_mode) minsize optsize nounwind {
entry:
  %tkey = alloca [64 x i8], align 1
  %o0 = call i32 @lml_json_expect_char(ptr %jc, i32 123) ; '{'
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek(ptr %jc)
  %is_e = icmp eq i32 %pk, 125 ; '}'
  br i1 %is_e, label %close, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %tkey, i32 64)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %colon
colon:
  %ok_c = call i32 @lml_json_expect_char(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %match_chk
match_chk:
  %mt = call i32 @target_key_matches_pass(ptr %tkey, ptr %target_os, ptr %target_arch, i32 %pass_mode)
  %is_m = icmp ne i32 %mt, 0
  br i1 %is_m, label %do_merge, label %do_skip
do_merge:
  %rm = call i32 @parse_manifest_object(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 0)
  br label %after_v
do_skip:
  %rs = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after_v
after_v:
  %vok = phi i32 [ %rm, %do_merge ], [ %rs, %do_skip ]
  %bad = icmp eq i32 %vok, 0
  br i1 %bad, label %fail, label %comma
comma:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek(ptr %jc)
  %is_cm = icmp eq i32 %pk2, 44
  br i1 %is_cm, label %eat_cm, label %close
eat_cm:
  %ec = call i32 @lml_json_expect_char(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_expect_char(ptr %jc, i32 125)
  ret i32 %ok_e
fail:
  ret i32 0
}

define internal i32 @parse_manifest_object(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 %allow_targets) minsize optsize nounwind {
entry:
  %key = alloca [64 x i8], align 1
  %bval = alloca i32, align 4
  %tjc = alloca %struct.LmlJsonCursor, align 8
  %o0 = call i32 @lml_json_expect_char(ptr %jc, i32 123) ; '{'
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail, label %chk_empty
chk_empty:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek(ptr %jc)
  %is_e = icmp eq i32 %pk, 125
  br i1 %is_e, label %close_obj, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %key, i32 64)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %colon
colon:
  %ok_c = call i32 @lml_json_expect_char(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %dispatch
dispatch:
  %m_name = call i32 @lml_str_eq(ptr %key, ptr @k_name)
  %is_name = icmp ne i32 %m_name, 0
  br i1 %is_name, label %do_name, label %chk_ver
do_name:
  %f0 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 0
  %r0 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f0, i32 128)
  br label %after_val
chk_ver:
  %m_ver = call i32 @lml_str_eq(ptr %key, ptr @k_version)
  %is_ver = icmp ne i32 %m_ver, 0
  br i1 %is_ver, label %do_ver, label %chk_ent
do_ver:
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
  br i1 %is_cpu, label %do_cpu, label %chk_crt
do_cpu:
  %f20 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 20
  %r20 = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %f20, i32 64)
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
  %f18 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 18
  %r18 = call i32 @parse_string_array(ptr %jc, ptr %f18)
  br label %after_val
chk_tgts:
  %m_tg = call i32 @lml_str_eq(ptr %key, ptr @k_targets)
  %is_tg = icmp ne i32 %m_tg, 0
  %can_tg = icmp ne i32 %allow_targets, 0
  %do_tg_b = and i1 %is_tg, %can_tg
  br i1 %do_tg_b, label %do_tgts, label %chk_deps
do_tgts:
  ; Capture raw "targets" JSON object for both C4 preservation and deferred M3 2-pass merge
  call void @lml_json_skip_ws(ptr %jc)
  %tpk = call i32 @lml_json_peek(ptr %jc)
  %t_is_obj = icmp eq i32 %tpk, 123 ; '{'
  br i1 %t_is_obj, label %cap_tgts, label %fail
cap_tgts:
  %raw_t = call ptr @capture_raw_json_value(ptr %jc)
  %rt_ok = icmp ne ptr %raw_t, null
  br i1 %rt_ok, label %save_rt, label %fail
save_rt:
  %f22 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 22
  %old_rt = load ptr, ptr %f22, align 8
  call void @lml_free(ptr %old_rt)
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
  %m_dd = or i32 %m_dd1, %m_dd2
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
  %pk_e = call i32 @cli_slist_push(ptr %f23, ptr %key)
  %pv_e = call i32 @cli_slist_push(ptr %f24, ptr %ev_s)
  call void @lml_free(ptr %ev_s)
  %both_e = and i32 %pk_e, %pv_e
  br label %after_val
plain_skip:
  %rs = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after_val
after_val:
  %vok = phi i32 [ %r0, %do_name ], [ %r1, %do_ver ], [ %r2, %do_ent ], [ %r3, %do_sub ],
                 [ %r4, %do_rc ], [ %r5, %do_out ], [ %r19, %do_opt ], [ %r20, %do_cpu ],
                 [ %r6, %do_crt ], [ %r8, %do_src ],
                 [ %r9, %do_tsrc ], [ %r10, %do_texc ], [ %r11, %do_libs ], [ %r21, %do_wlibs ],
                 [ %r18, %do_plats ], [ 1, %save_rt ], [ %r12, %do_deps ], [ %r15, %do_ddeps ],
                 [ %both_e, %store_extra ], [ %rs, %plain_skip ]
  %bad_v = icmp eq i32 %vok, 0
  br i1 %bad_v, label %fail, label %chk_comma
chk_comma:
  call void @lml_json_skip_ws(ptr %jc)
  %pk2 = call i32 @lml_json_peek(ptr %jc)
  %is_cm = icmp eq i32 %pk2, 44
  br i1 %is_cm, label %eat_cm, label %close_obj
eat_cm:
  %ec = call i32 @lml_json_expect_char(ptr %jc, i32 44)
  br label %loop
close_obj:
  %ok_e = call i32 @lml_json_expect_char(ptr %jc, i32 125)
  %end_bad = icmp eq i32 %ok_e, 0
  br i1 %end_bad, label %fail, label %apply_targets_chk
apply_targets_chk:
  %do_apply1 = icmp ne i32 %allow_targets, 0
  %has_os = icmp ne ptr %target_os, null
  %do_apply = and i1 %do_apply1, %has_os
  br i1 %do_apply, label %chk_raw_t, label %ret1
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

define dso_local i32 @cli_manifest_load(ptr %path_u8, ptr %target_os, ptr %target_arch, ptr %out_m) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %jc = alloca %struct.LmlJsonCursor, align 8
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
  call void @lml_json_init(ptr %jc, ptr %data, i32 %len)
  %ok = call i32 @parse_manifest_object(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch, i32 1)
  call void @lml_buf_free(ptr %buf)
  %good = icmp ne i32 %ok, 0
  br i1 %good, label %ret1, label %fail_m
ret1:
  ret i32 1
fail_m:
  call void @cli_manifest_free(ptr %out_m)
  ret i32 0
fail_free:
  call void @lml_buf_free(ptr %buf)
  call void @cli_manifest_free(ptr %out_m)
  ret i32 0
}

; ============================================================================
; Manifest Pretty-Printer (lml.json) -- Preserves "targets", "winLibs", extras
; ============================================================================

define internal void @emit_j_str(ptr %buf, ptr %s) minsize optsize nounwind {
entry:
  %n = call i32 @lml_str_len(ptr %s)
  %r = call i32 @lml_json_append_escaped_string(ptr %buf, ptr %s, i32 %n)
  ret void
}

define internal void @emit_j_kv_str(ptr %buf, ptr %first_p, ptr %key, ptr %val) minsize optsize nounwind {
entry:
  %c0 = load i8, ptr %val, align 1
  %empty = icmp eq i8 %c0, 0
  br i1 %empty, label %done, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  call void @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  call void @emit_j_str(ptr %buf, ptr %val)
  br label %done
done:
  ret void
}

define internal void @emit_j_kv_raw(ptr %buf, ptr %first_p, ptr %key, ptr %raw_val) minsize optsize nounwind {
entry:
  %is_null = icmp eq ptr %raw_val, null
  br i1 %is_null, label %done, label %chk_emp
chk_emp:
  %c0 = load i8, ptr %raw_val, align 1
  %empty = icmp eq i8 %c0, 0
  br i1 %empty, label %done, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  call void @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %v1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr %raw_val)
  br label %done
done:
  ret void
}

define internal void @emit_j_kv_slist(ptr %buf, ptr %first_p, ptr %key, ptr %slist) minsize optsize nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %slist, i64 0, i32 1
  %len = load i32, ptr %lp, align 4
  %empty = icmp sle i32 %len, 0
  br i1 %empty, label %done, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  call void @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %b1 = call i32 @lml_buf_push_u8(ptr %buf, i8 91) ; '['
  br label %loop
loop:
  %i = phi i32 [ 0, %no_cm ], [ %i1_n, %item ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %sep, label %item
sep:
  %sp1 = call i32 @lml_buf_push_u8(ptr %buf, i8 44)
  %sp2 = call i32 @lml_buf_push_u8(ptr %buf, i8 32)
  br label %item
item:
  %s = call ptr @cli_slist_get(ptr %slist, i32 %i)
  call void @emit_j_str(ptr %buf, ptr %s)
  %i1_n = add i32 %i, 1
  %more = icmp slt i32 %i1_n, %len
  br i1 %more, label %loop, label %close
close:
  %b2 = call i32 @lml_buf_push_u8(ptr %buf, i8 93) ; ']'
  br label %done
done:
  ret void
}

define internal void @emit_j_kv_deps(ptr %buf, ptr %first_p, ptr %key, ptr %arr, i32 %len, i32 %force_empty) minsize optsize nounwind {
entry:
  %empty = icmp sle i32 %len, 0
  %skip_empty = icmp eq i32 %force_empty, 0
  %skip = and i1 %empty, %skip_empty
  br i1 %skip, label %done, label %emit
emit:
  %f = load i32, ptr %first_p, align 4
  %is_f = icmp ne i32 %f, 0
  br i1 %is_f, label %no_cm, label %add_cm
add_cm:
  %cm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %no_cm
no_cm:
  store i32 0, ptr %first_p, align 4
  %i1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  call void @emit_j_str(ptr %buf, ptr %key)
  %c1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  br i1 %empty, label %emit_empty, label %open_obj
emit_empty:
  %e1 = call i32 @lml_buf_push_u8(ptr %buf, i8 123)
  %e2 = call i32 @lml_buf_push_u8(ptr %buf, i8 125)
  br label %done
open_obj:
  %o1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_open)
  br label %loop
loop:
  %i = phi i32 [ 0, %open_obj ], [ %i1_n, %item ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %sep, label %item
sep:
  %sc = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %item
item:
  %i4 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind4)
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlDep, ptr %arr, i64 %i64
  %en = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 0
  %es = getelementptr %struct.LmlDep, ptr %el, i64 0, i32 1
  call void @emit_j_str(ptr %buf, ptr %en)
  %cl = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  call void @emit_j_str(ptr %buf, ptr %es)
  %i1_n = add i32 %i, 1
  %more = icmp slt i32 %i1_n, %len
  br i1 %more, label %loop, label %close
close:
  %nl = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_nl)
  %i2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  %b2 = call i32 @lml_buf_push_u8(ptr %buf, i8 125)
  br label %done
done:
  ret void
}

define dso_local i32 @cli_manifest_save(ptr %path_u8, ptr %m) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %first = alloca i32, align 4
  call void @lml_buf_init(ptr %buf)
  store i32 1, ptr %first, align 4
  %o = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_open)
  %f0 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 0
  %f1 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 1
  %f2 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 2
  %f3 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 3
  %f4 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 4
  %f5 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 5
  %f19 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 19
  %f20 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 20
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

  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_name, ptr %f0)
  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_version, ptr %f1)
  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_subsystem, ptr %f3)
  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_entry, ptr %f2)
  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_rc, ptr %f4)
  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_out, ptr %f5)
  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_opt_level, ptr %f19)
  call void @emit_j_kv_str(ptr %buf, ptr %first, ptr @k_cpu, ptr %f20)

  %ac = load i32, ptr %f6p, align 4
  %has_ac = icmp ne i32 %ac, 0
  br i1 %has_ac, label %emit_ac, label %after_ac
emit_ac:
  call void @emit_j_kv_raw(ptr %buf, ptr %first, ptr @k_allow_crt, ptr @j_true)
  br label %after_ac
after_ac:
  %f18 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 18
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_platforms, ptr %f18)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_sources, ptr %f8)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_test_sources, ptr %f9)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_test_exclude, ptr %f10)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_libs, ptr %f11)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_win_libs, ptr %f21)

  %deps = load ptr, ptr %f12p, align 8
  %dlen = load i32, ptr %f13p, align 4
  call void @emit_j_kv_deps(ptr %buf, ptr %first, ptr @k_deps, ptr %deps, i32 %dlen, i32 1)

  %ddeps = load ptr, ptr %f15p, align 8
  %ddlen = load i32, ptr %f16p, align 4
  call void @emit_j_kv_deps(ptr %buf, ptr %first, ptr @k_dev_deps, ptr %ddeps, i32 %ddlen, i32 0)

  ; Preserve "targets" verbatim (C4)
  %f22p = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 22
  %rt_s = load ptr, ptr %f22p, align 8
  call void @emit_j_kv_raw(ptr %buf, ptr %first, ptr @k_targets, ptr %rt_s)

  ; Preserve unknown top-level keys verbatim (C4)
  %f23 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 23
  %f24 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 24
  %ex_lp = getelementptr %struct.LmlStrList, ptr %f23, i64 0, i32 1
  %ex_cnt = load i32, ptr %ex_lp, align 4
  %has_ex = icmp sgt i32 %ex_cnt, 0
  br i1 %has_ex, label %ex_loop, label %finish
ex_loop:
  %ei = phi i32 [ 0, %after_ac ], [ %ei1, %ex_loop ]
  %ek = call ptr @cli_slist_get(ptr %f23, i32 %ei)
  %ev = call ptr @cli_slist_get(ptr %f24, i32 %ei)
  call void @emit_j_kv_raw(ptr %buf, ptr %first, ptr %ek, ptr %ev)
  %ei1 = add i32 %ei, 1
  %emore = icmp slt i32 %ei1, %ex_cnt
  br i1 %emore, label %ex_loop, label %finish

finish:
  %nl = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_nl)
  %cl = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_close)
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %wr = call i32 @cli_write_file(ptr %path_u8, ptr %data, i32 %len)
  call void @lml_buf_free(ptr %buf)
  ret i32 %wr
}

; ============================================================================
; Lockfile (lml.lock)
; ============================================================================

define dso_local void @cli_lock_init(ptr %lf) minsize optsize nounwind {
entry:
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %p1 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %p2 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 2
  store ptr null, ptr %p0, align 8
  store i32 0, ptr %p1, align 4
  store i32 0, ptr %p2, align 4
  ret void
}

define dso_local void @cli_lock_free(ptr %lf) minsize optsize nounwind {
entry:
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %arr = load ptr, ptr %p0, align 8
  call void @lml_free(ptr %arr)
  call void @cli_lock_init(ptr %lf)
  ret void
}

define dso_local ptr @cli_lock_find(ptr %lf, ptr %name) minsize optsize nounwind {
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
  br i1 %hit, label %found, label %next
found:
  ret ptr %el
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %ret_null
ret_null:
  ret ptr null
}

define dso_local i32 @cli_lock_upsert(ptr %lf, ptr %name, ptr %spec, ptr %commit, ptr %path) minsize optsize nounwind {
entry:
  %ex = call ptr @cli_lock_find(ptr %lf, ptr %name)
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
  %hc = icmp sgt i32 %cap, 0
  %c2 = shl i32 %cap, 1
  %ncap = select i1 %hc, i32 %c2, i32 8
  %nc64 = zext i32 %ncap to i64
  %bytes = mul i64 %nc64, 1216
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
  %slot = phi ptr [ %ex, %entry ], [ %dst, %alloc_slot ]
  %f0 = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 0
  %f1 = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 1
  %f2 = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 2
  %f3 = getelementptr %struct.LmlLockEntry, ptr %slot, i64 0, i32 3
  %c0 = call i32 @lml_str_copy(ptr %f0, i32 128, ptr %name)
  %c1 = call i32 @lml_str_copy(ptr %f1, i32 512, ptr %spec)
  %c2_s = call i32 @lml_str_copy(ptr %f2, i32 64, ptr %commit)
  %c3 = call i32 @lml_str_copy(ptr %f3, i32 512, ptr %path)
  ret i32 1
fail:
  ret i32 0
}

define internal i32 @parse_lock_entry(ptr %jc, ptr %name, ptr %lf) minsize optsize nounwind {
entry:
  %k = alloca [32 x i8], align 1
  %spec = alloca [512 x i8], align 1
  %commit = alloca [64 x i8], align 1
  %path = alloca [512 x i8], align 1
  store i8 0, ptr %spec, align 1
  store i8 0, ptr %commit, align 1
  store i8 0, ptr %path, align 1
  %o0 = call i32 @lml_json_expect_char(ptr %jc, i32 123)
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail, label %chk_e
chk_e:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek(ptr %jc)
  %is_e = icmp eq i32 %pk, 125
  br i1 %is_e, label %close, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %k, i32 32)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail, label %col
col:
  %ok_c = call i32 @lml_json_expect_char(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail, label %disp
disp:
  %ms = call i32 @lml_str_eq(ptr %k, ptr @k_spec)
  %is_s = icmp ne i32 %ms, 0
  br i1 %is_s, label %do_s, label %chk_cm
do_s:
  %rs = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %spec, i32 512)
  br label %after
chk_cm:
  %mc = call i32 @lml_str_eq(ptr %k, ptr @k_commit)
  %is_c = icmp ne i32 %mc, 0
  br i1 %is_c, label %do_c, label %chk_p
do_c:
  %rc = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %commit, i32 64)
  br label %after
chk_p:
  %mp = call i32 @lml_str_eq(ptr %k, ptr @k_path)
  %is_p = icmp ne i32 %mp, 0
  br i1 %is_p, label %do_p, label %do_sk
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
  %pk2 = call i32 @lml_json_peek(ptr %jc)
  %is_cm = icmp eq i32 %pk2, 44
  br i1 %is_cm, label %eat_cm, label %close
eat_cm:
  %ec = call i32 @lml_json_expect_char(ptr %jc, i32 44)
  br label %loop
close:
  %ok_e = call i32 @lml_json_expect_char(ptr %jc, i32 125)
  %e_bad = icmp eq i32 %ok_e, 0
  br i1 %e_bad, label %fail, label %do_up
do_up:
  %up = call i32 @cli_lock_upsert(ptr %lf, ptr %name, ptr %spec, ptr %commit, ptr %path)
  ret i32 %up
fail:
  ret i32 0
}

define dso_local i32 @cli_lock_load(ptr %path_u8, ptr %lf) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %jc = alloca %struct.LmlJsonCursor, align 8
  %k = alloca [64 x i8], align 1
  %pk_name = alloca [128 x i8], align 1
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
  %o0 = call i32 @lml_json_expect_char(ptr %jc, i32 123)
  %c0 = icmp eq i32 %o0, 0
  br i1 %c0, label %fail_free, label %chk_e
chk_e:
  call void @lml_json_skip_ws(ptr %jc)
  %pk = call i32 @lml_json_peek(ptr %jc)
  %is_e = icmp eq i32 %pk, 125
  br i1 %is_e, label %ok_done, label %loop
loop:
  %ok_k = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %k, i32 64)
  %ck = icmp eq i32 %ok_k, 0
  br i1 %ck, label %fail_free, label %col
col:
  %ok_c = call i32 @lml_json_expect_char(ptr %jc, i32 58)
  %cc = icmp eq i32 %ok_c, 0
  br i1 %cc, label %fail_free, label %disp
disp:
  %mp = call i32 @lml_str_eq(ptr %k, ptr @k_packages)
  %is_p = icmp ne i32 %mp, 0
  br i1 %is_p, label %do_pkgs, label %do_sk
do_pkgs:
  %op = call i32 @lml_json_expect_char(ptr %jc, i32 123)
  %cop = icmp eq i32 %op, 0
  br i1 %cop, label %fail_free, label %pk_chk
pk_chk:
  call void @lml_json_skip_ws(ptr %jc)
  %ppk = call i32 @lml_json_peek(ptr %jc)
  %pe = icmp eq i32 %ppk, 125
  br i1 %pe, label %pk_close, label %pk_loop
pk_loop:
  %ok_pn = call i32 @lml_json_parse_string_cstr(ptr %jc, ptr %pk_name, i32 128)
  %cpn = icmp eq i32 %ok_pn, 0
  br i1 %cpn, label %fail_free, label %pk_col
pk_col:
  %ok_pc = call i32 @lml_json_expect_char(ptr %jc, i32 58)
  %cpc = icmp eq i32 %ok_pc, 0
  br i1 %cpc, label %fail_free, label %pk_val
pk_val:
  %ok_pv = call i32 @parse_lock_entry(ptr %jc, ptr %pk_name, ptr %lf)
  %cpv = icmp eq i32 %ok_pv, 0
  br i1 %cpv, label %fail_free, label %pk_cm
pk_cm:
  call void @lml_json_skip_ws(ptr %jc)
  %ppk2 = call i32 @lml_json_peek(ptr %jc)
  %pcm = icmp eq i32 %ppk2, 44
  br i1 %pcm, label %pk_eat, label %pk_close
pk_eat:
  %pec = call i32 @lml_json_expect_char(ptr %jc, i32 44)
  br label %pk_loop
pk_close:
  %pce = call i32 @lml_json_expect_char(ptr %jc, i32 125)
  br label %after_top
do_sk:
  %rsk = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after_top
after_top:
  %vok = phi i32 [ %pce, %pk_close ], [ %rsk, %do_sk ]
  %bad = icmp eq i32 %vok, 0
  br i1 %bad, label %fail_free, label %top_cm
top_cm:
  call void @lml_json_skip_ws(ptr %jc)
  %tpk = call i32 @lml_json_peek(ptr %jc)
  %tcm = icmp eq i32 %tpk, 44
  br i1 %tcm, label %top_eat, label %ok_done
top_eat:
  %tec = call i32 @lml_json_expect_char(ptr %jc, i32 44)
  br label %loop
ok_done:
  %ok_e = call i32 @lml_json_expect_char(ptr %jc, i32 125)
  %e_ok = icmp ne i32 %ok_e, 0
  br i1 %e_ok, label %ret_ok, label %fail_free
ret_ok:
  call void @lml_buf_free(ptr %buf)
  ret i32 1
fail_free:
  call void @lml_buf_free(ptr %buf)
  call void @cli_lock_free(ptr %lf)
  ret i32 0
}

define dso_local i32 @cli_lock_save(ptr %path_u8, ptr %lf) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %h = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_lock_hdr)
  %p0 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 0
  %p1 = getelementptr %struct.LmlLockFile, ptr %lf, i64 0, i32 1
  %arr = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %loop, label %finish
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %sep, label %item
sep:
  %sc = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %item
item:
  %i64 = zext i32 %i to i64
  %el = getelementptr %struct.LmlLockEntry, ptr %arr, i64 %i64
  %f0 = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 0
  %f1 = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 1
  %f2 = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 2
  %f3 = getelementptr %struct.LmlLockEntry, ptr %el, i64 0, i32 3
  %a1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind4)
  call void @emit_j_str(ptr %buf, ptr %f0)
  %a2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %a3 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_open)

  %b1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind6)
  call void @emit_j_str(ptr %buf, ptr @k_spec)
  %b2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  call void @emit_j_str(ptr %buf, ptr %f1)

  %c0 = load i8, ptr %f2, align 1
  %has_cm = icmp ne i8 %c0, 0
  br i1 %has_cm, label %emit_cm, label %chk_path
emit_cm:
  %cm1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  %cm2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind6)
  call void @emit_j_str(ptr %buf, ptr @k_commit)
  %cm3 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  call void @emit_j_str(ptr %buf, ptr %f2)
  br label %chk_path
chk_path:
  %p0c = load i8, ptr %f3, align 1
  %has_p = icmp ne i8 %p0c, 0
  br i1 %has_p, label %emit_p, label %close_el
emit_p:
  %pm1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  %pm2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind6)
  call void @emit_j_str(ptr %buf, ptr @k_path)
  %pm3 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  call void @emit_j_str(ptr %buf, ptr %f3)
  br label %close_el
close_el:
  %ce1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_nl)
  %ce2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind4)
  %ce3 = call i32 @lml_buf_push_u8(ptr %buf, i8 125)
  br label %next
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %end_nl
end_nl:
  %en1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_nl)
  br label %finish
finish:
  %ft = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_lock_ftr)
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %blen = load i32, ptr %lp, align 4
  %wr = call i32 @cli_write_file(ptr %path_u8, ptr %data, i32 %blen)
  call void @lml_buf_free(ptr %buf)
  ret i32 %wr
}

; ============================================================================
; Recursive Dependency Resolver (path:, github:, git:)
; ============================================================================

define dso_local void @cli_resolved_init(ptr %res) minsize optsize nounwind {
entry:
  %p0 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 0
  %p1 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %p2 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %p3 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %p4 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 4
  call void @cli_slist_init(ptr %p0)
  call void @cli_slist_init(ptr %p1)
  call void @cli_slist_init(ptr %p2)
  call void @cli_lock_init(ptr %p3)
  store i32 0, ptr %p4, align 4
  ret void
}

define dso_local void @cli_resolved_free(ptr %res) minsize optsize nounwind {
entry:
  %p0 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 0
  %p1 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %p2 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %p3 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  %p4 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 4
  call void @cli_slist_free(ptr %p0)
  call void @cli_slist_free(ptr %p1)
  call void @cli_slist_free(ptr %p2)
  call void @cli_lock_free(ptr %p3)
  store i32 0, ptr %p4, align 4
  ret void
}

; Splits "<base>[@<ref>][#<subpath>]" into url/base, ref (default "HEAD"), and subpath (default "").
; Respects URL authority userinfo (https://user:pass@host/...) and SCP user@host:repo (H7).
define dso_local void @cli_split_git_spec(ptr %body, ptr %out_base, i32 %base_cap, ptr %out_ref, i32 %ref_cap, ptr %out_sub, i32 %sub_cap) minsize optsize nounwind {
entry:
  %tmp = alloca [512 x i8], align 1
  %c0 = call i32 @lml_str_copy(ptr %tmp, i32 512, ptr %body)
  %r0 = call i32 @lml_str_copy(ptr %out_ref, i32 %ref_cap, ptr @s_head)
  store i8 0, ptr %out_sub, align 1
  br label %find_hash
find_hash:
  %i = phi i64 [ 0, %entry ], [ %i1, %fh_next ]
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
  %cs = call i32 @lml_str_copy(ptr %out_sub, i32 %sub_cap, ptr %sp)
  br label %find_min_at
fh_next:
  %i1 = add nuw i64 %i, 1
  br label %find_hash

find_min_at:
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
  %min_scp = select i1 %has_fc, i32 %fc_p1, i32 1
  br label %find_at_start

find_at_start:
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
  %cr = call i32 @lml_str_copy(ptr %out_ref, i32 %ref_cap, ptr %rp)
  br label %copy_base
copy_base:
  %cb = call i32 @lml_str_copy(ptr %out_base, i32 %base_cap, ptr %tmp)
  ret void
}

; Builds unique staging dir path: "<target_dir>.tmp.<pid>.<seq>"
define internal void @make_stage_dir(ptr %target_dir, ptr %out_stage, i32 %cap) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %pid = call i32 @cli_get_pid()
  %seq0 = load i32, ptr @g_stage_seq, align 4
  %seq1 = add i32 %seq0, 1
  store i32 %seq1, ptr @g_stage_seq, align 4
  %a1 = call i32 @lml_buf_push_cstr(ptr %buf, ptr %target_dir)
  %a2 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @s_tmp_dot)
  %a3 = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %pid)
  %a4 = call i32 @lml_buf_push_cstr(ptr %buf, ptr @s_dot)
  %a5 = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %seq1)
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %ds = load ptr, ptr %dp, align 8
  %cp = call i32 @lml_str_copy(ptr %out_stage, i32 %cap, ptr %ds)
  call void @lml_buf_free(ptr %buf)
  ret void
}

; Runs `git -C <cache_dir> rev-parse --verify --end-of-options <ref>^{commit}` via argv array.
; Writes validated 40/64-char hex commit into %out_sha. Returns 1 on success, 0 on failure.
define internal i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %ref_or_sha, ptr %out_sha, i32 %sha_cap) minsize optsize nounwind {
entry:
  %argv = alloca %struct.LmlStrList, align 8
  %ref_arg = alloca [256 x i8], align 1
  %cap = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  call void @cli_slist_init(ptr %argv)
  call void @lml_buf_init(ptr %cap)
  %c1 = call i32 @lml_str_copy(ptr %ref_arg, i32 256, ptr %ref_or_sha)
  %c2 = call i32 @lml_str_append(ptr %ref_arg, i32 256, ptr @ga_commit_sfx)
  %p0 = call i32 @cli_slist_push(ptr %argv, ptr %git_exe)
  %p1 = call i32 @cli_slist_push(ptr %argv, ptr @ga_C)
  %p2 = call i32 @cli_slist_push(ptr %argv, ptr %cache_dir)
  %p3 = call i32 @cli_slist_push(ptr %argv, ptr @ga_revp)
  %p4 = call i32 @cli_slist_push(ptr %argv, ptr @ga_verify)
  %p5 = call i32 @cli_slist_push(ptr %argv, ptr @ga_eoo)
  %p6 = call i32 @cli_slist_push(ptr %argv, ptr %ref_arg)
  %rp = call i32 @cli_run_argv(ptr %argv, ptr null, ptr %cap, ptr %ec)
  call void @cli_slist_free(ptr %argv)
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
  br i1 %is_v, label %copy_out, label %fail
copy_out:
  %cp = call i32 @lml_str_copy(ptr %out_sha, i32 %sha_cap, ptr %raw)
  call void @lml_buf_free(ptr %cap)
  ret i32 1
fail:
  call void @lml_buf_free(ptr %cap)
  ret i32 0
}

define internal i32 @resolve_git_dep(ptr %name, ptr %spec, ptr %url, ptr %ref, ptr %subpath, ptr %existing_lock, i32 %update_lock, ptr %out_root, i32 %root_cap, ptr %out_commit, i32 %commit_cap) minsize optsize nounwind {
entry:
  %prof = alloca [512 x i8], align 1
  %san = alloca [64 x i8], align 1
  %cache_key_buf = alloca %struct.LmlByteBuf, align 8
  %cache_base = alloca [768 x i8], align 1
  %store_base = alloca [768 x i8], align 1
  %cache_dir = alloca [1024 x i8], align 1
  %stage_dir = alloca [1024 x i8], align 1
  %store_dir = alloca [1024 x i8], align 1
  %pinned_cm = alloca [64 x i8], align 1
  %git_exe = alloca [512 x i8], align 1
  %gitdir_arg = alloca [1088 x i8], align 1
  %wt_arg = alloca [1088 x i8], align 1
  %argv = alloca %struct.LmlStrList, align 8
  %ec = alloca i32, align 4

  store i8 0, ptr %out_commit, align 1
  store i8 0, ptr %pinned_cm, align 1

  ; Strict C1 validation of URL and ref before anything touches git or filesystem
  %u_ok = call i32 @cli_validate_git_url(ptr %url)
  %r_ok = call i32 @cli_validate_git_ref(ptr %ref)
  %ur_ok = and i32 %u_ok, %r_ok
  %is_ur = icmp ne i32 %ur_ok, 0
  br i1 %is_ur, label %chk_sub_valid, label %err_bad_url
err_bad_url:
  call void @cli_err(ptr @e_bad_url)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @j_nl)
  ret i32 0

chk_sub_valid:
  %sub0_v = load i8, ptr %subpath, align 1
  %has_sub_v = icmp ne i8 %sub0_v, 0
  br i1 %has_sub_v, label %do_sub_valid, label %get_home
do_sub_valid:
  %sv_ok = call i32 @cli_is_safe_rel_subpath(ptr %subpath)
  %is_sv = icmp ne i32 %sv_ok, 0
  br i1 %is_sv, label %get_home, label %err_bad_sub
err_bad_sub:
  call void @cli_err(ptr @e_bad_path)
  call void @cli_err(ptr %subpath)
  call void @cli_err(ptr @j_nl)
  ret i32 0

get_home:
  %pn = call i32 @cli_get_home(ptr %prof, i32 512)
  %has_p = icmp sgt i32 %pn, 0
  br i1 %has_p, label %init_bases, label %fail
init_bases:
  call void @cli_path_join(ptr %prof, ptr @s_lml_cache_rel, ptr %cache_base, i32 768)
  call void @cli_path_join(ptr %prof, ptr @s_lml_store_rel, ptr %store_base, i32 768)
  br label %chk_lock

chk_lock:
  %use_lk = icmp eq i32 %update_lock, 0
  %has_lk = icmp ne ptr %existing_lock, null
  %try_lk = and i1 %use_lk, %has_lk
  br i1 %try_lk, label %find_lk, label %need_git
find_lk:
  %le = call ptr @cli_lock_find(ptr %existing_lock, ptr %name)
  %has_le = icmp ne ptr %le, null
  br i1 %has_le, label %chk_le, label %need_git
chk_le:
  %le_sp = getelementptr %struct.LmlLockEntry, ptr %le, i64 0, i32 1
  %le_cm = getelementptr %struct.LmlLockEntry, ptr %le, i64 0, i32 2
  %sp_eq = call i32 @lml_str_eq(ptr %le_sp, ptr %spec)
  %cm0 = load i8, ptr %le_cm, align 1
  %ok_sp = icmp ne i32 %sp_eq, 0
  %ok_cm = icmp ne i8 %cm0, 0
  %both_lk = and i1 %ok_sp, %ok_cm
  br i1 %both_lk, label %val_le_sha, label %need_git
val_le_sha:
  ; Reject non-hex commit in lml.lock (C3 commit path traversal prevention)
  %sha_v = call i32 @cli_is_valid_hex_sha(ptr %le_cm)
  %sha_ok = icmp ne i32 %sha_v, 0
  br i1 %sha_ok, label %save_pinned, label %err_bad_sha
err_bad_sha:
  call void @cli_err(ptr @e_bad_sha)
  call void @cli_err(ptr %le_cm)
  call void @cli_err(ptr @j_nl)
  ret i32 0
save_pinned:
  %cp_pin = call i32 @lml_str_copy(ptr %pinned_cm, i32 64, ptr %le_cm)
  call void @cli_path_join(ptr %store_base, ptr %pinned_cm, ptr %store_dir, i32 1024)
  %st_sym = call i32 @cli_is_symlink(ptr %store_dir)
  %not_sym = icmp eq i32 %st_sym, 0
  %st_ex = call i32 @cli_dir_exists(ptr %store_dir)
  %st_ok = icmp ne i32 %st_ex, 0
  %hit = and i1 %not_sym, %st_ok
  br i1 %hit, label %offline_hit, label %need_git
offline_hit:
  %oc1 = call i32 @lml_str_copy(ptr %out_commit, i32 %commit_cap, ptr %pinned_cm)
  br label %finish_root

need_git:
  %has_pinned = phi i32 [ 0, %chk_lock ], [ 0, %find_lk ], [ 0, %chk_le ], [ 1, %save_pinned ]
  %gf = call i32 @cli_find_tool(ptr @s_git_tool, ptr %git_exe, i32 512)
  %has_g = icmp ne i32 %gf, 0
  br i1 %has_g, label %prep_cache, label %err_nogit
err_nogit:
  call void @cli_err(ptr @e_no_git)
  call void @cli_err(ptr %name)
  call void @cli_err(ptr @j_nl)
  ret i32 0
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
  %ckdp = getelementptr %struct.LmlByteBuf, ptr %cache_key_buf, i64 0, i32 0
  %ck_str = load ptr, ptr %ckdp, align 8
  %mkc = call i32 @cli_mkdir_p(ptr %cache_base)
  call void @cli_path_join(ptr %cache_base, ptr %ck_str, ptr %cache_dir, i32 1024)
  call void @lml_buf_free(ptr %cache_key_buf)

  %cex = call i32 @cli_dir_exists(ptr %cache_dir)
  %has_cache = icmp ne i32 %cex, 0
  br i1 %has_cache, label %chk_pinned_in_cache, label %do_clone

chk_pinned_in_cache:
  ; If pinned commit already exists in local bare cache, skip network fetch!
  %is_pin0 = icmp ne i32 %has_pinned, 0
  br i1 %is_pin0, label %try_pin_local, label %do_fetch
try_pin_local:
  %loc_ok = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %pinned_cm, ptr %out_commit, i32 %commit_cap)
  %loc_hit = icmp ne i32 %loc_ok, 0
  br i1 %loc_hit, label %have_sha, label %do_fetch

do_clone:
  ; H6: atomic staging clone into <cache_dir>.tmp.<pid>.<seq> -> rename
  call void @make_stage_dir(ptr %cache_dir, ptr %stage_dir, i32 1024)
  %rm_st0 = call i32 @cli_remove_dir_recursive(ptr %stage_dir)
  call void @cli_slist_init(ptr %argv)
  %cl0 = call i32 @cli_slist_push(ptr %argv, ptr %git_exe)
  %cl1 = call i32 @cli_slist_push(ptr %argv, ptr @ga_clone)
  %cl2 = call i32 @cli_slist_push(ptr %argv, ptr @ga_bare)
  %cl3 = call i32 @cli_slist_push(ptr %argv, ptr @ga_c)
  %cl4 = call i32 @cli_slist_push(ptr %argv, ptr @ga_no_ext)
  %cl5 = call i32 @cli_slist_push(ptr %argv, ptr @ga_dashdash)
  %cl6 = call i32 @cli_slist_push(ptr %argv, ptr %url)
  %cl7 = call i32 @cli_slist_push(ptr %argv, ptr %stage_dir)
  %rp_cl = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @cli_slist_free(ptr %argv)
  %ec_cl = load i32, ptr %ec, align 4
  %cl_ok1 = icmp ne i32 %rp_cl, 0
  %cl_ok2 = icmp eq i32 %ec_cl, 0
  %cl_ok = and i1 %cl_ok1, %cl_ok2
  br i1 %cl_ok, label %promote_cache, label %clone_fail
clone_fail:
  %rm_clf = call i32 @cli_remove_dir_recursive(ptr %stage_dir)
  br label %err_git
promote_cache:
  %mv_c = call i32 @cli_move_dir_atomic(ptr %stage_dir, ptr %cache_dir)
  %mv_c_ok = icmp ne i32 %mv_c, 0
  br i1 %mv_c_ok, label %resolve_sha, label %chk_cache_race
chk_cache_race:
  %rm_cr = call i32 @cli_remove_dir_recursive(ptr %stage_dir)
  %cex2 = call i32 @cli_dir_exists(ptr %cache_dir)
  %race_ok = icmp ne i32 %cex2, 0
  br i1 %race_ok, label %resolve_sha, label %err_git

do_fetch:
  call void @cli_slist_init(ptr %argv)
  %ft0 = call i32 @cli_slist_push(ptr %argv, ptr %git_exe)
  %ft1 = call i32 @cli_slist_push(ptr %argv, ptr @ga_C)
  %ft2 = call i32 @cli_slist_push(ptr %argv, ptr %cache_dir)
  %ft3 = call i32 @cli_slist_push(ptr %argv, ptr @ga_c)
  %ft4 = call i32 @cli_slist_push(ptr %argv, ptr @ga_no_ext)
  %ft5 = call i32 @cli_slist_push(ptr %argv, ptr @ga_fetch)
  %ft6 = call i32 @cli_slist_push(ptr %argv, ptr @ga_origin)
  %ft7 = call i32 @cli_slist_push(ptr %argv, ptr @ga_ref_heads)
  %ft8 = call i32 @cli_slist_push(ptr %argv, ptr @ga_ref_tags)
  %ft9 = call i32 @cli_slist_push(ptr %argv, ptr @ga_q)
  %rp_ft = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @cli_slist_free(ptr %argv)
  %ec_ft = load i32, ptr %ec, align 4
  %ft_ok1 = icmp ne i32 %rp_ft, 0
  %ft_ok2 = icmp eq i32 %ec_ft, 0
  %ft_ok = and i1 %ft_ok1, %ft_ok2
  br i1 %ft_ok, label %resolve_sha, label %err_git

resolve_sha:
  ; C3: When update_lock == 0 and lockfile had a valid pinned commit, NEVER re-resolve %ref!
  %is_pin = icmp ne i32 %has_pinned, 0
  br i1 %is_pin, label %verify_pinned, label %revparse_ref
verify_pinned:
  %vp1 = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %pinned_cm, ptr %out_commit, i32 %commit_cap)
  %vp1_ok = icmp ne i32 %vp1, 0
  br i1 %vp1_ok, label %have_sha, label %fetch_exact_pin
fetch_exact_pin:
  ; Fallback: try fetching the exact commit SHA directly from origin
  call void @cli_slist_init(ptr %argv)
  %fp0 = call i32 @cli_slist_push(ptr %argv, ptr %git_exe)
  %fp1 = call i32 @cli_slist_push(ptr %argv, ptr @ga_C)
  %fp2 = call i32 @cli_slist_push(ptr %argv, ptr %cache_dir)
  %fp3 = call i32 @cli_slist_push(ptr %argv, ptr @ga_c)
  %fp4 = call i32 @cli_slist_push(ptr %argv, ptr @ga_no_ext)
  %fp5 = call i32 @cli_slist_push(ptr %argv, ptr @ga_fetch)
  %fp6 = call i32 @cli_slist_push(ptr %argv, ptr @ga_origin)
  %fp7 = call i32 @cli_slist_push(ptr %argv, ptr %pinned_cm)
  %fp8 = call i32 @cli_slist_push(ptr %argv, ptr @ga_q)
  %rp_fp = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @cli_slist_free(ptr %argv)
  %vp2 = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %pinned_cm, ptr %out_commit, i32 %commit_cap)
  %vp2_ok = icmp ne i32 %vp2, 0
  br i1 %vp2_ok, label %have_sha, label %err_git
revparse_ref:
  %rv = call i32 @git_rev_parse_commit(ptr %git_exe, ptr %cache_dir, ptr %ref, ptr %out_commit, i32 %commit_cap)
  %rv_ok = icmp ne i32 %rv, 0
  br i1 %rv_ok, label %have_sha, label %err_git

have_sha:
  %mks_base = call i32 @cli_mkdir_p(ptr %store_base)
  call void @cli_path_join(ptr %store_base, ptr %out_commit, ptr %store_dir, i32 1024)
  %sex = call i32 @cli_dir_exists(ptr %store_dir)
  %has_st = icmp ne i32 %sex, 0
  br i1 %has_st, label %finish_root, label %do_checkout

do_checkout:
  ; H6: atomic checkout into staging temp dir -> rename to final store_dir
  call void @make_stage_dir(ptr %store_dir, ptr %stage_dir, i32 1024)
  %rm_s0 = call i32 @cli_remove_dir_recursive(ptr %stage_dir)
  %mk = call i32 @cli_mkdir_p(ptr %stage_dir)
  %mk_ok = icmp ne i32 %mk, 0
  br i1 %mk_ok, label %run_co, label %err_git
run_co:
  %g1 = call i32 @lml_str_copy(ptr %gitdir_arg, i32 1088, ptr @ga_gitdir_pfx)
  %g2 = call i32 @lml_str_append(ptr %gitdir_arg, i32 1088, ptr %cache_dir)
  %w1 = call i32 @lml_str_copy(ptr %wt_arg, i32 1088, ptr @ga_wt_pfx)
  %w2 = call i32 @lml_str_append(ptr %wt_arg, i32 1088, ptr %stage_dir)
  call void @cli_slist_init(ptr %argv)
  %k0 = call i32 @cli_slist_push(ptr %argv, ptr %git_exe)
  %k1 = call i32 @cli_slist_push(ptr %argv, ptr %gitdir_arg)
  %k2 = call i32 @cli_slist_push(ptr %argv, ptr %wt_arg)
  %k3 = call i32 @cli_slist_push(ptr %argv, ptr @ga_checkout)
  %k4 = call i32 @cli_slist_push(ptr %argv, ptr @ga_f)
  %k5 = call i32 @cli_slist_push(ptr %argv, ptr @ga_q)
  %k6 = call i32 @cli_slist_push(ptr %argv, ptr %out_commit)
  %k7 = call i32 @cli_slist_push(ptr %argv, ptr @ga_dashdash)
  %rp2 = call i32 @cli_run_argv(ptr %argv, ptr null, ptr null, ptr %ec)
  call void @cli_slist_free(ptr %argv)
  %ec2 = load i32, ptr %ec, align 4
  %ok_r2 = icmp ne i32 %rp2, 0
  %ok_e2 = icmp eq i32 %ec2, 0
  %ok_co = and i1 %ok_r2, %ok_e2
  br i1 %ok_co, label %promote_store, label %co_fail
co_fail:
  %rm_cf = call i32 @cli_remove_dir_recursive(ptr %stage_dir)
  br label %err_git
promote_store:
  %mv_s = call i32 @cli_move_dir_atomic(ptr %stage_dir, ptr %store_dir)
  %mv_s_ok = icmp ne i32 %mv_s, 0
  br i1 %mv_s_ok, label %finish_root, label %chk_store_race
chk_store_race:
  %rm_sr = call i32 @cli_remove_dir_recursive(ptr %stage_dir)
  %sex2 = call i32 @cli_dir_exists(ptr %store_dir)
  %sr_ok = icmp ne i32 %sex2, 0
  br i1 %sr_ok, label %finish_root, label %err_git

finish_root:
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
  ret i32 0
copy_st:
  %cs_r = call i32 @lml_str_copy(ptr %out_root, i32 %root_cap, ptr %store_dir)
  br label %ret1
ret1:
  ret i32 1
err_git:
  call void @cli_err(ptr @e_git_fail)
  call void @cli_err(ptr %url)
  call void @cli_err(ptr @j_nl)
  br label %fail
fail:
  ret i32 0
}

define dso_local i32 @cli_pkg_supports_target(ptr %pkg_m, ptr %target_os, ptr %target_arch) minsize optsize nounwind {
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
  %h1 = call i32 @cli_slist_contains(ptr %pl_p, ptr %target_os, i32 1)
  %ok1 = icmp ne i32 %h1, 0
  br i1 %ok1, label %ret1, label %chk_pair
chk_pair:
  %has_ar = icmp ne ptr %target_arch, null
  br i1 %has_ar, label %do_pair, label %ret0
do_pair:
  %c1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %c2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %c3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %target_arch)
  %h2 = call i32 @cli_slist_contains(ptr %pl_p, ptr %pair, i32 1)
  %ok2 = icmp ne i32 %h2, 0
  br i1 %ok2, label %ret1, label %chk_short
chk_short:
  %sh = call ptr @arch_short_alias(ptr %target_arch)
  %has_sh = icmp ne ptr %sh, null
  br i1 %has_sh, label %do_short, label %ret0
do_short:
  %cs1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %cs2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %cs3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %sh)
  %h3 = call i32 @cli_slist_contains(ptr %pl_p, ptr %pair, i32 1)
  %ok3 = icmp ne i32 %h3, 0
  br i1 %ok3, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Merges library flags from %src_libs into %dst_libs.
; On macOS, deduplicates adjacent ("-framework", "<Name>") pairs as a unit so multi-framework
; manifests never lose subsequent "-framework" flags.
; Case-insensitive dedup is used ONLY on Windows; Linux/macOS stay case-sensitive.
define internal void @merge_libs_into(ptr %src_libs, ptr %dst_libs, ptr %target_os) minsize optsize nounwind {
entry:
  %has_tos = icmp ne ptr %target_os, null
  br i1 %has_tos, label %chk_os, label %set_flags0
chk_os:
  %iw = call i32 @lml_str_eq_icase(ptr %target_os, ptr @s_win_os)
  %im = call i32 @lml_str_eq_icase(ptr %target_os, ptr @s_mac_os)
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
  %slp = getelementptr %struct.LmlStrList, ptr %src_libs, i64 0, i32 1
  %slen = load i32, ptr %slp, align 4
  %dlp = getelementptr %struct.LmlStrList, ptr %dst_libs, i64 0, i32 1
  br label %loop
loop:
  %i = phi i32 [ 0, %prep ], [ %i_next, %step ]
  %done = icmp sge i32 %i, %slen
  br i1 %done, label %ret_void, label %rd
rd:
  %item = call ptr @cli_slist_get(ptr %src_libs, i32 %i)
  %ip1 = add i32 %i, 1
  %has_next = icmp slt i32 %ip1, %slen
  %try_fw = and i1 %is_mac_b, %has_next
  br i1 %try_fw, label %chk_fw, label %push_single
chk_fw:
  %efw = call i32 @lml_str_eq(ptr %item, ptr @s_framework)
  %is_fw = icmp ne i32 %efw, 0
  br i1 %is_fw, label %do_fw_pair, label %push_single
do_fw_pair:
  %fw_name = call ptr @cli_slist_get(ptr %src_libs, i32 %ip1)
  %dlen = load i32, ptr %dlp, align 4
  %dlim = sub i32 %dlen, 1
  br label %fw_scan
fw_scan:
  %j = phi i32 [ 0, %do_fw_pair ], [ %j1, %fw_next ]
  %fend = icmp sge i32 %j, %dlim
  br i1 %fend, label %fw_push, label %fw_chk
fw_chk:
  %dj = call ptr @cli_slist_get(ptr %dst_libs, i32 %j)
  %e_dj = call i32 @lml_str_eq(ptr %dj, ptr @s_framework)
  %b_dj = icmp ne i32 %e_dj, 0
  br i1 %b_dj, label %fw_chk2, label %fw_next
fw_chk2:
  %jp1 = add i32 %j, 1
  %dj1 = call ptr @cli_slist_get(ptr %dst_libs, i32 %jp1)
  %e_nm = call i32 @lml_str_eq(ptr %dj1, ptr %fw_name)
  %b_nm = icmp ne i32 %e_nm, 0
  br i1 %b_nm, label %fw_done, label %fw_next
fw_next:
  %j1 = add i32 %j, 1
  br label %fw_scan
fw_push:
  %pf1 = call i32 @cli_slist_push(ptr %dst_libs, ptr %item)
  %pf2 = call i32 @cli_slist_push(ptr %dst_libs, ptr %fw_name)
  br label %fw_done
fw_done:
  %i_fw = add i32 %i, 2
  br label %step
push_single:
  %ps = call i32 @cli_slist_push_unique(ptr %dst_libs, ptr %item, i32 %lib_ic)
  br label %step
step:
  %i_next = phi i32 [ %i_fw, %fw_done ], [ %ip1, %push_single ]
  br label %loop
ret_void:
  ret void
}

; Finds index of %name in LmlStrList %list (exact match), or -1 if absent.
define internal i32 @slist_find_idx(ptr %list, ptr %name) minsize optsize nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 1
  %len = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %loop, label %ret_neg
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %cur = call ptr @cli_slist_get(ptr %list, i32 %i)
  %eq = call i32 @lml_str_eq(ptr %cur, ptr %name)
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %found, label %next
found:
  ret i32 %i
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %ret_neg
ret_neg:
  ret i32 -1
}

define internal i32 @resolve_one_dep(ptr %decl_dir, ptr %dep_name, ptr %spec, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res) minsize optsize nounwind {
entry:
  %pkg_root = alloca [1024 x i8], align 1
  %pkg_man_path = alloca [1024 x i8], align 1
  %commit = alloca [64 x i8], align 1
  %git_base = alloca [512 x i8], align 1
  %git_url = alloca [512 x i8], align 1
  %git_ref = alloca [128 x i8], align 1
  %git_sub = alloca [256 x i8], align 1
  %src_full = alloca [1024 x i8], align 1
  %pkg_m = alloca %struct.LmlManifest, align 8

  ; Fast path if already resolved with identical raw spec (NEVER for path:, since relative
  ; path: specs depend on declaring manifest's directory and must compare canonical pkg_root!)
  %is_p0 = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_path)
  %bp0 = icmp ne i32 %is_p0, 0
  %names_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 0
  %seen_idx = call i32 @slist_find_idx(ptr %names_p, ptr %dep_name)
  %is_seen = icmp sge i32 %seen_idx, 0
  %not_p0 = xor i1 %bp0, true
  %can_fast = and i1 %is_seen, %not_p0
  br i1 %can_fast, label %chk_fast_spec, label %parse_spec
chk_fast_spec:
  %out_lk_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 3
  %prev_le = call ptr @cli_lock_find(ptr %out_lk_p, ptr %dep_name)
  %has_ple = icmp ne ptr %prev_le, null
  br i1 %has_ple, label %cmp_fast_spec, label %parse_spec
cmp_fast_spec:
  %ple_sp = getelementptr %struct.LmlLockEntry, ptr %prev_le, i64 0, i32 1
  %same_raw = call i32 @lml_str_eq(ptr %ple_sp, ptr %spec)
  %is_same_raw = icmp ne i32 %same_raw, 0
  br i1 %is_same_raw, label %ret1, label %parse_spec

parse_spec:
  store i8 0, ptr %commit, align 1
  br i1 %bp0, label %do_path, label %chk_gh
do_path:
  %rel0 = getelementptr i8, ptr %spec, i64 5
  call void @cli_path_join(ptr %decl_dir, ptr %rel0, ptr %pkg_root, i32 1024)
  br label %after_resolve
chk_gh:
  %is_gh = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_gh)
  %b_gh = icmp ne i32 %is_gh, 0
  br i1 %b_gh, label %do_gh, label %chk_git
do_gh:
  %gh_body = getelementptr i8, ptr %spec, i64 7
  call void @cli_split_git_spec(ptr %gh_body, ptr %git_base, i32 512, ptr %git_ref, i32 128, ptr %git_sub, i32 256)
  %gh_ok = call i32 @cli_validate_github_base(ptr %git_base)
  %is_gh_ok = icmp ne i32 %gh_ok, 0
  br i1 %is_gh_ok, label %gh_build_url, label %err_spec
gh_build_url:
  %u1 = call i32 @lml_str_copy(ptr %git_url, i32 512, ptr @s_gh_url)
  %u2 = call i32 @lml_str_append(ptr %git_url, i32 512, ptr %git_base)
  %u3 = call i32 @lml_str_append(ptr %git_url, i32 512, ptr @s_dot_git)
  %rg1 = call i32 @resolve_git_dep(ptr %dep_name, ptr %spec, ptr %git_url, ptr %git_ref, ptr %git_sub, ptr %existing_lock, i32 %update_lock, ptr %pkg_root, i32 1024, ptr %commit, i32 64)
  %ok_g1 = icmp ne i32 %rg1, 0
  br i1 %ok_g1, label %after_resolve, label %ret0
chk_git:
  %is_git = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_git)
  %b_git = icmp ne i32 %is_git, 0
  br i1 %b_git, label %do_git, label %err_spec
do_git:
  %git_body = getelementptr i8, ptr %spec, i64 4
  call void @cli_split_git_spec(ptr %git_body, ptr %git_url, i32 512, ptr %git_ref, i32 128, ptr %git_sub, i32 256)
  %rg2 = call i32 @resolve_git_dep(ptr %dep_name, ptr %spec, ptr %git_url, ptr %git_ref, ptr %git_sub, ptr %existing_lock, i32 %update_lock, ptr %pkg_root, i32 1024, ptr %commit, i32 64)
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
  ; M7: If already seen, compare canonical resolved pkg_root (allows monorepo github: + path:../ sibling)
  br i1 %is_seen, label %chk_conflict, label %load_pkg
chk_conflict:
  %prev_root = call ptr @cli_slist_get(ptr %seen_keys, i32 %seen_idx)
  %ic_k = call i32 @cli_is_case_insensitive_fs()
  %do_ic = icmp ne i32 %ic_k, 0
  br i1 %do_ic, label %cmp_k_ic, label %cmp_k_cs
cmp_k_ic:
  %keq1 = call i32 @lml_str_eq_icase(ptr %prev_root, ptr %pkg_root)
  br label %eval_conflict
cmp_k_cs:
  %keq2 = call i32 @lml_str_eq(ptr %prev_root, ptr %pkg_root)
  br label %eval_conflict
eval_conflict:
  %keq = phi i32 [ %keq1, %cmp_k_ic ], [ %keq2, %cmp_k_cs ]
  %same_root = icmp ne i32 %keq, 0
  br i1 %same_root, label %ret1, label %err_conflict
err_conflict:
  call void @cli_err(ptr @e_conflict)
  call void @cli_err(ptr %dep_name)
  call void @cli_err(ptr @j_nl)
  ret i32 0

load_pkg:
  call void @cli_path_join(ptr %pkg_root, ptr @s_pkg_json, ptr %pkg_man_path, i32 1024)
  %ex1 = call i32 @cli_file_exists(ptr %pkg_man_path)
  %ok1 = icmp ne i32 %ex1, 0
  br i1 %ok1, label %do_load, label %try_lml_json
try_lml_json:
  call void @cli_path_join(ptr %pkg_root, ptr @s_lml_json, ptr %pkg_man_path, i32 1024)
  %ex2 = call i32 @cli_file_exists(ptr %pkg_man_path)
  %ok2 = icmp ne i32 %ex2, 0
  br i1 %ok2, label %do_load, label %err_nopkg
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
  %ps_n = call i32 @cli_slist_push(ptr %names_p, ptr %dep_name)
  %ps_k = call i32 @cli_slist_push(ptr %seen_keys, ptr %pkg_root)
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
  %rok = call i32 @resolve_one_dep(ptr %pkg_root, ptr %dn, ptr %ds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res)
  %rbad = icmp eq i32 %rok, 0
  br i1 %rbad, label %fail_pkg, label %dep_next
dep_next:
  %di1 = add i32 %di, 1
  %dmore = icmp slt i32 %di1, %dlen
  br i1 %dmore, label %dep_loop, label %collect_srcs

collect_srcs:
  %ic_fs = call i32 @cli_is_case_insensitive_fs()
  %src_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 8
  %slp = getelementptr %struct.LmlStrList, ptr %src_p, i64 0, i32 1
  %slen = load i32, ptr %slp, align 4
  %res_srcs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 1
  %has_s = icmp sgt i32 %slen, 0
  br i1 %has_s, label %src_loop, label %collect_libs
src_loop:
  %si = phi i32 [ 0, %collect_srcs ], [ %si1, %src_next ]
  %srel = call ptr @cli_slist_get(ptr %src_p, i32 %si)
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
  %ps_s = call i32 @cli_slist_push_unique(ptr %res_srcs, ptr %src_full, i32 %ic_fs)
  br label %src_next
src_next:
  %si1 = add i32 %si, 1
  %smore = icmp slt i32 %si1, %slen
  br i1 %smore, label %src_loop, label %collect_libs

collect_libs:
  %lib_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 11
  %res_libs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 2
  call void @merge_libs_into(ptr %lib_p, ptr %res_libs, ptr %target_os)
  %has_tos = icmp ne ptr %target_os, null
  br i1 %has_tos, label %chk_win_t, label %save_lock
chk_win_t:
  %iw = call i32 @lml_str_eq_icase(ptr %target_os, ptr @s_win_os)
  %is_wt = icmp ne i32 %iw, 0
  br i1 %is_wt, label %do_wlibs_c, label %save_lock
do_wlibs_c:
  %wlib_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 21
  call void @merge_libs_into(ptr %wlib_p, ptr %res_libs, ptr %target_os)
  br label %save_lock

save_lock:
  %lk_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 3
  %empty_p = getelementptr [2 x i8], ptr @j_nl, i64 0, i64 1
  %up = call i32 @cli_lock_upsert(ptr %lk_p, ptr %dep_name, ptr %spec, ptr %commit, ptr %empty_p)
  call void @cli_manifest_free(ptr %pkg_m)
  ret i32 1
fail_pkg:
  call void @cli_manifest_free(ptr %pkg_m)
  br label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define dso_local i32 @cli_resolve_all(ptr %project_dir, ptr %manifest, ptr %target_os, ptr %target_arch, i32 %include_dev, i32 %update_lock, ptr %out_res) minsize optsize nounwind {
entry:
  %lock_path = alloca [1024 x i8], align 1
  %existing_lock = alloca %struct.LmlLockFile, align 8
  %seen_keys = alloca %struct.LmlStrList, align 8
  call void @cli_resolved_init(ptr %out_res)
  call void @cli_lock_init(ptr %existing_lock)
  call void @cli_slist_init(ptr %seen_keys)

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
  call void @cli_path_join(ptr %project_dir, ptr @s_lock_json, ptr %lock_path, i32 1024)
  %ex = call i32 @cli_file_exists(ptr %lock_path)
  %has_lk = icmp ne i32 %ex, 0
  br i1 %has_lk, label %load_lk, label %do_deps
load_lk:
  %ll = call i32 @cli_lock_load(ptr %lock_path, ptr %existing_lock)
  br label %do_deps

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
  %ok = call i32 @resolve_one_dep(ptr %project_dir, ptr %dn, ptr %ds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res)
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
  %ok2 = call i32 @resolve_one_dep(ptr %project_dir, ptr %ddn, ptr %dds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %seen_keys, ptr %out_res)
  %bad2 = icmp eq i32 %ok2, 0
  br i1 %bad2, label %fail, label %ddnext
ddnext:
  %j1 = add i32 %j, 1
  %more2 = icmp slt i32 %j1, %ddlen
  br i1 %more2, label %ddloop, label %add_own_libs

add_own_libs:
  %mlib_p = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 11
  %res_libs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 2
  call void @merge_libs_into(ptr %mlib_p, ptr %res_libs, ptr %target_os)
  %has_tos = icmp ne ptr %target_os, null
  br i1 %has_tos, label %chk_own_win, label %done_ok
chk_own_win:
  %ow = call i32 @lml_str_eq_icase(ptr %target_os, ptr @s_win_os)
  %is_ow = icmp ne i32 %ow, 0
  br i1 %is_ow, label %do_own_wlibs, label %done_ok
do_own_wlibs:
  %mwlib_p = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 21
  call void @merge_libs_into(ptr %mwlib_p, ptr %res_libs, ptr %target_os)
  br label %done_ok

done_ok:
  call void @cli_slist_free(ptr %seen_keys)
  call void @cli_lock_free(ptr %existing_lock)
  ret i32 1
fail:
  call void @cli_slist_free(ptr %seen_keys)
  call void @cli_lock_free(ptr %existing_lock)
  call void @cli_resolved_free(ptr %out_res)
  ret i32 0
}
