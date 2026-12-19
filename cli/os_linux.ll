; cli/os_linux.ll -- Linux OS, filesystem, path, process runner
; (clone + execve + pipe2 + wait4), and toolchain discovery (arch-independent;
; uses @lml_linux_syscall{1..6}_by_id from lml/core).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; lml/core imports
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @lml_alloc_zero(i64)
declare void @lml_free(ptr)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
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
declare ptr @lml_os_envp()
declare i64 @lml_linux_syscall1_by_id(i32, i64)
declare i64 @lml_linux_syscall2_by_id(i32, i64, i64)
declare i64 @lml_linux_syscall3_by_id(i32, i64, i64, i64)
declare i64 @lml_linux_syscall4_by_id(i32, i64, i64, i64, i64)
declare i64 @lml_linux_syscall5_by_id(i32, i64, i64, i64, i64, i64)

; cli/os_linux_x64/arm64 arch imports
declare i32 @cli_linux_o_nofollow()
declare i64 @cli_linux_faccessat(i64, ptr, i64)
declare i32 @cli_linux_getpid()
declare i64 @cli_linux_clear_cloexec(i64)
declare i64 @cli_linux_sched_getaffinity(ptr, i64)

; Shared CLI imports
declare void @cli_path_norm_slashes(ptr)
declare void @cli_path_dirname(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_write_all(i64, ptr, i32)
declare i1 @cli_posix_valid_child(ptr)
declare i32 @cli_find_tool(ptr, ptr, i32)
declare i32 @cli_slist_push(ptr, ptr)
declare ptr @cli_slist_get(ptr, i32)
declare i32 @cli_should_skip_dir(ptr)
declare void @cli_slist_rollback(ptr, i32)
declare void @cli_temp_name(ptr)
declare i1 @cli_child_fits(ptr, ptr)

; Entry point implemented by cli/cli_main.ll or tests/test_all.ll
declare i32 @lml_entry()

; String constants
@s_null = private constant [10 x i8] c"/dev/null\00"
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

; statx(AT_FDCWD=-100, path, flags=0, mask=STATX_BASIC_STATS(2047), stx_256)
define internal i32 @cli_statx(ptr %path_u8, ptr %stx_buf) nounwind {
entry:
  %pi = ptrtoint ptr %path_u8 to i64
  %bi = ptrtoint ptr %stx_buf to i64
  ; sys id 19 = statx
  %r = call i64 @lml_linux_syscall5_by_id(i32 19, i64 -100, i64 %pi, i64 0, i64 2047, i64 %bi)
  %ok = icmp eq i64 %r, 0
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local i32 @cli_dir_is_case_insensitive(ptr %dir) nounwind {
entry:
  ret i32 0
}

; Strip trailing separators before no-follow lookup, without modifying the caller.
define dso_local i32 @cli_path_kind_nofollow(ptr %p) nounwind {
entry:
  %path = alloca [4096 x i8], align 1
  %st = alloca [256 x i8], align 8
  %len = call i32 @lml_str_len(ptr %p)
  %fits = icmp ult i32 %len, 4096
  br i1 %fits, label %copy, label %fail
copy:
  %n = call i32 @lml_str_copy(ptr %path, i32 4096, ptr %p)
  call void @cli_path_norm_slashes(ptr %path)
  %pi = ptrtoint ptr %path to i64
  %si = ptrtoint ptr %st to i64
  %r = call i64 @lml_linux_syscall5_by_id(i32 19, i64 -100, i64 %pi, i64 256, i64 2047, i64 %si)
  %ok = icmp eq i64 %r, 0
  br i1 %ok, label %classify, label %error
error:
  %errno = sub i64 0, %r
  %e = trunc i64 %errno to i32
  %missing = icmp eq i32 %e, 2
  %notdir = icmp eq i32 %e, 20
  %absent = or i1 %missing, %notdir
  %status = select i1 %absent, i32 0, i32 -1
  ret i32 %status
classify:
  %mp = getelementptr i8, ptr %st, i64 28
  %mode = load i16, ptr %mp
  %ft = and i16 %mode, -4096
  switch i16 %ft, label %other [
    i16 -32768, label %file
    i16 16384, label %dir
    i16 -24576, label %link
  ]
file:
  ret i32 1
dir:
  ret i32 2
link:
  ret i32 3
other:
  ret i32 4
fail:
  ret i32 -1
}

; Returns mtime in nanoseconds since Unix epoch (at least 1 if exists), or 0 if missing.
define dso_local i64 @cli_file_mtime(ptr %path_u8) nounwind {
entry:
  %stx = alloca [256 x i8], align 8
  %ok = call i32 @cli_statx(ptr %path_u8, ptr %stx)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %pack, label %ret0
pack:
  %sp = getelementptr i8, ptr %stx, i64 112
  %np = getelementptr i8, ptr %stx, i64 120
  %sec = load i64, ptr %sp, align 8
  %nsec = load i32, ptr %np, align 4
  %ns64 = zext i32 %nsec to i64
  %s_ns = mul i64 %sec, 1000000000
  %tot = add i64 %s_ns, %ns64
  %is_z = icmp eq i64 %tot, 0
  %res = select i1 %is_z, i64 1, i64 %tot
  ret i64 %res
ret0:
  ret i64 0
}

define dso_local i64 @cli_file_size(ptr %path_u8) nounwind {
entry:
  %stx = alloca [256 x i8], align 8
  %ok = call i32 @cli_statx(ptr %path_u8, ptr %stx)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %load_sz, label %ret0
load_sz:
  %psz = getelementptr i8, ptr %stx, i64 40
  %sz64 = load i64, ptr %psz, align 8
  ret i64 %sz64
ret0:
  ret i64 0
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
  %ps = call i32 @cli_slist_push(ptr %out_slist, ptr %child)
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
  call void @cli_slist_rollback(ptr %out_list, i32 %start)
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

; ============================================================================
; Process Runner (clone + execve + pipe2 + wait4, direct argv array)
; ============================================================================

define dso_local i32 @cli_run_argv(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code) nounwind {
entry:
  %r = call i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 false)
  ret i32 %r
}

define dso_local i32 @cli_run_argv_stdout(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit) nounwind {
entry:
  %valid = icmp ne ptr %out_stdout, null
  br i1 %valid, label %run, label %fail
run:
  %r = call i32 @run_child(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit, i1 true)
  ret i32 %r
fail:
  ret i32 0
}

define internal i1 @redirect_fd(i64 %from, i64 %to) nounwind {
entry:
  %same = icmp eq i64 %from, %to
  br i1 %same, label %clear, label %dup
clear:
  %fc = call i64 @cli_linux_clear_cloexec(i64 %from)
  %ok = icmp eq i64 %fc, 0
  ret i1 %ok
dup:
  %d = call i64 @lml_linux_syscall3_by_id(i32 16, i64 %from, i64 %to, i64 0)
  %good = icmp eq i64 %d, %to
  ret i1 %good
}

define internal i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 %stdout_only) nounwind {
entry:
  %exe_path = alloca [4096 x i8], align 1
  ; A successful exec closes the status writer without sending a byte.
  ; This distinguishes setup failure from a real child exit code of 127.
  %status_pipe = alloca [2 x i32], align 4
  %pipefds = alloca [2 x i32], align 4
  %chunk = alloca [4096 x i8], align 1
  %wstatus = alloca i32, align 4
  %cap_ok = alloca i32, align 4
  store i32 1, ptr %cap_ok, align 4

  %has_ec = icmp ne ptr %out_exit_code, null
  br i1 %has_ec, label %z_ec, label %chk_args
z_ec:
  store i32 -1, ptr %out_exit_code, align 4
  br label %chk_args
chk_args:
  %not_null = icmp ne ptr %argv_list, null
  br i1 %not_null, label %read_argc, label %ret0
read_argc:
  %lp = getelementptr %struct.LmlStrList, ptr %argv_list, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %has_args = icmp sgt i32 %argc, 0
  br i1 %has_args, label %resolve_exe, label %ret0
resolve_exe:
  %prog0 = call ptr @cli_slist_get(ptr %argv_list, i32 0)
  %found = call i32 @cli_find_tool(ptr %prog0, ptr %exe_path, i32 4096)
  %ok_exe = icmp ne i32 %found, 0
  br i1 %ok_exe, label %build_argv, label %ret0
build_argv:
  %argc_ok = icmp slt i32 %argc, 268435456
  br i1 %argc_ok, label %alloc_argv, label %ret0
alloc_argv:
  %n1 = add i32 %argc, 1
  %n64 = zext i32 %n1 to i64
  %bytes = shl i64 %n64, 3
  %argv_arr = call ptr @lml_alloc_zero(i64 %bytes)
  %av_ok = icmp ne ptr %argv_arr, null
  br i1 %av_ok, label %fill_argv, label %ret0
fill_argv:
  %ip = getelementptr %struct.LmlStrList, ptr %argv_list, i64 0, i32 0
  %items = load ptr, ptr %ip, align 8
  %cnt64 = zext i32 %argc to i64
  %cp_bytes = shl i64 %cnt64, 3
  %mc = call ptr @memcpy(ptr %argv_arr, ptr %items, i64 %cp_bytes)
  %end_slot = getelementptr ptr, ptr %argv_arr, i64 %cnt64
  store ptr null, ptr %end_slot, align 8

  %do_cap = icmp ne ptr %capture_buf, null
  br i1 %do_cap, label %mk_pipe, label %status_open
mk_pipe:
  %pfi = ptrtoint ptr %pipefds to i64
  ; sys id 17 = pipe2(pipefds, O_CLOEXEC=524288)
  %pr = call i64 @lml_linux_syscall2_by_id(i32 17, i64 %pfi, i64 524288)
  %pok = icmp eq i64 %pr, 0
  br i1 %pok, label %status_open, label %fail_argv
status_open:
  %status_w = getelementptr i32, ptr %status_pipe, i64 1
  %spi = ptrtoint ptr %status_pipe to i64
  %sr = call i64 @lml_linux_syscall2_by_id(i32 17, i64 %spi, i64 524288)
  %sok = icmp eq i64 %sr, 0
  br i1 %sok, label %status_ready, label %fail_pipe
status_ready:
  %err_rd = load i32, ptr %status_pipe
  %err_wr = load i32, ptr %status_w
  %ew = sext i32 %err_wr to i64
  %erfd = sext i32 %err_rd to i64
  br label %do_clone
fail_status:
  %sr1 = call i1 @close_fd(i32 %err_rd)
  %sr2 = call i1 @close_fd(i32 %err_wr)
  br label %fail_pipe
do_clone:
  ; sys id 6 = clone(SIGCHLD=17, 0, 0, 0, 0) -- portable across x86_64 & aarch64
  %pid = call i64 @lml_linux_syscall5_by_id(i32 6, i64 17, i64 0, i64 0, i64 0, i64 0)
  %is_err = icmp slt i64 %pid, 0
  br i1 %is_err, label %fail_status, label %chk_child
chk_child:
  %is_child = icmp eq i64 %pid, 0
  br i1 %is_child, label %child_proc, label %parent_proc

child_proc:
  %discard = call i1 @close_fd(i32 %err_rd)
  %has_cwd = icmp ne ptr %cwd_u8, null
  br i1 %has_cwd, label %child_chdir, label %child_redir
child_chdir:
  %cwdi = ptrtoint ptr %cwd_u8 to i64
  ; sys id 10 = chdir(cwd_u8)
  %cdr = call i64 @lml_linux_syscall1_by_id(i32 10, i64 %cwdi)
  %cd_bad = icmp slt i64 %cdr, 0
  br i1 %cd_bad, label %child_fail_cd, label %child_redir
child_fail_cd:
  br label %child_error
child_redir:
  br i1 %do_cap, label %child_dup, label %child_exec
child_dup:
  %rd_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 0
  %wr_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 1
  %rdfd = load i32, ptr %rd_p, align 4
  %wrfd = load i32, ptr %wr_p, align 4
  %rdfd64 = sext i32 %rdfd to i64
  %wrfd64 = sext i32 %wrfd to i64
  %c_rd = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %rdfd64)
  %out_ok = call i1 @redirect_fd(i64 %wrfd64, i64 1)
  br i1 %out_ok, label %stderr, label %child_error
stderr:
  br i1 %stdout_only, label %devnull, label %merge
devnull:
  %ni = ptrtoint ptr @s_null to i64
  %nullfd = call i64 @lml_linux_syscall4_by_id(i32 13, i64 -100, i64 %ni, i64 524289, i64 0)
  %valid = icmp sge i64 %nullfd, 0
  br i1 %valid, label %redirect, label %child_error
merge:
  br label %redirect
redirect:
  %source = phi i64 [ %nullfd, %devnull ], [ %wrfd64, %merge ]
  %err_ok = call i1 @redirect_fd(i64 %source, i64 2)
  br i1 %err_ok, label %check_wr, label %child_error
check_wr:
  %gt2 = icmp sgt i32 %wrfd, 2
  br i1 %gt2, label %close_wr_c, label %child_exec
close_wr_c:
  %cw_c = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %wrfd64)
  br label %child_exec
