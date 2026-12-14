; tests/test_linux.ll -- Linux CLI OS backend unit tests
; (host identity, getcwd, POSIX lexical path join, direct syscall file roundtrip,
; argv process execution, and pid/stat helpers).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

declare void @lml_test_record(ptr, i32)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)

declare void @cli_slist_init(ptr)
declare void @cli_slist_free(ptr)
declare i32 @cli_slist_push(ptr, ptr)
declare ptr @cli_host_os()
declare i32 @cli_get_pid()
declare i32 @cli_get_cwd(ptr, i32)
declare i32 @cli_path_join(ptr, ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_is_symlink(ptr)
declare i64 @cli_file_mtime(ptr)
declare i64 @cli_file_size(ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_delete_file(ptr)
declare i32 @cli_find_tool(ptr, ptr, i32)
declare i32 @cli_run_argv(ptr, ptr, ptr, ptr)
declare i32 @cli_supports_parallel()
declare i32 @cli_cpu_count()
declare i64 @cli_spawn_argv(ptr, ptr)
declare i64 @cli_wait_any(ptr)

@t_lin_os = private unnamed_addr constant [20 x i8] c"linux/host_cwd_path\00", align 1
@t_lin_fs = private unnamed_addr constant [19 x i8] c"linux/fs_roundtrip\00", align 1
@t_lin_av = private unnamed_addr constant [17 x i8] c"linux/run_argv\00\00\00", align 1
@t_lin_pr = private unnamed_addr constant [21 x i8] c"linux/parallel_spawn\00", align 1
@d_tool_true = private unnamed_addr constant [5 x i8] c"true\00", align 1

@d_linux = private unnamed_addr constant [6 x i8] c"linux\00", align 1
@d_p_base = private unnamed_addr constant [7 x i8] c"/a/b/c\00", align 1
@d_p_rel = private unnamed_addr constant [9 x i8] c"../d/./e\00", align 1
@d_p_exp = private unnamed_addr constant [9 x i8] c"/a/b/d/e\00", align 1
@d_tmp_file = private unnamed_addr constant [25 x i8] c"build/lml_linux_test.tmp\00", align 1
@d_payload = private unnamed_addr constant [16 x i8] c"hello-zero-libc\00", align 1
@d_tool_echo = private unnamed_addr constant [5 x i8] c"echo\00", align 1
@d_echo_arg = private unnamed_addr constant [20 x i8] c"a b \22quoted\22 $HOME\00\00", align 1

define dso_local void @test_platform_extra() minsize optsize nounwind {
entry:
  %cwd = alloca [512 x i8], align 1
  %joined = alloca [128 x i8], align 1
  %fbuf = alloca %struct.LmlByteBuf, align 8
  %echo_exe = alloca [512 x i8], align 1
  %argv = alloca %struct.LmlStrList, align 8
  %cap = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4

  %hos = call ptr @cli_host_os()
  %os_eq = call i32 @lml_str_eq(ptr %hos, ptr @d_linux)
  %pid = call i32 @cli_get_pid()
  %clen = call i32 @cli_get_cwd(ptr %cwd, i32 512)
  %c0 = load i8, ptr %cwd, align 1
  %pj = call i32 @cli_path_join(ptr @d_p_base, ptr @d_p_rel, ptr %joined, i32 128)
  %pj_trunc = call i32 @cli_path_join(ptr @d_p_base, ptr @d_p_rel, ptr %joined, i32 4)
  %pj2 = call i32 @cli_path_join(ptr @d_p_base, ptr @d_p_rel, ptr %joined, i32 128)
  %p_eq = call i32 @lml_str_eq(ptr %joined, ptr @d_p_exp)
  %o1 = icmp ne i32 %os_eq, 0
  %o2 = icmp sgt i32 %clen, 0
  %o3 = icmp eq i8 %c0, 47
  %o4a = icmp ne i32 %p_eq, 0
  %o4b = icmp ne i32 %pj, 0
  %o4c = icmp eq i32 %pj_trunc, 0
  %o4d = icmp ne i32 %pj2, 0
  %o4x = and i1 %o4a, %o4b
  %o4y = and i1 %o4c, %o4d
  %o4 = and i1 %o4x, %o4y
  %o5 = icmp sgt i32 %pid, 0
  %oa = and i1 %o1, %o2
  %ob = and i1 %o3, %o4
  %oc = and i1 %oa, %ob
  %ook = and i1 %oc, %o5
  %ooki = zext i1 %ook to i32
  call void @lml_test_record(ptr @t_lin_os, i32 %ooki)

  %wr = call i32 @cli_write_file(ptr @d_tmp_file, ptr @d_payload, i32 15)
  %ex1 = call i32 @cli_file_exists(ptr @d_tmp_file)
  %sym0 = call i32 @cli_is_symlink(ptr @d_tmp_file)
  %sz = call i64 @cli_file_size(ptr @d_tmp_file)
  %mt = call i64 @cli_file_mtime(ptr @d_tmp_file)
  call void @lml_buf_init(ptr %fbuf)
  %rd = call i32 @cli_read_file(ptr @d_tmp_file, ptr %fbuf)
  %dp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 0
  %fdata = load ptr, ptr %dp, align 8
  %feq = call i32 @lml_str_eq(ptr %fdata, ptr @d_payload)
  call void @lml_buf_free(ptr %fbuf)
  %del = call i32 @cli_delete_file(ptr @d_tmp_file)
  %ex2 = call i32 @cli_file_exists(ptr @d_tmp_file)
  %f1 = icmp ne i32 %wr, 0
  %f2 = icmp ne i32 %ex1, 0
  %f3 = icmp eq i64 %sz, 15
  %f4 = icmp ne i64 %mt, 0
  %f5 = icmp ne i32 %rd, 0
  %f6 = icmp ne i32 %feq, 0
  %f7 = icmp ne i32 %del, 0
  %f8 = icmp eq i32 %ex2, 0
  %f9 = icmp eq i32 %sym0, 0
  %fa = and i1 %f1, %f2
  %fb = and i1 %f3, %f4
  %fc = and i1 %f5, %f6
  %fd = and i1 %f7, %f8
  %fab = and i1 %fa, %fb
  %fcd = and i1 %fc, %fd
  %fok0 = and i1 %fab, %fcd
  %fok = and i1 %fok0, %f9
  %foki = zext i1 %fok to i32
  call void @lml_test_record(ptr @t_lin_fs, i32 %foki)

  ; D1: Verify cli_run_argv passes spaces, quotes, and $HOME literally without shell expansion
  %fe = call i32 @cli_find_tool(ptr @d_tool_echo, ptr %echo_exe, i32 512)
  %has_e = icmp ne i32 %fe, 0
  br i1 %has_e, label %run_echo, label %echo_fail
run_echo:
  call void @cli_slist_init(ptr %argv)
  call void @lml_buf_init(ptr %cap)
  %a0 = call i32 @cli_slist_push(ptr %argv, ptr %echo_exe)
  %a1 = call i32 @cli_slist_push(ptr %argv, ptr @d_echo_arg)
  %rp = call i32 @cli_run_argv(ptr %argv, ptr null, ptr %cap, ptr %ec)
  call void @cli_slist_free(ptr %argv)
  %ecv = load i32, ptr %ec, align 4
  %cdp = getelementptr %struct.LmlByteBuf, ptr %cap, i64 0, i32 0
  %cds = load ptr, ptr %cdp, align 8
  %efnd = call i32 @lml_str_find(ptr %cds, ptr @d_echo_arg)
  call void @lml_buf_free(ptr %cap)
  %r1 = icmp ne i32 %rp, 0
  %r2 = icmp eq i32 %ecv, 0
  %r3 = icmp sge i32 %efnd, 0
  %r12 = and i1 %r1, %r2
  %rok = and i1 %r12, %r3
  %roki = zext i1 %rok to i32
  call void @lml_test_record(ptr @t_lin_av, i32 %roki)
  br label %test_par
echo_fail:
  call void @lml_test_record(ptr @t_lin_av, i32 0)
  br label %test_par
test_par:
  %sp_sup = call i32 @cli_supports_parallel()
  %ncpu = call i32 @cli_cpu_count()
  %ft = call i32 @cli_find_tool(ptr @d_tool_true, ptr %echo_exe, i32 512)
  %has_t = icmp ne i32 %ft, 0
  br i1 %has_t, label %run_par, label %par_fail
run_par:
  call void @cli_slist_init(ptr %argv)
  %tp0 = call i32 @cli_slist_push(ptr %argv, ptr %echo_exe)
  %p1 = call i64 @cli_spawn_argv(ptr %argv, ptr null)
  %p2 = call i64 @cli_spawn_argv(ptr %argv, ptr null)
  call void @cli_slist_free(ptr %argv)
  %w1 = call i64 @cli_wait_any(ptr %ec)
  %ec1 = load i32, ptr %ec, align 4
  %w2 = call i64 @cli_wait_any(ptr %ec)
  %ec2 = load i32, ptr %ec, align 4
  %q1 = icmp eq i32 %sp_sup, 1
  %q2 = icmp sge i32 %ncpu, 1
  %q3 = icmp sgt i64 %p1, 0
  %q4 = icmp sgt i64 %p2, 0
  %q5 = icmp eq i32 %ec1, 0
  %q6 = icmp eq i32 %ec2, 0
  %m1 = icmp eq i64 %w1, %p1
  %m2 = icmp eq i64 %w2, %p2
  %ord1 = and i1 %m1, %m2
  %m3 = icmp eq i64 %w1, %p2
  %m4 = icmp eq i64 %w2, %p1
  %ord2 = and i1 %m3, %m4
  %q7 = or i1 %ord1, %ord2
  %qa = and i1 %q1, %q2
  %qb = and i1 %q3, %q4
  %qc = and i1 %q5, %q6
  %qab = and i1 %qa, %qb
  %qcd = and i1 %qc, %q7
  %pok = and i1 %qab, %qcd
  %poki = zext i1 %pok to i32
  call void @lml_test_record(ptr @t_lin_pr, i32 %poki)
  ret void
par_fail:
  call void @lml_test_record(ptr @t_lin_pr, i32 0)
  ret void
}
