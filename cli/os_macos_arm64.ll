; cli/os_macos_arm64.ll -- macOS arm64 (64-bit inode default) lstat/fdopendir wrappers.

declare i32 @lstat(ptr, ptr)

define dso_local i32 @cli_darwin_lstat(ptr %path, ptr %st_buf) nounwind {
entry:
  %r = call i32 @lstat(ptr %path, ptr %st_buf)
  ret i32 %r
}

declare ptr @fdopendir(i32)

define dso_local ptr @cli_darwin_fdopendir(i32 %fd) nounwind {
entry:
  %r = call ptr @fdopendir(i32 %fd)
  ret ptr %r
}
