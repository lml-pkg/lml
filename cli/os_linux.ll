; cli/os_linux.ll -- Linux filesystem operations and executable lookup.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

declare i32 @cli_path_kind_nofollow(ptr)

; lml/core imports
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare void @lml_exit(i32)

; lml/core Linux syscall & startup imports
declare ptr @lml_arch_linux_triple()
declare i32 @lml_sys_o_directory()
declare void @lml_linux_save_startup(i64, ptr, ptr)
declare i64 @lml_linux_syscall1_by_id(i32, i64)
declare i64 @lml_linux_syscall3_by_id(i32, i64, i64, i64)
declare i64 @lml_linux_syscall4_by_id(i32, i64, i64, i64, i64)
declare i64 @lml_linux_syscall5_by_id(i32, i64, i64, i64, i64, i64)

; cli/os_linux_x64/arm64 arch imports
declare i32 @cli_linux_o_nofollow()
declare i64 @cli_linux_faccessat(i64, ptr, i64)
declare i32 @cli_linux_getpid()

; Shared CLI imports
declare void @cli_path_norm_slashes(ptr)
declare void @cli_path_dirname(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_write_all(i64, ptr, i32)
declare i1 @cli_posix_valid_child(ptr)
declare i32 @lml_str_list_push_dup(ptr, ptr)
declare i32 @cli_should_skip_dir(ptr)
declare void @lml_str_list_truncate(ptr, i32)
declare void @cli_temp_name(ptr)
declare i1 @cli_child_fits(ptr, ptr)

; Entry point implemented by cli/cli_main.ll or tests/test_all.ll
declare i32 @lml_entry()

; String constants
@s_host_os = private unnamed_addr constant [6 x i8] c"linux\00", align 1
@s_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@s_dotdot = private unnamed_addr constant [3 x i8] c"..\00", align 1
@s_slash = private unnamed_addr constant [2 x i8] c"/\00", align 1

; ============================================================================
; Entry Point & Host Identity
; ============================================================================

define dso_local void @lml_linux_start(i64 %argc, ptr %argv, ptr %envp) nounwind {
entry:
  call void @lml_linux_save_startup(i64 %argc, ptr %argv, ptr %envp)
  %rc = call i32 @lml_entry()
  call void @lml_exit(i32 %rc)
  unreachable
}

define dso_local ptr @cli_host_os() nounwind memory(none) {
entry:
  ret ptr @s_host_os
}

define dso_local ptr @cli_host_triple() nounwind {
entry:
  %r = call ptr @lml_arch_linux_triple()
  ret ptr %r
}

define dso_local i32 @cli_is_case_insensitive_fs() nounwind memory(none) {
entry:
  ret i32 0
}

; ============================================================================
; Process ID
; ============================================================================

define dso_local i32 @cli_get_pid() nounwind {
entry:
  %p = call i32 @cli_linux_getpid()
  ret i32 %p
}

; ============================================================================
; File & Directory Operations (Linux Syscalls via @lml_linux_syscall1_by_id..5)
; ============================================================================

define dso_local i32 @cli_dir_is_case_insensitive(ptr %dir) nounwind {
entry:
  ret i32 0
}

declare i64 @cli_linux_sigmask(i64, ptr, ptr)
declare i64 @cli_linux_sigtimedwait(ptr, ptr)

; Block SIGPIPE only on this thread while writing. Consume a newly
; generated signal before restoring an originally unblocked mask.
define dso_local i32 @cli_out_n_checked(ptr %buf, i32 %len) nounwind {
entry:
  %set = alloca i64
  %old = alloca i64
  %zero = alloca [2 x i64], align 8
  store [2 x i64] zeroinitializer, ptr %zero
  store i64 4096, ptr %set
  %rc = call i64 @cli_linux_sigmask(i64 0, ptr %set, ptr %old)
  %blocked = icmp eq i64 %rc, 0
  br i1 %blocked, label %write, label %fail
write:
  %ok = call i32 @cli_write_all(i64 1, ptr %buf, i32 %len)
  %failed = icmp eq i32 %ok, 0
  %mask = load i64, ptr %old
  %bit = and i64 %mask, 4096
  %unblocked = icmp eq i64 %bit, 0
  %check = and i1 %failed, %unblocked
  br i1 %check, label %drain, label %restore
drain:
  %sig = call i64 @cli_linux_sigtimedwait(ptr %set, ptr %zero)
  %intr = icmp eq i64 %sig, -4
  br i1 %intr, label %drain, label %restore
restore:
  %rc2 = call i64 @cli_linux_sigmask(i64 2, ptr %old, ptr null)
  %restored = icmp eq i64 %rc2, 0
  %result = select i1 %restored, i32 %ok, i32 0
  ret i32 %result
fail:
  ret i32 0
}

define dso_local i32 @cli_write_file_excl(ptr %path, ptr %data, i32 %len) nounwind {
entry:
  %r = call i32 @write_path(ptr %path, ptr %data, i32 %len, i1 true)
  ret i32 %r
}

define dso_local i32 @cli_write_file(ptr %path_u8, ptr %data, i32 %len) nounwind {
entry:
  %r = call i32 @write_path(ptr %path_u8, ptr %data, i32 %len, i1 false)
  ret i32 %r
}

define internal i32 @write_path(ptr %path, ptr %data, i32 %len, i1 %exclusive) nounwind {
entry:
  %dir = alloca [1024 x i8], align 1
  %tmp = alloca [22 x i8], align 1
  %n = call i32 @lml_str_len(ptr %path)
  %bound = add i32 %n, -1
  %fits = icmp ult i32 %bound, 1023
  %positive = icmp sge i32 %len, 0
  %valid = and i1 %fits, %positive
  br i1 %valid, label %prepare, label %fail
prepare:
  call void @cli_path_dirname(ptr %path, ptr %dir, i32 1024)
  %mk = call i32 @cli_mkdir_p(ptr %dir)
  %exists = icmp ne i32 %mk, 0
  br i1 %exists, label %split, label %fail
split:
  ; Keep the basename verbatim. Reject a trailing separator.
  br label %scan
scan:
  %i = phi i32 [ %n, %split ], [ %prev, %check ]
  %start = icmp eq i32 %i, 0
  br i1 %start, label %leaf, label %check
check:
  %prev = sub i32 %i, 1
  %p = getelementptr i8, ptr %path, i32 %prev
  %c = load i8, ptr %p
  %boundary = icmp eq i8 %c, 47
  br i1 %boundary, label %leaf, label %scan
leaf:
  %empty = icmp eq i32 %i, %n
  %base = getelementptr i8, ptr %path, i32 %i
  br i1 %empty, label %fail, label %parent
parent:
  ; Pin the same parent across creation, cleanup and rename.
  %dfd = call i32 @open_dir_at(i32 -100, ptr %dir, i1 false)
  %ready = icmp sge i32 %dfd, 0
  br i1 %ready, label %choose, label %fail
choose:
  br i1 %exclusive, label %create, label %temporary
temporary:
  %attempt = phi i32 [ 0, %choose ], [ %next, %retry ]
  call void @cli_temp_name(ptr %tmp)
  %same = call i32 @lml_str_eq(ptr %base, ptr %tmp)
  %conflict = icmp ne i32 %same, 0
  br i1 %conflict, label %retry, label %create
create:
  %tries = phi i32 [ 0, %choose ], [ %attempt, %temporary ]
  %name = phi ptr [ %base, %choose ], [ %tmp, %temporary ]
  ; O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW
  %nf = call i32 @cli_linux_o_nofollow()
  %flags = or i32 %nf, 524481
  %fl = zext i32 %flags to i64
  %di = sext i32 %dfd to i64
  %pi = ptrtoint ptr %name to i64
  %fd = call i64 @lml_linux_syscall4_by_id(i32 13, i64 %di, i64 %pi, i64 %fl, i64 420)
  %bad = icmp slt i64 %fd, 0
  br i1 %bad, label %error, label %write
error:
  %collision = icmp eq i64 %fd, -17
  %staging = xor i1 %exclusive, true
  %again = and i1 %collision, %staging
  br i1 %again, label %retry, label %failed
retry:
  %count = phi i32 [ %attempt, %temporary ], [ %tries, %error ]
  %next = add i32 %count, 1
  %more = icmp ult i32 %next, 64
  br i1 %more, label %temporary, label %failed
write:
  %written = call i32 @cli_write_all(i64 %fd, ptr %data, i32 %len)
  %rc = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %fd)
  %closed = icmp eq i64 %rc, 0
  %full = icmp ne i32 %written, 0
  %ok = and i1 %full, %closed
  br i1 %ok, label %publish, label %cleanup
publish:
  br i1 %exclusive, label %success, label %rename
rename:
  %dest = ptrtoint ptr %base to i64
  %mv = call i64 @lml_linux_syscall5_by_id(i32 18, i64 %di, i64 %pi, i64 %di, i64 %dest, i64 0)
  %moved = icmp eq i64 %mv, 0
  br i1 %moved, label %success, label %cleanup
cleanup:
  %removed = call i1 @unlink_at(i32 %dfd, ptr %name, i1 false)
  br label %failed
failed:
  br label %finish
success:
  br label %finish
finish:
  %result = phi i32 [ 0, %failed ], [ 1, %success ]
  %dc = call i1 @close_fd(i32 %dfd)
  ret i32 %result
fail:
  ret i32 0
}

