; cli/manifest_lock.ll -- Manifest (lml.json / lml-pkg.json), lockfile (lml.lock),
; and target-aware recursive dependency resolver (path:, github:, git:) using lml/json.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlJsonCursor = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; Dependency key/spec pair (640 bytes)
%struct.LmlDep = type { [128 x i8], [512 x i8] }

; Project or package manifest (1008 bytes)
; 0: name, 1: version, 2: entry, 3: subsystem, 4: rc, 5: out,
; 6: allow_crt, 7: is_pkg,
; 8: sources, 9: test_sources, 10: test_exclude, 11: libs (winLibs/libs),
; 12: deps, 13: dep_len, 14: dep_cap,
; 15: dev_deps, 16: dev_dep_len, 17: dev_dep_cap,
; 18: platforms, 19: opt_level, 20: cpu
%struct.LmlManifest = type {
  [128 x i8], [64 x i8], [64 x i8], [32 x i8], [260 x i8], [260 x i8],
  i32, i32,
  %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList,
  ptr, i32, i32,
  ptr, i32, i32,
  %struct.LmlStrList,
  [16 x i8], [64 x i8]
}

; Lockfile entry (1216 bytes): 0: name, 1: spec, 2: commit, 3: path
%struct.LmlLockEntry = type { [128 x i8], [512 x i8], [64 x i8], [512 x i8] }
%struct.LmlLockFile = type { ptr, i32, i32 }

; Resolved dependency graph output
; 0: pkg_names, 1: sources, 2: win_libs, 3: lock
%struct.LmlResolved = type { %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList, %struct.LmlLockFile }

