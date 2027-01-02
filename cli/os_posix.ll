; cli/os_posix.ll -- Linux and macOS startup, tool lookup and directory traversal.

%struct.LmlStrList = type { ptr, i32, i32 }
%struct.LmlFileInfo = type { i32, i32, i64, i64 }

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
declare i32 @lml_fs_fstat(i64, ptr, ptr)
declare hidden i32 @cli_posix_open_lock(ptr)
declare hidden i32 @cli_posix_flock(i32)
declare i32 @lml_fs_close(i64)
declare i32 @lml_fs_write_pipe_all(i64, ptr, i64, ptr) nounwind
declare i32 @lml_str_ends_with(ptr, ptr)
declare void @lml_str_list_truncate(ptr, i32)
declare i32 @cli_path_kind_nofollow(ptr)
declare void @cli_path_norm_slashes(ptr)
declare i32 @cli_should_skip_dir(ptr)
declare hidden i1 @cli_join_child(ptr, ptr, ptr)
declare hidden i32 @cli_posix_at_fdcwd() nounwind memory(none)
declare hidden i32 @cli_posix_open_dir_at(i32, ptr, i1)
declare hidden i1 @cli_posix_unlink_at(i32, ptr, i1)
declare hidden i1 @cli_posix_walk_dir(i32, ptr, ptr, i32, ptr, i32)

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