child_exec:
  %exi = ptrtoint ptr %exe_path to i64
  %avi = ptrtoint ptr %argv_arr to i64
  %envp = call ptr @lml_os_envp()
  %evi = ptrtoint ptr %envp to i64
  ; sys id 7 = execve(exe_path, argv_arr, envp)
  %er = call i64 @lml_linux_syscall3_by_id(i32 7, i64 %exi, i64 %avi, i64 %evi)
  br label %child_error
child_error:
  %exit_status = phi i32 [ 126, %child_fail_cd ], [ 127, %child_dup ], [ 127, %devnull ], [ 127, %redirect ], [ 127, %child_exec ]
  %reported = call i32 @cli_write_all(i64 %ew, ptr @s_null, i32 1)
  call void @lml_exit(i32 %exit_status)
  unreachable

parent_proc:
  %discard_wr = call i1 @close_fd(i32 %err_wr)
  br label %read_status
read_status:
  %buf_i = ptrtoint ptr %chunk to i64
  %nr = call i64 @lml_linux_syscall3_by_id(i32 0, i64 %erfd, i64 %buf_i, i64 1)
  %again = icmp eq i64 %nr, -4
  %exec_ok = icmp eq i64 %nr, 0
  br i1 %again, label %read_status, label %status_done
status_done:
  %discard_rd = call i1 @close_fd(i32 %err_rd)
  %started = zext i1 %exec_ok to i32
  store i32 %started, ptr %cap_ok
  br i1 %do_cap, label %parent_cap, label %wait_loop
