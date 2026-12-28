; cli/os_macos.ll -- macOS filesystem operations and executable lookup
; (uses lml/core and cli/os_macos_arm64.ll for inode APIs).

; lml/core imports
declare void @lml_exit(i32)

; lml/core macOS arch & startup imports
declare ptr @lml_arch_macos_triple()
declare void @lml_macos_save_startup(i32, ptr, ptr)

; macOS inode imports
declare ptr @lml_macos_readdir(ptr)

; libSystem.B.dylib POSIX imports
declare ptr @__error()
declare i32 @access(ptr, i32)
declare i64 @pathconf(ptr, i32)
declare i32 @mkdir(ptr, i16 zeroext)
declare i32 @flock(i32, i32)
declare i32 @openat(i32, ptr, i32, ...)
declare i32 @unlinkat(i32, ptr, i32)
declare ptr @cli_darwin_fdopendir(i32)
declare i32 @closedir(ptr)

; Shared CLI imports
declare hidden i1 @cli_posix_close_fd(i32)
declare hidden i1 @cli_posix_visit(i32, ptr, ptr, ptr, i32, ptr, i32)

; Entry point implemented by cli/cli_main.ll or tests/test_all.ll
declare i32 @lml_entry()

; String constants
@s_host_os = private unnamed_addr constant [6 x i8] c"macos\00", align 1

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
; File & Directory Operations (macOS libSystem.B.dylib, 64-bit inode ABI)
; struct dirent: d_type @ 20 (u8), d_name @ 21
; ============================================================================

define dso_local i32 @cli_dir_is_case_insensitive(ptr %dir) nounwind {
entry:
  %sensitive = call i64 @pathconf(ptr %dir, i32 11) ; _PC_CASE_SENSITIVE
  %known = icmp eq i64 %sensitive, 0
  %r = zext i1 %known to i32
  ret i32 %r
}

define hidden i1 @cli_mkdir_exclusive(ptr %path) nounwind {
entry:
  %rc = call i32 @mkdir(ptr %path, i16 zeroext 493) ; 0755
  %ok = icmp eq i32 %rc, 0
  ret i1 %ok
}

define hidden i32 @cli_posix_open_lock(ptr %path) nounwind {
entry:
  ; O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK | O_CREAT | O_RDWR, mode 0600.
  %fd = call i32 (i32, ptr, i32, ...) @openat(i32 -2, ptr %path, i32 16777990, i32 384)
  ret i32 %fd
}

define hidden i32 @cli_posix_flock(i32 %fd) nounwind {
entry:
  %rc = call i32 @flock(i32 %fd, i32 2) ; LOCK_EX
  %ok = icmp eq i32 %rc, 0
  br i1 %ok, label %done, label %error
error:
  %ep = call ptr @__error()
  %err = load i32, ptr %ep, align 4
  %negative = sub i32 0, %err
  ret i32 %negative
done:
  ret i32 0
}

define hidden i32 @cli_posix_at_fdcwd() nounwind memory(none) {
entry:
  ret i32 -2
}

; Return a descriptor or a negative error. No path component opened for removal may
; resolve through a symbolic link.
define hidden i32 @cli_posix_open_dir_at(i32 %parent, ptr %name, i1 %nofollow) nounwind {
entry:
  ; O_DIRECTORY | O_CLOEXEC, optionally O_NOFOLLOW
  %flags = select i1 %nofollow, i32 17826048, i32 17825792
  %fd = call i32 (i32, ptr, i32, ...) @openat(i32 %parent, ptr %name, i32 %flags)
  ret i32 %fd
}

define hidden i1 @cli_posix_unlink_at(i32 %parent, ptr %name, i1 %dir) nounwind {
entry:
  %flags = select i1 %dir, i32 128, i32 0
  %r = call i32 @unlinkat(i32 %parent, ptr %name, i32 %flags)
  %ok = icmp eq i32 %r, 0
  ret i1 %ok
}

; Consume the directory FD. A null scan context selects deletion.
define hidden i1 @cli_posix_walk_dir(i32 %dirfd, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth) nounwind {
entry:
  %dp = call ptr @cli_darwin_fdopendir(i32 %dirfd)
  %bad = icmp eq ptr %dp, null
  br i1 %bad, label %open_failed, label %loop
open_failed:
  %c = call i1 @cli_posix_close_fd(i32 %dirfd)
  ret i1 false
loop:
  %errno = call ptr @__error()
  store i32 0, ptr %errno
  %ent = call ptr @lml_macos_readdir(ptr %dp)
  %end = icmp eq ptr %ent, null
  br i1 %end, label %end_read, label %proc
proc:
  %np = getelementptr i8, ptr %ent, i64 21
  %accepted = call i1 @cli_posix_visit(i32 %dirfd, ptr %np, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth)
  br i1 %accepted, label %loop, label %fail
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