; lml/core & lml/json imports
declare ptr @memset(ptr, i32, i64)
declare ptr @memmove(ptr, ptr, i64)
declare ptr @lml_realloc(ptr, i64)
declare void @lml_free(ptr)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_u8(ptr, i8)
declare i32 @lml_buf_push_cstr(ptr, ptr)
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
declare void @cli_out(ptr)
declare void @cli_err(ptr)
declare ptr @cli_host_os()
declare i32 @cli_is_case_insensitive_fs()
declare i32 @cli_get_home(ptr, i32)
declare void @cli_path_join(ptr, ptr, ptr, i32)
declare void @cli_path_sanitize_id(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_dir_exists(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_run_proc(ptr, ptr, ptr, ptr)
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

; Spec prefixes & paths
@s_pfx_path = private unnamed_addr constant [6 x i8] c"path:\00", align 1
@s_pfx_gh = private unnamed_addr constant [8 x i8] c"github:\00", align 1
@s_pfx_git = private unnamed_addr constant [5 x i8] c"git:\00", align 1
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
@s_dash = private unnamed_addr constant [2 x i8] c"-\00", align 1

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

; Git command fragments
@g_clone = private unnamed_addr constant [15 x i8] c" clone --bare \00", align 1
@g_fetch = private unnamed_addr constant [5 x i8] c" -C \00", align 1
@g_fetch2 = private unnamed_addr constant [69 x i8] c" fetch origin +refs/heads/*:refs/heads/* +refs/tags/*:refs/tags/* -q\00", align 1
@g_revp = private unnamed_addr constant [12 x i8] c" rev-parse \00", align 1
@g_commit_sfx = private unnamed_addr constant [10 x i8] c"^{commit}\00", align 1
@g_gitdir = private unnamed_addr constant [13 x i8] c" --git-dir=\22\00", align 1
@g_worktree = private unnamed_addr constant [16 x i8] c"\22 --work-tree=\22\00", align 1
@g_checkout = private unnamed_addr constant [19 x i8] c"\22 checkout -f -q \22\00", align 1

; Error / status messages
@e_no_pkg = private unnamed_addr constant [32 x i8] c"lml: missing package manifest: \00", align 1
@e_bad_spec = private unnamed_addr constant [31 x i8] c"lml: unsupported dep spec for \00", align 1
@e_no_git = private unnamed_addr constant [41 x i8] c"lml: git not found in PATH for git dep: \00", align 1
@e_git_fail = private unnamed_addr constant [26 x i8] c"lml: git command failed: \00", align 1
@e_bad_plat1 = private unnamed_addr constant [14 x i8] c"lml: package \00", align 1
@e_bad_plat2 = private unnamed_addr constant [26 x i8] c" does not support target \00", align 1
@m_fetching = private unnamed_addr constant [15 x i8] c"  [git] fetch \00", align 1
@s_colon_sp = private unnamed_addr constant [3 x i8] c": \00", align 1

; ============================================================================
; Manifest Lifecycle & Dependency Mutators
; ============================================================================

define dso_local void @cli_manifest_init(ptr %m) minsize optsize nounwind {
entry:
  %z = call ptr @memset(ptr %m, i32 0, i64 1008)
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
  call void @cli_slist_free(ptr %p8)
  call void @cli_slist_free(ptr %p9)
  call void @cli_slist_free(ptr %p10)
  call void @cli_slist_free(ptr %p11)
  call void @cli_slist_free(ptr %p18)
  %d1 = load ptr, ptr %p12, align 8
  %d2 = load ptr, ptr %p15, align 8
  call void @lml_free(ptr %d1)
  call void @lml_free(ptr %d2)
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

; Checks if key matches target_os (e.g. "linux") or "<target_os>-<target_arch>" (e.g. "linux-x86_64").
define internal i32 @target_key_matches(ptr %key, ptr %target_os, ptr %target_arch) minsize optsize nounwind {
entry:
  %pair = alloca [64 x i8], align 1
  %has_os = icmp ne ptr %target_os, null
  br i1 %has_os, label %chk_os, label %ret0
chk_os:
  %e1 = call i32 @lml_str_eq_icase(ptr %key, ptr %target_os)
  %m1 = icmp ne i32 %e1, 0
  br i1 %m1, label %ret1, label %chk_arch
chk_arch:
  %has_ar = icmp ne ptr %target_arch, null
  br i1 %has_ar, label %build_pair, label %ret0
build_pair:
  %c1 = call i32 @lml_str_copy(ptr %pair, i32 64, ptr %target_os)
  %c2 = call i32 @lml_str_append(ptr %pair, i32 64, ptr @s_dash)
  %c3 = call i32 @lml_str_append(ptr %pair, i32 64, ptr %target_arch)
  %e2 = call i32 @lml_str_eq_icase(ptr %key, ptr %pair)
  %m2 = icmp ne i32 %e2, 0
  br i1 %m2, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define internal i32 @parse_targets_object(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch) minsize optsize nounwind {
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
  %mt = call i32 @target_key_matches(ptr %tkey, ptr %target_os, ptr %target_arch)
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
chk_wlibs:
  %m_wlib = call i32 @lml_str_eq(ptr %key, ptr @k_win_libs)
  %is_wlib = icmp ne i32 %m_wlib, 0
  br i1 %is_wlib, label %chk_wlibs_os, label %chk_plats
chk_wlibs_os:
  %no_os = icmp eq ptr %target_os, null
  br i1 %no_os, label %do_libs, label %chk_wlibs_win
chk_wlibs_win:
  %is_wos_i = call i32 @lml_str_eq_icase(ptr %target_os, ptr @s_win_os)
  %is_wos = icmp ne i32 %is_wos_i, 0
  br i1 %is_wos, label %do_libs, label %do_skip
do_libs:
  %f11 = getelementptr %struct.LmlManifest, ptr %out_m, i64 0, i32 11
  %r11 = call i32 @parse_string_array(ptr %jc, ptr %f11)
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
  %rtg = call i32 @parse_targets_object(ptr %jc, ptr %out_m, ptr %target_os, ptr %target_arch)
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
  %rs = call i32 @lml_json_skip_value(ptr %jc, i32 0)
  br label %after_val
after_val:
  %vok = phi i32 [ %r0, %do_name ], [ %r1, %do_ver ], [ %r2, %do_ent ], [ %r3, %do_sub ],
                 [ %r4, %do_rc ], [ %r5, %do_out ], [ %r19, %do_opt ], [ %r20, %do_cpu ],
                 [ %r6, %do_crt ], [ %r8, %do_src ],
                 [ %r9, %do_tsrc ], [ %r10, %do_texc ], [ %r11, %do_libs ], [ %r18, %do_plats ],
                 [ %rtg, %do_tgts ], [ %r12, %do_deps ], [ %r15, %do_ddeps ], [ %rs, %do_skip ]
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
  ret i32 %ok_e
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
; Manifest Pretty-Printer (lml.json)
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
  %fv = load i32, ptr %first, align 4
  %isf = icmp ne i32 %fv, 0
  br i1 %isf, label %ac_body, label %ac_cm
ac_cm:
  %acm = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_comma_nl)
  br label %ac_body
ac_body:
  store i32 0, ptr %first, align 4
  %ai = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_ind2)
  call void @emit_j_str(ptr %buf, ptr @k_allow_crt)
  %acl = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_colon)
  %at = call i32 @lml_buf_push_cstr(ptr %buf, ptr @j_true)
  br label %after_ac
after_ac:
  %f18 = getelementptr %struct.LmlManifest, ptr %m, i64 0, i32 18
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_platforms, ptr %f18)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_sources, ptr %f8)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_test_sources, ptr %f9)
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr @k_test_exclude, ptr %f10)
  %hos = call ptr @cli_host_os()
  %is_wos_i = call i32 @lml_str_eq_icase(ptr %hos, ptr @s_win_os)
  %is_wos = icmp ne i32 %is_wos_i, 0
  %lib_k = select i1 %is_wos, ptr @k_win_libs, ptr @k_libs
  call void @emit_j_kv_slist(ptr %buf, ptr %first, ptr %lib_k, ptr %f11)

  %deps = load ptr, ptr %f12p, align 8
  %dlen = load i32, ptr %f13p, align 4
  call void @emit_j_kv_deps(ptr %buf, ptr %first, ptr @k_deps, ptr %deps, i32 %dlen, i32 1)

  %ddeps = load ptr, ptr %f15p, align 8
  %ddlen = load i32, ptr %f16p, align 4
  call void @emit_j_kv_deps(ptr %buf, ptr %first, ptr @k_dev_deps, ptr %ddeps, i32 %ddlen, i32 0)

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
  %up = call i32 @cli_lock_upsert(ptr %lf, ptr %name, ptr %spec, ptr %commit, ptr %path)
  ret i32 %ok_e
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
  call void @lml_buf_free(ptr %buf)
  ret i32 %ok_e
