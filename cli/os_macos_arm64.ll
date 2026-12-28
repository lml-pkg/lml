; cli/os_macos_arm64.ll -- macOS arm64 (64-bit inode default) fdopendir wrapper.

declare ptr @fdopendir(i32)

define dso_local ptr @cli_darwin_fdopendir(i32 %fd) nounwind {
entry:
  %r = call ptr @fdopendir(i32 %fd)
  ret ptr %r
}
