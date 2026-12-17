; cli/os_linux.ll -- Linux OS, filesystem, path, process runner
; (clone + execve + pipe2 + wait4), and toolchain discovery (arch-independent;
; uses @lml_sys1..6 from lml/core).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; lml/core imports
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @lml_alloc_zero(i64)
declare void @lml_free(ptr)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare void @lml_exit(i32)

; lml/core Linux syscall & startup imports
declare ptr @lml_arch_name()
declare ptr @lml_arch_linux_triple()
declare i32 @lml_sys_o_directory()
declare void @lml_linux_save_startup(i64, ptr, ptr)
declare i32 @lml_os_argc()
declare ptr @lml_os_argv()
declare ptr @lml_os_envp()
declare i64 @lml_sys1(i32, i64)
declare i64 @lml_sys2(i32, i64, i64)
declare i64 @lml_sys3(i32, i64, i64, i64)
declare i64 @lml_sys4(i32, i64, i64, i64, i64)
declare i64 @lml_sys5(i32, i64, i64, i64, i64, i64)

; cli/os_linux_x64/arm64 arch imports
declare i32 @cli_linux_o_nofollow()
declare i64 @cli_linux_faccessat(i64, ptr, i64)
declare i32 @cli_linux_getpid()
declare i64 @cli_linux_clear_cloexec(i64)
declare i64 @cli_linux_sched_getaffinity(ptr, i64)

; cli/os_common imports
declare void @cli_slist_init(ptr)
declare void @cli_slist_free(ptr)
declare i32 @cli_slist_push(ptr, ptr)
declare ptr @cli_slist_get(ptr, i32)
declare i32 @cli_should_skip_dir(ptr)
declare void @cli_split_cmdline(ptr, ptr)
declare void @cli_slist_rollback(ptr, i32)
declare void @cli_temp_name(ptr)
declare i1 @cli_child_fits(ptr, ptr)

; Entry point implemented by cli/cli_main.ll or tests/test_all.ll
declare i32 @lml_entry()

; String constants
@s_empty = private constant [1 x i8] zeroinitializer
@s_null = private constant [10 x i8] c"/dev/null\00"
@s_host_os = private unnamed_addr constant [6 x i8] c"linux\00", align 1
@s_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@s_dotdot = private unnamed_addr constant [3 x i8] c"..\00", align 1
@s_slash = private unnamed_addr constant [2 x i8] c"/\00", align 1
@s_env_home = private unnamed_addr constant [5 x i8] c"HOME\00", align 1
@s_env_path = private unnamed_addr constant [5 x i8] c"PATH\00", align 1
@s_usr_bin = private unnamed_addr constant [10 x i8] c"/usr/bin/\00", align 1
@s_usr_local_bin = private unnamed_addr constant [16 x i8] c"/usr/local/bin/\00", align 1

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

define dso_local ptr @cli_host_arch() nounwind {
entry:
  %r = call ptr @lml_arch_name()
  ret ptr %r
}

define dso_local ptr @cli_host_triple() nounwind {
entry:
  %r = call ptr @lml_arch_linux_triple()
  ret ptr %r
}

define dso_local i8 @cli_path_sep() nounwind memory(none) {
entry:
  ret i8 47
}

define dso_local i32 @cli_is_case_insensitive_fs() nounwind memory(none) {
entry:
  ret i32 0
}

; ============================================================================
; Process Arguments, Environment, Home & CWD
; ============================================================================

define dso_local i32 @cli_get_args_checked(ptr %out_list) nounwind {
entry:
  call void @cli_slist_init(ptr %out_list)
  %argc = call i32 @lml_os_argc()
  %argv = call ptr @lml_os_argv()
  %ok1 = icmp sgt i32 %argc, 0
  %ok2 = icmp ne ptr %argv, null
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %loop, label %done
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %i64 = zext i32 %i to i64
  %ep = getelementptr ptr, ptr %argv, i64 %i64
  %s = load ptr, ptr %ep, align 8
  %has = icmp ne ptr %s, null
  br i1 %has, label %push, label %done
push:
  %p = call i32 @cli_slist_push(ptr %out_list, ptr %s)
  %pushed = icmp ne i32 %p, 0
  br i1 %pushed, label %next, label %fail
fail:
  call void @cli_slist_free(ptr %out_list)
  ret i32 0
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %argc
  br i1 %more, label %loop, label %done
done:
  ret i32 1
}

define dso_local void @cli_get_args(ptr %out_args) nounwind {
entry:
  %ok = call i32 @cli_get_args_checked(ptr %out_args)
  ret void
}

; Internal: returns direct pointer to environment variable value in envp (or null).
define internal ptr @cli_get_env_ptr(ptr %name_u8) nounwind {
entry:
  %envp = call ptr @lml_os_envp()
  %nlen = call i32 @lml_str_len(ptr %name_u8)
  %ok1 = icmp ne ptr %envp, null
  %ok2 = icmp sgt i32 %nlen, 0
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %eloop, label %ret_null
eloop:
  %i = phi i64 [ 0, %entry ], [ %i1, %enext ]
  %ep = getelementptr ptr, ptr %envp, i64 %i
  %ent = load ptr, ptr %ep, align 8
  %end = icmp eq ptr %ent, null
  br i1 %end, label %ret_null, label %cmp_init
cmp_init:
  br label %cloop
cloop:
  %j = phi i32 [ 0, %cmp_init ], [ %j1, %cstep ]
  %done_k = icmp sge i32 %j, %nlen
  br i1 %done_k, label %chk_eq, label %crd
crd:
  %j64 = zext i32 %j to i64
  %np = getelementptr i8, ptr %name_u8, i64 %j64
  %kp = getelementptr i8, ptr %ent, i64 %j64
  %nc = load i8, ptr %np, align 1
  %kc = load i8, ptr %kp, align 1
  %same = icmp eq i8 %nc, %kc
  br i1 %same, label %cstep, label %enext
cstep:
  %j1 = add i32 %j, 1
  br label %cloop
chk_eq:
  %nl64 = zext i32 %nlen to i64
  %eqp = getelementptr i8, ptr %ent, i64 %nl64
  %eqc = load i8, ptr %eqp, align 1
  %is_eq = icmp eq i8 %eqc, 61 ; '='
  br i1 %is_eq, label %found, label %enext
enext:
  %i1 = add nuw i64 %i, 1
  br label %eloop
found:
  %valp = getelementptr i8, ptr %eqp, i64 1
  ret ptr %valp
ret_null:
  ret ptr null
}

define dso_local i32 @cli_get_env(ptr %name_u8, ptr %out_u8, i32 %cap) nounwind {
entry:
  %valp = call ptr @cli_get_env_ptr(ptr %name_u8)
  %ok = icmp ne ptr %valp, null
  br i1 %ok, label %found, label %fail
found:
  %len = call i32 @lml_str_len(ptr %valp)
  %fits = icmp slt i32 %len, %cap
  br i1 %fits, label %copy, label %fail
copy:
  %copied = call i32 @lml_str_copy(ptr %out_u8, i32 %cap, ptr %valp)
  ret i32 %copied
fail:
  %has_c = icmp sgt i32 %cap, 0
  br i1 %has_c, label %z0, label %ret0
z0:
  store i8 0, ptr %out_u8, align 1
  br label %ret0
ret0:
  ret i32 0
}

define dso_local i32 @cli_get_pid() nounwind {
entry:
  %p = call i32 @cli_linux_getpid()
  ret i32 %p
}

define dso_local i32 @cli_get_home(ptr %out_u8, i32 %cap) nounwind {
entry:
  %r = call i32 @cli_get_env(ptr @s_env_home, ptr %out_u8, i32 %cap)
  ret i32 %r
}

define dso_local i32 @cli_get_cwd(ptr %out_u8, i32 %cap) nounwind {
entry:
  %bad = icmp sle i32 %cap, 1
  br i1 %bad, label %fail, label %do_sys
do_sys:
  %p_i = ptrtoint ptr %out_u8 to i64
  %c64 = zext i32 %cap to i64
  ; sys id 9 = getcwd(buf, size)
  %r = call i64 @lml_sys2(i32 9, i64 %p_i, i64 %c64)
  %ok = icmp sgt i64 %r, 0
  br i1 %ok, label %good, label %fail
good:
  %n = call i32 @lml_str_len(ptr %out_u8)
  ret i32 %n
fail:
  %has_c = icmp sgt i32 %cap, 0
  br i1 %has_c, label %z0, label %ret0
z0:
  store i8 0, ptr %out_u8, align 1
  br label %ret0
ret0:
  ret i32 0
}

