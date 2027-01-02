; tests/test_linux.ll -- Linux CLI OS backend unit tests
; (host identity, getcwd, POSIX lexical path join, direct syscall file roundtrip,
; argv process execution, and pid/stat helpers).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

declare hidden void @test_parallel(ptr, ptr, ptr)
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
declare i32 @cli_delete_file(ptr)
declare i32 @cli_remove_dir_recursive(ptr)
declare i32 @cli_remove_rel_dir_in_cwd(ptr)
declare i32 @cli_scan_files_ext_checked(ptr, ptr, i32, ptr)
declare void @lml_str_list_init(ptr)
declare void @lml_str_list_free(ptr)
declare i32 @cli_run_argv_stdout(ptr, ptr, ptr, ptr)
declare i32 @cli_run_argv(ptr, ptr, ptr, ptr)
declare void @lml_test_record(ptr, i32)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare hidden i32 @cli_find_sibling_tool(ptr, ptr, ptr, i32)

declare ptr @cli_host_os()
declare i32 @lml_os_pid()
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
  %pid = call i32 @lml_os_pid()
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
  call void @test_remove_symlink_ancestor(ptr %dir)
  call void @test_scan_skips_file_symlink(ptr %dir)
  call void @test_find_sibling_tool(ptr %dir)
  call void @test_parallel(ptr @yes, ptr @no, ptr @t_lin_pr)
  call void @test_large_stdout()
  call void @test_launch_status()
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

@t_status = private constant [20 x i8] c"linux/launch_status\00"
@exit_127 = private constant [9 x i8] c"exit 127\00"
@terminate = private constant [14 x i8] c"kill -TERM $$\00"
@exit_items = private constant [3 x ptr] [ptr @sh, ptr @dash_c, ptr @exit_127]
@signal_items = private constant [3 x ptr] [ptr @sh, ptr @dash_c, ptr @terminate]
@exit_args = private constant %struct.LmlStrList { ptr @exit_items, i32 3, i32 3 }
@signal_args = private constant %struct.LmlStrList { ptr @signal_items, i32 3, i32 3 }

define internal void @test_launch_status() nounwind {
entry:
  %ec = alloca i32, align 4
  ; The working directory is a device. exec must never run in this case.
  %bad = call i32 @cli_run_argv(ptr @exit_args, ptr @devnull, ptr null, ptr %ec)
  %failed = load i32, ptr %ec, align 4
  %run = call i32 @cli_run_argv(ptr @exit_args, ptr null, ptr null, ptr %ec)
  %exit = load i32, ptr %ec, align 4
  %sig = call i32 @cli_run_argv(ptr @signal_args, ptr null, ptr null, ptr %ec)
  %killed = load i32, ptr %ec, align 4
  %a = icmp eq i32 %bad, 0
  %b = icmp eq i32 %failed, -1
  %c = icmp eq i32 %exit, 127
  %d = icmp eq i32 %killed, 143
  %ab = and i1 %a, %b
  %cd = and i1 %c, %d
  %codes = and i1 %ab, %cd
  %both = and i32 %run, %sig
  %ok = select i1 %codes, i32 %both, i32 0
  call void @lml_test_record(ptr @t_status, i32 %ok)
  ret void
}

