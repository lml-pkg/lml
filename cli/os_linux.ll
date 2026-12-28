; cli/os_linux.ll -- Linux filesystem operations and executable lookup.

; lml/core imports
declare void @lml_exit(i32)

; lml/core Linux syscall & startup imports
declare ptr @lml_arch_linux_triple()
declare i32 @lml_sys_o_directory()
declare void @lml_linux_save_startup(i64, ptr, ptr)
declare i64 @lml_linux_syscall1_by_id(i32, i64)
declare i64 @lml_linux_syscall3_by_id(i32, i64, i64, i64)
declare i64 @lml_linux_syscall4_by_id(i32, i64, i64, i64, i64)

; cli/os_linux_x64/arm64 arch imports
declare i32 @cli_linux_o_nofollow()
declare i64 @cli_linux_faccessat(i64, ptr, i64)

; Shared CLI imports
declare hidden i1 @cli_posix_close_fd(i32)
declare hidden i1 @cli_posix_visit(i32, ptr, ptr, ptr, i32, ptr, i32)

; Entry point implemented by cli/cli_main.ll or tests/test_all.ll
declare i32 @lml_entry()

; String constants
@s_host_os = private unnamed_addr constant [6 x i8] c"linux\00", align 1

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
; File & Directory Operations (Linux Syscalls via @lml_linux_syscall1_by_id..5)
; ============================================================================

define dso_local i32 @cli_dir_is_case_insensitive(ptr %dir) nounwind {
entry:
  ret i32 0
}

define hidden i32 @cli_posix_at_fdcwd() nounwind memory(none) {
entry:
  ret i32 -100
}

define hidden i1 @cli_mkdir_exclusive(ptr %path) nounwind {
entry:
  %pi = ptrtoint ptr %path to i64
  %r = call i64 @lml_linux_syscall3_by_id(i32 14, i64 -100, i64 %pi, i64 493) ; mkdirat, 0755
  %ok = icmp eq i64 %r, 0
  ret i1 %ok
}

define hidden i32 @cli_posix_open_lock(ptr %path) nounwind {
entry:
  ; O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK | O_CREAT | O_RDWR, mode 0600.
  %nf = call i32 @cli_linux_o_nofollow()
  %flags = or i32 %nf, 526402
  %fl = zext i32 %flags to i64
  %pi = ptrtoint ptr %path to i64
  %r = call i64 @lml_linux_syscall4_by_id(i32 13, i64 -100, i64 %pi, i64 %fl, i64 384)
  %fd = trunc i64 %r to i32
  ret i32 %fd
}

; Return a descriptor or a negative error. No path component opened for removal may
; resolve through a symbolic link.
define hidden i32 @cli_posix_open_dir_at(i32 %parent, ptr %name, i1 %nofollow) nounwind {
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

define hidden i1 @cli_posix_unlink_at(i32 %parent, ptr %name, i1 %dir) nounwind {
entry:
  %pi = sext i32 %parent to i64
  %ni = ptrtoint ptr %name to i64
  %flags = select i1 %dir, i64 512, i64 0
  %r = call i64 @lml_linux_syscall3_by_id(i32 15, i64 %pi, i64 %ni, i64 %flags)
  %ok = icmp eq i64 %r, 0
  ret i1 %ok
}

; Consume the directory FD. A null scan context selects deletion.
define hidden i1 @cli_posix_walk_dir(i32 %dirfd, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth) nounwind {
entry:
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
  %accepted = call i1 @cli_posix_visit(i32 %dirfd, ptr %np, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth)
  br i1 %accepted, label %enext, label %fail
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
  %closed = call i1 @cli_posix_close_fd(i32 %dirfd)
  %result = and i1 %ok, %closed
  ret i1 %result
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
