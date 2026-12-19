; tests/test_linux.ll -- Linux CLI OS backend unit tests
; (host identity, getcwd, POSIX lexical path join, direct syscall file roundtrip,
; argv process execution, and pid/stat helpers).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

declare hidden void @test_backend_files(ptr, ptr)
declare hidden i32 @test_child_output(ptr, ptr)
declare hidden void @fixture_path(ptr, ptr, ptr)
declare i64 @lml_linux_syscall1_by_id(i32, i64)
declare i64 @lml_linux_syscall3_by_id(i32, i64, i64, i64)
declare void @lml_exit(i32)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_path_kind_nofollow(ptr)
declare i32 @cli_write_file_excl(ptr, ptr, i32)
declare i32 @cli_remove_rel_dir_in_cwd(ptr)
declare i32 @cli_run_argv_stdout(ptr, ptr, ptr, ptr)
declare i32 @cli_run_argv(ptr, ptr, ptr, ptr)
declare i32 @cli_supports_parallel()
declare i32 @cli_cpu_count()
declare i64 @cli_spawn_argv(ptr, ptr)
declare i64 @cli_wait_any(ptr)
declare void @lml_test_record(ptr, i32)
declare i32 @lml_str_eq(ptr, ptr)

declare ptr @cli_host_os()
declare i32 @cli_get_pid()
declare i32 @cli_get_cwd(ptr, i32)
declare i32 @cli_path_join(ptr, ptr, ptr, i32)

@t_lin_os = private unnamed_addr constant [20 x i8] c"linux/host_cwd_path\00", align 1
@t_lin_fs = private unnamed_addr constant [19 x i8] c"linux/fs_roundtrip\00", align 1
@t_lin_av = private unnamed_addr constant [17 x i8] c"linux/run_argv\00\00\00", align 1
@t_lin_pr = private unnamed_addr constant [21 x i8] c"linux/parallel_spawn\00", align 1

@d_linux = private unnamed_addr constant [6 x i8] c"linux\00", align 1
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
@t_paths = private unnamed_addr constant [24 x i8] c"linux/nofollow_and_join\00"
@t_remove = private unnamed_addr constant [22 x i8] c"linux/remove_relative\00"
@t_large = private unnamed_addr constant [19 x i8] c"linux/stdout_large\00"
@literal = private unnamed_addr constant [4 x i8] c"x\5Cy\00"
@literal_path = private unnamed_addr constant [11 x i8] c"/a/b/c/x\5Cy\00"
@devnull = private unnamed_addr constant [10 x i8] c"/dev/null\00"
@link = private unnamed_addr constant [6 x i8] c"/link\00"
@ln = private unnamed_addr constant [8 x i8] c"/bin/ln\00"
@sym = private unnamed_addr constant [3 x i8] c"-s\00"
@link_name = private unnamed_addr constant [5 x i8] c"link\00"
@build = private unnamed_addr constant [6 x i8] c"build\00"
@nested = private unnamed_addr constant [11 x i8] c"keep/child\00"
@true_cmd = private unnamed_addr constant [5 x i8] c"true\00"
@false_cmd = private unnamed_addr constant [6 x i8] c"false\00"
@large_script = private unnamed_addr constant [89 x i8] c"printf ignored >&2; i=0; while [ \22$i\22 -lt 1024 ]; do printf 0123456789; i=$((i+1)); done\00"
@make_link_items = private constant [4 x ptr] [ptr @ln, ptr @sym, ptr @devnull, ptr @link_name]
@make_link = private constant %struct.LmlStrList { ptr @make_link_items, i32 4, i32 4 }
@large_items = private constant [3 x ptr] [ptr @sh, ptr @dash_c, ptr @large_script]
@large = private constant %struct.LmlStrList { ptr @large_items, i32 3, i32 3 }
@yes_items = private constant [1 x ptr] [ptr @true_cmd]
@yes = private constant %struct.LmlStrList { ptr @yes_items, i32 1, i32 1 }
@no_items = private constant [1 x ptr] [ptr @false_cmd]
@no = private constant %struct.LmlStrList { ptr @no_items, i32 1, i32 1 }

