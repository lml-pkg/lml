; cli/os_macos.ll -- macOS OS, filesystem, path, process runner
; (fork + execve + pipe + waitpid), and toolchain discovery
; (uses lml/core and cli/os_macos_arm64.ll for inode APIs).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; lml/core imports
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @lml_alloc_zero(i64)
declare void @lml_free(ptr)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_ascii_icase(ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare void @lml_exit(i32)

; lml/core macOS arch & startup imports
declare ptr @lml_arch_macos_triple()
declare void @lml_macos_save_startup(i32, ptr, ptr)
declare ptr @lml_os_envp()

; macOS inode imports
declare i32 @lml_macos_stat(ptr, ptr)
declare i32 @cli_darwin_lstat(ptr, ptr)
declare ptr @lml_macos_readdir(ptr)

; libSystem.B.dylib POSIX imports
declare ptr @__error()
declare i32 @getpid()
declare i32 @access(ptr, i32)
declare i32 @chdir(ptr)
declare i32 @open(ptr, i32, ...)
declare i64 @read(i32, ptr, i64)
declare i32 @close(i32)
declare i64 @pathconf(ptr, i32)
declare i32 @openat(i32, ptr, i32, ...)
declare i32 @unlinkat(i32, ptr, i32)
declare i32 @renameat(i32, ptr, i32, ptr)
declare ptr @cli_darwin_fdopendir(i32)
declare i32 @closedir(ptr)
declare i32 @fcntl(i32, i32, ...)
declare i32 @pipe(ptr)
declare i32 @fork()
declare i32 @dup2(i32, i32)
declare i32 @execve(ptr, ptr, ptr)
declare i64 @sysconf(i32)
declare i32 @waitpid(i32, ptr, i32)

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
@s_host_os = private unnamed_addr constant [6 x i8] c"macos\00", align 1
@s_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@s_dotdot = private unnamed_addr constant [3 x i8] c"..\00", align 1
@s_slash = private unnamed_addr constant [2 x i8] c"/\00", align 1

; ============================================================================
; Entry Point & Host Identity
; ============================================================================

define dso_local i32 @main(i32 %argc, ptr %argv, ptr %envp) nounwind {
entry:
  call void @lml_macos_save_startup(i32 %argc, ptr %argv, ptr %envp)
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
  %r = call ptr @lml_arch_macos_triple()
  ret ptr %r
}

define dso_local i32 @cli_is_case_insensitive_fs() nounwind memory(none) {
entry:
  ret i32 1
}

; ============================================================================
; Process ID
; ============================================================================

define dso_local i32 @cli_get_pid() nounwind {
entry:
  %p = call i32 @getpid()
  ret i32 %p
}

; ============================================================================
; File & Directory Operations (macOS libSystem.B.dylib, 64-bit inode ABI)
; struct stat (144 B): st_mode @ 4 (u16), st_mtimespec @ 48 (i64,i64), st_size @ 96 (i64)
; struct dirent: d_type @ 20 (u8), d_name @ 21
; ============================================================================

define dso_local i32 @cli_dir_is_case_insensitive(ptr %dir) nounwind {
entry:
  %sensitive = call i64 @pathconf(ptr %dir, i32 11) ; _PC_CASE_SENSITIVE
  %known = icmp eq i64 %sensitive, 0
  %r = zext i1 %known to i32
  ret i32 %r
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
  %r = call i32 @cli_darwin_lstat(ptr %path, ptr %st)
  %ok = icmp eq i32 %r, 0
  br i1 %ok, label %classify, label %error
error:
  %ep = call ptr @__error()
  %e = load i32, ptr %ep
  %missing = icmp eq i32 %e, 2
  %notdir = icmp eq i32 %e, 20
  %absent = or i1 %missing, %notdir
  %status = select i1 %absent, i32 0, i32 -1
  ret i32 %status
classify:
  %mp = getelementptr i8, ptr %st, i64 4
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

define dso_local i64 @cli_file_mtime(ptr %path_u8) nounwind {
entry:
  %st = alloca [144 x i8], align 8
  %r = call i32 @lml_macos_stat(ptr %path_u8, ptr %st)
  %ok = icmp eq i32 %r, 0
  br i1 %ok, label %pack, label %ret0
pack:
  %sp = getelementptr i8, ptr %st, i64 48
  %np = getelementptr i8, ptr %st, i64 56
  %sec = load i64, ptr %sp, align 8
  %nsec = load i64, ptr %np, align 8
  %s_ns = mul i64 %sec, 1000000000
  %tot = add i64 %s_ns, %nsec
  %is_z = icmp eq i64 %tot, 0
  %res = select i1 %is_z, i64 1, i64 %tot
  ret i64 %res
ret0:
  ret i64 0
}

define dso_local i64 @cli_file_size(ptr %path_u8) nounwind {
entry:
  %st = alloca [144 x i8], align 8
  %r = call i32 @lml_macos_stat(ptr %path_u8, ptr %st)
  %ok = icmp eq i32 %r, 0
  br i1 %ok, label %load_sz, label %ret0
load_sz:
  %psz = getelementptr i8, ptr %st, i64 96
  %sz64 = load i64, ptr %psz, align 8
  ret i64 %sz64
ret0:
  ret i64 0
}

declare i32 @pthread_sigmask(i32, ptr, ptr)
declare i32 @sigpending(ptr)
declare i32 @sigwait(ptr, ptr)

; Block SIGPIPE only on this thread while writing. Consume a newly
; generated signal before restoring an originally unblocked mask.
define dso_local i32 @cli_out_n_checked(ptr %buf, i32 %len) nounwind {
entry:
  %set = alloca i32
  %old = alloca i32
  %pending = alloca i32
  %signo = alloca i32
  store i32 4096, ptr %set
  %rc = call i32 @pthread_sigmask(i32 1, ptr %set, ptr %old)
  %blocked = icmp eq i32 %rc, 0
  br i1 %blocked, label %write, label %fail
write:
  %ok = call i32 @cli_write_all(i64 1, ptr %buf, i32 %len)
  %failed = icmp eq i32 %ok, 0
  %mask = load i32, ptr %old
  %bit = and i32 %mask, 4096
  %unblocked = icmp eq i32 %bit, 0
  %check = and i1 %failed, %unblocked
  br i1 %check, label %drain, label %restore
drain:
  %pr = call i32 @sigpending(ptr %pending)
  %valid = icmp eq i32 %pr, 0
  br i1 %valid, label %inspect, label %restore
inspect:
  %bits = load i32, ptr %pending
  %pipe = and i32 %bits, 4096
  %sent = icmp ne i32 %pipe, 0
  br i1 %sent, label %consume, label %restore
consume:
  %wr = call i32 @sigwait(ptr %set, ptr %signo)
  br label %restore
restore:
  %rc2 = call i32 @pthread_sigmask(i32 3, ptr %old, ptr null)
  %restored = icmp eq i32 %rc2, 0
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
  %dfd = call i32 @open_dir_at(i32 -2, ptr %dir, i1 false)
  %ready = icmp sge i32 %dfd, 0
  br i1 %ready, label %choose, label %fail
choose:
  br i1 %exclusive, label %create, label %temporary
temporary:
  %attempt = phi i32 [ 0, %choose ], [ %next, %retry ]
  call void @cli_temp_name(ptr %tmp)
  %same = call i32 @lml_str_eq_ascii_icase(ptr %base, ptr %tmp)
  %conflict = icmp ne i32 %same, 0
  br i1 %conflict, label %retry, label %create
create:
  %tries = phi i32 [ 0, %choose ], [ %attempt, %temporary ]
  %name = phi ptr [ %base, %choose ], [ %tmp, %temporary ]
  ; O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW
  %fd = call i32 (i32, ptr, i32, ...) @openat(i32 %dfd, ptr %name, i32 16780033, i32 420)
  %bad = icmp slt i32 %fd, 0
  br i1 %bad, label %error, label %write
error:
  %ep = call ptr @__error()
  %errno = load i32, ptr %ep
  %collision = icmp eq i32 %errno, 17
  %staging = xor i1 %exclusive, true
  %again = and i1 %collision, %staging
  br i1 %again, label %retry, label %failed
retry:
  %count = phi i32 [ %attempt, %temporary ], [ %tries, %error ]
  %next = add i32 %count, 1
  %more = icmp ult i32 %next, 64
  br i1 %more, label %temporary, label %failed
write:
  %write_fd = zext i32 %fd to i64
  %written = call i32 @cli_write_all(i64 %write_fd, ptr %data, i32 %len)
  %closed = call i1 @close_fd(i32 %fd)
  %full = icmp ne i32 %written, 0
  %ok = and i1 %full, %closed
  br i1 %ok, label %publish, label %cleanup
publish:
  br i1 %exclusive, label %success, label %rename
rename:
  %mv = call i32 @renameat(i32 %dfd, ptr %name, i32 %dfd, ptr %base)
  %moved = icmp eq i32 %mv, 0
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
  ; O_DIRECTORY | O_CLOEXEC, optionally O_NOFOLLOW
  %flags = select i1 %nofollow, i32 17826048, i32 17825792
  %fd = call i32 (i32, ptr, i32, ...) @openat(i32 %parent, ptr %name, i32 %flags)
  ret i32 %fd
}

define internal i1 @close_fd(i32 %fd) nounwind {
entry:
  %r = call i32 @close(i32 %fd)
  %ok = icmp eq i32 %r, 0
  ret i1 %ok
}

define internal i1 @unlink_at(i32 %parent, ptr %name, i1 %dir) nounwind {
entry:
  %flags = select i1 %dir, i32 128, i32 0
  %r = call i32 @unlinkat(i32 %parent, ptr %name, i32 %flags)
  %ok = icmp eq i32 %r, 0
  ret i1 %ok
}

; Consume the directory FD. A null scan context selects deletion.
define internal i1 @walk_dir(i32 %dirfd, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth) nounwind {
entry:
  %child = alloca [1024 x i8], align 1
  %dp = call ptr @cli_darwin_fdopendir(i32 %dirfd)
  %bad = icmp eq ptr %dp, null
  br i1 %bad, label %open_failed, label %loop
open_failed:
  %c = call i1 @close_fd(i32 %dirfd)
  ret i1 false
loop:
  %errno = call ptr @__error()
  store i32 0, ptr %errno
  %ent = call ptr @lml_macos_readdir(ptr %dp)
  %end = icmp eq ptr %ent, null
  br i1 %end, label %end_read, label %proc
proc:
  %np = getelementptr i8, ptr %ent, i64 21
  %d1 = call i32 @lml_str_eq(ptr %np, ptr @s_dot)
  %d2 = call i32 @lml_str_eq(ptr %np, ptr @s_dotdot)
  %skip = or i32 %d1, %d2
  %is_sk = icmp ne i32 %skip, 0
  br i1 %is_sk, label %loop, label %mk_child
mk_child:
  %deleting = icmp eq ptr %dir_u8, null
  br i1 %deleting, label %unlink, label %scan
unlink:
  ; unlinkat without AT_REMOVEDIR never traverses symlinks or removes dirs.
  %removed = call i1 @unlink_at(i32 %dirfd, ptr %np, i1 false)
  br i1 %removed, label %loop, label %remove_dir
remove_dir:
  %deeper = add i32 %depth, 1
  %deleted = call i1 @cli_remove_dir_recursive_depth(i32 %dirfd, ptr %np, i32 %deeper)
  br i1 %deleted, label %loop, label %fail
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
    i32 4, label %loop
  ]
on_link:
  %reg = call i32 @cli_file_exists(ptr %child)
  %regular = icmp ne i32 %reg, 0
  br i1 %regular, label %on_file, label %loop
on_dir:
  %do_rec = icmp ne i32 %recursive, 0
  %skd = call i32 @cli_should_skip_dir(ptr %np)
  %wanted = icmp eq i32 %skd, 0
  %recurse = and i1 %wanted, %do_rec
  br i1 %recurse, label %rec_call, label %loop
rec_call:
  %depth1 = add i32 %depth, 1
  %scanned = call i1 @cli_scan_files_ext_depth(i32 %dirfd, ptr %np, ptr %child, ptr %ext_u8, i32 1, ptr %out_slist, i32 %depth1)
  br i1 %scanned, label %loop, label %fail
on_file:
  %ew = call i32 @lml_str_ends_with(ptr %np, ptr %ext_u8)
  %match = icmp ne i32 %ew, 0
  br i1 %match, label %push_f, label %loop
push_f:
  %ps = call i32 @cli_slist_push(ptr %out_slist, ptr %child)
  %pushed = icmp ne i32 %ps, 0
  br i1 %pushed, label %loop, label %fail
end_read:
  %err = load i32, ptr %errno
  br label %check_end
check_end:
  %eof = icmp eq i32 %err, 0
  br label %cleanup
fail:
  br label %cleanup
cleanup:
  %ok = phi i1 [ false, %fail ], [ %eof, %check_end ]
  %rc = call i32 @closedir(ptr %dp)
  %closed = icmp eq i32 %rc, 0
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
  %rootfd = call i32 @open_dir_at(i32 -2, ptr @s_slash, i1 true)
  %valid = icmp sge i32 %rootfd, 0
  %after = getelementptr i8, ptr %buf, i64 1
  br i1 %valid, label %begin, label %fail
begin:
  %parent = phi i32 [ -2, %copy ], [ %rootfd, %root ], [ %fd, %advance ]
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
  %ok = call i1 @cli_remove_dir_recursive_depth(i32 -2, ptr %rel_name, i32 0)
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
  %ok = call i1 @cli_scan_files_ext_depth(i32 -2, ptr %dir, ptr %dir, ptr %ext, i32 %recursive, ptr %out_list, i32 0)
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

@s_tool_dirs = private unnamed_addr constant [42 x i8] c"/usr/bin:/usr/local/bin:/opt/homebrew/bin\00"

define hidden ptr @cli_default_tool_path() nounwind memory(none) {
entry:
  ret ptr @s_tool_dirs
}

define hidden i32 @cli_posix_x_ok(ptr %path_u8) nounwind {
entry:
  %ar = call i32 @access(ptr %path_u8, i32 1) ; X_OK = 1
  %xok = icmp eq i32 %ar, 0
  %res = zext i1 %xok to i32
  ret i32 %res
}

; ============================================================================
; Process Runner (fork + execve + pipe + waitpid, direct argv array)
; ============================================================================

define dso_local i32 @cli_run_argv(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code) nounwind {
entry:
  %r = call i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 false, ptr null)
  ret i32 %r
}

define dso_local i32 @cli_run_argv_stdout(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit) nounwind {
entry:
  %valid = icmp ne ptr %out_stdout, null
  br i1 %valid, label %run, label %fail
run:
  %r = call i32 @run_child(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit, i1 true, ptr null)
  ret i32 %r
fail:
  ret i32 0
}

define internal i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 %stdout_only, ptr %async_pid) nounwind {
entry:
  %exe_path = alloca [4096 x i8], align 1
  ; A successful exec closes the status writer without sending a byte.
  ; This distinguishes setup failure from a real child exit code of 127.
  %status_pipe = alloca [2 x i32], align 4
  %pipefds = alloca [2 x i32], align 4
  %chunk = alloca [4096 x i8], align 1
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
  %pr = call i32 @pipe(ptr %pipefds)
  %pok = icmp eq i32 %pr, 0
  br i1 %pok, label %status_open, label %fail_argv
status_open:
  %status_w = getelementptr i32, ptr %status_pipe, i64 1
  %sr = call i32 @pipe(ptr %status_pipe)
  %sok = icmp eq i32 %sr, 0
  br i1 %sok, label %status_ready, label %fail_pipe
status_ready:
  %err_rd = load i32, ptr %status_pipe
  %err_wr = load i32, ptr %status_w
  %fr = call i32 (i32, i32, ...) @fcntl(i32 %err_wr, i32 2, i32 1)
  %set = icmp eq i32 %fr, 0
  br i1 %set, label %do_fork, label %fail_status
fail_status:
  %sr1 = call i1 @close_fd(i32 %err_rd)
  %sr2 = call i1 @close_fd(i32 %err_wr)
  br label %fail_pipe
do_fork:
  %pid = call i32 @fork()
  %is_err = icmp slt i32 %pid, 0
  br i1 %is_err, label %fail_status, label %chk_child
chk_child:
  %is_child = icmp eq i32 %pid, 0
  br i1 %is_child, label %child_proc, label %parent_proc

child_proc:
  %discard = call i1 @close_fd(i32 %err_rd)
  %has_cwd = icmp ne ptr %cwd_u8, null
  br i1 %has_cwd, label %child_chdir, label %child_redir
child_chdir:
  %cdr = call i32 @chdir(ptr %cwd_u8)
  %cd_bad = icmp slt i32 %cdr, 0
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
  %c_rd = call i32 @close(i32 %rdfd)
  %d1 = call i32 @dup2(i32 %wrfd, i32 1)
  %out_ok = icmp sge i32 %d1, 0
  br i1 %out_ok, label %stderr, label %child_error
stderr:
  br i1 %stdout_only, label %devnull, label %merge
devnull:
  %nullfd = call i32 (ptr, i32, ...) @open(ptr @s_null, i32 1)
  %valid = icmp sge i32 %nullfd, 0
  br i1 %valid, label %redirect, label %child_error
merge:
  br label %redirect
redirect:
  %source = phi i32 [ %nullfd, %devnull ], [ %wrfd, %merge ]
  %d2 = call i32 @dup2(i32 %source, i32 2)
  %err_ok = icmp sge i32 %d2, 0
  %extra = icmp ne i32 %source, 2
  %close_null = and i1 %stdout_only, %extra
  br i1 %close_null, label %drop_null, label %check_err
drop_null:
  %dn = call i32 @close(i32 %source)
  br label %check_err
check_err:
  br i1 %err_ok, label %check_wr, label %child_error
check_wr:
  %gt2 = icmp sgt i32 %wrfd, 2
  br i1 %gt2, label %close_wr_c, label %child_exec
close_wr_c:
  %cw_c = call i32 @close(i32 %wrfd)
  br label %child_exec
child_exec:
  %envp = call ptr @lml_os_envp()
  %er = call i32 @execve(ptr %exe_path, ptr %argv_arr, ptr %envp)
  br label %child_error
child_error:
  %exit_status = phi i32 [ 126, %child_fail_cd ], [ 127, %child_dup ], [ 127, %devnull ], [ 127, %check_err ], [ 127, %child_exec ]
  %write_fd = zext i32 %err_wr to i64
  %reported = call i32 @cli_write_all(i64 %write_fd, ptr @s_null, i32 1)
  call void @lml_exit(i32 %exit_status)
  unreachable

parent_proc:
  %discard_wr = call i1 @close_fd(i32 %err_wr)
  br label %read_status
read_status:
  %nr = call i64 @read(i32 %err_rd, ptr %chunk, i64 1)
  %exec_ok = icmp eq i64 %nr, 0
  %negative = icmp slt i64 %nr, 0
  %eptr = call ptr @__error()
  %eno = load i32, ptr %eptr
  %interrupted = icmp eq i32 %eno, 4
  %again = and i1 %negative, %interrupted
  br i1 %again, label %read_status, label %status_done
status_done:
  %discard_rd = call i1 @close_fd(i32 %err_rd)
  %started = zext i1 %exec_ok to i32
  store i32 %started, ptr %cap_ok
  ; Only hand successful, non-capturing execs to the compiler queue.
  ; Reap setup failures here so the caller never sees a phantom job.
  %async = icmp ne ptr %async_pid, null
  %detach = and i1 %async, %exec_ok
  br i1 %detach, label %handoff, label %sync
handoff:
  store i32 %pid, ptr %async_pid
  br label %ok_free
sync:
  br i1 %do_cap, label %parent_cap, label %wait_loop
parent_cap:
  %prd_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 0
  %pwr_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 1
  %prdfd = load i32, ptr %prd_p, align 4
  %pwrfd = load i32, ptr %pwr_p, align 4
  %cpw = call i32 @close(i32 %pwrfd)
  br label %cap_loop
cap_loop:
  %rn = call i64 @read(i32 %prdfd, ptr %chunk, i64 4096)
  %rpos = icmp sgt i64 %rn, 0
  br i1 %rpos, label %cap_push, label %cap_chk_err
cap_chk_err:
  %rneg = icmp slt i64 %rn, 0
  br i1 %rneg, label %cap_eintr, label %cap_close
cap_eintr:
  %cep = call ptr @__error()
  %cev = load i32, ptr %cep, align 4
  %is_ce = icmp eq i32 %cev, 4
  br i1 %is_ce, label %cap_loop, label %cap_close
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
  %cpr = call i32 @close(i32 %prdfd)
  br label %wait_loop
wait_loop:
  %joined = call i32 @wait_child(i32 %pid, ptr %out_exit_code)
  %ok_wait = icmp eq i32 %joined, %pid
  br i1 %ok_wait, label %ok_free, label %fail_argv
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
  %cf1 = call i32 @close(i32 %frd)
  %cf2 = call i32 @close(i32 %fwr)
  br label %fail_argv
fail_argv:
  call void @lml_free(ptr %argv_arr)
  br label %ret0
ret0:
  ret i32 0
}

