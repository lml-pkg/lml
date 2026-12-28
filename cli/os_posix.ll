; cli/os_posix.ll -- Linux and macOS startup arguments and tool lookup.

declare i32 @lml_os_argc()
declare ptr @lml_os_argv()
declare ptr @lml_os_envp()
declare ptr @memcpy(ptr, ptr, i64)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_starts_with(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare i32 @lml_fs_get_env(ptr, ptr, i32)
declare void @lml_str_list_init(ptr)
declare void @lml_str_list_free(ptr)
declare i32 @lml_str_list_push_dup(ptr, ptr)
declare i32 @cli_path_is_abs(ptr)
declare i32 @cli_get_cwd(ptr, i32)
declare i32 @cli_move_file_replace(ptr, ptr)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_posix_x_ok(ptr)
declare ptr @cli_default_tool_path()

@s_dot = private unnamed_addr constant [2 x i8] c".\00"
@s_dotdot = private unnamed_addr constant [3 x i8] c"..\00"
@s_slash = private unnamed_addr constant [2 x i8] c"/\00"
@s_env_home = private unnamed_addr constant [5 x i8] c"HOME\00"
@s_env_path = private unnamed_addr constant [6 x i8] c"PATH=\00"

; POSIX filenames are byte strings; do not apply Windows Unicode limits.
define hidden i1 @cli_native_path_ok(ptr %path) nounwind memory(none) {
entry:
  %ok = icmp ne ptr %path, null
  ret i1 %ok
}

define dso_local i8 @cli_path_sep() nounwind memory(none) {
entry:
  ret i8 47
}

define dso_local i32 @cli_move_dir_atomic(ptr %src_u8, ptr %dst_u8) nounwind {
entry:
  %r = call i32 @cli_move_file_replace(ptr %src_u8, ptr %dst_u8)
  ret i32 %r
}

define dso_local i32 @cli_get_args_checked(ptr %out_list) nounwind {
entry:
  call void @lml_str_list_init(ptr %out_list)
  %argc = call i32 @lml_os_argc()
  %argv = call ptr @lml_os_argv()
  %ok1 = icmp sgt i32 %argc, 0
  %ok2 = icmp ne ptr %argv, null
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %loop, label %done
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %i64 = zext i32 %i to i64
  %ep = getelementptr ptr, ptr %argv, i64 %i64
  %s = load ptr, ptr %ep, align 8
  %has = icmp ne ptr %s, null
  br i1 %has, label %push, label %done
push:
  %p = call i32 @lml_str_list_push_dup(ptr %out_list, ptr %s)
  %pushed = icmp ne i32 %p, 0
  br i1 %pushed, label %next, label %fail
fail:
  call void @lml_str_list_free(ptr %out_list)
  ret i32 0
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %argc
  br i1 %more, label %loop, label %done
done:
  ret i32 1
}

define dso_local i32 @cli_get_home(ptr %out_u8, i32 %cap) nounwind {
entry:
  %r = call i32 @cli_get_env(ptr @s_env_home, ptr %out_u8, i32 %cap)
  ret i32 %r
}

; lml/fs returns a success flag, the CLI returns the length in bytes.
define dso_local i32 @cli_get_env(ptr %name, ptr %out, i32 %cap) nounwind {
entry:
  %r = call i32 @lml_fs_get_env(ptr %name, ptr %out, i32 %cap)
  %ok = icmp ne i32 %r, 0
  br i1 %ok, label %measure, label %fail
measure:
  %n = call i32 @lml_str_len(ptr %out)
  ret i32 %n
fail:
  ret i32 0
}

; Look at the startup environment directly for PATH: it may be much
; longer than the maximum length of an individual tool path.
define internal ptr @tool_path() nounwind {
entry:
  %envp = call ptr @lml_os_envp()
  %present = icmp ne ptr %envp, null
  br i1 %present, label %loop, label %missing
loop:
  %slot = phi ptr [ %envp, %entry ], [ %next, %check ]
  %var = load ptr, ptr %slot, align 8
  %end = icmp eq ptr %var, null
  br i1 %end, label %missing, label %check
check:
  %match = call i32 @lml_str_starts_with(ptr %var, ptr @s_env_path)
  %found = icmp ne i32 %match, 0
  %next = getelementptr ptr, ptr %slot, i64 1
  br i1 %found, label %done, label %loop
done:
  %value = getelementptr i8, ptr %var, i64 5
  ret ptr %value
missing:
  ret ptr null
}

define internal i32 @cli_has_slash(ptr %s) nounwind {
entry:
  %pos = call i32 @lml_str_find(ptr %s, ptr @s_slash)
  %found = icmp sge i32 %pos, 0
  %r = zext i1 %found to i32
  ret i32 %r
}

define hidden i1 @cli_posix_valid_child(ptr %name) nounwind {
entry:
  %c = load i8, ptr %name
  %empty = icmp eq i8 %c, 0
  %dot = call i32 @lml_str_eq(ptr %name, ptr @s_dot)
  %dd = call i32 @lml_str_eq(ptr %name, ptr @s_dotdot)
  %slash = call i32 @cli_has_slash(ptr %name)
  %d = or i32 %dot, %dd
  %bits = or i32 %d, %slash
  %bad = icmp ne i32 %bits, 0
  %unsafe = or i1 %empty, %bad
  %valid = xor i1 %unsafe, true
  ret i1 %valid
}

define internal i32 @cli_is_exec_file(ptr %path) nounwind {
entry:
  %file = call i32 @cli_file_exists(ptr %path)
  %regular = icmp ne i32 %file, 0
  br i1 %regular, label %check, label %fail
check:
  %r = call i32 @cli_posix_x_ok(ptr %path)
  ret i32 %r
fail:
  ret i32 0
}

; Preserve symlink/.. resolution by prefixing the parent CWD verbatim.
define internal i32 @absolute_tool(ptr %name, ptr %out, i32 %cap) nounwind {
entry:
  %abs = call i32 @cli_path_is_abs(ptr %name)
  %direct = icmp ne i32 %abs, 0
  br i1 %direct, label %copy, label %relative
copy:
  %c = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr %name)
  ret i32 1
relative:
  %n = call i32 @cli_get_cwd(ptr %out, i32 %cap)
  %ok = icmp sgt i32 %n, 0
  %room = sub i32 %cap, %n
  %max = sub i32 %room, 1
  %len = call i32 @lml_str_len(ptr %name)
  %fits = icmp slt i32 %len, %max
  %valid = and i1 %fits, %ok
  br i1 %valid, label %append, label %fail
append:
  %a = call i32 @lml_str_append(ptr %out, i32 %cap, ptr @s_slash)
  %b = call i32 @lml_str_append(ptr %out, i32 %cap, ptr %name)
  ret i32 1
fail:
  store i8 0, ptr %out
  ret i32 0
}