define dso_local void @test_platform_extra(ptr %dir) nounwind {
entry:
  %cwd = alloca [512 x i8], align 1
  %joined = alloca [128 x i8], align 1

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

  call void @test_backend_files(ptr %dir, ptr @t_lin_fs)
  %args = call i32 @test_child_output(ptr @shell_args, ptr @expected)
  call void @lml_test_record(ptr @t_lin_av, i32 %args)
  call void @test_linux_paths(ptr %dir)
  call void @test_remove_relative(ptr %dir)
  call void @test_parallel()
  call void @test_large_stdout()
  ret void
}

define dso_local i32 @test_mkdir_exclusive(ptr %dir) nounwind {
entry:
  ; mkdirat(AT_FDCWD, dir, 0700)
  %path = ptrtoint ptr %dir to i64
  %rc = call i64 @lml_linux_syscall3_by_id(i32 14, i64 -100, i64 %path, i64 448)
  %ok = icmp eq i64 %rc, 0
  %created = zext i1 %ok to i32
  ret i32 %created
}

define internal void @test_linux_paths(ptr %dir) nounwind {
entry:
  %file = alloca [128 x i8], align 1
  %joined = alloca [128 x i8], align 1
  %ec = alloca i32, align 4
  %join = call i32 @cli_path_join(ptr @d_p_base, ptr @literal, ptr %joined, i32 128)
  %equal = call i32 @lml_str_eq(ptr %joined, ptr @literal_path)
  call void @fixture_path(ptr %file, ptr %dir, ptr @link)
  %run = call i32 @cli_run_argv(ptr @make_link, ptr %dir, ptr null, ptr %ec)
  %code = load i32, ptr %ec
  %kind = call i32 @cli_path_kind_nofollow(ptr %file)
  %special = call i32 @cli_path_kind_nofollow(ptr @devnull)
  %write = call i32 @cli_write_file_excl(ptr %file, ptr @arg1, i32 3)
  %still = call i32 @cli_path_kind_nofollow(ptr %file)
  %zero = icmp eq i32 %code, 0
  %symlink = icmp eq i32 %kind, 3
  %device = icmp eq i32 %special, 4
  %refused = icmp eq i32 %write, 0
  %intact = icmp eq i32 %still, 3
  %checks0 = and i1 %zero, %symlink
  %checks1 = and i1 %checks0, %device
  %checks2 = and i1 %checks1, %refused
  %checks = and i1 %checks2, %intact
  %passed0 = and i32 %join, %equal
  %passed = and i32 %passed0, %run
  %ok = select i1 %checks, i32 %passed, i32 0
  call void @lml_test_record(ptr @t_paths, i32 %ok)
  ret void
}

; Never pass "build" to the removal helper unless chdir to our fixture succeeded.
define internal void @test_remove_relative(ptr %dir) nounwind {
entry:
  %cwd = alloca [4096 x i8], align 1
  %len = call i32 @cli_get_cwd(ptr %cwd, i32 4096)
  %saved = icmp sgt i32 %len, 0
  br i1 %saved, label %enter, label %fail
enter:
  %path = ptrtoint ptr %dir to i64
  %cd = call i64 @lml_linux_syscall1_by_id(i32 10, i64 %path)
  %entered = icmp eq i64 %cd, 0
  br i1 %entered, label %test, label %fail
test:
  %mk = call i32 @cli_mkdir_p(ptr @build)
  %other = call i32 @cli_mkdir_p(ptr @nested)
  %bad = call i32 @cli_remove_rel_dir_in_cwd(ptr @nested)
  %rm = call i32 @cli_remove_rel_dir_in_cwd(ptr @build)
  %gone = call i32 @cli_path_kind_nofollow(ptr @build)
  %sibling = call i32 @cli_path_kind_nofollow(ptr @nested)
  %orig = ptrtoint ptr %cwd to i64
  %restore = call i64 @lml_linux_syscall1_by_id(i32 10, i64 %orig)
  %restored = icmp eq i64 %restore, 0
  br i1 %restored, label %check, label %abort
abort:
  ; Relative cleanup would be unsafe in the wrong working directory.
  call void @lml_exit(i32 1)
  unreachable
check:
  %denied = icmp eq i32 %bad, 0
  %absent = icmp eq i32 %gone, 0
  %kept = icmp eq i32 %sibling, 2
  %removed = and i1 %denied, %absent
  %valid = and i1 %removed, %kept
  %setup = and i32 %mk, %other
  %done = and i32 %setup, %rm
  %ok = select i1 %valid, i32 %done, i32 0
  call void @lml_test_record(ptr @t_remove, i32 %ok)
  ret void
fail:
  call void @lml_test_record(ptr @t_remove, i32 0)
  ret void
}