fail_free:
  call void @lml_buf_free(ptr %buf)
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
  call void @cli_slist_init(ptr %p0)
  call void @cli_slist_init(ptr %p1)
  call void @cli_slist_init(ptr %p2)
  call void @cli_lock_init(ptr %p3)
  ret void
}

define dso_local void @cli_resolved_free(ptr %res) minsize optsize nounwind {
entry:
  %p0 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 0
  %p1 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 1
  %p2 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 2
  %p3 = getelementptr %struct.LmlResolved, ptr %res, i64 0, i32 3
  call void @cli_slist_free(ptr %p0)
  call void @cli_slist_free(ptr %p1)
  call void @cli_slist_free(ptr %p2)
  call void @cli_lock_free(ptr %p3)
  ret void
}

; Splits "<base>[@<ref>][#<subpath>]" into url/base, ref (default "HEAD"), and subpath (default "").
define internal void @split_git_spec(ptr %body, ptr %out_base, i32 %base_cap, ptr %out_ref, i32 %ref_cap, ptr %out_sub, i32 %sub_cap) minsize optsize nounwind {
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
  br i1 %end, label %find_at_start, label %fh_chk
fh_chk:
  %is_h = icmp eq i8 %c, 35 ; '#'
  br i1 %is_h, label %cut_hash, label %fh_next
cut_hash:
  store i8 0, ptr %p, align 1
  %sp = getelementptr i8, ptr %p, i64 1
  %cs = call i32 @lml_str_copy(ptr %out_sub, i32 %sub_cap, ptr %sp)
  br label %find_at_start
fh_next:
  %i1 = add nuw i64 %i, 1
  br label %find_hash
find_at_start:
  %tlen = call i32 @lml_str_len(ptr %tmp)
  br label %find_at
find_at:
  %k = phi i32 [ %tlen, %find_at_start ], [ %km1, %fa_chk ]
  %gt0 = icmp sgt i32 %k, 0
  br i1 %gt0, label %fa_chk, label %copy_base
fa_chk:
  %km1 = sub i32 %k, 1
  %k64 = zext i32 %km1 to i64
  %ap = getelementptr i8, ptr %tmp, i64 %k64
  %ac = load i8, ptr %ap, align 1
  %is_at = icmp eq i8 %ac, 64 ; '@'
  br i1 %is_at, label %cut_at, label %find_at
cut_at:
  store i8 0, ptr %ap, align 1
  %rp = getelementptr i8, ptr %ap, i64 1
  %cr = call i32 @lml_str_copy(ptr %out_ref, i32 %ref_cap, ptr %rp)
  br label %copy_base
copy_base:
  %cb = call i32 @lml_str_copy(ptr %out_base, i32 %base_cap, ptr %tmp)
  ret void
}