@t_sym_rm = private unnamed_addr constant [30 x i8] c"linux/remove_symlink_ancestor\00", align 1
@sym_real_sub = private unnamed_addr constant [14 x i8] c"/real_dir/sub\00", align 1
@sym_real_keep = private unnamed_addr constant [19 x i8] c"/real_dir/keep.txt\00", align 1
@sym_real_nest = private unnamed_addr constant [23 x i8] c"/real_dir/sub/nest.txt\00", align 1
@sym_real_dir = private unnamed_addr constant [10 x i8] c"/real_dir\00", align 1
@sym_link_root = private unnamed_addr constant [9 x i8] c"/sym_dir\00", align 1
@sym_via_keep_slash = private unnamed_addr constant [19 x i8] c"/sym_dir/keep.txt/\00", align 1
@sym_via_keep = private unnamed_addr constant [18 x i8] c"/sym_dir/keep.txt\00", align 1
@sym_via_sub = private unnamed_addr constant [13 x i8] c"/sym_dir/sub\00", align 1
@sym_target_rel = private unnamed_addr constant [9 x i8] c"real_dir\00", align 1
@sym_name_rel = private unnamed_addr constant [8 x i8] c"sym_dir\00", align 1
@make_dir_link_items = private constant [4 x ptr] [ptr @ln, ptr @sym, ptr @sym_target_rel, ptr @sym_name_rel]
@make_dir_link = private constant %struct.LmlStrList { ptr @make_dir_link_items, i32 4, i32 4 }

define internal void @test_remove_symlink_ancestor(ptr %dir) nounwind {
entry:
  %sub = alloca [256 x i8], align 1
  %keep = alloca [256 x i8], align 1
  %nest = alloca [256 x i8], align 1
  %real_dir = alloca [256 x i8], align 1
  %sym_root = alloca [256 x i8], align 1
  %via_keep_slash = alloca [256 x i8], align 1
  %via_keep = alloca [256 x i8], align 1
  %via_sub = alloca [256 x i8], align 1
  %ec = alloca i32, align 4

  call void @fixture_path(ptr %sub, ptr %dir, ptr @sym_real_sub)
  call void @fixture_path(ptr %keep, ptr %dir, ptr @sym_real_keep)
  call void @fixture_path(ptr %nest, ptr %dir, ptr @sym_real_nest)
  call void @fixture_path(ptr %real_dir, ptr %dir, ptr @sym_real_dir)
  call void @fixture_path(ptr %sym_root, ptr %dir, ptr @sym_link_root)
  call void @fixture_path(ptr %via_keep_slash, ptr %dir, ptr @sym_via_keep_slash)
  call void @fixture_path(ptr %via_keep, ptr %dir, ptr @sym_via_keep)
  call void @fixture_path(ptr %via_sub, ptr %dir, ptr @sym_via_sub)

  %mk = call i32 @cli_mkdir_p(ptr %sub)
  %w1 = call i32 @cli_write_file_excl(ptr %keep, ptr @arg1, i32 3)
  %w2 = call i32 @cli_write_file_excl(ptr %nest, ptr @arg1, i32 3)
  %ln_run = call i32 @cli_run_argv(ptr @make_dir_link, ptr %dir, ptr null, ptr %ec)
  %ln_code = load i32, ptr %ec, align 4

  ; Trailing slash on a regular file must fail and leave the file intact.
  %bad_tr = call i32 @cli_delete_file(ptr %via_keep_slash)
  %k_still = call i32 @cli_path_kind_nofollow(ptr %keep)

  ; Deletion through a symlinked ancestor must succeed for files and subdirs.
  %del_f = call i32 @cli_delete_file(ptr %via_keep)
  %k_gone = call i32 @cli_path_kind_nofollow(ptr %keep)
  %del_d = call i32 @cli_remove_dir_recursive(ptr %via_sub)
  %s_gone = call i32 @cli_path_kind_nofollow(ptr %sub)

  ; Recursive removal on a symlink leaf itself must still be refused (O_NOFOLLOW).
  %bad_leaf = call i32 @cli_remove_dir_recursive(ptr %sym_root)
  %r_still = call i32 @cli_path_kind_nofollow(ptr %real_dir)

  %c0 = icmp eq i32 %ln_code, 0
  %c1 = icmp eq i32 %bad_tr, 0
  %c2 = icmp eq i32 %k_still, 1
  %c3 = icmp eq i32 %k_gone, 0
  %c4 = icmp eq i32 %s_gone, 0
  %c5 = icmp eq i32 %bad_leaf, 0
  %c6 = icmp eq i32 %r_still, 2
  %p0 = and i1 %c0, %c1
  %p1 = and i1 %c2, %c3
  %p2 = and i1 %c4, %c5
  %p3 = and i1 %p0, %p1
  %p4 = and i1 %p2, %c6
  %all_b = and i1 %p3, %p4
  %s0 = and i32 %mk, %w1
  %s1 = and i32 %w2, %ln_run
  %s2 = and i32 %del_f, %del_d
  %s3 = and i32 %s0, %s1
  %all_i = and i32 %s3, %s2
  %ok = select i1 %all_b, i32 %all_i, i32 0
  call void @lml_test_record(ptr @t_sym_rm, i32 %ok)
  ret void
}