define internal void @test_parallel() nounwind {
entry:
  %ec = alloca i32, align 4
  store i32 -1, ptr %ec
  %supported = call i32 @cli_supports_parallel()
  %cpus = call i32 @cli_cpu_count()
  %p1 = call i64 @cli_spawn_argv(ptr @yes, ptr null)
  %p2 = call i64 @cli_spawn_argv(ptr @no, ptr null)
  %w1 = call i64 @cli_wait_any(ptr %ec)
  %ec1 = load i32, ptr %ec
  store i32 -1, ptr %ec
  %w2 = call i64 @cli_wait_any(ptr %ec)
  %ec2 = load i32, ptr %ec
  %first = icmp eq i64 %w1, %p1
  %true_pid = select i1 %first, i64 %w1, i64 %w2
  %false_pid = select i1 %first, i64 %w2, i64 %w1
  %true_ec = select i1 %first, i32 %ec1, i32 %ec2
  %false_ec = select i1 %first, i32 %ec2, i32 %ec1
  %a = icmp eq i32 %supported, 1
  %b = icmp sge i32 %cpus, 1
  %c = icmp sgt i64 %p1, 0
  %d = icmp sgt i64 %p2, 0
  %e = icmp eq i64 %true_pid, %p1
  %f = icmp eq i64 %false_pid, %p2
  %g = icmp eq i32 %true_ec, 0
  %h = icmp eq i32 %false_ec, 1
  %passed0 = and i1 %a, %b
  %passed1 = and i1 %passed0, %c
  %passed2 = and i1 %passed1, %d
  %passed3 = and i1 %passed2, %e
  %passed4 = and i1 %passed3, %f
  %passed5 = and i1 %passed4, %g
  %passed = and i1 %passed5, %h
  %ok = zext i1 %passed to i32
  call void @lml_test_record(ptr @t_lin_pr, i32 %ok)
  ret void
}

define internal void @test_large_stdout() nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %ec = alloca i32, align 4
  call void @lml_buf_init(ptr %buf)
  %run = call i32 @cli_run_argv_stdout(ptr @large, ptr null, ptr %buf, ptr %ec)
  %code = load i32, ptr %ec
  %data = load ptr, ptr %buf
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i32 0, i32 1
  %len = load i32, ptr %lp
  %started = icmp eq i32 %run, 1
  %zero = icmp eq i32 %code, 0
  %size = icmp eq i32 %len, 10240
  %success = and i1 %started, %zero
  %ready = and i1 %success, %size
  br i1 %ready, label %loop, label %finish
loop:
  %i = phi i32 [ 0, %entry ], [ %next, %advance ]
  %p = getelementptr i8, ptr %data, i32 %i
  %byte = load i8, ptr %p
  %mod = urem i32 %i, 10
  %digit = trunc i32 %mod to i8
  %expected = add i8 %digit, 48
  %match = icmp eq i8 %byte, %expected
  br i1 %match, label %advance, label %finish
advance:
  %next = add i32 %i, 1
  %done = icmp eq i32 %next, 10240
  br i1 %done, label %finish, label %loop
finish:
  %ok = phi i32 [ 0, %entry ], [ 0, %loop ], [ 1, %advance ]
  call void @lml_buf_free(ptr %buf)
  call void @lml_test_record(ptr @t_large, i32 %ok)
  ret void
}
