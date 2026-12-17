; cli/os_macos_x64.ll -- macOS x86_64 ($INODE64) stat/lstat/dir wrappers matching
; the 144-byte struct stat and 64-bit struct dirent layout.

declare i32 @"stat$INODE64"(ptr, ptr)
declare i32 @"lstat$INODE64"(ptr, ptr)
declare ptr @"opendir$INODE64"(ptr)
declare ptr @"readdir$INODE64"(ptr)

define dso_local i32 @cli_darwin_stat(ptr %path, ptr %st_buf) nounwind {
entry:
  %r = call i32 @"stat$INODE64"(ptr %path, ptr %st_buf)
  ret i32 %r
}

define dso_local i32 @cli_darwin_lstat(ptr %path, ptr %st_buf) nounwind {
entry:
  %r = call i32 @"lstat$INODE64"(ptr %path, ptr %st_buf)
  ret i32 %r
}

define dso_local ptr @cli_darwin_opendir(ptr %path) nounwind {
entry:
  %r = call ptr @"opendir$INODE64"(ptr %path)
  ret ptr %r
}

define dso_local ptr @cli_darwin_readdir(ptr %dirp) nounwind {
entry:
  %r = call ptr @"readdir$INODE64"(ptr %dirp)
  ret ptr %r
}

declare i32 @"fstat$INODE64"(i32, ptr)

define dso_local i32 @cli_darwin_fstat(i32 %fd, ptr %st) nounwind {
entry:
  %r = call i32 @"fstat$INODE64"(i32 %fd, ptr %st)
  ret i32 %r
}

declare ptr @"fdopendir$INODE64"(i32)

define dso_local ptr @cli_darwin_fdopendir(i32 %fd) nounwind {
entry:
  %r = call ptr @"fdopendir$INODE64"(i32 %fd)
  ret ptr %r
}