@t_scan_sym = private unnamed_addr constant [30 x i8] c"linux/scan_skips_file_symlink\00", align 1
@scan_dir_s = private unnamed_addr constant [10 x i8] c"/scan_sym\00", align 1
@scan_real_f = private unnamed_addr constant [18 x i8] c"/scan_sym/real.ll\00", align 1
@scan_ext_ll = private unnamed_addr constant [4 x i8] c".ll\00", align 1
@scan_real_rel = private unnamed_addr constant [8 x i8] c"real.ll\00", align 1
@scan_link_rel = private unnamed_addr constant [9 x i8] c"alias.ll\00", align 1
@make_file_link_items = private constant [4 x ptr] [ptr @ln, ptr @sym, ptr @scan_real_rel, ptr @scan_link_rel]
@make_file_link = private constant %struct.LmlStrList { ptr @make_file_link_items, i32 4, i32 4 }

define internal void @test_scan_skips_file_symlink(ptr %dir) nounwind {
entry:
  %sdir = alloca [256 x i8], align 1
  %rfile = alloca [256 x i8], align 1
  %files = alloca %struct.LmlStrList, align 8
  %ec = alloca i32, align 4
  call void @lml_str_list_init(ptr %files)
  call void @fixture_path(ptr %sdir, ptr %dir, ptr @scan_dir_s)
  call void @fixture_path(ptr %rfile, ptr %dir, ptr @scan_real_f)
  %mk = call i32 @cli_mkdir_p(ptr %sdir)
  %wf = call i32 @cli_write_file_excl(ptr %rfile, ptr @arg1, i32 3)
  %ln = call i32 @cli_run_argv(ptr @make_file_link, ptr %sdir, ptr null, ptr %ec)
  %lnc = load i32, ptr %ec, align 4
  %sc = call i32 @cli_scan_files_ext_checked(ptr %sdir, ptr @scan_ext_ll, i32 1, ptr %files)
  %lp = getelementptr %struct.LmlStrList, ptr %files, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  call void @lml_str_list_free(ptr %files)
  %c0 = icmp eq i32 %lnc, 0
  %c1 = icmp eq i32 %cnt, 1
  %cb = and i1 %c0, %c1
  %i0 = and i32 %mk, %wf
  %i1 = and i32 %ln, %sc
  %ia = and i32 %i0, %i1
  %ok = select i1 %cb, i32 %ia, i32 0
  call void @lml_test_record(ptr @t_scan_sym, i32 %ok)
  ret void
}

@t_sib_tool = private unnamed_addr constant [24 x i8] c"linux/find_sibling_tool\00", align 1
@sib_dir_s = private unnamed_addr constant [10 x i8] c"/sib_test\00", align 1
@sib_ref_f = private unnamed_addr constant [14 x i8] c"/sib_test/ref\00", align 1
@sib_noex_f = private unnamed_addr constant [17 x i8] c"/sib_test/noexec\00", align 1
@sib_exec_f = private unnamed_addr constant [20 x i8] c"/sib_test/exec_tool\00", align 1
@sib_noex_n = private unnamed_addr constant [7 x i8] c"noexec\00", align 1
@sib_exec_n = private unnamed_addr constant [10 x i8] c"exec_tool\00", align 1
@sib_bare = private unnamed_addr constant [9 x i8] c"ref_bare\00", align 1
@chmod_cmd = private unnamed_addr constant [6 x i8] c"chmod\00", align 1
@chmod_px = private unnamed_addr constant [3 x i8] c"+x\00", align 1
@chmod_items = private constant [3 x ptr] [ptr @chmod_cmd, ptr @chmod_px, ptr @sib_exec_n]
@chmod_args = private constant %struct.LmlStrList { ptr @chmod_items, i32 3, i32 3 }