; ============================================================================
; POSIX Path Helpers (Pure IR Lexical Canonicalization)
; ============================================================================

; A backslash is an ordinary POSIX filename byte.
define dso_local void @cli_path_norm_slashes(ptr %p) nounwind {
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %next, %advance ]
  %n = phi i64 [ 0, %entry ], [ %used, %advance ]
  %prev = phi i1 [ false, %entry ], [ %slash, %advance ]
  %src = getelementptr i8, ptr %p, i64 %i
  %c = load i8, ptr %src
  %end = icmp eq i8 %c, 0
  br i1 %end, label %finish, label %check
check:
  %slash = icmp eq i8 %c, 47
  %duplicate = and i1 %slash, %prev
  br i1 %duplicate, label %advance, label %copy
copy:
  %dst = getelementptr i8, ptr %p, i64 %n
  store i8 %c, ptr %dst
  %inc = add i64 %n, 1
  br label %advance
advance:
  %used = phi i64 [ %n, %check ], [ %inc, %copy ]
  %next = add i64 %i, 1
  br label %loop
finish:
  %long = icmp ugt i64 %n, 1
  %trim = and i1 %long, %prev
  %cut = zext i1 %trim to i64
  %len = sub i64 %n, %cut
  %z = getelementptr i8, ptr %p, i64 %len
  store i8 0, ptr %z
  ret void
}

define dso_local i32 @cli_path_is_abs(ptr captures(none) %p) nounwind memory(read) {
entry:
  %c0 = load i8, ptr %p, align 1
  %is_fs = icmp eq i8 %c0, 47
  %res = zext i1 %is_fs to i32
  ret i32 %res
}

; Joins base + rel (or uses rel if absolute), prepends CWD if relative, and
; lexically resolves '.' and '..' segments into canonical POSIX path.
; Returns 1 on exact success, 0 on truncation, depth overflow (>128), or invalid cap.
define dso_local i32 @cli_path_join(ptr %base, ptr %rel, ptr %out, i32 %cap) nounwind {
entry:
  %cwd = alloca [1024 x i8], align 1
  %raw = alloca [2048 x i8], align 1
  %seg_off = alloca [128 x i32], align 4
  %seg_len = alloca [128 x i32], align 4

  %bad_cap = icmp sle i32 %cap, 1
  br i1 %bad_cap, label %fail, label %check_rel

check_rel:
  %rel_len = call i32 @lml_str_len(ptr %rel)
  %rel_abs = call i32 @cli_path_is_abs(ptr %rel)
  %is_rabs = icmp ne i32 %rel_abs, 0
  br i1 %is_rabs, label %use_rel, label %chk_base
use_rel:
  %ur_ok = icmp slt i32 %rel_len, 2048
  br i1 %ur_ok, label %use_rel_cp, label %fail
use_rel_cp:
  %r0 = call i32 @lml_str_copy(ptr %raw, i32 2048, ptr %rel)
  br label %norm_raw
chk_base:
  %blen = call i32 @lml_str_len(ptr %base)
  %has_b = icmp sgt i32 %blen, 0
  br i1 %has_b, label %chk_babs, label %use_cwd_rel
chk_babs:
  %b_abs = call i32 @cli_path_is_abs(ptr %base)
  %is_babs = icmp ne i32 %b_abs, 0
  br i1 %is_babs, label %join_base_rel, label %join_cwd_base_rel
join_base_rel:
  %jb_b64 = zext i32 %blen to i64
  %jb_r64 = zext i32 %rel_len to i64
  %jb_t1 = add i64 %jb_b64, 1
  %jb_tot = add i64 %jb_t1, %jb_r64
  %jb_ok = icmp ult i64 %jb_tot, 2048
  br i1 %jb_ok, label %join_base_rel_cp, label %fail
join_base_rel_cp:
  %j1 = call i32 @lml_str_copy(ptr %raw, i32 2048, ptr %base)
  %j2 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr @s_slash)
  %j3 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr %rel)
  br label %norm_raw
join_cwd_base_rel:
  %cw1 = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cw1_pos = icmp sgt i32 %cw1, 0
  br i1 %cw1_pos, label %jc_chk, label %fail
jc_chk:
  %jc_c64 = zext i32 %cw1 to i64
  %jc_b64 = zext i32 %blen to i64
  %jc_r64 = zext i32 %rel_len to i64
  %jc_t1 = add i64 %jc_c64, %jc_b64
  %jc_t2 = add i64 %jc_t1, %jc_r64
  %jc_tot = add i64 %jc_t2, 2
  %jc_ok = icmp ult i64 %jc_tot, 2048
  br i1 %jc_ok, label %jc_cp, label %fail
jc_cp:
  %jc1 = call i32 @lml_str_copy(ptr %raw, i32 2048, ptr %cwd)
  %jc2 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr @s_slash)
  %jc3 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr %base)
  %jc4 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr @s_slash)
  %jc5 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr %rel)
  br label %norm_raw
use_cwd_rel:
  %cw2 = call i32 @cli_get_cwd(ptr %cwd, i32 1024)
  %cw2_pos = icmp sgt i32 %cw2, 0
  br i1 %cw2_pos, label %ju_chk, label %fail
ju_chk:
  %ju_c64 = zext i32 %cw2 to i64
  %ju_r64 = zext i32 %rel_len to i64
  %ju_t1 = add i64 %ju_c64, 1
  %ju_tot = add i64 %ju_t1, %ju_r64
  %ju_ok = icmp ult i64 %ju_tot, 2048
  br i1 %ju_ok, label %ju_cp, label %fail
ju_cp:
  %ju1 = call i32 @lml_str_copy(ptr %raw, i32 2048, ptr %cwd)
  %ju2 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr @s_slash)
  %ju3 = call i32 @lml_str_append(ptr %raw, i32 2048, ptr %rel)
  br label %norm_raw

norm_raw:
  call void @cli_path_norm_slashes(ptr %raw)
  %rlen = call i32 @lml_str_len(ptr %raw)
  br label %scan_loop

scan_loop:
  %pos = phi i32 [ 0, %norm_raw ], [ %pos_next, %seg_done ]
  %depth = phi i32 [ 0, %norm_raw ], [ %depth_next, %seg_done ]
  %at_end = icmp sge i32 %pos, %rlen
  br i1 %at_end, label %emit_prep, label %skip_sl
skip_sl:
  %p0 = phi i32 [ %pos, %scan_loop ], [ %p1, %skip_sl_adv ]
  %eof0 = icmp sge i32 %p0, %rlen
  br i1 %eof0, label %emit_prep, label %chk_sl0
chk_sl0:
  %p0_64 = zext i32 %p0 to i64
  %cp0 = getelementptr i8, ptr %raw, i64 %p0_64
  %c0 = load i8, ptr %cp0, align 1
  %is_sl0 = icmp eq i8 %c0, 47
  br i1 %is_sl0, label %skip_sl_adv, label %find_seg_end
skip_sl_adv:
  %p1 = add i32 %p0, 1
  br label %skip_sl
find_seg_end:
  %q = phi i32 [ %p0, %chk_sl0 ], [ %q1, %seg_adv ]
  %eof1 = icmp sge i32 %q, %rlen
  br i1 %eof1, label %eval_seg, label %chk_q
chk_q:
  %q64 = zext i32 %q to i64
  %qp = getelementptr i8, ptr %raw, i64 %q64
  %qc = load i8, ptr %qp, align 1
  %is_sl1 = icmp eq i8 %qc, 47
  br i1 %is_sl1, label %eval_seg, label %seg_adv
seg_adv:
  %q1 = add i32 %q, 1
  br label %find_seg_end