define internal i32 @resolve_git_dep(ptr %name, ptr %spec, ptr %url, ptr %ref, ptr %subpath, ptr %existing_lock, i32 %update_lock, ptr %out_root, i32 %root_cap, ptr %out_commit, i32 %commit_cap) minsize optsize nounwind {
entry:
  %prof = alloca [512 x i8], align 1
  %san = alloca [256 x i8], align 1
  %cache_base = alloca [768 x i8], align 1
  %store_base = alloca [768 x i8], align 1
  %cache_dir = alloca [1024 x i8], align 1
  %store_dir = alloca [1024 x i8], align 1
  %git_exe = alloca [512 x i8], align 1
  %cmd = alloca %struct.LmlByteBuf, align 8
  %cap = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4

  store i8 0, ptr %out_commit, align 1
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
  br i1 %both_lk, label %chk_store_hit, label %need_git
chk_store_hit:
  call void @cli_path_join(ptr %store_base, ptr %le_cm, ptr %store_dir, i32 1024)
  %st_ex = call i32 @cli_dir_exists(ptr %store_dir)
  %st_ok = icmp ne i32 %st_ex, 0
  br i1 %st_ok, label %offline_hit, label %need_git
offline_hit:
  %oc1 = call i32 @lml_str_copy(ptr %out_commit, i32 %commit_cap, ptr %le_cm)
  br label %finish_root

need_git:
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
  call void @cli_path_sanitize_id(ptr %url, ptr %san, i32 256)
  %mkc = call i32 @cli_mkdir_p(ptr %cache_base)
  call void @cli_path_join(ptr %cache_base, ptr %san, ptr %cache_dir, i32 1024)
  call void @lml_buf_init(ptr %cmd)
  call void @lml_buf_init(ptr %cap)
  %cex = call i32 @cli_dir_exists(ptr %cache_dir)
  %has_cache = icmp ne i32 %cex, 0
  br i1 %has_cache, label %do_fetch, label %do_clone
do_clone:
  %q1 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %q2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %git_exe)
  %q3 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %q4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_clone)
  %q5 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %q6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %url)
  %q7 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %q8 = call i32 @lml_buf_push_u8(ptr %cmd, i8 32)
  %q9 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %q10 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %cache_dir)
  %q11 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  br label %run_sync
do_fetch:
  %f1 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %f2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %git_exe)
  %f3 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %f4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_fetch)
  %f5 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %f6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %cache_dir)
  %f7 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %f8 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_fetch2)
  br label %run_sync