parent_cap:
  %prd_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 0
  %pwr_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 1
  %prdfd = load i32, ptr %prd_p, align 4
  %pwrfd = load i32, ptr %pwr_p, align 4
  %prdfd64 = sext i32 %prdfd to i64
  %pwrfd64 = sext i32 %pwrfd to i64
  %cpw = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %pwrfd64)
  br label %cap_loop
cap_loop:
  %chi = ptrtoint ptr %chunk to i64
  %rn = call i64 @lml_linux_syscall3_by_id(i32 0, i64 %prdfd64, i64 %chi, i64 4096)
  %reintr = icmp eq i64 %rn, -4
  br i1 %reintr, label %cap_loop, label %cap_chk
cap_chk:
  %rpos = icmp sgt i64 %rn, 0
  br i1 %rpos, label %cap_push, label %cap_close
cap_push:
  %co_cur = load i32, ptr %cap_ok, align 4
  %co_live = icmp ne i32 %co_cur, 0
  br i1 %co_live, label %cap_push_do, label %cap_loop
cap_push_do:
  %rn32 = trunc i64 %rn to i32
  %pb = call i32 @lml_buf_push_bytes(ptr %capture_buf, ptr %chunk, i32 %rn32)
  %pb_ok = icmp ne i32 %pb, 0
  br i1 %pb_ok, label %cap_loop, label %cap_oom