eval_seg:
  %slen = sub i32 %q, %p0
  ; Check "."
  %is_1 = icmp eq i32 %slen, 1
  br i1 %is_1, label %chk_dot1, label %chk_2
chk_dot1:
  %d1c = load i8, ptr %cp0, align 1
  %is_d1 = icmp eq i8 %d1c, 46
  br i1 %is_d1, label %seg_done, label %push_seg
chk_2:
  %is_2 = icmp eq i32 %slen, 2
  br i1 %is_2, label %chk_dot2, label %push_seg
chk_dot2:
  %d2a = load i8, ptr %cp0, align 1
  %cp1 = getelementptr i8, ptr %cp0, i64 1
  %d2b = load i8, ptr %cp1, align 1
  %ia = icmp eq i8 %d2a, 46
  %ib = icmp eq i8 %d2b, 46
  %is_dd = and i1 %ia, %ib
  br i1 %is_dd, label %pop_seg, label %push_seg
pop_seg:
  %can_pop = icmp sgt i32 %depth, 0
  %dm1 = sub i32 %depth, 1
  %d_pop = select i1 %can_pop, i32 %dm1, i32 0
  br label %seg_done
push_seg:
  %room = icmp slt i32 %depth, 128
  br i1 %room, label %do_push, label %fail
do_push:
  %d64 = zext i32 %depth to i64
  %op = getelementptr [128 x i32], ptr %seg_off, i64 0, i64 %d64
  %lp = getelementptr [128 x i32], ptr %seg_len, i64 0, i64 %d64
  store i32 %p0, ptr %op, align 4
  store i32 %slen, ptr %lp, align 4
  %d_push = add i32 %depth, 1
  br label %seg_done
seg_done:
  %depth_next = phi i32 [ %depth, %chk_dot1 ], [ %d_pop, %pop_seg ], [ %d_push, %do_push ]
  %pos_next = add i32 %q, 0
  br label %scan_loop

emit_prep:
  %final_depth = phi i32 [ %depth, %scan_loop ], [ %depth, %skip_sl ]
  %is_root = icmp eq i32 %final_depth, 0
  br i1 %is_root, label %emit_root, label %emit_loop
emit_root:
  %cr = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr @s_slash)
  ret i32 1
emit_loop:
  %k = phi i32 [ 0, %emit_prep ], [ %k1, %emit_next ]
  %out_pos = phi i32 [ 0, %emit_prep ], [ %out_pos2, %emit_next ]
  %max_out = sub i32 %cap, 1
  %has_sl_room = icmp slt i32 %out_pos, %max_out
  br i1 %has_sl_room, label %put_sl, label %fail
put_sl:
  %op64 = zext i32 %out_pos to i64
  %osp = getelementptr i8, ptr %out, i64 %op64
  store i8 47, ptr %osp, align 1
  %out_pos1 = add i32 %out_pos, 1
  %k64 = zext i32 %k to i64
  %sop = getelementptr [128 x i32], ptr %seg_off, i64 0, i64 %k64
  %slp = getelementptr [128 x i32], ptr %seg_len, i64 0, i64 %k64
  %soff = load i32, ptr %sop, align 4
  %sl = load i32, ptr %slp, align 4
  %rem = sub i32 %max_out, %out_pos1
  %fits = icmp sle i32 %sl, %rem
  br i1 %fits, label %chk_cpy, label %fail
chk_cpy:
  %cpy_pos = icmp sgt i32 %sl, 0
  br i1 %cpy_pos, label %do_cpy, label %emit_next
do_cpy:
  %s64 = zext i32 %soff to i64
  %d64_o = zext i32 %out_pos1 to i64
  %cn64 = zext i32 %sl to i64
  %src_p = getelementptr i8, ptr %raw, i64 %s64
  %dst_p = getelementptr i8, ptr %out, i64 %d64_o
  %mc = call ptr @memcpy(ptr %dst_p, ptr %src_p, i64 %cn64)
  br label %emit_next
emit_next:
  %out_pos2 = add i32 %out_pos1, %sl
  %k1 = add i32 %k, 1
  %more_k = icmp slt i32 %k1, %final_depth
  br i1 %more_k, label %emit_loop, label %emit_term
emit_term:
  %ep64 = zext i32 %out_pos2 to i64
  %ep = getelementptr i8, ptr %out, i64 %ep64
  store i8 0, ptr %ep, align 1
  ret i32 1
fail:
  %has_c = icmp sgt i32 %cap, 0
  br i1 %has_c, label %fail_nul, label %ret0
fail_nul:
  store i8 0, ptr %out, align 1
  br label %ret0
ret0:
  ret i32 0
}

define dso_local void @cli_path_dirname(ptr %path, ptr %out, i32 %cap) nounwind {
entry:
  %positive = icmp sgt i32 %cap, 0
  br i1 %positive, label %start, label %no_space
no_space:
  ret void
start:
  %n = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr %path)
  call void @cli_path_norm_slashes(ptr %out)
  %len = call i32 @lml_str_len(ptr %out)
  br label %scan
scan:
  %i = phi i32 [ %len, %start ], [ %im1, %chk ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %chk, label %use_dot
chk:
  %im1 = sub i32 %i, 1
  %i64 = zext i32 %im1 to i64
  %cp = getelementptr i8, ptr %out, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_fs = icmp eq i8 %c, 47
  br i1 %is_fs, label %cut, label %scan
cut:
  %is_root = icmp eq i32 %im1, 0
  br i1 %is_root, label %keep_root, label %cut_here
keep_root:
  %p1 = getelementptr i8, ptr %out, i64 1
  store i8 0, ptr %p1, align 1
  ret void
cut_here:
  store i8 0, ptr %cp, align 1
  ret void
use_dot:
  %cd = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr @s_dot)
  ret void
}

; ============================================================================
; File & Directory Operations (Linux Syscalls via @lml_sys1..5)
; ============================================================================

