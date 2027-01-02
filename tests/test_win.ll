; tests/test_win.ll -- Windows CLI OS backend unit tests
; (host identity, CWD, path join & short relative dirname, file write/stat/read/delete roundtrip).

%struct.LmlStrList = type { ptr, i32, i32 }
%struct.LmlByteBuf = type { ptr, i32, i32 }

declare hidden void @test_parallel(ptr, ptr, ptr)
declare hidden void @test_backend_files(ptr, ptr)
declare hidden i32 @test_child_output(ptr, ptr)
declare hidden void @fixture_path(ptr, ptr, ptr)
declare i32 @cli_write_file_excl(ptr, ptr, i32)
declare hidden i32 @cli_find_sibling_tool(ptr, ptr, ptr, i32)
declare i32 @lml_str_ends_with(ptr, ptr)
declare dllimport i32 @CreateDirectoryW(ptr, ptr)
declare dllimport i32 @MultiByteToWideChar(i32, i32, ptr, i32, ptr, i32)
declare hidden i1 @cli_native_path_ok(ptr)
declare i32 @cli_path_is_abs(ptr)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_cli_quote_windows(i32, ptr, ptr)
declare hidden i32 @cli_split_cmdline_checked(ptr, ptr)
declare ptr @lml_str_list_get(ptr, i32)
declare void @lml_str_list_free(ptr)
declare void @lml_test_record(ptr, i32)
declare i32 @lml_str_eq(ptr, ptr)

declare ptr @cli_host_os()
declare i32 @lml_os_pid()
declare i32 @cli_get_cwd(ptr, i32)
declare i32 @cli_path_join(ptr, ptr, ptr, i32)
declare void @cli_path_dirname(ptr, ptr, i32)

@t_win_os = private unnamed_addr constant [18 x i8] c"win/host_cwd_path\00", align 1
@t_win_fs = private unnamed_addr constant [17 x i8] c"win/fs_roundtrip\00", align 1

@d_windows = private unnamed_addr constant [8 x i8] c"windows\00", align 1
@d_p_base = private unnamed_addr constant [9 x i8] c"C:\\a\\b\\c\00", align 1
@d_p_rel = private unnamed_addr constant [9 x i8] c"../d/./e\00", align 1
@d_p_exp = private unnamed_addr constant [11 x i8] c"C:\\a\\b\\d\\e\00", align 1
@d_short1 = private unnamed_addr constant [2 x i8] c"a\00", align 1
@d_short2 = private unnamed_addr constant [3 x i8] c"ab\00", align 1
@d_dot = private unnamed_addr constant [2 x i8] c".\00", align 1

@t_win_paths = private unnamed_addr constant [27 x i8] c"win/drive_relative_and_unc\00"
@t_win_argv = private unnamed_addr constant [19 x i8] c"win/argv_roundtrip\00"
@t_win_child = private unnamed_addr constant [14 x i8] c"win/cmd_child\00"
@t_win_utf8 = private unnamed_addr constant [21 x i8] c"win/strict_path_utf8\00"
@invalid_utf8 = private unnamed_addr constant [3 x i8] c"\C0\AF\00"
@drive_path = private unnamed_addr constant [5 x i8] c"C:/x\00"
@drive_root = private unnamed_addr constant [4 x i8] c"C:\5C\00"
@drive_rel = private unnamed_addr constant [6 x i8] c"C:tmp\00"
@unc = private unnamed_addr constant [15 x i8] c"//server/share\00"
@cmd = private unnamed_addr constant [8 x i8] c"cmd.exe\00"
@no_autorun = private unnamed_addr constant [3 x i8] c"/d\00"
@execute = private unnamed_addr constant [3 x i8] c"/c\00"
@echo = private unnamed_addr constant [5 x i8] c"echo\00"
@words = private unnamed_addr constant [4 x i8] c"a b\00"
@empty = private unnamed_addr constant [1 x i8] c"\00"
@tricky = private unnamed_addr constant [16 x i8] c"text \22quoted\22 \5C\00"
@expected = private unnamed_addr constant [11 x i8] c"\22a b\22 \22\22\0D\0A\00"
@cmdline_items = private constant [6 x ptr] [ptr @cmd, ptr @no_autorun, ptr @execute, ptr @echo, ptr @words, ptr @empty]
@cmdline = private constant %struct.LmlStrList { ptr @cmdline_items, i32 6, i32 6 }
@quoted_items = private constant [3 x ptr] [ptr @cmd, ptr @tricky, ptr @empty]

@t_win_pr = private unnamed_addr constant [24 x i8] c"win/parallel_exit_codes\00"
@exit = private unnamed_addr constant [5 x i8] c"exit\00"
@zero = private unnamed_addr constant [2 x i8] c"0\00"
@one = private unnamed_addr constant [2 x i8] c"1\00"
@yes_items = private constant [5 x ptr] [ptr @cmd, ptr @no_autorun, ptr @execute, ptr @exit, ptr @zero]
@no_items = private constant [5 x ptr] [ptr @cmd, ptr @no_autorun, ptr @execute, ptr @exit, ptr @one]
@yes = private constant %struct.LmlStrList { ptr @yes_items, i32 5, i32 5 }
@no = private constant %struct.LmlStrList { ptr @no_items, i32 5, i32 5 }