cap_oom:
  store i32 0, ptr %cap_ok, align 4
  br label %cap_loop
cap_close:
  %clean = icmp eq i64 %rn, 0
  br i1 %clean, label %close_reader, label %read_error
read_error:
  store i32 0, ptr %cap_ok
  br label %close_reader
close_reader:
  %cpr = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %prdfd64)
  br label %wait_loop
wait_loop:
  store i32 0, ptr %wstatus, align 4
  %wsi = ptrtoint ptr %wstatus to i64
  ; sys id 8 = wait4(pid, &wstatus, 0, NULL)
  %wr = call i64 @lml_linux_syscall4_by_id(i32 8, i64 %pid, i64 %wsi, i64 0, i64 0)
  %weintr = icmp eq i64 %wr, -4
  br i1 %weintr, label %wait_loop, label %chk_wait
chk_wait:
  %werr = icmp slt i64 %wr, 0
  br i1 %werr, label %fail_argv, label %decode_st
decode_st:
  br i1 %has_ec, label %st_ec, label %ok_free
st_ec:
  %ws = load i32, ptr %wstatus, align 4
  %sig = and i32 %ws, 127
  %exited = icmp eq i32 %sig, 0
  %code_sh = lshr i32 %ws, 8
  %code_norm = and i32 %code_sh, 255
  %code_sig = add i32 %sig, 128
  %final_ec = select i1 %exited, i32 %code_norm, i32 %code_sig
  store i32 %final_ec, ptr %out_exit_code, align 4
  br label %ok_free