run_sync:
  %cp0 = getelementptr %struct.LmlByteBuf, ptr %cmd, i64 0, i32 0
  %cs0 = load ptr, ptr %cp0, align 8
  %rp0 = call i32 @cli_run_proc(ptr %cs0, ptr null, ptr null, ptr %ec)
  %ec0 = load i32, ptr %ec, align 4
  %ok_r0 = icmp ne i32 %rp0, 0
  %ok_e0 = icmp eq i32 %ec0, 0
  %ok_sync = and i1 %ok_r0, %ok_e0
  call void @lml_buf_free(ptr %cmd)
  br i1 %ok_sync, label %do_revparse, label %err_git
do_revparse:
  call void @lml_buf_init(ptr %cmd)
  %r1 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %r2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %git_exe)
  %r3 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %r4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_fetch)
  %r5 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %r6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %cache_dir)
  %r7 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %r8 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_revp)
  %r9 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %ref)
  %r10 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_commit_sfx)
  %cs1 = load ptr, ptr %cp0, align 8
  %rp1 = call i32 @cli_run_proc(ptr %cs1, ptr null, ptr %cap, ptr %ec)
  %ec1 = load i32, ptr %ec, align 4
  %ok_r1 = icmp ne i32 %rp1, 0
  %ok_e1 = icmp eq i32 %ec1, 0
  %ok_rp = and i1 %ok_r1, %ok_e1
  call void @lml_buf_free(ptr %cmd)
  br i1 %ok_rp, label %got_sha, label %err_git_cap
got_sha:
  %cap_p = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 0
  %sha_raw = load ptr, ptr %cap_p, align 8
  %has_sha = icmp ne ptr %sha_raw, null
  br i1 %has_sha, label %trim_sha, label %err_git_cap
trim_sha:
  call void @lml_str_trim_inplace(ptr %sha_raw)
  %oc2 = call i32 @lml_str_copy(ptr %out_commit, i32 %commit_cap, ptr %sha_raw)
  call void @lml_buf_free(ptr %cap)
  call void @cli_path_join(ptr %store_base, ptr %out_commit, ptr %store_dir, i32 1024)
  %sex = call i32 @cli_dir_exists(ptr %store_dir)
  %has_st = icmp ne i32 %sex, 0
  br i1 %has_st, label %finish_root, label %do_checkout
do_checkout:
  %mk = call i32 @cli_mkdir_p(ptr %store_dir)
  call void @lml_buf_init(ptr %cmd)
  %k1 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %k2 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %git_exe)
  %k3 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %k4 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_gitdir)
  %k5 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %cache_dir)
  %k6 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_worktree)
  %k7 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %store_dir)
  %k8 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr @g_checkout)
  %k9 = call i32 @lml_buf_push_cstr(ptr %cmd, ptr %out_commit)
  %k10 = call i32 @lml_buf_push_u8(ptr %cmd, i8 34)
  %cs2 = load ptr, ptr %cp0, align 8
  %rp2 = call i32 @cli_run_proc(ptr %cs2, ptr null, ptr null, ptr %ec)
  %ec2 = load i32, ptr %ec, align 4
  %ok_r2 = icmp ne i32 %rp2, 0
  %ok_e2 = icmp eq i32 %ec2, 0
  %ok_co = and i1 %ok_r2, %ok_e2
  call void @lml_buf_free(ptr %cmd)
  br i1 %ok_co, label %finish_root, label %err_git
finish_root:
  %sub0 = load i8, ptr %subpath, align 1
  %has_sub = icmp ne i8 %sub0, 0
  br i1 %has_sub, label %join_sub, label %copy_st
join_sub:
  call void @cli_path_join(ptr %store_dir, ptr %subpath, ptr %out_root, i32 %root_cap)
  ret i32 1
copy_st:
  %cs_r = call i32 @lml_str_copy(ptr %out_root, i32 %root_cap, ptr %store_dir)
  ret i32 1
err_git_cap:
  call void @lml_buf_free(ptr %cap)
  br label %err_git
