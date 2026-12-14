; tests/test_win.ll -- Windows CLI OS backend unit tests
; (host identity, CWD, path join & short relative dirname, file write/stat/read/delete roundtrip).

%struct.LmlByteBuf = type { ptr, i32, i32 }

declare void @lml_test_record(ptr, i32)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_str_eq(ptr, ptr)

declare ptr @cli_host_os()
declare i32 @cli_get_pid()
declare i32 @cli_get_cwd(ptr, i32)
declare i32 @cli_path_join(ptr, ptr, ptr, i32)
declare void @cli_path_dirname(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_is_symlink(ptr)
declare i64 @cli_file_mtime(ptr)
declare i64 @cli_file_size(ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_delete_file(ptr)

@t_win_os = private unnamed_addr constant [18 x i8] c"win/host_cwd_path\00", align 1
@t_win_fs = private unnamed_addr constant [17 x i8] c"win/fs_roundtrip\00", align 1

@d_windows = private unnamed_addr constant [8 x i8] c"windows\00", align 1
@d_p_base = private unnamed_addr constant [9 x i8] c"C:\\a\\b\\c\00", align 1
@d_p_rel = private unnamed_addr constant [9 x i8] c"../d/./e\00", align 1
@d_p_exp = private unnamed_addr constant [11 x i8] c"C:\\a\\b\\d\\e\00", align 1
@d_short1 = private unnamed_addr constant [2 x i8] c"a\00", align 1
@d_short2 = private unnamed_addr constant [3 x i8] c"ab\00", align 1
@d_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@d_tmp_file = private unnamed_addr constant [23 x i8] c"build/lml_win_test.tmp\00", align 1
@d_payload = private unnamed_addr constant [15 x i8] c"hello-zero-crt\00", align 1

define dso_local void @test_platform_extra() minsize optsize nounwind {
entry:
  %cwd = alloca [512 x i8], align 1
  %joined = alloca [128 x i8], align 1
  %dn1 = alloca [32 x i8], align 1
  %dn2 = alloca [32 x i8], align 1
  %fbuf = alloca %struct.LmlByteBuf, align 8

  %hos = call ptr @cli_host_os()
  %os_eq = call i32 @lml_str_eq(ptr %hos, ptr @d_windows)
  %pid = call i32 @cli_get_pid()
  %clen = call i32 @cli_get_cwd(ptr %cwd, i32 512)
  %pj = call i32 @cli_path_join(ptr @d_p_base, ptr @d_p_rel, ptr %joined, i32 128)
  %p_eq = call i32 @lml_str_eq(ptr %joined, ptr @d_p_exp)
  call void @cli_path_dirname(ptr @d_short1, ptr %dn1, i32 32)
  call void @cli_path_dirname(ptr @d_short2, ptr %dn2, i32 32)
  %de1 = call i32 @lml_str_eq(ptr %dn1, ptr @d_dot)
  %de2 = call i32 @lml_str_eq(ptr %dn2, ptr @d_dot)
  %o1 = icmp ne i32 %os_eq, 0
  %o2 = icmp sgt i32 %clen, 2
  %o3a = icmp ne i32 %p_eq, 0
  %o3b = icmp ne i32 %pj, 0
  %o3 = and i1 %o3a, %o3b
  %o4 = icmp sgt i32 %pid, 0
  %o5 = icmp ne i32 %de1, 0
  %o6 = icmp ne i32 %de2, 0
  %oa = and i1 %o1, %o2
  %ob = and i1 %o3, %o4
  %oc = and i1 %o5, %o6
  %oab = and i1 %oa, %ob
  %ook = and i1 %oab, %oc
  %ooki = zext i1 %ook to i32
  call void @lml_test_record(ptr @t_win_os, i32 %ooki)

  %wr = call i32 @cli_write_file(ptr @d_tmp_file, ptr @d_payload, i32 14)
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
  %f3 = icmp eq i64 %sz, 14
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
  call void @lml_test_record(ptr @t_win_fs, i32 %foki)
  ret void
}