define dso_local i32 @cli_delete_file(ptr %path_u8) nounwind {
entry:
  %r = call i32 @remove_path(ptr %path_u8, i1 false)
  ret i32 %r
}

; Return a descriptor or a negative error. No path component opened for removal may
; resolve through a symbolic link.
define internal i32 @open_dir_at(i32 %parent, ptr %name, i1 %nofollow) nounwind {
entry:
  %dir = call i32 @lml_sys_o_directory()
  %nf = call i32 @cli_linux_o_nofollow()
  %extra = select i1 %nofollow, i32 %nf, i32 0
  %f = or i32 %dir, %extra
  %flags = or i32 %f, 524288
  %fl = zext i32 %flags to i64
  %pi = sext i32 %parent to i64
  %ni = ptrtoint ptr %name to i64
  %r = call i64 @lml_linux_syscall4_by_id(i32 13, i64 %pi, i64 %ni, i64 %fl, i64 0)
  %fd = trunc i64 %r to i32
  ret i32 %fd
}

define internal i1 @close_fd(i32 %fd) nounwind {
entry:
  %fi = sext i32 %fd to i64
  %r = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %fi)
  %ok = icmp eq i64 %r, 0
  ret i1 %ok
}

define internal i1 @unlink_at(i32 %parent, ptr %name, i1 %dir) nounwind {
entry:
  %pi = sext i32 %parent to i64
  %ni = ptrtoint ptr %name to i64
  %flags = select i1 %dir, i64 512, i64 0
  %r = call i64 @lml_linux_syscall3_by_id(i32 15, i64 %pi, i64 %ni, i64 %flags)
  %ok = icmp eq i64 %r, 0
  ret i1 %ok
}

