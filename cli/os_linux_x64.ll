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

define dso_local i32 @cli_linux_getpid() nounwind {
entry:
  ; __NR_getpid = 39 on x86_64
  %r = call i64 asm sideeffect "syscall", "={rax},{rax},~{rcx},~{r11},~{memory}"(i64 39)
  %p = trunc i64 %r to i32
  ret i32 %p
}

define dso_local i64 @cli_linux_clear_cloexec(i64 %fd) nounwind {
entry:
  ; __NR_fcntl = 72 on x86_64, F_SETFD = 2, flags = 0
  %r = call i64 asm sideeffect "syscall", "={rax},{rax},{rdi},{rsi},{rdx},~{rcx},~{r11},~{memory}"(i64 72, i64 %fd, i64 2, i64 0)
  ret i64 %r
}

define dso_local i64 @cli_linux_sched_getaffinity(ptr %mask, i64 %sz) nounwind {
entry:
  %mi = ptrtoint ptr %mask to i64
  ; __NR_sched_getaffinity = 204 on x86_64: sched_getaffinity(0, cpusetsize, mask)
  %r = call i64 asm sideeffect "syscall", "={rax},{rax},{rdi},{rsi},{rdx},~{rcx},~{r11},~{memory}"(i64 204, i64 0, i64 %sz, i64 %mi)
  ret i64 %r
}

; Signal syscalls use the kernel's 8-byte sigset on both architectures.
define hidden i64 @cli_linux_sigmask(i64 %how, ptr %set, ptr %old) nounwind {
entry:
  %r = call i64 asm sideeffect "syscall", "={rax},{rax},{rdi},{rsi},{rdx},{r10},~{rcx},~{r11},~{memory}"(i64 14, i64 %how, ptr %set, ptr %old, i64 8)
  ret i64 %r
}

define hidden i64 @cli_linux_sigtimedwait(ptr %set, ptr %timeout) nounwind {
entry:
  %r = call i64 asm sideeffect "syscall", "={rax},{rax},{rdi},{rsi},{rdx},{r10},~{rcx},~{r11},~{memory}"(i64 128, ptr %set, ptr null, ptr %timeout, i64 8)
  ret i64 %r
}