define internal void @test_find_sibling_tool(ptr %dir) nounwind {
entry:
  %sdir = alloca [256 x i8], align 1
  %ref = alloca [256 x i8], align 1
  %noex = alloca [256 x i8], align 1
  %exf = alloca [256 x i8], align 1
  %out = alloca [256 x i8], align 1
  %ec = alloca i32, align 4

  call void @fixture_path(ptr %sdir, ptr %dir, ptr @sib_dir_s)
  call void @fixture_path(ptr %ref, ptr %dir, ptr @sib_ref_f)
  call void @fixture_path(ptr %noex, ptr %dir, ptr @sib_noex_f)
  call void @fixture_path(ptr %exf, ptr %dir, ptr @sib_exec_f)

  %mk = call i32 @cli_mkdir_p(ptr %sdir)
  %w1 = call i32 @cli_write_file_excl(ptr %ref, ptr @arg1, i32 3)
  %w2 = call i32 @cli_write_file_excl(ptr %noex, ptr @arg1, i32 3)
  %w3 = call i32 @cli_write_file_excl(ptr %exf, ptr @arg1, i32 3)
  %ch = call i32 @cli_run_argv(ptr @chmod_args, ptr %sdir, ptr null, ptr %ec)
  %chc = load i32, ptr %ec, align 4

  ; Non-executable sibling must be rejected (X_OK enforced).
  %r_noex = call i32 @cli_find_sibling_tool(ptr %ref, ptr @sib_noex_n, ptr %out, i32 256)
  ; Executable sibling alongside ref must be found and returned.
  %r_ex = call i32 @cli_find_sibling_tool(ptr %ref, ptr @sib_exec_n, ptr %out, i32 256)
  %ex_match = call i32 @lml_str_ends_with(ptr %out, ptr @sib_exec_f)
  ; Missing sibling must fall back to PATH lookup.
  %r_fb = call i32 @cli_find_sibling_tool(ptr %ref, ptr @true_cmd, ptr %out, i32 256)
  ; Bare ref without directory separator must not probe CWD, only fallback PATH.
  %r_bare_miss = call i32 @cli_find_sibling_tool(ptr @sib_bare, ptr @sib_exec_n, ptr %out, i32 256)
  %r_bare_hit = call i32 @cli_find_sibling_tool(ptr @sib_bare, ptr @true_cmd, ptr %out, i32 256)

  %c0 = icmp eq i32 %chc, 0
  %c1 = icmp eq i32 %r_noex, 0
  %c2 = icmp ne i32 %r_ex, 0
  %c3 = icmp ne i32 %ex_match, 0
  %c4 = icmp ne i32 %r_fb, 0
  %c5 = icmp eq i32 %r_bare_miss, 0
  %c6 = icmp ne i32 %r_bare_hit, 0
  %p0 = and i1 %c0, %c1
  %p1 = and i1 %c2, %c3
  %p2 = and i1 %c4, %c5
  %p3 = and i1 %p0, %p1
  %p4 = and i1 %p2, %c6
  %all_b = and i1 %p3, %p4
  %s0 = and i32 %mk, %w1
  %s1 = and i32 %w2, %w3
  %s2 = and i32 %s0, %s1
  %all_i = and i32 %s2, %ch
  %ok = select i1 %all_b, i32 %all_i, i32 0
  call void @lml_test_record(ptr @t_sib_tool, i32 %ok)
  ret void
}