ok_free:
  call void @lml_free(ptr %argv_arr)
  %co_fin = load i32, ptr %cap_ok, align 4
  %co_fin_ok = icmp ne i32 %co_fin, 0
  br i1 %co_fin_ok, label %ret1, label %ret0
ret1:
  ret i32 1

fail_pipe:
  br i1 %do_cap, label %cl_pf, label %fail_argv
cl_pf:
  %frd_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 0
  %fwr_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 1
  %frd = load i32, ptr %frd_p, align 4
  %fwr = load i32, ptr %fwr_p, align 4
  %frd64 = sext i32 %frd to i64
  %fwr64 = sext i32 %fwr to i64
  %cf1 = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %frd64)
  %cf2 = call i64 @lml_linux_syscall1_by_id(i32 2, i64 %fwr64)
  br label %fail_argv
fail_argv:
  call void @lml_free(ptr %argv_arr)
  br label %ret0
ret0:
  ret i32 0
}

; ============================================================================
; Parallel Process Execution & CPU Count (clone + execve + wait4(-1))
; ============================================================================

define dso_local i32 @cli_supports_parallel() nounwind memory(none) {
entry:
  ret i32 1
}

define dso_local i32 @cli_cpu_count() nounwind {
entry:
  %mask = alloca [128 x i8], align 8
  %n = call i64 @cli_linux_sched_getaffinity(ptr %mask, i64 128)
  %ok = icmp sgt i64 %n, 0
  br i1 %ok, label %clamp, label %fallback
clamp:
  %gt128 = icmp sgt i64 %n, 128
  %lim = select i1 %gt128, i64 128, i64 %n
  br label %bloop
bloop:
  %i = phi i64 [ 0, %clamp ], [ %i1, %bnext ]
  %cnt = phi i32 [ 0, %clamp ], [ %cnt_b, %bnext ]
  %done = icmp sge i64 %i, %lim
  br i1 %done, label %fin, label %load_b
load_b:
  %bp = getelementptr i8, ptr %mask, i64 %i
  %b0 = load i8, ptr %bp, align 1
  br label %pop_loop
pop_loop:
  %b = phi i8 [ %b0, %load_b ], [ %b_next, %pop_step ]
  %c = phi i32 [ %cnt, %load_b ], [ %c1, %pop_step ]
  %nz = icmp ne i8 %b, 0
  br i1 %nz, label %pop_step, label %bnext
pop_step:
  %bm1 = sub i8 %b, 1
  %b_next = and i8 %b, %bm1
  %c1 = add i32 %c, 1
  br label %pop_loop
bnext:
  %cnt_b = phi i32 [ %c, %pop_loop ]
  %i1 = add nuw i64 %i, 1
  br label %bloop
fin:
  %pos = icmp sgt i32 %cnt, 0
  %res = select i1 %pos, i32 %cnt, i32 1
  ret i32 %res
fallback:
  ret i32 4
}