define dso_local i32 @cli_out_n_checked(ptr %buf, i32 %len) nounwind {
entry:
  %size = sext i32 %len to i64
  %r = call i32 @lml_fs_write_pipe_all(i64 1, ptr %buf, i64 %size, ptr null)
  %complete = icmp eq i32 %r, 1
  %ok = zext i1 %complete to i32
  ret i32 %ok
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

define internal i1 @cli_posix_valid_child(ptr %name) nounwind {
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

; The kernel holds the lock until the last close, including process exit.
; O_CLOEXEC prevents Git and its children from keeping the lock alive.
define hidden i64 @cli_lock_cache(ptr %path) nounwind {
entry:
  %info = alloca %struct.LmlFileInfo, align 8
  %fd = call i32 @cli_posix_open_lock(ptr %path)
  %opened = icmp sge i32 %fd, 0
  br i1 %opened, label %stat, label %fail
stat:
  %handle = zext i32 %fd to i64
  %status = call i32 @lml_fs_fstat(i64 %handle, ptr %info, ptr null)
  %valid = icmp eq i32 %status, 1
  br i1 %valid, label %check, label %close
check:
  %kind = load i32, ptr %info, align 8
  %regular = icmp eq i32 %kind, 1
  br i1 %regular, label %lock, label %close
lock:
  %rc = call i32 @cli_posix_flock(i32 %fd)
  switch i32 %rc, label %close [
    i32 0, label %done
    i32 -4, label %lock ; EINTR
  ]
done:
  ret i64 %handle
close:
  %ignored = call i32 @lml_fs_close(i64 %handle)
  br label %fail
fail:
  ret i64 -1
}

define hidden void @cli_unlock_cache(i64 %handle) nounwind {
entry:
  %ignored = call i32 @lml_fs_close(i64 %handle)
  ret void
}

; Native iterators consume their directory descriptor, even on error.
define hidden i1 @cli_posix_close_fd(i32 %fd) nounwind {
entry:
  %n = sext i32 %fd to i64
  %rc = call i32 @lml_fs_close(i64 %n)
  %ok = icmp eq i32 %rc, 0
  ret i1 %ok
}

define dso_local i32 @cli_delete_file(ptr %path_u8) nounwind {
entry:
  %r = call i32 @remove_path(ptr %path_u8, i1 false)
  ret i32 %r
}

; The native enumerator lends one filename at a time. Keep matching,
; recursion, skip rules and the choice between scan and removal identical.
define hidden i1 @cli_posix_visit(i32 %dirfd, ptr %np, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth) nounwind {
entry:
  %child = alloca [1024 x i8], align 1
  %d1 = call i32 @lml_str_eq(ptr %np, ptr @s_dot)
  %d2 = call i32 @lml_str_eq(ptr %np, ptr @s_dotdot)
  %skip = or i32 %d1, %d2
  %is_sk = icmp ne i32 %skip, 0
  br i1 %is_sk, label %done, label %mk_child
mk_child:
  %deleting = icmp eq ptr %dir_u8, null
  br i1 %deleting, label %unlink, label %scan
unlink:
  ; unlinkat without AT_REMOVEDIR never traverses symlinks or removes dirs.
  %removed = call i1 @cli_posix_unlink_at(i32 %dirfd, ptr %np, i1 false)
  br i1 %removed, label %done, label %remove_dir
remove_dir:
  %deeper = add i32 %depth, 1
  %deleted = call i1 @cli_remove_dir_recursive_depth(i32 %dirfd, ptr %np, i32 %deeper)
  br i1 %deleted, label %done, label %fail
scan:
  %fits = call i1 @cli_join_child(ptr %child, ptr %dir_u8, ptr %np)
  br i1 %fits, label %join, label %fail
join:
  %kind = call i32 @cli_path_kind_nofollow(ptr %child)
  switch i32 %kind, label %fail [
    i32 1, label %on_file
    i32 2, label %on_dir
    i32 3, label %on_link
    i32 4, label %done
  ]
on_link:
  %reg = call i32 @cli_file_exists(ptr %child)
  %regular = icmp ne i32 %reg, 0
  br i1 %regular, label %on_file, label %done
on_dir:
  %do_rec = icmp ne i32 %recursive, 0
  %skd = call i32 @cli_should_skip_dir(ptr %np)
  %wanted = icmp eq i32 %skd, 0
  %recurse = and i1 %wanted, %do_rec
  br i1 %recurse, label %rec_call, label %done
rec_call:
  %depth1 = add i32 %depth, 1
  %scanned = call i1 @cli_scan_files_ext_depth(i32 %dirfd, ptr %np, ptr %child, ptr %ext_u8, i32 1, ptr %out_slist, i32 %depth1)
  br i1 %scanned, label %done, label %fail
on_file:
  %ew = call i32 @lml_str_ends_with(ptr %np, ptr %ext_u8)
  %match = icmp ne i32 %ew, 0
  br i1 %match, label %push_f, label %done
push_f:
  %ps = call i32 @lml_str_list_push_dup(ptr %out_slist, ptr %child)
  %pushed = icmp ne i32 %ps, 0
  br i1 %pushed, label %done, label %fail
done:
  ret i1 true
fail:
  ret i1 false
}

define internal i1 @cli_remove_dir_recursive_depth(i32 %parent, ptr %name, i32 %depth) nounwind {
entry:
  %deep = icmp uge i32 %depth, 64
  br i1 %deep, label %fail, label %open
open:
  %fd = call i32 @cli_posix_open_dir_at(i32 %parent, ptr %name, i1 true)
  %valid = icmp sge i32 %fd, 0
  br i1 %valid, label %walk, label %fail
walk:
  %ok = call i1 @cli_posix_walk_dir(i32 %fd, ptr null, ptr null, i32 0, ptr null, i32 %depth)
  br i1 %ok, label %remove, label %fail
remove:
  %r = call i1 @cli_posix_unlink_at(i32 %parent, ptr %name, i1 true)
  ret i1 %r
fail:
  ret i1 false
}

; Resolve ancestors one component at a time, pinning the parent of the
; final name across enumeration and unlinkat. Reject roots and dot targets.
define internal i32 @remove_path(ptr %path, i1 %directory) nounwind {
entry:
  %cwd = call i32 @cli_posix_at_fdcwd()
  %buf = alloca [4096 x i8], align 1
  %len = call i32 @lml_str_len(ptr %path)
  %fits = icmp ult i32 %len, 4096
  br i1 %fits, label %copy, label %fail
copy:
  %n = call i32 @lml_str_copy(ptr %buf, i32 4096, ptr %path)
  %not_dir = xor i1 %directory, true
  %has_len = icmp sgt i32 %n, 0
  %chk_tr = and i1 %not_dir, %has_len
  br i1 %chk_tr, label %check_trailing, label %norm
check_trailing:
  %last_i = sub i32 %n, 1
  %last_p = getelementptr i8, ptr %buf, i32 %last_i
  %last_c = load i8, ptr %last_p
  %ends_slash = icmp eq i8 %last_c, 47
  br i1 %ends_slash, label %fail, label %norm
norm:
  call void @cli_path_norm_slashes(ptr %buf)
  %c = load i8, ptr %buf
  %abs = icmp eq i8 %c, 47
  br i1 %abs, label %root, label %begin
root:
  %rootfd = call i32 @cli_posix_open_dir_at(i32 %cwd, ptr @s_slash, i1 false)
  %valid = icmp sge i32 %rootfd, 0
  %after = getelementptr i8, ptr %buf, i64 1
  br i1 %valid, label %begin, label %fail
begin:
  %parent = phi i32 [ %cwd, %norm ], [ %rootfd, %root ], [ %fd, %advance ]
  %name = phi ptr [ %buf, %norm ], [ %after, %root ], [ %next, %advance ]
  br label %scan
scan:
  %p = phi ptr [ %name, %begin ], [ %next, %scan ]
  %ch = load i8, ptr %p
  %next = getelementptr i8, ptr %p, i64 1
  switch i8 %ch, label %scan [
    i8 47, label %ancestor
    i8 0, label %leaf
  ]
ancestor:
  store i8 0, ptr %p
  %fd = call i32 @cli_posix_open_dir_at(i32 %parent, ptr %name, i1 false)
  %owned = icmp sge i32 %parent, 0
  br i1 %owned, label %drop, label %advance
drop:
  %closed = call i1 @cli_posix_close_fd(i32 %parent)
  br label %advance
advance:
  %opened = icmp sge i32 %fd, 0
  br i1 %opened, label %begin, label %fail
leaf:
  %valid_name = call i1 @cli_posix_valid_child(ptr %name)
  br i1 %valid_name, label %act, label %finish
act:
  br i1 %directory, label %tree, label %file
tree:
  %rm = call i1 @cli_remove_dir_recursive_depth(i32 %parent, ptr %name, i32 0)
  br label %finish
file:
  %ul = call i1 @cli_posix_unlink_at(i32 %parent, ptr %name, i1 false)
  br label %finish
finish:
  %ok = phi i1 [ false, %leaf ], [ %rm, %tree ], [ %ul, %file ]
  %close = icmp sge i32 %parent, 0
  br i1 %close, label %release, label %done
release:
  %rc = call i1 @cli_posix_close_fd(i32 %parent)
  br label %done
done:
  %r = zext i1 %ok to i32
  ret i32 %r
fail:
  ret i32 0
}

define dso_local i32 @cli_remove_rel_dir_in_cwd(ptr %rel_name) nounwind {
entry:
  %cwd = call i32 @cli_posix_at_fdcwd()
  %valid = call i1 @cli_posix_valid_child(ptr %rel_name)
  br i1 %valid, label %remove, label %fail
remove:
  %ok = call i1 @cli_remove_dir_recursive_depth(i32 %cwd, ptr %rel_name, i32 0)
  %r = zext i1 %ok to i32
  ret i32 %r
fail:
  ret i32 0
}

define dso_local i32 @cli_remove_dir_recursive(ptr %dir_u8) nounwind {
entry:
  %r = call i32 @remove_path(ptr %dir_u8, i1 true)
  ret i32 %r
}

define internal i1 @cli_scan_files_ext_depth(i32 %parent, ptr %name, ptr %dir, ptr %ext, i32 %recursive, ptr %out, i32 %depth) nounwind {
entry:
  %deep = icmp uge i32 %depth, 64
  br i1 %deep, label %fail, label %open
open:
  %sub = icmp ne i32 %depth, 0
  %fd = call i32 @cli_posix_open_dir_at(i32 %parent, ptr %name, i1 %sub)
  %valid = icmp sge i32 %fd, 0
  br i1 %valid, label %walk, label %fail
walk:
  %r = call i1 @cli_posix_walk_dir(i32 %fd, ptr %dir, ptr %ext, i32 %recursive, ptr %out, i32 %depth)
  ret i1 %r
fail:
  ret i1 false
}

define dso_local i32 @cli_scan_files_ext_checked(ptr %dir, ptr %ext, i32 %recursive, ptr %out_list) nounwind {
entry:
  %cwd = call i32 @cli_posix_at_fdcwd()
  %lp = getelementptr %struct.LmlStrList, ptr %out_list, i64 0, i32 1
  %start = load i32, ptr %lp
  %ok = call i1 @cli_scan_files_ext_depth(i32 %cwd, ptr %dir, ptr %dir, ptr %ext, i32 %recursive, ptr %out_list, i32 0)
  br i1 %ok, label %done, label %fail
fail:
  call void @lml_str_list_truncate(ptr %out_list, i32 %start)
  ret i32 0
done:
  ret i32 1
}