; Consume the directory FD. A null scan context selects deletion.
define internal i1 @walk_dir(i32 %dirfd, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth) nounwind {
entry:
  %child = alloca [1024 x i8], align 1
  %dbuf = alloca [4096 x i8], align 8
  %fd = sext i32 %dirfd to i64
  br label %dloop
dloop:
  %bi = ptrtoint ptr %dbuf to i64
  %n = call i64 @lml_linux_syscall3_by_id(i32 11, i64 %fd, i64 %bi, i64 4096)
  %more = icmp sgt i64 %n, 0
  br i1 %more, label %eloop, label %end_read
eloop:
  %pos = phi i64 [ 0, %dloop ], [ %pos_next, %enext ]
  %at_end = icmp sge i64 %pos, %n
  br i1 %at_end, label %dloop, label %eproc
eproc:
  %ep = getelementptr i8, ptr %dbuf, i64 %pos
  %rlp = getelementptr i8, ptr %ep, i64 16
  %np = getelementptr i8, ptr %ep, i64 19
  %reclen16 = load i16, ptr %rlp, align 2
  %reclen = zext i16 %reclen16 to i64
  %d1 = call i32 @lml_str_eq(ptr %np, ptr @s_dot)
  %d2 = call i32 @lml_str_eq(ptr %np, ptr @s_dotdot)
  %skip = or i32 %d1, %d2
  %is_sk = icmp ne i32 %skip, 0
  br i1 %is_sk, label %enext, label %mk_child
mk_child:
  %deleting = icmp eq ptr %dir_u8, null
  br i1 %deleting, label %unlink, label %scan
unlink:
  ; unlinkat without AT_REMOVEDIR never traverses symlinks or removes dirs.
  %removed = call i1 @unlink_at(i32 %dirfd, ptr %np, i1 false)
  br i1 %removed, label %enext, label %remove_dir
remove_dir:
  %deeper = add i32 %depth, 1
  %deleted = call i1 @cli_remove_dir_recursive_depth(i32 %dirfd, ptr %np, i32 %deeper)
  br i1 %deleted, label %enext, label %fail
scan:
  %fits = call i1 @cli_child_fits(ptr %dir_u8, ptr %np)
  br i1 %fits, label %join, label %fail
join:
  %j1 = call i32 @lml_str_copy(ptr %child, i32 1024, ptr %dir_u8)
  %j2 = call i32 @lml_str_append(ptr %child, i32 1024, ptr @s_slash)
  %j3 = call i32 @lml_str_append(ptr %child, i32 1024, ptr %np)
  %kind = call i32 @cli_path_kind_nofollow(ptr %child)
  switch i32 %kind, label %fail [
    i32 1, label %on_file
    i32 2, label %on_dir
    i32 3, label %on_link
    i32 4, label %enext
  ]
on_link:
  %reg = call i32 @cli_file_exists(ptr %child)
  %regular = icmp ne i32 %reg, 0
  br i1 %regular, label %on_file, label %enext
on_dir:
  %do_rec = icmp ne i32 %recursive, 0
  %skd = call i32 @cli_should_skip_dir(ptr %np)
  %wanted = icmp eq i32 %skd, 0
  %recurse = and i1 %wanted, %do_rec
  br i1 %recurse, label %rec_call, label %enext
rec_call:
  %depth1 = add i32 %depth, 1
  %scanned = call i1 @cli_scan_files_ext_depth(i32 %dirfd, ptr %np, ptr %child, ptr %ext_u8, i32 1, ptr %out_slist, i32 %depth1)
  br i1 %scanned, label %enext, label %fail
on_file:
  %ew = call i32 @lml_str_ends_with(ptr %np, ptr %ext_u8)
  %match = icmp ne i32 %ew, 0
  br i1 %match, label %push_f, label %enext
push_f:
  %ps = call i32 @lml_str_list_push_dup(ptr %out_slist, ptr %child)
  %pushed = icmp ne i32 %ps, 0
  br i1 %pushed, label %enext, label %fail
enext:
  %pos_next = add i64 %pos, %reclen
  br label %eloop
end_read:
  %intr = icmp eq i64 %n, -4
  br i1 %intr, label %dloop, label %check_end
check_end:
  %eof = icmp eq i64 %n, 0
  br label %cleanup
fail:
  br label %cleanup
cleanup:
  %ok = phi i1 [ false, %fail ], [ %eof, %check_end ]
  %closed = call i1 @close_fd(i32 %dirfd)
  %result = and i1 %ok, %closed
  ret i1 %result
}