err_git:
  call void @cli_err(ptr @e_git_fail)
  call void @cli_err(ptr %url)
  call void @cli_err(ptr @j_nl)
  br label %fail
fail:
  ret i32 0
}

define internal i32 @pkg_supports_target(ptr %pkg_m, ptr %target_os, ptr %target_arch) minsize optsize nounwind {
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
  br i1 %ok2, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define internal i32 @resolve_one_dep(ptr %decl_dir, ptr %dep_name, ptr %spec, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %out_res) minsize optsize nounwind {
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

  %names_p = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 0
  %seen = call i32 @cli_slist_contains(ptr %names_p, ptr %dep_name, i32 0)
  %is_seen = icmp ne i32 %seen, 0
  br i1 %is_seen, label %ret1, label %parse_spec

parse_spec:
  store i8 0, ptr %commit, align 1
  %is_path = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_path)
  %b_path = icmp ne i32 %is_path, 0
  br i1 %b_path, label %do_path, label %chk_gh
do_path:
  %rel = getelementptr i8, ptr %spec, i64 5
  call void @cli_path_join(ptr %decl_dir, ptr %rel, ptr %pkg_root, i32 1024)
  br label %load_pkg
chk_gh:
  %is_gh = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_gh)
  %b_gh = icmp ne i32 %is_gh, 0
  br i1 %b_gh, label %do_gh, label %chk_git
do_gh:
  %gh_body = getelementptr i8, ptr %spec, i64 7
  call void @split_git_spec(ptr %gh_body, ptr %git_base, i32 512, ptr %git_ref, i32 128, ptr %git_sub, i32 256)
  %u1 = call i32 @lml_str_copy(ptr %git_url, i32 512, ptr @s_gh_url)
  %u2 = call i32 @lml_str_append(ptr %git_url, i32 512, ptr %git_base)
  %u3 = call i32 @lml_str_append(ptr %git_url, i32 512, ptr @s_dot_git)
  %rg1 = call i32 @resolve_git_dep(ptr %dep_name, ptr %spec, ptr %git_url, ptr %git_ref, ptr %git_sub, ptr %existing_lock, i32 %update_lock, ptr %pkg_root, i32 1024, ptr %commit, i32 64)
  %ok_g1 = icmp ne i32 %rg1, 0
  br i1 %ok_g1, label %load_pkg, label %ret0
chk_git:
  %is_git = call i32 @lml_str_starts_with(ptr %spec, ptr @s_pfx_git)
  %b_git = icmp ne i32 %is_git, 0
  br i1 %b_git, label %do_git, label %err_spec
do_git:
  %git_body = getelementptr i8, ptr %spec, i64 4
  call void @split_git_spec(ptr %git_body, ptr %git_url, i32 512, ptr %git_ref, i32 128, ptr %git_sub, i32 256)
  %rg2 = call i32 @resolve_git_dep(ptr %dep_name, ptr %spec, ptr %git_url, ptr %git_ref, ptr %git_sub, ptr %existing_lock, i32 %update_lock, ptr %pkg_root, i32 1024, ptr %commit, i32 64)
  %ok_g2 = icmp ne i32 %rg2, 0
  br i1 %ok_g2, label %load_pkg, label %ret0
err_spec:
  call void @cli_err(ptr @e_bad_spec)
  call void @cli_err(ptr %dep_name)
  call void @cli_err(ptr @s_colon_sp)
  call void @cli_err(ptr %spec)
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
  %psup = call i32 @pkg_supports_target(ptr %pkg_m, ptr %target_os, ptr %target_arch)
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
  ; Mark visited before recursing to prevent cycles
  %ps_n = call i32 @cli_slist_push(ptr %names_p, ptr %dep_name)
  ; Recursively resolve transitive dependencies first (topological order)
  %dp = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 12
  %dlp = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 13
  %deps = load ptr, ptr %dp, align 8
  %dlen = load i32, ptr %dlp, align 4
  %has_d = icmp sgt i32 %dlen, 0
  br i1 %has_d, label %dep_loop, label %collect_srcs
