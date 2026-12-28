; cli/os_linux_x64.ll -- Linux x86_64 ELF entry point (_start) and arch syscalls.

declare void @lml_linux_start(i64, ptr, ptr)

module asm ".text"
module asm ".globl _start"
module asm "_start:"
module asm "  movq (%rsp), %rdi"
module asm "  leaq 8(%rsp), %rsi"
module asm "  leaq 16(%rsp,%rdi,8), %rdx"
module asm "  andq $-16, %rsp"
module asm "  call lml_linux_start"
module asm "  ud2"

define dso_local i32 @cli_linux_o_nofollow() nounwind memory(none) {
entry:
  ret i32 131072 ; 0400000 on x86_64
}

define dso_local i64 @cli_linux_faccessat(i64 %dirfd, ptr %path, i64 %mode) nounwind {
entry:
  %pi = ptrtoint ptr %path to i64
  ; __NR_faccessat = 269 on x86_64
  %r = call i64 asm sideeffect "syscall", "={rax},{rax},{rdi},{rsi},{rdx},~{rcx},~{r11},~{memory}"(i64 269, i64 %dirfd, i64 %pi, i64 %mode)
  ret i64 %r
}

; flock(fd, LOCK_EX)
define hidden i32 @cli_posix_flock(i32 %fd) nounwind {
entry:
  %n = zext i32 %fd to i64
  %r = call i64 asm sideeffect "syscall", "={rax},{rax},{rdi},{rsi},~{rcx},~{r11},~{memory}"(i64 73, i64 %n, i64 2)
  %rc = trunc i64 %r to i32
  ret i32 %rc
}