define internal i1 @cli_remove_dir_recursive_depth(i32 %parent, ptr %name, i32 %depth) nounwind {
entry:
  %deep = icmp uge i32 %depth, 64
  br i1 %deep, label %fail, label %open
open:
  %fd = call i32 @open_dir_at(i32 %parent, ptr %name, i1 true)
  %valid = icmp sge i32 %fd, 0
  br i1 %valid, label %walk, label %fail
walk:
  %ok = call i1 @walk_dir(i32 %fd, ptr null, ptr null, i32 0, ptr null, i32 %depth)
  br i1 %ok, label %remove, label %fail
remove:
  %r = call i1 @unlink_at(i32 %parent, ptr %name, i1 true)
  ret i1 %r
fail:
  ret i1 false
}

; Resolve ancestors one component at a time, pinning the parent of the
; final name across enumeration and unlinkat. Reject roots and dot targets.
define internal i32 @remove_path(ptr %path, i1 %directory) nounwind {
entry:
  %buf = alloca [4096 x i8], align 1
  %len = call i32 @lml_str_len(ptr %path)
  %fits = icmp ult i32 %len, 4096
  br i1 %fits, label %copy, label %fail
copy:
  %n = call i32 @lml_str_copy(ptr %buf, i32 4096, ptr %path)
  call void @cli_path_norm_slashes(ptr %buf)
  %c = load i8, ptr %buf
  %abs = icmp eq i8 %c, 47
  br i1 %abs, label %root, label %begin
root:
  %rootfd = call i32 @open_dir_at(i32 -100, ptr @s_slash, i1 true)
  %valid = icmp sge i32 %rootfd, 0
  %after = getelementptr i8, ptr %buf, i64 1
  br i1 %valid, label %begin, label %fail
begin:
  %parent = phi i32 [ -100, %copy ], [ %rootfd, %root ], [ %fd, %advance ]
  %name = phi ptr [ %buf, %copy ], [ %after, %root ], [ %next, %advance ]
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
  %fd = call i32 @open_dir_at(i32 %parent, ptr %name, i1 true)
  %owned = icmp sge i32 %parent, 0
  br i1 %owned, label %drop, label %advance
drop:
  %closed = call i1 @close_fd(i32 %parent)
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
  %ul = call i1 @unlink_at(i32 %parent, ptr %name, i1 false)
  br label %finish
finish:
  %ok = phi i1 [ false, %leaf ], [ %rm, %tree ], [ %ul, %file ]
  %close = icmp sge i32 %parent, 0
  br i1 %close, label %release, label %done
release:
  %rc = call i1 @close_fd(i32 %parent)
  br label %done
done:
  %r = zext i1 %ok to i32
  ret i32 %r
fail:
  ret i32 0
}