dep_loop:
  %di = phi i32 [ 0, %mark_seen ], [ %di1, %dep_next ]
  %di64 = zext i32 %di to i64
  %del = getelementptr %struct.LmlDep, ptr %deps, i64 %di64
  %dn = getelementptr %struct.LmlDep, ptr %del, i64 0, i32 0
  %ds = getelementptr %struct.LmlDep, ptr %del, i64 0, i32 1
  %rok = call i32 @resolve_one_dep(ptr %pkg_root, ptr %dn, ptr %ds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %out_res)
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
  %si = phi i32 [ 0, %collect_srcs ], [ %si1, %src_loop ]
  %srel = call ptr @cli_slist_get(ptr %src_p, i32 %si)
  call void @cli_path_join(ptr %pkg_root, ptr %srel, ptr %src_full, i32 1024)
  %ps_s = call i32 @cli_slist_push_unique(ptr %res_srcs, ptr %src_full, i32 %ic_fs)
  %si1 = add i32 %si, 1
  %smore = icmp slt i32 %si1, %slen
  br i1 %smore, label %src_loop, label %collect_libs

collect_libs:
  %lib_p = getelementptr %struct.LmlManifest, ptr %pkg_m, i64 0, i32 11
  %llp = getelementptr %struct.LmlStrList, ptr %lib_p, i64 0, i32 1
  %llen = load i32, ptr %llp, align 4
  %res_libs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 2
  %has_l = icmp sgt i32 %llen, 0
  br i1 %has_l, label %lib_loop, label %save_lock
lib_loop:
  %li = phi i32 [ 0, %collect_libs ], [ %li1, %lib_loop ]
  %litem = call ptr @cli_slist_get(ptr %lib_p, i32 %li)
  %ps_l = call i32 @cli_slist_push_unique(ptr %res_libs, ptr %litem, i32 1)
  %li1 = add i32 %li, 1
  %lmore = icmp slt i32 %li1, %llen
  br i1 %lmore, label %lib_loop, label %save_lock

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
  call void @cli_resolved_init(ptr %out_res)
  call void @cli_lock_init(ptr %existing_lock)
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
  %ok = call i32 @resolve_one_dep(ptr %project_dir, ptr %dn, ptr %ds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %out_res)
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
  %ok2 = call i32 @resolve_one_dep(ptr %project_dir, ptr %ddn, ptr %dds, ptr %target_os, ptr %target_arch, ptr %existing_lock, i32 %update_lock, ptr %out_res)
  %bad2 = icmp eq i32 %ok2, 0
  br i1 %bad2, label %fail, label %ddnext
ddnext:
  %j1 = add i32 %j, 1
  %more2 = icmp slt i32 %j1, %ddlen
  br i1 %more2, label %ddloop, label %add_own_libs

add_own_libs:
  %mlib_p = getelementptr %struct.LmlManifest, ptr %manifest, i64 0, i32 11
  %mllp = getelementptr %struct.LmlStrList, ptr %mlib_p, i64 0, i32 1
  %mllen = load i32, ptr %mllp, align 4
  %res_libs = getelementptr %struct.LmlResolved, ptr %out_res, i64 0, i32 2
  %has_ml = icmp sgt i32 %mllen, 0
  br i1 %has_ml, label %mloop, label %done_ok
mloop:
  %k = phi i32 [ 0, %add_own_libs ], [ %k1, %mloop ]
  %lstr = call ptr @cli_slist_get(ptr %mlib_p, i32 %k)
  %ps = call i32 @cli_slist_push_unique(ptr %res_libs, ptr %lstr, i32 1)
  %k1 = add i32 %k, 1
  %mmore = icmp slt i32 %k1, %mllen
  br i1 %mmore, label %mloop, label %done_ok

done_ok:
  call void @cli_lock_free(ptr %existing_lock)
  ret i32 1
fail:
  call void @cli_lock_free(ptr %existing_lock)
  call void @cli_resolved_free(ptr %out_res)
  ret i32 0
}