; Spawns a child process without waiting. Returns child pid (>0) on success, 0 on failure.
define dso_local i64 @cli_spawn_argv(ptr %argv_list, ptr %cwd_u8) nounwind {
entry:
  %exe_path = alloca [4096 x i8], align 1
  %not_null = icmp ne ptr %argv_list, null
  br i1 %not_null, label %read_argc, label %ret0
read_argc:
  %lp = getelementptr %struct.LmlStrList, ptr %argv_list, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %has_args = icmp sgt i32 %argc, 0
  br i1 %has_args, label %resolve_exe, label %ret0
resolve_exe:
  %prog0 = call ptr @cli_slist_get(ptr %argv_list, i32 0)
  %found = call i32 @cli_find_tool(ptr %prog0, ptr %exe_path, i32 4096)
  %ok_exe = icmp ne i32 %found, 0
  br i1 %ok_exe, label %build_argv, label %ret0
build_argv:
  %argc_ok = icmp slt i32 %argc, 268435456
  br i1 %argc_ok, label %alloc_argv, label %ret0
alloc_argv:
  %n1 = add i32 %argc, 1
  %n64 = zext i32 %n1 to i64
  %bytes = shl i64 %n64, 3
  %argv_arr = call ptr @lml_alloc_zero(i64 %bytes)
  %av_ok = icmp ne ptr %argv_arr, null
  br i1 %av_ok, label %fill_argv, label %ret0
fill_argv:
  %ip = getelementptr %struct.LmlStrList, ptr %argv_list, i64 0, i32 0
  %items = load ptr, ptr %ip, align 8
  %cnt64 = zext i32 %argc to i64
  %cp_bytes = shl i64 %cnt64, 3
  %mc = call ptr @memcpy(ptr %argv_arr, ptr %items, i64 %cp_bytes)
  %end_slot = getelementptr ptr, ptr %argv_arr, i64 %cnt64
  store ptr null, ptr %end_slot, align 8
  ; sys id 6 = clone(SIGCHLD=17, 0, 0, 0, 0)
  %pid = call i64 @lml_linux_syscall5_by_id(i32 6, i64 17, i64 0, i64 0, i64 0, i64 0)
  %is_err = icmp slt i64 %pid, 0
  br i1 %is_err, label %fail_argv, label %chk_child
chk_child:
  %is_child = icmp eq i64 %pid, 0
  br i1 %is_child, label %child_proc, label %parent_ok
child_proc:
  %has_cwd = icmp ne ptr %cwd_u8, null
  br i1 %has_cwd, label %child_chdir, label %child_exec
child_chdir:
  %cwdi = ptrtoint ptr %cwd_u8 to i64
  %cdr = call i64 @lml_linux_syscall1_by_id(i32 10, i64 %cwdi)
  %cd_bad = icmp slt i64 %cdr, 0
  br i1 %cd_bad, label %child_fail_cd, label %child_exec
child_fail_cd:
  call void @lml_exit(i32 126)
  unreachable
child_exec:
  %exi = ptrtoint ptr %exe_path to i64
  %avi = ptrtoint ptr %argv_arr to i64
  %envp = call ptr @lml_os_envp()
  %evi = ptrtoint ptr %envp to i64
  %er = call i64 @lml_linux_syscall3_by_id(i32 7, i64 %exi, i64 %avi, i64 %evi)
  call void @lml_exit(i32 127)
  unreachable
parent_ok:
  call void @lml_free(ptr %argv_arr)
  ret i64 %pid
fail_argv:
  call void @lml_free(ptr %argv_arr)
  br label %ret0
ret0:
  ret i64 0
}

; Waits for any child process (wait4(-1)). Returns reaped pid (>0), or 0 on error.
define dso_local i64 @cli_wait_any(ptr %out_exit_code) nounwind {
entry:
  %wstatus = alloca i32, align 4
  %has_ec = icmp ne ptr %out_exit_code, null
  br i1 %has_ec, label %z_ec, label %wait_loop
z_ec:
  store i32 -1, ptr %out_exit_code, align 4
  br label %wait_loop
wait_loop:
  store i32 0, ptr %wstatus, align 4
  %wsi = ptrtoint ptr %wstatus to i64
  ; sys id 8 = wait4(-1, &wstatus, 0, NULL)
  %wr = call i64 @lml_linux_syscall4_by_id(i32 8, i64 -1, i64 %wsi, i64 0, i64 0)
  %weintr = icmp eq i64 %wr, -4
  br i1 %weintr, label %wait_loop, label %chk_wait
chk_wait:
  %ok = icmp sgt i64 %wr, 0
  br i1 %ok, label %decode_st, label %ret0
decode_st:
  br i1 %has_ec, label %st_ec, label %done
st_ec:
  %ws = load i32, ptr %wstatus, align 4
  %sig = and i32 %ws, 127
  %exited = icmp eq i32 %sig, 0
  %code_sh = lshr i32 %ws, 8
  %code_norm = and i32 %code_sh, 255
  %code_sig = add i32 %sig, 128
  %final_ec = select i1 %exited, i32 %code_norm, i32 %code_sig
  store i32 %final_ec, ptr %out_exit_code, align 4
  br label %done
done:
  ret i64 %wr
ret0:
  ret i64 0
}
