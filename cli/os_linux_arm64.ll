; cli/os_linux_arm64.ll -- Linux aarch64 ELF entry point (_start) and arch syscalls.

declare void @lml_linux_start(i64, ptr, ptr)

module asm ".text"
module asm ".globl _start"
module asm "_start:"
module asm "  mov x29, #0"
module asm "  mov x30, #0"
module asm "  ldr x0, [sp]"
module asm "  add x1, sp, #8"
module asm "  add x2, x1, x0, lsl #3"
module asm "  add x2, x2, #8"
module asm "  bl lml_linux_start"
module asm "  brk #0"

define dso_local i32 @cli_linux_o_nofollow() nounwind memory(none) {
entry:
  ret i32 32768 ; 0100000 on aarch64
}

define dso_local i64 @cli_linux_faccessat(i64 %dirfd, ptr %path, i64 %mode) nounwind {
entry:
  %pi = ptrtoint ptr %path to i64
  ; __NR_faccessat = 48 on aarch64
  %r = call i64 asm sideeffect "svc #0", "={x0},{x8},{x0},{x1},{x2},~{memory}"(i64 48, i64 %dirfd, i64 %pi, i64 %mode)
  ret i64 %r
}

define dso_local i32 @cli_linux_getpid() nounwind {
entry:
  ; __NR_getpid = 172 on aarch64
  %r = call i64 asm sideeffect "svc #0", "={x0},{x8},~{memory}"(i64 172)
  %p = trunc i64 %r to i32
  ret i32 %p
}

define dso_local i64 @cli_linux_clear_cloexec(i64 %fd) nounwind {
entry:
  ; __NR_fcntl = 25 on aarch64, F_SETFD = 2, flags = 0
  %r = call i64 asm sideeffect "svc #0", "={x0},{x8},{x0},{x1},{x2},~{memory}"(i64 25, i64 %fd, i64 2, i64 0)
  ret i64 %r
}

define dso_local i64 @cli_linux_sched_getaffinity(ptr %mask, i64 %sz) nounwind {
entry:
  %mi = ptrtoint ptr %mask to i64
  ; __NR_sched_getaffinity = 123 on aarch64: sched_getaffinity(0, cpusetsize, mask)
  %r = call i64 asm sideeffect "svc #0", "={x0},{x8},{x0},{x1},{x2},~{memory}"(i64 123, i64 0, i64 %sz, i64 %mi)
  ret i64 %r
}

; Signal syscalls use the kernel's 8-byte sigset on both architectures.
define hidden i64 @cli_linux_sigmask(i64 %how, ptr %set, ptr %old) nounwind {
entry:
  %r = call i64 asm sideeffect "svc #0", "={x0},{x8},{x0},{x1},{x2},{x3},~{memory}"(i64 135, i64 %how, ptr %set, ptr %old, i64 8)
  ret i64 %r
}

define hidden i64 @cli_linux_sigtimedwait(ptr %set, ptr %timeout) nounwind {
entry:
  %r = call i64 asm sideeffect "svc #0", "={x0},{x8},{x0},{x1},{x2},{x3},~{memory}"(i64 137, ptr %set, ptr null, ptr %timeout, i64 8)
  ret i64 %r
}