define internal i32 @wait_child(i32 %pid, ptr %out_exit_code) nounwind {
entry:
  %wstatus = alloca i32, align 4
  %has_ec = icmp ne ptr %out_exit_code, null
  br label %wait_loop
wait_loop:
  store i32 0, ptr %wstatus, align 4
  %wr = call i32 @waitpid(i32 %pid, ptr %wstatus, i32 0)
  %wneg = icmp slt i32 %wr, 0
  br i1 %wneg, label %w_eintr, label %decode_st
w_eintr:
  %wep = call ptr @__error()
  %wev = load i32, ptr %wep, align 4
  %is_we = icmp eq i32 %wev, 4
  br i1 %is_we, label %wait_loop, label %fail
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
  ret i32 %wr
fail:
  ret i32 0
}

define dso_local i32 @cli_supports_parallel() nounwind memory(none) {
entry:
  ret i32 1
}

define dso_local i32 @cli_cpu_count() nounwind {
entry:
  %online = call i64 @sysconf(i32 58) ; _SC_NPROCESSORS_ONLN
  %ok = icmp sgt i64 %online, 0
  %n = trunc i64 %online to i32
  %cpus = select i1 %ok, i32 %n, i32 1
  ret i32 %cpus
}

define dso_local i64 @cli_spawn_argv(ptr %argv_list, ptr %cwd_u8) nounwind {
entry:
  %pid = alloca i32, align 4
  store i32 0, ptr %pid
  %r = call i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr null, ptr null, i1 false, ptr %pid)
  %child = load i32, ptr %pid
  %id = zext i32 %child to i64
  ret i64 %id
}

define dso_local i64 @cli_wait_any(ptr %out_exit_code) nounwind {
entry:
  %child = call i32 @wait_child(i32 -1, ptr %out_exit_code)
  %id = zext i32 %child to i64
  ret i64 %id
}