define dso_local void @test_platform_extra(ptr %dir) nounwind {
entry:
  %cwd = alloca [512 x i8], align 1
  %joined = alloca [128 x i8], align 1
  %dn1 = alloca [32 x i8], align 1
  %dn2 = alloca [32 x i8], align 1

  %hos = call ptr @cli_host_os()
  %os_eq = call i32 @lml_str_eq(ptr %hos, ptr @d_windows)
  %pid = call i32 @lml_os_pid()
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

  call void @test_backend_files(ptr %dir, ptr @t_win_fs)
  %drive = call i32 @cli_path_is_abs(ptr @drive_rel)
  %network = call i32 @cli_path_is_abs(ptr @unc)
  %relative = icmp eq i32 %drive, 0
  %paths = select i1 %relative, i32 %network, i32 0
  call void @lml_test_record(ptr @t_win_paths, i32 %paths)
  %bad = call i1 @cli_native_path_ok(ptr @invalid_utf8)
  %good = call i1 @cli_native_path_ok(ptr @drive_path)
  call void @cli_path_dirname(ptr @drive_path, ptr %dn1, i32 32)
  %root = call i32 @lml_str_eq(ptr %dn1, ptr @drive_root)
  %valid = select i1 %bad, i1 false, i1 %good
  %strict = select i1 %valid, i32 %root, i32 0
  call void @lml_test_record(ptr @t_win_utf8, i32 %strict)
  call void @test_parallel(ptr @yes, ptr @no, ptr @t_win_pr)
  call void @test_quotes()
  call void @test_win_sibling_tool(ptr %dir)
  ; cmd's built-in echo prints the literal quotation marks and CRLF.
  %child = call i32 @test_child_output(ptr @cmdline, ptr @expected)
  call void @lml_test_record(ptr @t_win_child, i32 %child)
  ret void
}

define dso_local i32 @test_mkdir_exclusive(ptr %dir) nounwind {
entry:
  %path = alloca [128 x i16], align 2
  %n = call i32 @MultiByteToWideChar(i32 65001, i32 8, ptr %dir, i32 -1, ptr %path, i32 128)
  %valid = icmp sgt i32 %n, 0
  br i1 %valid, label %create, label %fail
create:
  %created = call i32 @CreateDirectoryW(ptr %path, ptr null)
  ret i32 %created
fail:
  ret i32 0
}

define internal void @test_quotes() nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  %args = alloca %struct.LmlStrList, align 8
  call void @lml_buf_init(ptr %buf)
  %encoded = call i32 @lml_cli_quote_windows(i32 3, ptr @quoted_items, ptr %buf)
  %valid = icmp ne i32 %encoded, 0
  br i1 %valid, label %decode, label %finish
decode:
  %line = load ptr, ptr %buf
  %decoded = call i32 @cli_split_cmdline_checked(ptr %line, ptr %args)
  %lp = getelementptr %struct.LmlStrList, ptr %args, i32 0, i32 1
  %len = load i32, ptr %lp
  %count = icmp eq i32 %len, 3
  %exe = call ptr @lml_str_list_get(ptr %args, i32 0)
  %first = call ptr @lml_str_list_get(ptr %args, i32 1)
  %second = call ptr @lml_str_list_get(ptr %args, i32 2)
  %a = call i32 @lml_str_eq(ptr %exe, ptr @cmd)
  %b = call i32 @lml_str_eq(ptr %first, ptr @tricky)
  %c = call i32 @lml_str_eq(ptr %second, ptr @empty)
  call void @lml_str_list_free(ptr %args)
  %ab = and i32 %a, %b
  %cd = and i32 %c, %decoded
  %same = and i32 %ab, %cd
  %ok = select i1 %count, i32 %same, i32 0
  br label %finish
finish:
  %passed = phi i32 [ 0, %entry ], [ %ok, %decode ]
  call void @lml_buf_free(ptr %buf)
  call void @lml_test_record(ptr @t_win_argv, i32 %passed)
  ret void
}

@t_win_sib = private unnamed_addr constant [22 x i8] c"win/find_sibling_tool\00", align 1
@w_sib_ref = private unnamed_addr constant [9 x i8] c"/ref.exe\00", align 1
@w_sib_exe = private unnamed_addr constant [13 x i8] c"/sibtool.exe\00", align 1
@w_sib_name = private unnamed_addr constant [8 x i8] c"sibtool\00", align 1
@w_sib_sfx = private unnamed_addr constant [12 x i8] c"sibtool.exe\00", align 1
@w_cmd_bare = private unnamed_addr constant [4 x i8] c"cmd\00", align 1

define internal void @test_win_sibling_tool(ptr %dir) nounwind {
entry:
  %ref = alloca [256 x i8], align 1
  %sib = alloca [256 x i8], align 1
  %out = alloca [256 x i8], align 1
  call void @fixture_path(ptr %ref, ptr %dir, ptr @w_sib_ref)
  call void @fixture_path(ptr %sib, ptr %dir, ptr @w_sib_exe)
  %w1 = call i32 @cli_write_file_excl(ptr %ref, ptr @words, i32 3)
  %w2 = call i32 @cli_write_file_excl(ptr %sib, ptr @words, i32 3)
  ; Bare tool name "sibtool" must match sibling "sibtool.exe".
  %found = call i32 @cli_find_sibling_tool(ptr %ref, ptr @w_sib_name, ptr %out, i32 256)
  %match = call i32 @lml_str_ends_with(ptr %out, ptr @w_sib_sfx)
  ; Absent sibling "cmd" must fall back to PATH and find cmd.exe.
  %fb = call i32 @cli_find_sibling_tool(ptr %ref, ptr @w_cmd_bare, ptr %out, i32 256)
  %a = and i32 %w1, %w2
  %b = and i32 %found, %match
  %c = and i32 %a, %b
  %ok = and i32 %c, %fb
  call void @lml_test_record(ptr @t_win_sib, i32 %ok)
  ret void
}