define dso_local i32 @cli_remove_rel_dir_in_cwd(ptr %rel_name) nounwind {
entry:
  %valid = call i1 @cli_posix_valid_child(ptr %rel_name)
  br i1 %valid, label %remove, label %fail
remove:
  %ok = call i1 @cli_remove_dir_recursive_depth(i32 -100, ptr %rel_name, i32 0)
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
  %fd = call i32 @open_dir_at(i32 %parent, ptr %name, i1 %sub)
  %valid = icmp sge i32 %fd, 0
  br i1 %valid, label %walk, label %fail
walk:
  %r = call i1 @walk_dir(i32 %fd, ptr %dir, ptr %ext, i32 %recursive, ptr %out, i32 %depth)
  ret i1 %r
fail:
  ret i1 false
}

define dso_local i32 @cli_scan_files_ext_checked(ptr %dir, ptr %ext, i32 %recursive, ptr %out_list) nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %out_list, i64 0, i32 1
  %start = load i32, ptr %lp
  %ok = call i1 @cli_scan_files_ext_depth(i32 -100, ptr %dir, ptr %dir, ptr %ext, i32 %recursive, ptr %out_list, i32 0)
  br i1 %ok, label %done, label %fail
fail:
  call void @lml_str_list_truncate(ptr %out_list, i32 %start)
  ret i32 0
done:
  ret i32 1
}

; ============================================================================
; Host-specific tool lookup (see os_posix.ll)
; ============================================================================

@s_tool_dirs = private unnamed_addr constant [24 x i8] c"/usr/bin:/usr/local/bin\00"

define hidden ptr @cli_default_tool_path() nounwind memory(none) {
entry:
  ret ptr @s_tool_dirs
}

define hidden i32 @cli_posix_x_ok(ptr %path_u8) nounwind {
entry:
  ; faccessat(AT_FDCWD=-100, path, X_OK=1) == 0
  %ar = call i64 @cli_linux_faccessat(i64 -100, ptr %path_u8, i64 1)
  %xok = icmp eq i64 %ar, 0
  %res = zext i1 %xok to i32
  ret i32 %res
}