; statx(AT_FDCWD=-100, path, flags=0, mask=STATX_BASIC_STATS(2047), stx_256)
define internal i32 @cli_statx(ptr %path_u8, ptr %stx_buf) nounwind {
entry:
  %pi = ptrtoint ptr %path_u8 to i64
  %bi = ptrtoint ptr %stx_buf to i64
  ; sys id 19 = statx
  %r = call i64 @lml_sys5(i32 19, i64 -100, i64 %pi, i64 0, i64 2047, i64 %bi)
  %ok = icmp eq i64 %r, 0
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local i32 @cli_dir_is_case_insensitive(ptr %dir) nounwind {
entry:
  ret i32 0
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
  %pi = ptrtoint ptr %path to i64
  %si = ptrtoint ptr %st to i64
  %r = call i64 @lml_sys5(i32 19, i64 -100, i64 %pi, i64 256, i64 2047, i64 %si)
  %ok = icmp eq i64 %r, 0
  br i1 %ok, label %classify, label %error
error:
  %errno = sub i64 0, %r
  %e = trunc i64 %errno to i32
  %missing = icmp eq i32 %e, 2
  %notdir = icmp eq i32 %e, 20
  %absent = or i1 %missing, %notdir
  %status = select i1 %absent, i32 0, i32 -1
  ret i32 %status
classify:
  %mp = getelementptr i8, ptr %st, i64 28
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

define dso_local i32 @cli_is_symlink(ptr %path_u8) nounwind {
entry:
  %kind = call i32 @cli_path_kind_nofollow(ptr %path_u8)
  ; Existing confinement callers must also reject indeterminate metadata.
  %link = icmp eq i32 %kind, 3
  %error = icmp slt i32 %kind, 0
  %unsafe = or i1 %link, %error
  %r = zext i1 %unsafe to i32
  ret i32 %r
}

define dso_local i32 @cli_path_exists_nofollow(ptr %path_u8) nounwind {
entry:
  %kind = call i32 @cli_path_kind_nofollow(ptr %path_u8)
  ; Indeterminate paths cannot be treated as vacant.
  %exists = icmp ne i32 %kind, 0
  %r = zext i1 %exists to i32
  ret i32 %r
}

define dso_local i32 @cli_file_exists(ptr %path_u8) nounwind {
entry:
  %stx = alloca [256 x i8], align 8
  %ok = call i32 @cli_statx(ptr %path_u8, ptr %stx)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %chk_mode, label %ret0
chk_mode:
  %mp = getelementptr i8, ptr %stx, i64 28
  %mode = load i16, ptr %mp, align 4
  %ft = and i16 %mode, -4096
  %reg = icmp eq i16 %ft, -32768
  %res = zext i1 %reg to i32
  ret i32 %res
ret0:
  ret i32 0
}

define dso_local i32 @cli_dir_exists(ptr %path_u8) nounwind {
entry:
  %stx = alloca [256 x i8], align 8
  %ok = call i32 @cli_statx(ptr %path_u8, ptr %stx)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %chk_mode, label %ret0
chk_mode:
  %mp = getelementptr i8, ptr %stx, i64 28
  %mode = load i16, ptr %mp, align 4
  %ft = and i16 %mode, -4096 ; 0xF000
  %is_dir = icmp eq i16 %ft, 16384 ; 0x4000
  %res = zext i1 %is_dir to i32
  ret i32 %res
ret0:
  ret i32 0
}

define dso_local i32 @cli_mkdir_p(ptr %dir_u8) nounwind {
entry:
  %buf = alloca [1024 x i8], align 1
  %size = call i32 @lml_str_len(ptr %dir_u8)
  %fits = icmp ult i32 %size, 1024
  br i1 %fits, label %copy, label %too_long
too_long:
  ret i32 0
copy:
  %n = call i32 @lml_str_copy(ptr %buf, i32 1024, ptr %dir_u8)
  call void @cli_path_norm_slashes(ptr %buf)
  %ex = call i32 @cli_dir_exists(ptr %buf)
  %already = icmp ne i32 %ex, 0
  br i1 %already, label %ret1, label %walk_start
walk_start:
  %len = call i32 @lml_str_len(ptr %buf)
  br label %loop
loop:
  %i = phi i32 [ 1, %walk_start ], [ %i1, %next ]
  %end = icmp sgt i32 %i, %len
  br i1 %end, label %check_final, label %inspect
inspect:
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %buf, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_sep = icmp eq i8 %c, 47
  %is_end = icmp eq i8 %c, 0
  %at_bound = or i1 %is_sep, %is_end
  br i1 %at_bound, label %do_mk, label %next
do_mk:
  store i8 0, ptr %cp, align 1
  %bi = ptrtoint ptr %buf to i64
  ; sys id 14 = mkdirat(AT_FDCWD=-100, path, 0755=493)
  %mk = call i64 @lml_sys3(i32 14, i64 -100, i64 %bi, i64 493)
  store i8 %c, ptr %cp, align 1
  br label %next
next:
  %i1 = add i32 %i, 1
  br label %loop
check_final:
  %ok = call i32 @cli_dir_exists(ptr %buf)
  ret i32 %ok
ret1:
  ret i32 1
}

; Returns mtime in nanoseconds since Unix epoch (at least 1 if exists), or 0 if missing.
define dso_local i64 @cli_file_mtime(ptr %path_u8) nounwind {
entry:
  %stx = alloca [256 x i8], align 8
  %ok = call i32 @cli_statx(ptr %path_u8, ptr %stx)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %pack, label %ret0
pack:
  %sp = getelementptr i8, ptr %stx, i64 112
  %np = getelementptr i8, ptr %stx, i64 120
  %sec = load i64, ptr %sp, align 8
  %nsec = load i32, ptr %np, align 4
  %ns64 = zext i32 %nsec to i64
  %s_ns = mul i64 %sec, 1000000000
  %tot = add i64 %s_ns, %ns64
  %is_z = icmp eq i64 %tot, 0
  %res = select i1 %is_z, i64 1, i64 %tot
  ret i64 %res
ret0:
  ret i64 0
}

define dso_local i64 @cli_file_size(ptr %path_u8) nounwind {
entry:
  %stx = alloca [256 x i8], align 8
  %ok = call i32 @cli_statx(ptr %path_u8, ptr %stx)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %load_sz, label %ret0
load_sz:
  %psz = getelementptr i8, ptr %stx, i64 40
  %sz64 = load i64, ptr %psz, align 8
  ret i64 %sz64
ret0:
  ret i64 0
}

define dso_local i32 @cli_read_file(ptr %path_u8, ptr %out_buf) nounwind {
entry:
  %st = alloca [256 x i8], align 8
  %chunk = alloca [8192 x i8], align 1
  %pi = ptrtoint ptr %path_u8 to i64
  ; sys id 13 = openat(AT_FDCWD=-100, path, O_NONBLOCK|O_CLOEXEC, 0)
  %fd = call i64 @lml_sys4(i32 13, i64 -100, i64 %pi, i64 526336, i64 0)
  %bad = icmp slt i64 %fd, 0
  br i1 %bad, label %ret0, label %stat_fd
stat_fd:
  %empty = ptrtoint ptr @s_empty to i64
  %si = ptrtoint ptr %st to i64
  ; AT_EMPTY_PATH queries the already-open descriptor.
  %sr = call i64 @lml_sys5(i32 19, i64 %fd, i64 %empty, i64 4096, i64 2047, i64 %si)
  %valid = icmp eq i64 %sr, 0
  br i1 %valid, label %mode_check, label %fail_close
mode_check:
  %mp = getelementptr i8, ptr %st, i64 28
  %mode = load i16, ptr %mp
  %ft = and i16 %mode, -4096
  %reg = icmp eq i16 %ft, -32768
  br i1 %reg, label %rloop, label %fail_close
rloop:
  %ci = ptrtoint ptr %chunk to i64
  ; sys id 0 = read(fd, chunk, 8192)
  %n = call i64 @lml_sys3(i32 0, i64 %fd, i64 %ci, i64 8192)
  %eintr = icmp eq i64 %n, -4
  br i1 %eintr, label %rloop, label %chk_n
chk_n:
  %eof = icmp eq i64 %n, 0
  br i1 %eof, label %ok_close, label %chk_err
chk_err:
  %err = icmp slt i64 %n, 0
  br i1 %err, label %fail_close, label %push
push:
  %n32 = trunc i64 %n to i32
  %pb = call i32 @lml_buf_push_bytes(ptr %out_buf, ptr %chunk, i32 %n32)
  %pb_ok = icmp ne i32 %pb, 0
  br i1 %pb_ok, label %rloop, label %fail_close
ok_close:
  %c1 = call i64 @lml_sys1(i32 2, i64 %fd)
  ret i32 1
fail_close:
  %c0 = call i64 @lml_sys1(i32 2, i64 %fd)
  ret i32 0
ret0:
  ret i32 0
}

define internal i32 @write_all(i64 %fd, ptr %data, i32 %len) nounwind {
entry:
  %bad = icmp slt i32 %len, 0
  br i1 %bad, label %fail, label %wloop
wloop:
  %off = phi i32 [ 0, %entry ], [ %off_next, %w_adv ]
  %done = icmp sge i32 %off, %len
  br i1 %done, label %success, label %do_w
do_w:
  %rem = sub i32 %len, %off
  %o64 = zext i32 %off to i64
  %r64 = zext i32 %rem to i64
  %dp = getelementptr i8, ptr %data, i64 %o64
  %di = ptrtoint ptr %dp to i64
  ; sys id 1 = write(fd, dp, rem)
  %n = call i64 @lml_sys3(i32 1, i64 %fd, i64 %di, i64 %r64)
  %eintr = icmp eq i64 %n, -4
  br i1 %eintr, label %do_w, label %w_chk
w_chk:
  %prog = icmp sgt i64 %n, 0
  br i1 %prog, label %w_adv, label %fail
w_adv:
  %n32 = trunc i64 %n to i32
  %off_next = add i32 %off, %n32
  br label %wloop
success:
  ret i32 1
fail:
  ret i32 0
}

declare i64 @cli_linux_sigmask(i64, ptr, ptr)
declare i64 @cli_linux_sigtimedwait(ptr, ptr)

; Block SIGPIPE only on this thread while writing. Consume a newly
; generated signal before restoring an originally unblocked mask.
define dso_local i32 @cli_out_n_checked(ptr %buf, i32 %len) nounwind {
entry:
  %set = alloca i64
  %old = alloca i64
  %zero = alloca [2 x i64], align 8
  store [2 x i64] zeroinitializer, ptr %zero
  store i64 4096, ptr %set
  %rc = call i64 @cli_linux_sigmask(i64 0, ptr %set, ptr %old)
  %blocked = icmp eq i64 %rc, 0
  br i1 %blocked, label %write, label %fail
write:
  %ok = call i32 @write_all(i64 1, ptr %buf, i32 %len)
  %failed = icmp eq i32 %ok, 0
  %mask = load i64, ptr %old
  %bit = and i64 %mask, 4096
  %unblocked = icmp eq i64 %bit, 0
  %check = and i1 %failed, %unblocked
  br i1 %check, label %drain, label %restore
drain:
  %sig = call i64 @cli_linux_sigtimedwait(ptr %set, ptr %zero)
  %intr = icmp eq i64 %sig, -4
  br i1 %intr, label %drain, label %restore
restore:
  %rc2 = call i64 @cli_linux_sigmask(i64 2, ptr %old, ptr null)
  %restored = icmp eq i64 %rc2, 0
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
  %dfd = call i32 @open_dir_at(i32 -100, ptr %dir, i1 false)
  %ready = icmp sge i32 %dfd, 0
  br i1 %ready, label %choose, label %fail
choose:
  br i1 %exclusive, label %create, label %temporary
temporary:
  %attempt = phi i32 [ 0, %choose ], [ %next, %retry ]
  call void @cli_temp_name(ptr %tmp)
  %same = call i32 @lml_str_eq(ptr %base, ptr %tmp)
  %conflict = icmp ne i32 %same, 0
  br i1 %conflict, label %retry, label %create
create:
  %tries = phi i32 [ 0, %choose ], [ %attempt, %temporary ]
  %name = phi ptr [ %base, %choose ], [ %tmp, %temporary ]
  ; O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW
  %nf = call i32 @cli_linux_o_nofollow()
  %flags = or i32 %nf, 524481
  %fl = zext i32 %flags to i64
  %di = sext i32 %dfd to i64
  %pi = ptrtoint ptr %name to i64
  %fd = call i64 @lml_sys4(i32 13, i64 %di, i64 %pi, i64 %fl, i64 420)
  %bad = icmp slt i64 %fd, 0
  br i1 %bad, label %error, label %write
error:
  %collision = icmp eq i64 %fd, -17
  %staging = xor i1 %exclusive, true
  %again = and i1 %collision, %staging
  br i1 %again, label %retry, label %failed
retry:
  %count = phi i32 [ %attempt, %temporary ], [ %tries, %error ]
  %next = add i32 %count, 1
  %more = icmp ult i32 %next, 64
  br i1 %more, label %temporary, label %failed
write:
  %written = call i32 @write_all(i64 %fd, ptr %data, i32 %len)
  %rc = call i64 @lml_sys1(i32 2, i64 %fd)
  %closed = icmp eq i64 %rc, 0
  %full = icmp ne i32 %written, 0
  %ok = and i1 %full, %closed
  br i1 %ok, label %publish, label %cleanup
publish:
  br i1 %exclusive, label %success, label %rename
rename:
  %dest = ptrtoint ptr %base to i64
  %mv = call i64 @lml_sys5(i32 18, i64 %di, i64 %pi, i64 %di, i64 %dest, i64 0)
  %moved = icmp eq i64 %mv, 0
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

define dso_local i32 @cli_move_file_replace(ptr %src_u8, ptr %dst_u8) nounwind {
entry:
  %si = ptrtoint ptr %src_u8 to i64
  %di = ptrtoint ptr %dst_u8 to i64
  ; sys id 18 = renameat2(-100, src, -100, dst, 0)
  %r = call i64 @lml_sys5(i32 18, i64 -100, i64 %si, i64 -100, i64 %di, i64 0)
  %ok = icmp eq i64 %r, 0
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local i32 @cli_move_dir_atomic(ptr %src_u8, ptr %dst_u8) nounwind {
entry:
  %r = call i32 @cli_move_file_replace(ptr %src_u8, ptr %dst_u8)
  ret i32 %r
}

; Return a descriptor or a negative error. No path component opened for removal may
; resolve through a symbolic link.
define internal i32 @open_dir_at(i32 %parent, ptr %name, i1 %nofollow) nounwind {
entry:
  %dir = call i32 @lml_sys_o_directory()
  %nf = call i32 @cli_linux_o_nofollow()
  %extra = select i1 %nofollow, i32 %nf, i32 0
  %f = or i32 %dir, %extra
  %flags = or i32 %f, 524288
  %fl = zext i32 %flags to i64
  %pi = sext i32 %parent to i64
  %ni = ptrtoint ptr %name to i64
  %r = call i64 @lml_sys4(i32 13, i64 %pi, i64 %ni, i64 %fl, i64 0)
  %fd = trunc i64 %r to i32
  ret i32 %fd
}

define internal i1 @close_fd(i32 %fd) nounwind {
entry:
  %fi = sext i32 %fd to i64
  %r = call i64 @lml_sys1(i32 2, i64 %fi)
  %ok = icmp eq i64 %r, 0
  ret i1 %ok
}

define internal i1 @unlink_at(i32 %parent, ptr %name, i1 %dir) nounwind {
entry:
  %pi = sext i32 %parent to i64
  %ni = ptrtoint ptr %name to i64
  %flags = select i1 %dir, i64 512, i64 0
  %r = call i64 @lml_sys3(i32 15, i64 %pi, i64 %ni, i64 %flags)
  %ok = icmp eq i64 %r, 0
  ret i1 %ok
}

; Consume the directory FD. A null scan context selects deletion.
define internal i1 @walk_dir(i32 %dirfd, ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth) nounwind {
entry:
  %child = alloca [1024 x i8], align 1
  %dbuf = alloca [4096 x i8], align 8
  %fd = sext i32 %dirfd to i64
  br label %dloop
dloop:
  %bi = ptrtoint ptr %dbuf to i64
  %n = call i64 @lml_sys3(i32 11, i64 %fd, i64 %bi, i64 4096)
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
  %d1 = call i32 @lml_str_eq(ptr %np, ptr @s_dot)
  %d2 = call i32 @lml_str_eq(ptr %np, ptr @s_dotdot)
  %skip = or i32 %d1, %d2
  %is_sk = icmp ne i32 %skip, 0
  br i1 %is_sk, label %enext, label %mk_child
mk_child:
  %deleting = icmp eq ptr %dir_u8, null
  br i1 %deleting, label %unlink, label %scan
unlink:
  ; unlinkat without AT_REMOVEDIR never traverses symlinks or removes dirs.
  %removed = call i1 @unlink_at(i32 %dirfd, ptr %np, i1 false)
  br i1 %removed, label %enext, label %remove_dir
remove_dir:
  %deeper = add i32 %depth, 1
  %deleted = call i1 @cli_remove_dir_recursive_depth(i32 %dirfd, ptr %np, i32 %deeper)
  br i1 %deleted, label %enext, label %fail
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
    i32 4, label %enext
  ]
on_link:
  %reg = call i32 @cli_file_exists(ptr %child)
  %regular = icmp ne i32 %reg, 0
  br i1 %regular, label %on_file, label %enext
on_dir:
  %do_rec = icmp ne i32 %recursive, 0
  %skd = call i32 @cli_should_skip_dir(ptr %np)
  %wanted = icmp eq i32 %skd, 0
  %recurse = and i1 %wanted, %do_rec
  br i1 %recurse, label %rec_call, label %enext
rec_call:
  %depth1 = add i32 %depth, 1
  %scanned = call i1 @cli_scan_files_ext_depth(i32 %dirfd, ptr %np, ptr %child, ptr %ext_u8, i32 1, ptr %out_slist, i32 %depth1)
  br i1 %scanned, label %enext, label %fail
on_file:
  %ew = call i32 @lml_str_ends_with(ptr %np, ptr %ext_u8)
  %match = icmp ne i32 %ew, 0
  br i1 %match, label %push_f, label %enext
push_f:
  %ps = call i32 @cli_slist_push(ptr %out_slist, ptr %child)
  %pushed = icmp ne i32 %ps, 0
  br i1 %pushed, label %enext, label %fail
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
  %closed = call i1 @close_fd(i32 %dirfd)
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
  %rootfd = call i32 @open_dir_at(i32 -100, ptr @s_slash, i1 true)
  %valid = icmp sge i32 %rootfd, 0
  %after = getelementptr i8, ptr %buf, i64 1
  br i1 %valid, label %begin, label %fail
begin:
  %parent = phi i32 [ -100, %copy ], [ %rootfd, %root ], [ %fd, %advance ]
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
  %valid_name = call i1 @valid_child(ptr %name)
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

define internal i1 @valid_child(ptr %name) nounwind {
entry:
  %c = load i8, ptr %name
  %empty = icmp eq i8 %c, 0
  %dot = call i32 @lml_str_eq(ptr %name, ptr @s_dot)
  %dd = call i32 @lml_str_eq(ptr %name, ptr @s_dotdot)
  %slash = call i32 @cli_has_slash(ptr %name)
  %d = or i32 %dot, %dd
  %bits = or i32 %d, %slash
  %bad = icmp ne i32 %bits, 0
  %unsafe = or i1 %empty, %bad
  %valid = xor i1 %unsafe, true
  ret i1 %valid
}

define dso_local i32 @cli_remove_rel_dir_in_cwd(ptr %rel_name) nounwind {
entry:
  %valid = call i1 @valid_child(ptr %rel_name)
  br i1 %valid, label %remove, label %fail
remove:
  %ok = call i1 @cli_remove_dir_recursive_depth(i32 -100, ptr %rel_name, i32 0)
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
  %ok = call i1 @cli_scan_files_ext_depth(i32 -100, ptr %dir, ptr %dir, ptr %ext, i32 %recursive, ptr %out_list, i32 0)
  br i1 %ok, label %done, label %fail
fail:
  call void @cli_slist_rollback(ptr %out_list, i32 %start)
  ret i32 0
done:
  ret i32 1
}

define dso_local void @cli_scan_files_ext(ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist) nounwind {
entry:
  %ok = call i32 @cli_scan_files_ext_checked(ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist)
  ret void
}

; ============================================================================
; Toolchain Discovery (unbounded PATH scan + /usr/bin + /usr/local/bin)
; ============================================================================

define internal i32 @cli_is_exec_file(ptr %path_u8) nounwind {
entry:
  %stx = alloca [256 x i8], align 8
  %ok = call i32 @cli_statx(ptr %path_u8, ptr %stx)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %chk, label %ret0
chk:
  %mp = getelementptr i8, ptr %stx, i64 28
  %mode = load i16, ptr %mp, align 4
  %ft = and i16 %mode, -4096 ; 0xF000
  %is_reg = icmp eq i16 %ft, -32768 ; 0x8000 (S_IFREG)
  br i1 %is_reg, label %chk_xok, label %ret0
chk_xok:
  ; faccessat(AT_FDCWD=-100, path, X_OK=1) == 0
  %ar = call i64 @cli_linux_faccessat(i64 -100, ptr %path_u8, i64 1)
  %xok = icmp eq i64 %ar, 0
  %res = zext i1 %xok to i32
  ret i32 %res
ret0:
  ret i32 0
}

define internal i32 @cli_has_slash(ptr captures(none) %s) nounwind memory(read) {
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i1, %next ]
  %cp = getelementptr i8, ptr %s, i64 %i
  %c = load i8, ptr %cp, align 1
  %z = icmp eq i8 %c, 0
  br i1 %z, label %ret0, label %chk
chk:
  %sl = icmp eq i8 %c, 47
  br i1 %sl, label %ret1, label %next
next:
  %i1 = add nuw i64 %i, 1
  br label %loop
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Preserve symlink/.. resolution by prefixing the parent CWD verbatim.
define internal i32 @absolute_tool(ptr %name, ptr %out, i32 %cap) nounwind {
entry:
  %abs = call i32 @cli_path_is_abs(ptr %name)
  %direct = icmp ne i32 %abs, 0
  br i1 %direct, label %copy, label %relative
copy:
  %c = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr %name)
  ret i32 1
relative:
  %n = call i32 @cli_get_cwd(ptr %out, i32 %cap)
  %ok = icmp sgt i32 %n, 0
  %room = sub i32 %cap, %n
  %max = sub i32 %room, 1
  %len = call i32 @lml_str_len(ptr %name)
  %fits = icmp slt i32 %len, %max
  %valid = and i1 %fits, %ok
  br i1 %valid, label %append, label %fail
append:
  %a = call i32 @lml_str_append(ptr %out, i32 %cap, ptr @s_slash)
  %b = call i32 @lml_str_append(ptr %out, i32 %cap, ptr %name)
  ret i32 1
fail:
  store i8 0, ptr %out
  ret i32 0
}

define dso_local i32 @cli_find_tool(ptr %name_u8, ptr %out_path, i32 %cap) nounwind {
entry:
  %cand = alloca [4096 x i8], align 1
  %bad_cap = icmp sle i32 %cap, 0
  br i1 %bad_cap, label %ret0, label %start
start:
  %nlen = call i32 @lml_str_len(ptr %name_u8)
  %hs = call i32 @cli_has_slash(ptr %name_u8)
  %has_sl = icmp ne i32 %hs, 0
  br i1 %has_sl, label %chk_direct, label %scan_path
chk_direct:
  %ex = call i32 @cli_is_exec_file(ptr %name_u8)
  %ok_d = icmp ne i32 %ex, 0
  br i1 %ok_d, label %copy_direct, label %ret0
copy_direct:
  %d_fits = icmp slt i32 %nlen, %cap
  br i1 %d_fits, label %copy_direct_ok, label %fail_trunc
copy_direct_ok:
  %cd = call i32 @absolute_tool(ptr %name_u8, ptr %out_path, i32 %cap)
  ret i32 %cd
scan_path:
  %path_ptr = call ptr @cli_get_env_ptr(ptr @s_env_path)
  %has_p = icmp ne ptr %path_ptr, null
  br i1 %has_p, label %get_plen, label %fallback_usr
get_plen:
  %plen = call i32 @lml_str_len(ptr %path_ptr)
  %has_len = icmp sgt i32 %plen, 0
  br i1 %has_len, label %ploop, label %fallback_usr
ploop:
  %pos = phi i32 [ 0, %get_plen ], [ %next_pos, %pnext ]
  %done = icmp sge i32 %pos, %plen
  br i1 %done, label %fallback_usr, label %find_col
find_col:
  %q = phi i32 [ %pos, %ploop ], [ %q1, %col_adv ]
  %qeof = icmp sge i32 %q, %plen
  br i1 %qeof, label %try_seg, label %chk_col
chk_col:
  %q64 = zext i32 %q to i64
  %qp = getelementptr i8, ptr %path_ptr, i64 %q64
  %qc = load i8, ptr %qp, align 1
  %is_col = icmp eq i8 %qc, 58 ; ':'
  br i1 %is_col, label %try_seg, label %col_adv
col_adv:
  %q1 = add i32 %q, 1
  br label %find_col
try_seg:
  %slen = sub i32 %q, %pos
  %non_empty = icmp sgt i32 %slen, 0
  %s64_chk = zext i32 %slen to i64
  %n64_chk = zext i32 %nlen to i64
  %tot1 = add i64 %s64_chk, 1
  %tot2 = add i64 %tot1, %n64_chk
  %fits = icmp ult i64 %tot2, 4096
  %ok_seg = and i1 %non_empty, %fits
  br i1 %ok_seg, label %build_cand, label %pnext
build_cand:
  %p64 = zext i32 %pos to i64
  %sl64 = zext i32 %slen to i64
  %sp = getelementptr i8, ptr %path_ptr, i64 %p64
  %mc = call ptr @memcpy(ptr %cand, ptr %sp, i64 %sl64)
  %zp = getelementptr i8, ptr %cand, i64 %sl64
  store i8 0, ptr %zp, align 1
  %a1 = call i32 @lml_str_append(ptr %cand, i32 4096, ptr @s_slash)
  %a2 = call i32 @lml_str_append(ptr %cand, i32 4096, ptr %name_u8)
  %cex = call i32 @cli_is_exec_file(ptr %cand)
  %hit = icmp ne i32 %cex, 0
  br i1 %hit, label %found_cand, label %pnext
found_cand:
  %clen = call i32 @lml_str_len(ptr %cand)
  %c_fits = icmp slt i32 %clen, %cap
  br i1 %c_fits, label %found_cand_ok, label %fail_trunc
found_cand_ok:
  %fc = call i32 @absolute_tool(ptr %cand, ptr %out_path, i32 %cap)
  ret i32 %fc
pnext:
  %next_pos = add i32 %q, 1
  br label %ploop
fallback_usr:
  %u_fits = icmp slt i32 %nlen, 4086
  br i1 %u_fits, label %fallback_usr_do, label %ret0
fallback_usr_do:
  %u1 = call i32 @lml_str_copy(ptr %cand, i32 4096, ptr @s_usr_bin)
  %u2 = call i32 @lml_str_append(ptr %cand, i32 4096, ptr %name_u8)
  %ux = call i32 @cli_is_exec_file(ptr %cand)
  %uhit = icmp ne i32 %ux, 0
  br i1 %uhit, label %found_cand, label %fallback_local
fallback_local:
  %l_fits = icmp slt i32 %nlen, 4080
  br i1 %l_fits, label %fallback_local_do, label %ret0
fallback_local_do:
  %l1 = call i32 @lml_str_copy(ptr %cand, i32 4096, ptr @s_usr_local_bin)
  %l2 = call i32 @lml_str_append(ptr %cand, i32 4096, ptr %name_u8)
  %lx = call i32 @cli_is_exec_file(ptr %cand)
  %lhit = icmp ne i32 %lx, 0
  br i1 %lhit, label %found_cand, label %ret0
fail_trunc:
  store i8 0, ptr %out_path, align 1
  ret i32 0
ret0:
  ret i32 0
}

define dso_local i32 @cli_find_winsdk(ptr %target_arch, ptr %out_lib_dir, i32 %lib_cap, ptr %out_rc_exe, i32 %rc_cap) nounwind {
entry:
  ret i32 0
}

; ============================================================================
; Process Runner (clone + execve + pipe2 + wait4, direct argv array)
; ============================================================================

define dso_local i32 @cli_run_argv(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code) nounwind {
entry:
  %r = call i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 false)
  ret i32 %r
}

define dso_local i32 @cli_run_argv_stdout(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit) nounwind {
entry:
  %valid = icmp ne ptr %out_stdout, null
  br i1 %valid, label %run, label %fail
run:
  %r = call i32 @run_child(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit, i1 true)
  ret i32 %r
fail:
  ret i32 0
}

define internal i1 @redirect_fd(i64 %from, i64 %to) nounwind {
entry:
  %same = icmp eq i64 %from, %to
  br i1 %same, label %clear, label %dup
clear:
  %fc = call i64 @cli_linux_clear_cloexec(i64 %from)
  %ok = icmp eq i64 %fc, 0
  ret i1 %ok
dup:
  %d = call i64 @lml_sys3(i32 16, i64 %from, i64 %to, i64 0)
  %good = icmp eq i64 %d, %to
  ret i1 %good
}

define internal i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 %stdout_only) nounwind {
entry:
  %exe_path = alloca [4096 x i8], align 1
  ; A successful exec closes the status writer without sending a byte.
  ; This distinguishes setup failure from a real child exit code of 127.
  %status_pipe = alloca [2 x i32], align 4
  %pipefds = alloca [2 x i32], align 4
  %chunk = alloca [4096 x i8], align 1
  %wstatus = alloca i32, align 4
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
  %pfi = ptrtoint ptr %pipefds to i64
  ; sys id 17 = pipe2(pipefds, O_CLOEXEC=524288)
  %pr = call i64 @lml_sys2(i32 17, i64 %pfi, i64 524288)
  %pok = icmp eq i64 %pr, 0
  br i1 %pok, label %status_open, label %fail_argv
status_open:
  %status_w = getelementptr i32, ptr %status_pipe, i64 1
  %spi = ptrtoint ptr %status_pipe to i64
  %sr = call i64 @lml_sys2(i32 17, i64 %spi, i64 524288)
  %sok = icmp eq i64 %sr, 0
  br i1 %sok, label %status_ready, label %fail_pipe
status_ready:
  %err_rd = load i32, ptr %status_pipe
  %err_wr = load i32, ptr %status_w
  %ew = sext i32 %err_wr to i64
  %erfd = sext i32 %err_rd to i64
  br label %do_clone
fail_status:
  %sr1 = call i1 @close_fd(i32 %err_rd)
  %sr2 = call i1 @close_fd(i32 %err_wr)
  br label %fail_pipe
do_clone:
  ; sys id 6 = clone(SIGCHLD=17, 0, 0, 0, 0) -- portable across x86_64 & aarch64
  %pid = call i64 @lml_sys5(i32 6, i64 17, i64 0, i64 0, i64 0, i64 0)
  %is_err = icmp slt i64 %pid, 0
  br i1 %is_err, label %fail_status, label %chk_child
chk_child:
  %is_child = icmp eq i64 %pid, 0
  br i1 %is_child, label %child_proc, label %parent_proc

child_proc:
  %discard = call i1 @close_fd(i32 %err_rd)
  %has_cwd = icmp ne ptr %cwd_u8, null
  br i1 %has_cwd, label %child_chdir, label %child_redir
child_chdir:
  %cwdi = ptrtoint ptr %cwd_u8 to i64
  ; sys id 10 = chdir(cwd_u8)
  %cdr = call i64 @lml_sys1(i32 10, i64 %cwdi)
  %cd_bad = icmp slt i64 %cdr, 0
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
  %rdfd64 = sext i32 %rdfd to i64
  %wrfd64 = sext i32 %wrfd to i64
  %c_rd = call i64 @lml_sys1(i32 2, i64 %rdfd64)
  %out_ok = call i1 @redirect_fd(i64 %wrfd64, i64 1)
  br i1 %out_ok, label %stderr, label %child_error
stderr:
  br i1 %stdout_only, label %devnull, label %merge
devnull:
  %ni = ptrtoint ptr @s_null to i64
  %nullfd = call i64 @lml_sys4(i32 13, i64 -100, i64 %ni, i64 524289, i64 0)
  %valid = icmp sge i64 %nullfd, 0
  br i1 %valid, label %redirect, label %child_error
merge:
  br label %redirect
redirect:
  %source = phi i64 [ %nullfd, %devnull ], [ %wrfd64, %merge ]
  %err_ok = call i1 @redirect_fd(i64 %source, i64 2)
  br i1 %err_ok, label %check_wr, label %child_error
check_wr:
  %gt2 = icmp sgt i32 %wrfd, 2
  br i1 %gt2, label %close_wr_c, label %child_exec
close_wr_c:
  %cw_c = call i64 @lml_sys1(i32 2, i64 %wrfd64)
  br label %child_exec
child_exec:
  %exi = ptrtoint ptr %exe_path to i64
  %avi = ptrtoint ptr %argv_arr to i64
  %envp = call ptr @lml_os_envp()
  %evi = ptrtoint ptr %envp to i64
  ; sys id 7 = execve(exe_path, argv_arr, envp)
  %er = call i64 @lml_sys3(i32 7, i64 %exi, i64 %avi, i64 %evi)
  br label %child_error
child_error:
  %exit_status = phi i32 [ 126, %child_fail_cd ], [ 127, %child_dup ], [ 127, %devnull ], [ 127, %redirect ], [ 127, %child_exec ]
  %reported = call i32 @write_all(i64 %ew, ptr @s_null, i32 1)
  call void @lml_exit(i32 %exit_status)
  unreachable

parent_proc:
  %discard_wr = call i1 @close_fd(i32 %err_wr)
  br label %read_status
read_status:
  %buf_i = ptrtoint ptr %chunk to i64
  %nr = call i64 @lml_sys3(i32 0, i64 %erfd, i64 %buf_i, i64 1)
  %again = icmp eq i64 %nr, -4
  %exec_ok = icmp eq i64 %nr, 0
  br i1 %again, label %read_status, label %status_done
status_done:
  %discard_rd = call i1 @close_fd(i32 %err_rd)
  %started = zext i1 %exec_ok to i32
  store i32 %started, ptr %cap_ok
  br i1 %do_cap, label %parent_cap, label %wait_loop
parent_cap:
  %prd_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 0
  %pwr_p = getelementptr [2 x i32], ptr %pipefds, i64 0, i64 1
  %prdfd = load i32, ptr %prd_p, align 4
  %pwrfd = load i32, ptr %pwr_p, align 4
  %prdfd64 = sext i32 %prdfd to i64
  %pwrfd64 = sext i32 %pwrfd to i64
  %cpw = call i64 @lml_sys1(i32 2, i64 %pwrfd64)
  br label %cap_loop
cap_loop:
  %chi = ptrtoint ptr %chunk to i64
  %rn = call i64 @lml_sys3(i32 0, i64 %prdfd64, i64 %chi, i64 4096)
  %reintr = icmp eq i64 %rn, -4
  br i1 %reintr, label %cap_loop, label %cap_chk
cap_chk:
  %rpos = icmp sgt i64 %rn, 0
  br i1 %rpos, label %cap_push, label %cap_close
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
  %cpr = call i64 @lml_sys1(i32 2, i64 %prdfd64)
  br label %wait_loop
wait_loop:
  store i32 0, ptr %wstatus, align 4
  %wsi = ptrtoint ptr %wstatus to i64
  ; sys id 8 = wait4(pid, &wstatus, 0, NULL)
  %wr = call i64 @lml_sys4(i32 8, i64 %pid, i64 %wsi, i64 0, i64 0)
  %weintr = icmp eq i64 %wr, -4
  br i1 %weintr, label %wait_loop, label %chk_wait
chk_wait:
  %werr = icmp slt i64 %wr, 0
  br i1 %werr, label %fail_argv, label %decode_st
decode_st:
  br i1 %has_ec, label %st_ec, label %ok_free
st_ec:
  %ws = load i32, ptr %wstatus, align 4
  %sig = and i32 %ws, 127
  %exited = icmp eq i32 %sig, 0
  %code_sh = lshr i32 %ws, 8
  %code_norm = and i32 %code_sh, 255
  %code_sig = add i32 %sig, 128
  %final_ec = select i1 %exited, i32 %code_norm, i32 %code_sig
  store i32 %final_ec, ptr %out_exit_code, align 4
  br label %ok_free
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
  %frd64 = sext i32 %frd to i64
  %fwr64 = sext i32 %fwr to i64
  %cf1 = call i64 @lml_sys1(i32 2, i64 %frd64)
  %cf2 = call i64 @lml_sys1(i32 2, i64 %fwr64)
  br label %fail_argv
fail_argv:
  call void @lml_free(ptr %argv_arr)
  br label %ret0
ret0:
  ret i32 0
}

define dso_local i32 @cli_run_proc(ptr %cmdline_u8, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code) nounwind {
entry:
  %args = alloca %struct.LmlStrList, align 8
  call void @cli_split_cmdline(ptr %cmdline_u8, ptr %args)
  %r = call i32 @cli_run_argv(ptr %args, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code)
  call void @cli_slist_free(ptr %args)
  ret i32 %r
}

; ============================================================================
; Parallel Process Execution & CPU Count (clone + execve + wait4(-1))
; ============================================================================

define dso_local i32 @cli_supports_parallel() nounwind memory(none) {
entry:
  ret i32 1
}

define dso_local i32 @cli_cpu_count() nounwind {
entry:
  %mask = alloca [128 x i8], align 8
  %n = call i64 @cli_linux_sched_getaffinity(ptr %mask, i64 128)
  %ok = icmp sgt i64 %n, 0
  br i1 %ok, label %clamp, label %fallback
clamp:
  %gt128 = icmp sgt i64 %n, 128
  %lim = select i1 %gt128, i64 128, i64 %n
  br label %bloop
bloop:
  %i = phi i64 [ 0, %clamp ], [ %i1, %bnext ]
  %cnt = phi i32 [ 0, %clamp ], [ %cnt_b, %bnext ]
  %done = icmp sge i64 %i, %lim
  br i1 %done, label %fin, label %load_b
load_b:
  %bp = getelementptr i8, ptr %mask, i64 %i
  %b0 = load i8, ptr %bp, align 1
  br label %pop_loop
pop_loop:
  %b = phi i8 [ %b0, %load_b ], [ %b_next, %pop_step ]
  %c = phi i32 [ %cnt, %load_b ], [ %c1, %pop_step ]
  %nz = icmp ne i8 %b, 0
  br i1 %nz, label %pop_step, label %bnext
pop_step:
  %bm1 = sub i8 %b, 1
  %b_next = and i8 %b, %bm1
  %c1 = add i32 %c, 1
  br label %pop_loop
bnext:
  %cnt_b = phi i32 [ %c, %pop_loop ]
  %i1 = add nuw i64 %i, 1
  br label %bloop
fin:
  %pos = icmp sgt i32 %cnt, 0
  %res = select i1 %pos, i32 %cnt, i32 1
  ret i32 %res
fallback:
  ret i32 4
}

; Spawns a child process without waiting. Returns child pid (>0) on success, 0 on failure.
define dso_local i64 @cli_spawn_argv(ptr %argv_list, ptr %cwd_u8) nounwind {
entry:
  %exe_path = alloca [4096 x i8], align 1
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
  ; sys id 6 = clone(SIGCHLD=17, 0, 0, 0, 0)
  %pid = call i64 @lml_sys5(i32 6, i64 17, i64 0, i64 0, i64 0, i64 0)
  %is_err = icmp slt i64 %pid, 0
  br i1 %is_err, label %fail_argv, label %chk_child
chk_child:
  %is_child = icmp eq i64 %pid, 0
  br i1 %is_child, label %child_proc, label %parent_ok
child_proc:
  %has_cwd = icmp ne ptr %cwd_u8, null
  br i1 %has_cwd, label %child_chdir, label %child_exec
child_chdir:
  %cwdi = ptrtoint ptr %cwd_u8 to i64
  %cdr = call i64 @lml_sys1(i32 10, i64 %cwdi)
  %cd_bad = icmp slt i64 %cdr, 0
  br i1 %cd_bad, label %child_fail_cd, label %child_exec
child_fail_cd:
  call void @lml_exit(i32 126)
  unreachable
child_exec:
  %exi = ptrtoint ptr %exe_path to i64
  %avi = ptrtoint ptr %argv_arr to i64
  %envp = call ptr @lml_os_envp()
  %evi = ptrtoint ptr %envp to i64
  %er = call i64 @lml_sys3(i32 7, i64 %exi, i64 %avi, i64 %evi)
  call void @lml_exit(i32 127)
  unreachable
parent_ok:
  call void @lml_free(ptr %argv_arr)
  ret i64 %pid
fail_argv:
  call void @lml_free(ptr %argv_arr)
  br label %ret0
ret0:
  ret i64 0
}

; Waits for any child process (wait4(-1)). Returns reaped pid (>0), or 0 on error.
define dso_local i64 @cli_wait_any(ptr %out_exit_code) nounwind {
entry:
  %wstatus = alloca i32, align 4
  %has_ec = icmp ne ptr %out_exit_code, null
  br i1 %has_ec, label %z_ec, label %wait_loop
z_ec:
  store i32 -1, ptr %out_exit_code, align 4
  br label %wait_loop
wait_loop:
  store i32 0, ptr %wstatus, align 4
  %wsi = ptrtoint ptr %wstatus to i64
  ; sys id 8 = wait4(-1, &wstatus, 0, NULL)
  %wr = call i64 @lml_sys4(i32 8, i64 -1, i64 %wsi, i64 0, i64 0)
  %weintr = icmp eq i64 %wr, -4
  br i1 %weintr, label %wait_loop, label %chk_wait
chk_wait:
  %ok = icmp sgt i64 %wr, 0
  br i1 %ok, label %decode_st, label %ret0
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
  ret i64 %wr
ret0:
  ret i64 0
}