; Ignore empty PATH components (never implicitly search the CWD).
define dso_local i32 @cli_find_tool(ptr %name_u8, ptr %out_path, i32 %cap) nounwind {
entry:
  %cand = alloca [4096 x i8], align 1
  %bad_cap = icmp sle i32 %cap, 0
  br i1 %bad_cap, label %ret0, label %start
start:
  %nlen = call i32 @lml_str_len(ptr %name_u8)
  %hs = call i32 @cli_has_slash(ptr %name_u8)
  %has_sl = icmp ne i32 %hs, 0
  br i1 %has_sl, label %chk_direct, label %scan_path
chk_direct:
  %ex = call i32 @cli_is_exec_file(ptr %name_u8)
  %ok_d = icmp ne i32 %ex, 0
  br i1 %ok_d, label %copy_direct, label %ret0
copy_direct:
  %d_fits = icmp slt i32 %nlen, %cap
  br i1 %d_fits, label %copy_direct_ok, label %fail_trunc
copy_direct_ok:
  %cd = call i32 @absolute_tool(ptr %name_u8, ptr %out_path, i32 %cap)
  ret i32 %cd
scan_path:
  %env = call ptr @tool_path()
  %has_p = icmp ne ptr %env, null
  br i1 %has_p, label %get_plen, label %fallback
fallback:
  %dirs = call ptr @cli_default_tool_path()
  br label %get_plen
get_plen:
  %path_ptr = phi ptr [ %env, %scan_path ], [ %dirs, %fallback ]
  %last = phi i1 [ false, %scan_path ], [ true, %fallback ]
  %plen = call i32 @lml_str_len(ptr %path_ptr)
  br label %ploop
ploop:
  %pos = phi i32 [ 0, %get_plen ], [ %next_pos, %pnext ]
  %done = icmp sge i32 %pos, %plen
  br i1 %done, label %exhausted, label %find_col
find_col:
  %q = phi i32 [ %pos, %ploop ], [ %q1, %col_adv ]
  %qeof = icmp sge i32 %q, %plen
  br i1 %qeof, label %try_seg, label %chk_col
chk_col:
  %q64 = zext i32 %q to i64
  %qp = getelementptr i8, ptr %path_ptr, i64 %q64
  %qc = load i8, ptr %qp, align 1
  %is_col = icmp eq i8 %qc, 58 ; ':'
  br i1 %is_col, label %try_seg, label %col_adv
col_adv:
  %q1 = add i32 %q, 1
  br label %find_col
try_seg:
  %slen = sub i32 %q, %pos
  %non_empty = icmp sgt i32 %slen, 0
  %s64_chk = zext i32 %slen to i64
  %n64_chk = zext i32 %nlen to i64
  %tot1 = add i64 %s64_chk, 1
  %tot2 = add i64 %tot1, %n64_chk
  %fits = icmp ult i64 %tot2, 4096
  %ok_seg = and i1 %non_empty, %fits
  br i1 %ok_seg, label %build_cand, label %pnext
build_cand:
  %p64 = zext i32 %pos to i64
  %sl64 = zext i32 %slen to i64
  %sp = getelementptr i8, ptr %path_ptr, i64 %p64
  %mc = call ptr @memcpy(ptr %cand, ptr %sp, i64 %sl64)
  %zp = getelementptr i8, ptr %cand, i64 %sl64
  store i8 0, ptr %zp, align 1
  %a1 = call i32 @lml_str_append(ptr %cand, i32 4096, ptr @s_slash)
  %a2 = call i32 @lml_str_append(ptr %cand, i32 4096, ptr %name_u8)
  %cex = call i32 @cli_is_exec_file(ptr %cand)
  %hit = icmp ne i32 %cex, 0
  br i1 %hit, label %found_cand, label %pnext
found_cand:
  %clen = call i32 @lml_str_len(ptr %cand)
  %c_fits = icmp slt i32 %clen, %cap
  br i1 %c_fits, label %found_cand_ok, label %fail_trunc
found_cand_ok:
  %fc = call i32 @absolute_tool(ptr %cand, ptr %out_path, i32 %cap)
  ret i32 %fc
pnext:
  %next_pos = add i32 %q, 1
  br label %ploop
exhausted:
  br i1 %last, label %ret0, label %fallback
fail_trunc:
  store i8 0, ptr %out_path, align 1
  ret i32 0
ret0:
  ret i32 0
}

define dso_local i32 @cli_find_winsdk(ptr %target_arch, ptr %out_lib_dir, i32 %lib_cap, ptr %out_rc_exe, i32 %rc_cap) nounwind {
entry:
  ret i32 0
}

; POSIX rename replaces mapped executables directly; Windows handles these.
define hidden i1 @cli_running_file(ptr %path) nounwind memory(none) {
entry:
  ret i1 false
}

define hidden i1 @cli_mark_previous(ptr %old) nounwind memory(none) {
entry:
  ret i1 false
}

; The generic byte-length check already enforces the POSIX output limit.
define hidden i1 @cli_output_path_ok(ptr captures(none) %path) nounwind memory(none) {
entry:
  ret i1 true
}

; The driver reports failures at the calling build step on POSIX.
define hidden void @cli_report_os_error(ptr captures(none) %path, i32 %err, i1 %file) nounwind memory(none) {
entry:
  ret void
}
