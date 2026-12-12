; tests/test_linux.ll -- Linux CLI OS backend unit tests
; (host identity, getcwd, POSIX lexical path join, direct syscall file roundtrip).

%struct.LmlByteBuf = type { ptr, i32, i32 }

declare void @lml_test_record(ptr, i32)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_str_eq(ptr, ptr)

declare ptr @cli_host_os()
declare i32 @cli_get_cwd(ptr, i32)
declare void @cli_path_join(ptr, ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i64 @cli_file_mtime(ptr)
declare i32 @cli_file_size(ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_delete_file(ptr)

@t_lin_os = private unnamed_addr constant [20 x i8] c"linux/host_cwd_path\00", align 1
@t_lin_fs = private unnamed_addr constant [19 x i8] c"linux/fs_roundtrip\00", align 1

@d_linux = private unnamed_addr constant [6 x i8] c"linux\00", align 1
@d_p_base = private unnamed_addr constant [7 x i8] c"/a/b/c\00", align 1
@d_p_rel = private unnamed_addr constant [9 x i8] c"../d/./e\00", align 1
@d_p_exp = private unnamed_addr constant [9 x i8] c"/a/b/d/e\00", align 1
@d_tmp_file = private unnamed_addr constant [25 x i8] c"build/lml_linux_test.tmp\00", align 1
@d_payload = private unnamed_addr constant [16 x i8] c"hello-zero-libc\00", align 1

define dso_local void @test_platform_extra() minsize optsize {
entry:
  %cwd = alloca [512 x i8], align 1
  %joined = alloca [128 x i8], align 1
  %fbuf = alloca %struct.LmlByteBuf, align 8

  %hos = call ptr @cli_host_os()
  %os_eq = call i32 @lml_str_eq(ptr %hos, ptr @d_linux)
  %clen = call i32 @cli_get_cwd(ptr %cwd, i32 512)
  %c0 = load i8, ptr %cwd, align 1
  call void @cli_path_join(ptr @d_p_base, ptr @d_p_rel, ptr %joined, i32 128)
  %p_eq = call i32 @lml_str_eq(ptr %joined, ptr @d_p_exp)
  %o1 = icmp ne i32 %os_eq, 0
  %o2 = icmp sgt i32 %clen, 0
  %o3 = icmp eq i8 %c0, 47
  %o4 = icmp ne i32 %p_eq, 0
  %oa = and i1 %o1, %o2
  %ob = and i1 %o3, %o4
  %ook = and i1 %oa, %ob
  %ooki = zext i1 %ook to i32
  call void @lml_test_record(ptr @t_lin_os, i32 %ooki)

  %wr = call i32 @cli_write_file(ptr @d_tmp_file, ptr @d_payload, i32 15)
  %ex1 = call i32 @cli_file_exists(ptr @d_tmp_file)
  %sz = call i32 @cli_file_size(ptr @d_tmp_file)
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
  %f3 = icmp eq i32 %sz, 15
  %f4 = icmp ne i64 %mt, 0
  %f5 = icmp ne i32 %rd, 0
  %f6 = icmp ne i32 %feq, 0
  %f7 = icmp ne i32 %del, 0
  %f8 = icmp eq i32 %ex2, 0
  %fa = and i1 %f1, %f2
  %fb = and i1 %f3, %f4
  %fc = and i1 %f5, %f6
  %fd = and i1 %f7, %f8
  %fab = and i1 %fa, %fb
  %fcd = and i1 %fc, %fd
  %fok = and i1 %fab, %fcd
  %foki = zext i1 %fok to i32
  call void @lml_test_record(ptr @t_lin_fs, i32 %foki)
  ret void
}
