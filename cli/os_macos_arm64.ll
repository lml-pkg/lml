; cli/os_macos_arm64.ll -- macOS arm64 (64-bit inode default) stat/lstat/dir wrappers.

declare i32 @stat(ptr, ptr)
declare i32 @lstat(ptr, ptr)
declare ptr @opendir(ptr)
declare ptr @readdir(ptr)

define dso_local i32 @cli_darwin_stat(ptr %path, ptr %st_buf) nounwind {
entry:
  %r = call i32 @stat(ptr %path, ptr %st_buf)
  ret i32 %r
}

define dso_local i32 @cli_darwin_lstat(ptr %path, ptr %st_buf) nounwind {
entry:
  %r = call i32 @lstat(ptr %path, ptr %st_buf)
  ret i32 %r
}

define dso_local ptr @cli_darwin_opendir(ptr %path) nounwind {
entry:
  %r = call ptr @opendir(ptr %path)
  ret ptr %r
}

define dso_local ptr @cli_darwin_readdir(ptr %dirp) nounwind {
entry:
  %r = call ptr @readdir(ptr %dirp)
  ret ptr %r
}

declare i32 @fstat(i32, ptr)

define dso_local i32 @cli_darwin_fstat(i32 %fd, ptr %st) nounwind {
entry:
  %r = call i32 @fstat(i32 %fd, ptr %st)
  ret i32 %r
}

declare ptr @fdopendir(i32)

define dso_local ptr @cli_darwin_fdopendir(i32 %fd) nounwind {
entry:
  %r = call ptr @fdopendir(i32 %fd)
  ret ptr %r
}
