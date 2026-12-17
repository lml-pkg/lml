; tests/test_macos.ll -- macOS CLI OS backend unit tests
; (host identity, getcwd, POSIX lexical path join, libSystem file roundtrip, argv execution).

%struct.LmlStrList = type { ptr, i32, i32 }

declare hidden void @test_backend_files(ptr, ptr)
declare hidden i32 @test_child_output(ptr, ptr)
declare i32 @mkdir(ptr, i16 zeroext)
declare i32 @fork()
declare i32 @waitpid(i32, ptr, i32)
declare void @_exit(i32) noreturn
declare i32 @cli_run_argv(ptr, ptr, ptr, ptr)
declare void @lml_test_record(ptr, i32)
declare i32 @lml_str_eq(ptr, ptr)

declare ptr @cli_host_os()
declare i32 @cli_get_pid()
declare i32 @cli_get_cwd(ptr, i32)
declare i32 @cli_path_join(ptr, ptr, ptr, i32)

@t_mac_os = private unnamed_addr constant [20 x i8] c"macos/host_cwd_path\00", align 1
@t_mac_fs = private unnamed_addr constant [19 x i8] c"macos/fs_roundtrip\00", align 1
@t_mac_av = private unnamed_addr constant [15 x i8] c"macos/run_argv\00", align 1

@d_macos = private unnamed_addr constant [6 x i8] c"macos\00", align 1
@d_p_base = private unnamed_addr constant [7 x i8] c"/a/b/c\00", align 1
@d_p_rel = private unnamed_addr constant [9 x i8] c"../d/./e\00", align 1
@d_p_exp = private unnamed_addr constant [9 x i8] c"/a/b/d/e\00", align 1

@sh = private unnamed_addr constant [8 x i8] c"/bin/sh\00"
@dash_c = private unnamed_addr constant [3 x i8] c"-c\00"
@show_args = private unnamed_addr constant [47 x i8] c"printf '%s:<%s>:<%s>:<%s>' \22$#\22 \22$1\22 \22$2\22 \22$3\22\00"
@arg0 = private unnamed_addr constant [5 x i8] c"test\00"
@arg1 = private unnamed_addr constant [4 x i8] c"a b\00"
@arg2 = private unnamed_addr constant [1 x i8] c"\00"
@arg3 = private unnamed_addr constant [15 x i8] c"\22quoted\22 $HOME\00"
@expected = private unnamed_addr constant [28 x i8] c"3:<a b>:<>:<\22quoted\22 $HOME>\00"
@shell_args_items = private constant [7 x ptr] [ptr @sh, ptr @dash_c, ptr @show_args, ptr @arg0, ptr @arg1, ptr @arg2, ptr @arg3]
@shell_args = private constant %struct.LmlStrList { ptr @shell_args_items, i32 7, i32 7 }
@t_mac_pr = private unnamed_addr constant [26 x i8] c"macos/parallel_exit_codes\00"
@true_cmd = private unnamed_addr constant [5 x i8] c"true\00"
@false_cmd = private unnamed_addr constant [6 x i8] c"false\00"
@yes_items = private constant [3 x ptr] [ptr @sh, ptr @dash_c, ptr @true_cmd]
@yes = private constant %struct.LmlStrList { ptr @yes_items, i32 3, i32 3 }
@no_items = private constant [3 x ptr] [ptr @sh, ptr @dash_c, ptr @false_cmd]
@no = private constant %struct.LmlStrList { ptr @no_items, i32 3, i32 3 }

define dso_local void @test_platform_extra(ptr %dir) nounwind {
entry:
  %cwd = alloca [512 x i8], align 1
  %joined = alloca [128 x i8], align 1

  %hos = call ptr @cli_host_os()
  %os_eq = call i32 @lml_str_eq(ptr %hos, ptr @d_macos)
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
  call void @lml_test_record(ptr @t_mac_os, i32 %ooki)

  call void @test_backend_files(ptr %dir, ptr @t_mac_fs)
  %args = call i32 @test_child_output(ptr @shell_args, ptr @expected)
  call void @lml_test_record(ptr @t_mac_av, i32 %args)
  call void @test_parallel()
  ret void
}

define dso_local i32 @test_mkdir_exclusive(ptr %dir) nounwind {
entry:
  %rc = call i32 @mkdir(ptr %dir, i16 zeroext 448)
  %ok = icmp eq i32 %rc, 0
  %created = zext i1 %ok to i32
  ret i32 %created
}

; Darwin's cli_spawn_argv and cli_wait_any are stubs. Run the synchronous
; backend in two processes and verify both child statuses independently.
define internal void @test_parallel() nounwind {
entry:
  %ec = alloca i32, align 4
  %status = alloca i32, align 4
  store i32 -1, ptr %status
  %pid = call i32 @fork()
  %child = icmp eq i32 %pid, 0
  br i1 %child, label %run_true, label %parent
run_true:
  %a = call i32 @cli_run_argv(ptr @yes, ptr null, ptr null, ptr %ec)
  %code = load i32, ptr %ec
  %ran = icmp eq i32 %a, 1
  %result = select i1 %ran, i32 %code, i32 127
  call void @_exit(i32 %result)
  unreachable
parent:
  %spawned = icmp sgt i32 %pid, 0
  br i1 %spawned, label %run_false, label %finish
run_false:
  %b = call i32 @cli_run_argv(ptr @no, ptr null, ptr null, ptr %ec)
  %value = load i32, ptr %ec
  %waited = call i32 @waitpid(i32 %pid, ptr %status, i32 0)
  %raw = load i32, ptr %status
  %reaped = icmp eq i32 %waited, %pid
  %zero = icmp eq i32 %raw, 0
  %one = icmp eq i32 %value, 1
  %codes = and i1 %zero, %one
  %valid = and i1 %codes, %reaped
  %ok = select i1 %valid, i32 %b, i32 0
  br label %finish
finish:
  %passed = phi i32 [ 0, %parent ], [ %ok, %run_false ]
  call void @lml_test_record(ptr @t_mac_pr, i32 %passed)
  ret void
}
