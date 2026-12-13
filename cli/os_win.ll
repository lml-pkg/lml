; cli/os_win.ll -- Windows OS, filesystem, path, process runner
; (with pipe capture), LLVM / Windows SDK discovery, and mainCRTStartup entry.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; lml/core imports
declare ptr @memset(ptr, i32, i64)
declare void @lml_free(ptr)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_cmp(ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare i32 @lml_utf8_to_utf16_buf(ptr, i32, ptr, i32)
declare ptr @lml_utf8_to_utf16_alloc(ptr, i32)
declare i32 @lml_utf16_to_utf8_buf(ptr, i32, ptr, i32)
declare ptr @lml_utf16_to_utf8_alloc(ptr, ptr)
declare ptr @lml_arch_name()
declare ptr @lml_arch_win_triple()
declare void @lml_exit(i32)

; cli/os_common imports
declare i32 @cli_slist_push(ptr, ptr)
declare i32 @cli_should_skip_dir(ptr)
declare void @cli_split_cmdline(ptr, ptr)

; Entry point implemented by cli/cli_main.ll or tests/test_all.ll
declare i32 @lml_entry()

; Win32 kernel32 imports
declare dllimport ptr @GetCommandLineW()
declare dllimport i32 @SetConsoleOutputCP(i32)
declare dllimport ptr @GetStdHandle(i32)
declare dllimport i32 @WriteFile(ptr, ptr, i32, ptr, ptr)
declare dllimport i32 @ReadFile(ptr, ptr, i32, ptr, ptr)
declare dllimport ptr @CreateFileW(ptr, i32, i32, ptr, i32, i32, ptr)
declare dllimport i32 @CloseHandle(ptr)
declare dllimport i32 @GetFileAttributesW(ptr)
declare dllimport i32 @GetFileAttributesExW(ptr, i32, ptr)
declare dllimport i32 @CreateDirectoryW(ptr, ptr)
declare dllimport i32 @DeleteFileW(ptr)
declare dllimport i32 @RemoveDirectoryW(ptr)
declare dllimport i32 @MoveFileExW(ptr, ptr, i32)
declare dllimport ptr @FindFirstFileW(ptr, ptr)
declare dllimport i32 @FindNextFileW(ptr, ptr)
declare dllimport i32 @FindClose(ptr)
declare dllimport i32 @GetFullPathNameW(ptr, i32, ptr, ptr)
declare dllimport i32 @GetCurrentDirectoryW(i32, ptr)
declare dllimport i32 @GetEnvironmentVariableW(ptr, ptr, i32)
declare dllimport i32 @SearchPathW(ptr, ptr, ptr, i32, ptr, ptr)
declare dllimport i32 @CreatePipe(ptr, ptr, ptr, i32)
declare dllimport i32 @SetHandleInformation(ptr, i32, i32)
declare dllimport i32 @CreateProcessW(ptr, ptr, ptr, ptr, i32, i32, ptr, ptr, ptr, ptr)
declare dllimport i32 @WaitForSingleObject(ptr, i32)
declare dllimport i32 @GetExitCodeProcess(ptr, ptr)

; Host identity constants
@s_host_os = private unnamed_addr constant [8 x i8] c"windows\00", align 1
@s_arch_arm64 = private unnamed_addr constant [8 x i8] c"aarch64\00", align 1

; String constants
@s_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@s_dotdot = private unnamed_addr constant [3 x i8] c"..\00", align 1
@s_star = private unnamed_addr constant [3 x i8] c"\\*\00", align 1
@s_bs = private unnamed_addr constant [2 x i8] c"\\\00", align 1
@s_exe_lo = private unnamed_addr constant [5 x i8] c".exe\00", align 1
@s_exe_hi = private unnamed_addr constant [5 x i8] c".EXE\00", align 1

@s_env_userprofile = private unnamed_addr constant [12 x i8] c"USERPROFILE\00", align 1
@s_scoop_llvm = private unnamed_addr constant [30 x i8] c"\\scoop\\apps\\llvm\\current\\bin\\\00", align 1
@s_pf_llvm = private unnamed_addr constant [27 x i8] c"C:\\Program Files\\LLVM\\bin\\\00", align 1
@s_pf86_llvm = private unnamed_addr constant [33 x i8] c"C:\\Program Files (x86)\\LLVM\\bin\\\00", align 1
@s_vs_llvm1 = private unnamed_addr constant [79 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Community\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1
@s_vs_llvm2 = private unnamed_addr constant [80 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Enterprise\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1
@s_vs_llvm3 = private unnamed_addr constant [82 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Professional\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1
@s_vs_llvm4 = private unnamed_addr constant [80 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\BuildTools\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1

@s_sdk_lib_base = private unnamed_addr constant [44 x i8] c"C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\\00", align 1
@s_sdk_bin_base = private unnamed_addr constant [44 x i8] c"C:\\Program Files (x86)\\Windows Kits\\10\\bin\\\00", align 1
@s_sdk_um_x64 = private unnamed_addr constant [8 x i8] c"\\um\\x64\00", align 1
@s_sdk_um_arm64 = private unnamed_addr constant [10 x i8] c"\\um\\arm64\00", align 1
@s_sdk_k32 = private unnamed_addr constant [14 x i8] c"\\kernel32.lib\00", align 1
@s_sdk_rc_x64 = private unnamed_addr constant [12 x i8] c"\\x64\\rc.exe\00", align 1
@s_sdk_rc_arm64 = private unnamed_addr constant [14 x i8] c"\\arm64\\rc.exe\00", align 1
@s_rc_exe = private unnamed_addr constant [7 x i8] c"rc.exe\00", align 1

; ============================================================================
; Entry Point & Host Identity
; ============================================================================

define dso_local void @mainCRTStartup() minsize optsize nounwind {
entry:
  %cp = call i32 @SetConsoleOutputCP(i32 65001)
  %rc = call i32 @lml_entry()
  call void @lml_exit(i32 %rc)
  unreachable
}

define dso_local ptr @cli_host_os() minsize optsize nounwind {
entry:
  ret ptr @s_host_os
}

define dso_local ptr @cli_host_arch() minsize optsize nounwind {
entry:
  %r = call ptr @lml_arch_name()
  ret ptr %r
}

define dso_local ptr @cli_host_triple() minsize optsize nounwind {
entry:
  %r = call ptr @lml_arch_win_triple()
  ret ptr %r
}

define dso_local i8 @cli_path_sep() minsize optsize nounwind {
entry:
  ret i8 92
}

define dso_local i32 @cli_is_case_insensitive_fs() minsize optsize nounwind {
entry:
  ret i32 1
}

; ============================================================================
; Process Arguments, Environment, Home & CWD
; ============================================================================

define dso_local void @cli_get_args(ptr %out_args) minsize optsize nounwind {
entry:
  %wcmd = call ptr @GetCommandLineW()
  %u8 = call ptr @lml_utf16_to_utf8_alloc(ptr %wcmd, ptr null)
  call void @cli_split_cmdline(ptr %u8, ptr %out_args)
  call void @lml_free(ptr %u8)
  ret void
}

define dso_local i32 @cli_get_home(ptr %out_u8, i32 %cap) minsize optsize nounwind {
entry:
  %r = call i32 @cli_get_env(ptr @s_env_userprofile, ptr %out_u8, i32 %cap)
  ret i32 %r
}

define dso_local i32 @cli_get_env(ptr %name_u8, ptr %out_u8, i32 %cap) minsize optsize nounwind {
entry:
  %nw = alloca [128 x i16], align 2
  %vw = alloca [1024 x i16], align 2
  %nlen = call i32 @lml_str_len(ptr %name_u8)
  %wc = call i32 @lml_utf8_to_utf16_buf(ptr %name_u8, i32 %nlen, ptr %nw, i32 128)
  %r = call i32 @GetEnvironmentVariableW(ptr %nw, ptr %vw, i32 1024)
  %ok1 = icmp ugt i32 %r, 0
  %ok2 = icmp ult i32 %r, 1024
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %conv, label %fail
conv:
  %u8n = call i32 @lml_utf16_to_utf8_buf(ptr %vw, i32 %r, ptr %out_u8, i32 %cap)
  ret i32 %u8n
fail:
  %has_c = icmp sgt i32 %cap, 0
  br i1 %has_c, label %z0, label %ret0
z0:
  store i8 0, ptr %out_u8, align 1
  br label %ret0
ret0:
  ret i32 0
}

define dso_local i32 @cli_get_cwd(ptr %out_u8, i32 %cap) minsize optsize nounwind {
entry:
  %cw = alloca [520 x i16], align 2
  %r = call i32 @GetCurrentDirectoryW(i32 520, ptr %cw)
  %ok1 = icmp ugt i32 %r, 0
  %ok2 = icmp ult i32 %r, 520
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %conv, label %fail
conv:
  %n = call i32 @lml_utf16_to_utf8_buf(ptr %cw, i32 %r, ptr %out_u8, i32 %cap)
  ret i32 %n
fail:
  ret i32 0
}

; ============================================================================
; Windows Path Helpers
; ============================================================================

define dso_local void @cli_path_norm_slashes(ptr %p) minsize optsize nounwind {
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i1, %next ]
  %cp = getelementptr i8, ptr %p, i64 %i
  %c = load i8, ptr %cp, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %trim, label %chk_sl
chk_sl:
  %is_sl = icmp eq i8 %c, 47 ; '/'
  br i1 %is_sl, label %rep, label %next
rep:
  store i8 92, ptr %cp, align 1 ; '\'
  br label %next
next:
  %i1 = add nuw i64 %i, 1
  br label %loop
trim:
  %len = trunc i64 %i to i32
  br label %tloop
tloop:
  %k = phi i32 [ %len, %trim ], [ %km1, %tchop ]
  %gt3 = icmp sgt i32 %k, 3
  br i1 %gt3, label %tchk, label %done
tchk:
  %km1 = sub i32 %k, 1
  %k64 = zext i32 %km1 to i64
  %tp = getelementptr i8, ptr %p, i64 %k64
  %tc = load i8, ptr %tp, align 1
  %is_bs = icmp eq i8 %tc, 92
  br i1 %is_bs, label %tchop, label %done
tchop:
  store i8 0, ptr %tp, align 1
  br label %tloop
done:
  ret void
}

define dso_local i32 @cli_path_is_abs(ptr %p) minsize optsize nounwind {
entry:
  %c0 = load i8, ptr %p, align 1
  %z0 = icmp eq i8 %c0, 0
  br i1 %z0, label %ret0, label %chk1
chk1:
  %p1 = getelementptr i8, ptr %p, i64 1
  %c1 = load i8, ptr %p1, align 1
  %is_col = icmp eq i8 %c1, 58 ; ':'
  br i1 %is_col, label %ret1, label %chk_unc
chk_unc:
  %b0 = icmp eq i8 %c0, 92
  %b1 = icmp eq i8 %c1, 92
  %unc = and i1 %b0, %b1
  br i1 %unc, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Joins base + rel (or uses rel if absolute) and canonicalizes via GetFullPathNameW.
define dso_local void @cli_path_join(ptr %base, ptr %rel, ptr %out, i32 %cap) minsize optsize nounwind {
entry:
  %tmp = alloca [1024 x i8], align 1
  %tw = alloca [1024 x i16], align 2
  %fw = alloca [1024 x i16], align 2
  %is_a = call i32 @cli_path_is_abs(ptr %rel)
  %abs = icmp ne i32 %is_a, 0
  br i1 %abs, label %use_rel, label %do_join
use_rel:
  %c0 = call i32 @lml_str_copy(ptr %tmp, i32 1024, ptr %rel)
  br label %canon
do_join:
  %blen = call i32 @lml_str_len(ptr %base)
  %bempty = icmp eq i32 %blen, 0
  br i1 %bempty, label %use_rel, label %join2
join2:
  %c1 = call i32 @lml_str_copy(ptr %tmp, i32 1024, ptr %base)
  %c2 = call i32 @lml_str_append(ptr %tmp, i32 1024, ptr @s_bs)
  %c3 = call i32 @lml_str_append(ptr %tmp, i32 1024, ptr %rel)
  br label %canon
canon:
  call void @cli_path_norm_slashes(ptr %tmp)
  %tlen = call i32 @lml_str_len(ptr %tmp)
  %wlen = call i32 @lml_utf8_to_utf16_buf(ptr %tmp, i32 %tlen, ptr %tw, i32 1024)
  %fr = call i32 @GetFullPathNameW(ptr %tw, i32 1024, ptr %fw, ptr null)
  %ok1 = icmp ugt i32 %fr, 0
  %ok2 = icmp ult i32 %fr, 1024
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %to_u8, label %fallback
to_u8:
  %un = call i32 @lml_utf16_to_utf8_buf(ptr %fw, i32 %fr, ptr %out, i32 %cap)
  call void @cli_path_norm_slashes(ptr %out)
  ret void
fallback:
  %cf = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr %tmp)
  ret void
}

define dso_local void @cli_path_dirname(ptr %path, ptr %out, i32 %cap) minsize optsize nounwind {
entry:
  %n = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr %path)
  call void @cli_path_norm_slashes(ptr %out)
  %len = call i32 @lml_str_len(ptr %out)
  br label %scan
scan:
  %i = phi i32 [ %len, %entry ], [ %im1, %chk ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %chk, label %use_dot
chk:
  %im1 = sub i32 %i, 1
  %i64 = zext i32 %im1 to i64
  %cp = getelementptr i8, ptr %out, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_bs = icmp eq i8 %c, 92
  br i1 %is_bs, label %cut, label %scan
cut:
  %is_root = icmp eq i32 %im1, 2
  br i1 %is_root, label %keep_root, label %cut_here
keep_root:
  %p3 = getelementptr i8, ptr %out, i64 3
  store i8 0, ptr %p3, align 1
  ret void
cut_here:
  store i8 0, ptr %cp, align 1
  ret void
use_dot:
  %cd = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr @s_dot)
  ret void
}

; ============================================================================
; File & Directory Operations
; ============================================================================

define dso_local i32 @cli_file_exists(ptr %path_u8) minsize optsize nounwind {
entry:
  %pw = alloca [1024 x i16], align 2
  %len = call i32 @lml_str_len(ptr %path_u8)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %path_u8, i32 %len, ptr %pw, i32 1024)
  %attr = call i32 @GetFileAttributesW(ptr %pw)
  %bad = icmp eq i32 %attr, -1
  %dir_bit = and i32 %attr, 16
  %is_dir = icmp ne i32 %dir_bit, 0
  %no = or i1 %bad, %is_dir
  %ok = xor i1 %no, true
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local i32 @cli_dir_exists(ptr %path_u8) minsize optsize nounwind {
entry:
  %pw = alloca [1024 x i16], align 2
  %len = call i32 @lml_str_len(ptr %path_u8)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %path_u8, i32 %len, ptr %pw, i32 1024)
  %attr = call i32 @GetFileAttributesW(ptr %pw)
  %ok1 = icmp ne i32 %attr, -1
  %dir_bit = and i32 %attr, 16
  %ok2 = icmp ne i32 %dir_bit, 0
  %ok = and i1 %ok1, %ok2
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local i32 @cli_mkdir_p(ptr %dir_u8) minsize optsize nounwind {
entry:
  %buf = alloca [1024 x i8], align 1
  %pw = alloca [1024 x i16], align 2
  %n = call i32 @lml_str_copy(ptr %buf, i32 1024, ptr %dir_u8)
  call void @cli_path_norm_slashes(ptr %buf)
  %ex = call i32 @cli_dir_exists(ptr %buf)
  %already = icmp ne i32 %ex, 0
  br i1 %already, label %ret1, label %walk_start
walk_start:
  %len = call i32 @lml_str_len(ptr %buf)
  br label %loop
loop:
  %i = phi i32 [ 0, %walk_start ], [ %i1, %next ]
  %end = icmp sgt i32 %i, %len
  br i1 %end, label %check_final, label %inspect
inspect:
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %buf, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_sep = icmp eq i8 %c, 92
  %is_end = icmp eq i8 %c, 0
  %at_bound = or i1 %is_sep, %is_end
  %gt2 = icmp sgt i32 %i, 2
  %try_mk = and i1 %at_bound, %gt2
  br i1 %try_mk, label %do_mk, label %next
do_mk:
  store i8 0, ptr %cp, align 1
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %buf, i32 %i, ptr %pw, i32 1024)
  %mk = call i32 @CreateDirectoryW(ptr %pw, ptr null)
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

; Returns 64-bit FILETIME last-write timestamp, or 0 if file does not exist.
define dso_local i64 @cli_file_mtime(ptr %path_u8) minsize optsize nounwind {
entry:
  %pw = alloca [1024 x i16], align 2
  %fad = alloca [36 x i8], align 4
  %len = call i32 @lml_str_len(ptr %path_u8)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %path_u8, i32 %len, ptr %pw, i32 1024)
  %ok = call i32 @GetFileAttributesExW(ptr %pw, i32 0, ptr %fad)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %pack, label %ret0
pack:
  %pl = getelementptr i8, ptr %fad, i64 20
  %ph = getelementptr i8, ptr %fad, i64 24
  %lo = load i32, ptr %pl, align 4
  %hi = load i32, ptr %ph, align 4
  %lo64 = zext i32 %lo to i64
  %hi64 = zext i32 %hi to i64
  %hish = shl i64 %hi64, 32
  %res = or i64 %hish, %lo64
  ret i64 %res
ret0:
  ret i64 0
}

define dso_local i32 @cli_file_size(ptr %path_u8) minsize optsize nounwind {
entry:
  %pw = alloca [1024 x i16], align 2
  %fad = alloca [36 x i8], align 4
  %len = call i32 @lml_str_len(ptr %path_u8)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %path_u8, i32 %len, ptr %pw, i32 1024)
  %ok = call i32 @GetFileAttributesExW(ptr %pw, i32 0, ptr %fad)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %load_sz, label %ret0
load_sz:
  %psz = getelementptr i8, ptr %fad, i64 32
  %sz = load i32, ptr %psz, align 4
  ret i32 %sz
ret0:
  ret i32 0
}

define dso_local i32 @cli_read_file(ptr %path_u8, ptr %out_buf) minsize optsize nounwind {
entry:
  %pw = alloca [1024 x i16], align 2
  %chunk = alloca [8192 x i8], align 1
  %rn = alloca i32, align 4
  %len = call i32 @lml_str_len(ptr %path_u8)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %path_u8, i32 %len, ptr %pw, i32 1024)
  ; GENERIC_READ = 0x80000000 (-2147483648), FILE_SHARE_READ = 1, OPEN_EXISTING = 3
  %h = call ptr @CreateFileW(ptr %pw, i32 -2147483648, i32 1, ptr null, i32 3, i32 128, ptr null)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %ret0, label %rloop
rloop:
  store i32 0, ptr %rn, align 4
  %ok = call i32 @ReadFile(ptr %h, ptr %chunk, i32 8192, ptr %rn, ptr null)
  %rd_ok = icmp ne i32 %ok, 0
  br i1 %rd_ok, label %chk_n, label %fail_close
chk_n:
  %n = load i32, ptr %rn, align 4
  %eof = icmp eq i32 %n, 0
  br i1 %eof, label %ok_close, label %push
push:
  %pb = call i32 @lml_buf_push_bytes(ptr %out_buf, ptr %chunk, i32 %n)
  %pb_ok = icmp ne i32 %pb, 0
  br i1 %pb_ok, label %rloop, label %fail_close
ok_close:
  %c1 = call i32 @CloseHandle(ptr %h)
  ret i32 1
fail_close:
  %c0 = call i32 @CloseHandle(ptr %h)
  ret i32 0
ret0:
  ret i32 0
}

define dso_local i32 @cli_write_file(ptr %path_u8, ptr %data, i32 %len) minsize optsize nounwind {
entry:
  %dir = alloca [1024 x i8], align 1
  %pw = alloca [1024 x i16], align 2
  %wn = alloca i32, align 4
  call void @cli_path_dirname(ptr %path_u8, ptr %dir, i32 1024)
  %mk = call i32 @cli_mkdir_p(ptr %dir)
  %plen = call i32 @lml_str_len(ptr %path_u8)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %path_u8, i32 %plen, ptr %pw, i32 1024)
  ; GENERIC_WRITE = 0x40000000 (1073741824), CREATE_ALWAYS = 2
  %h = call ptr @CreateFileW(ptr %pw, i32 1073741824, i32 0, ptr null, i32 2, i32 128, ptr null)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %ret0, label %wloop
wloop:
  %off = phi i32 [ 0, %entry ], [ %off1, %w_adv ]
  %done = icmp sge i32 %off, %len
  br i1 %done, label %ok_close, label %do_w
do_w:
  %rem = sub i32 %len, %off
  %o64 = zext i32 %off to i64
  %dp = getelementptr i8, ptr %data, i64 %o64
  store i32 0, ptr %wn, align 4
  %ok = call i32 @WriteFile(ptr %h, ptr %dp, i32 %rem, ptr %wn, ptr null)
  %w_ok = icmp ne i32 %ok, 0
  br i1 %w_ok, label %w_adv, label %fail_close
w_adv:
  %n = load i32, ptr %wn, align 4
  %prog = icmp sgt i32 %n, 0
  %off1 = add i32 %off, %n
  br i1 %prog, label %wloop, label %fail_close
ok_close:
  %c1 = call i32 @CloseHandle(ptr %h)
  ret i32 1
fail_close:
  %c0 = call i32 @CloseHandle(ptr %h)
  ret i32 0
ret0:
  ret i32 0
}

define dso_local i32 @cli_delete_file(ptr %path_u8) minsize optsize nounwind {
entry:
  %pw = alloca [1024 x i16], align 2
  %len = call i32 @lml_str_len(ptr %path_u8)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %path_u8, i32 %len, ptr %pw, i32 1024)
  %r = call i32 @DeleteFileW(ptr %pw)
  %ok = icmp ne i32 %r, 0
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local i32 @cli_move_file_replace(ptr %src_u8, ptr %dst_u8) minsize optsize nounwind {
entry:
  %sw = alloca [1024 x i16], align 2
  %dw = alloca [1024 x i16], align 2
  %sl = call i32 @lml_str_len(ptr %src_u8)
  %dl = call i32 @lml_str_len(ptr %dst_u8)
  %w1 = call i32 @lml_utf8_to_utf16_buf(ptr %src_u8, i32 %sl, ptr %sw, i32 1024)
  %w2 = call i32 @lml_utf8_to_utf16_buf(ptr %dst_u8, i32 %dl, ptr %dw, i32 1024)
  ; MOVEFILE_REPLACE_EXISTING = 1
  %r = call i32 @MoveFileExW(ptr %sw, ptr %dw, i32 1)
  %ok = icmp ne i32 %r, 0
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local i32 @cli_remove_dir_recursive(ptr %dir_u8) minsize optsize nounwind {
entry:
  %pat = alloca [1024 x i8], align 1
  %pw = alloca [1024 x i16], align 2
  %fd = alloca [592 x i8], align 4
  %name = alloca [260 x i8], align 1
  %child = alloca [1024 x i8], align 1
  %c1 = call i32 @lml_str_copy(ptr %pat, i32 1024, ptr %dir_u8)
  %c2 = call i32 @lml_str_append(ptr %pat, i32 1024, ptr @s_star)
  %pl = call i32 @lml_str_len(ptr %pat)
  %w1 = call i32 @lml_utf8_to_utf16_buf(ptr %pat, i32 %pl, ptr %pw, i32 1024)
  %hf = call ptr @FindFirstFileW(ptr %pw, ptr %fd)
  %bad = icmp eq ptr %hf, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %rm_self, label %loop
loop:
  %fn_w = getelementptr i8, ptr %fd, i64 44
  %u8n = call i32 @lml_utf16_to_utf8_buf(ptr %fn_w, i32 -1, ptr %name, i32 260)
  %d1 = call i32 @lml_str_eq(ptr %name, ptr @s_dot)
  %d2 = call i32 @lml_str_eq(ptr %name, ptr @s_dotdot)
  %skip = or i32 %d1, %d2
  %is_sk = icmp ne i32 %skip, 0
  br i1 %is_sk, label %next, label %proc
proc:
  %j1 = call i32 @lml_str_copy(ptr %child, i32 1024, ptr %dir_u8)
  %j2 = call i32 @lml_str_append(ptr %child, i32 1024, ptr @s_bs)
  %j3 = call i32 @lml_str_append(ptr %child, i32 1024, ptr %name)
  %attr = load i32, ptr %fd, align 4
  %dbit = and i32 %attr, 16
  %is_dir = icmp ne i32 %dbit, 0
  br i1 %is_dir, label %rm_sub, label %rm_file
rm_sub:
  %rs = call i32 @cli_remove_dir_recursive(ptr %child)
  br label %next
rm_file:
  %rf = call i32 @cli_delete_file(ptr %child)
  br label %next
next:
  %more = call i32 @FindNextFileW(ptr %hf, ptr %fd)
  %has_m = icmp ne i32 %more, 0
  br i1 %has_m, label %loop, label %close_f
close_f:
  %fc = call i32 @FindClose(ptr %hf)
  br label %rm_self
rm_self:
  %dl = call i32 @lml_str_len(ptr %dir_u8)
  %w2 = call i32 @lml_utf8_to_utf16_buf(ptr %dir_u8, i32 %dl, ptr %pw, i32 1024)
  %rm = call i32 @RemoveDirectoryW(ptr %pw)
  %ok = icmp ne i32 %rm, 0
  %res = zext i1 %ok to i32
  ret i32 %res
}

define dso_local void @cli_scan_files_ext(ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist) minsize optsize nounwind {
entry:
  %pat = alloca [1024 x i8], align 1
  %pw = alloca [1024 x i16], align 2
  %fd = alloca [592 x i8], align 4
  %name = alloca [260 x i8], align 1
  %child = alloca [1024 x i8], align 1
  %c1 = call i32 @lml_str_copy(ptr %pat, i32 1024, ptr %dir_u8)
  %c2 = call i32 @lml_str_append(ptr %pat, i32 1024, ptr @s_star)
  %pl = call i32 @lml_str_len(ptr %pat)
  %w1 = call i32 @lml_utf8_to_utf16_buf(ptr %pat, i32 %pl, ptr %pw, i32 1024)
  %hf = call ptr @FindFirstFileW(ptr %pw, ptr %fd)
  %bad = icmp eq ptr %hf, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %done, label %loop
loop:
  %fn_w = getelementptr i8, ptr %fd, i64 44
  %u8n = call i32 @lml_utf16_to_utf8_buf(ptr %fn_w, i32 -1, ptr %name, i32 260)
  %d1 = call i32 @lml_str_eq(ptr %name, ptr @s_dot)
  %d2 = call i32 @lml_str_eq(ptr %name, ptr @s_dotdot)
  %skip = or i32 %d1, %d2
  %is_sk = icmp ne i32 %skip, 0
  br i1 %is_sk, label %next, label %proc
proc:
  %j1 = call i32 @lml_str_copy(ptr %child, i32 1024, ptr %dir_u8)
  %j2 = call i32 @lml_str_append(ptr %child, i32 1024, ptr @s_bs)
  %j3 = call i32 @lml_str_append(ptr %child, i32 1024, ptr %name)
  %attr = load i32, ptr %fd, align 4
  %dbit = and i32 %attr, 16
  %is_dir = icmp ne i32 %dbit, 0
  br i1 %is_dir, label %on_dir, label %on_file
on_dir:
  %do_rec = icmp ne i32 %recursive, 0
  br i1 %do_rec, label %chk_skip, label %next
chk_skip:
  %skd = call i32 @cli_should_skip_dir(ptr %name)
  %is_skd = icmp ne i32 %skd, 0
  br i1 %is_skd, label %next, label %rec_call
rec_call:
  call void @cli_scan_files_ext(ptr %child, ptr %ext_u8, i32 1, ptr %out_slist)
  br label %next
on_file:
  %ew = call i32 @lml_str_ends_with(ptr %name, ptr %ext_u8)
  %match = icmp ne i32 %ew, 0
  br i1 %match, label %push_f, label %next
push_f:
  %ps = call i32 @cli_slist_push(ptr %out_slist, ptr %child)
  br label %next
next:
  %more = call i32 @FindNextFileW(ptr %hf, ptr %fd)
  %has_m = icmp ne i32 %more, 0
  br i1 %has_m, label %loop, label %close_f
close_f:
  %fc = call i32 @FindClose(ptr %hf)
  br label %done
done:
  ret void
}

; ============================================================================
; Process Runner (CreateProcessW + optional stdout/stderr pipe capture)
; ============================================================================

define dso_local i32 @cli_run_proc(ptr %cmdline_u8, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code) minsize optsize nounwind {
entry:
  %sa = alloca [24 x i8], align 8
  %si = alloca [104 x i8], align 8
  %pi = alloca [24 x i8], align 8
  %h_rd = alloca ptr, align 8
  %h_wr = alloca ptr, align 8
  %chunk = alloca [4096 x i8], align 1
  %rn = alloca i32, align 4
  %ec = alloca i32, align 4

  store ptr null, ptr %h_rd, align 8
  store ptr null, ptr %h_wr, align 8
  %has_ec = icmp ne ptr %out_exit_code, null
  br i1 %has_ec, label %z_ec, label %alloc_cmd
z_ec:
  store i32 -1, ptr %out_exit_code, align 4
  br label %alloc_cmd
alloc_cmd:
  %clen = call i32 @lml_str_len(ptr %cmdline_u8)
  %cmd_w = call ptr @lml_utf8_to_utf16_alloc(ptr %cmdline_u8, i32 %clen)
  %cmd_ok = icmp ne ptr %cmd_w, null
  br i1 %cmd_ok, label %chk_cwd, label %ret0
chk_cwd:
  %has_cwd = icmp ne ptr %cwd_u8, null
  br i1 %has_cwd, label %alloc_cwd, label %prep_si
alloc_cwd:
  %dlen = call i32 @lml_str_len(ptr %cwd_u8)
  %cwd_w0 = call ptr @lml_utf8_to_utf16_alloc(ptr %cwd_u8, i32 %dlen)
  br label %prep_si
prep_si:
  %cwd_w = phi ptr [ null, %chk_cwd ], [ %cwd_w0, %alloc_cwd ]
  %z1 = call ptr @memset(ptr %si, i32 0, i64 104)
  store i32 104, ptr %si, align 4
  %z2 = call ptr @memset(ptr %pi, i32 0, i64 24)
  %do_cap = icmp ne ptr %capture_buf, null
  br i1 %do_cap, label %mk_pipe, label %spawn
mk_pipe:
  %z3 = call ptr @memset(ptr %sa, i32 0, i64 24)
  store i32 24, ptr %sa, align 4
  %sa16 = getelementptr i8, ptr %sa, i64 16
  store i32 1, ptr %sa16, align 4 ; bInheritHandle = TRUE
  %cp = call i32 @CreatePipe(ptr %h_rd, ptr %h_wr, ptr %sa, i32 0)
  %cp_ok = icmp ne i32 %cp, 0
  br i1 %cp_ok, label %cfg_pipe, label %fail_free
cfg_pipe:
  %rd_h = load ptr, ptr %h_rd, align 8
  %wr_h = load ptr, ptr %h_wr, align 8
  ; HANDLE_FLAG_INHERIT = 1 -> clear inherit on parent read end
  %shi = call i32 @SetHandleInformation(ptr %rd_h, i32 1, i32 0)
  %si60 = getelementptr i8, ptr %si, i64 60
  store i32 256, ptr %si60, align 4 ; STARTF_USESTDHANDLES
  %h_in = call ptr @GetStdHandle(i32 -10)
  %si80 = getelementptr i8, ptr %si, i64 80
  %si88 = getelementptr i8, ptr %si, i64 88
  %si96 = getelementptr i8, ptr %si, i64 96
  store ptr %h_in, ptr %si80, align 8
  store ptr %wr_h, ptr %si88, align 8
  store ptr %wr_h, ptr %si96, align 8
  br label %spawn
spawn:
  %ok = call i32 @CreateProcessW(ptr null, ptr %cmd_w, ptr null, ptr null, i32 1, i32 0, ptr null, ptr %cwd_w, ptr %si, ptr %pi)
  %wr_close = load ptr, ptr %h_wr, align 8
  %has_wr = icmp ne ptr %wr_close, null
  br i1 %has_wr, label %close_wr, label %chk_spawn
close_wr:
  %cw = call i32 @CloseHandle(ptr %wr_close)
  store ptr null, ptr %h_wr, align 8
  br label %chk_spawn
chk_spawn:
  %sp_ok = icmp ne i32 %ok, 0
  br i1 %sp_ok, label %post_spawn, label %fail_pipe
post_spawn:
  br i1 %do_cap, label %read_loop, label %wait_proc
read_loop:
  %rd_h2 = load ptr, ptr %h_rd, align 8
  store i32 0, ptr %rn, align 4
  %rok = call i32 @ReadFile(ptr %rd_h2, ptr %chunk, i32 4096, ptr %rn, ptr null)
  %r_good = icmp ne i32 %rok, 0
  %n = load i32, ptr %rn, align 4
  %n_pos = icmp sgt i32 %n, 0
  %keep = and i1 %r_good, %n_pos
  br i1 %keep, label %push_cap, label %close_rd
push_cap:
  %pb = call i32 @lml_buf_push_bytes(ptr %capture_buf, ptr %chunk, i32 %n)
  br label %read_loop
close_rd:
  %rd_h3 = load ptr, ptr %h_rd, align 8
  %crd = call i32 @CloseHandle(ptr %rd_h3)
  store ptr null, ptr %h_rd, align 8
  br label %wait_proc
wait_proc:
  %hproc = load ptr, ptr %pi, align 8
  %p8 = getelementptr i8, ptr %pi, i64 8
  %hthr = load ptr, ptr %p8, align 8
  %wf = call i32 @WaitForSingleObject(ptr %hproc, i32 -1) ; INFINITE
  store i32 0, ptr %ec, align 4
  %gec = call i32 @GetExitCodeProcess(ptr %hproc, ptr %ec)
  %c_p = call i32 @CloseHandle(ptr %hproc)
  %c_t = call i32 @CloseHandle(ptr %hthr)
  br i1 %has_ec, label %st_ec, label %ok_free
st_ec:
  %ecv = load i32, ptr %ec, align 4
  store i32 %ecv, ptr %out_exit_code, align 4
  br label %ok_free
ok_free:
  call void @lml_free(ptr %cmd_w)
  call void @lml_free(ptr %cwd_w)
  ret i32 1
fail_pipe:
  %rd_f = load ptr, ptr %h_rd, align 8
  %has_rdf = icmp ne ptr %rd_f, null
  br i1 %has_rdf, label %cl_rdf, label %fail_free
cl_rdf:
  %crdf = call i32 @CloseHandle(ptr %rd_f)
  br label %fail_free
fail_free:
  call void @lml_free(ptr %cmd_w)
  call void @lml_free(ptr %cwd_w)
  br label %ret0
ret0:
  ret i32 0
}

; ============================================================================
; Toolchain Discovery (LLVM + Windows SDK)
; ============================================================================

define internal i32 @cli_try_dir_tool(ptr %dir_prefix, ptr %exe_name, ptr %out_path, i32 %cap) minsize optsize nounwind {
entry:
  %c1 = call i32 @lml_str_copy(ptr %out_path, i32 %cap, ptr %dir_prefix)
  %c2 = call i32 @lml_str_append(ptr %out_path, i32 %cap, ptr %exe_name)
  %ex = call i32 @cli_file_exists(ptr %out_path)
  ret i32 %ex
}

; Accepts bare tool names ("clang", "ld.lld", "git") or ".exe" names.
define dso_local i32 @cli_find_tool(ptr %name_u8, ptr %out_path, i32 %cap) minsize optsize nounwind {
entry:
  %name_exe = alloca [128 x i8], align 1
  %ew = alloca [128 x i16], align 2
  %fw = alloca [1024 x i16], align 2
  %prof = alloca [512 x i8], align 1
  %sc = alloca [640 x i8], align 1
  %n0 = call i32 @lml_str_copy(ptr %name_exe, i32 128, ptr %name_u8)
  %e_lo = call i32 @lml_str_ends_with(ptr %name_exe, ptr @s_exe_lo)
  %e_hi = call i32 @lml_str_ends_with(ptr %name_exe, ptr @s_exe_hi)
  %has_ext = or i32 %e_lo, %e_hi
  %need_ext = icmp eq i32 %has_ext, 0
  br i1 %need_ext, label %add_ext, label %search
add_ext:
  %a0 = call i32 @lml_str_append(ptr %name_exe, i32 128, ptr @s_exe_lo)
  br label %search
search:
  %elen = call i32 @lml_str_len(ptr %name_exe)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %name_exe, i32 %elen, ptr %ew, i32 128)
  %sr = call i32 @SearchPathW(ptr null, ptr %ew, ptr null, i32 1024, ptr %fw, ptr null)
  %ok1 = icmp ugt i32 %sr, 0
  %ok2 = icmp ult i32 %sr, 1024
  %found_path = and i1 %ok1, %ok2
  br i1 %found_path, label %from_search, label %try_scoop
from_search:
  %u = call i32 @lml_utf16_to_utf8_buf(ptr %fw, i32 %sr, ptr %out_path, i32 %cap)
  ret i32 1
try_scoop:
  %pn = call i32 @cli_get_env(ptr @s_env_userprofile, ptr %prof, i32 512)
  %has_p = icmp sgt i32 %pn, 0
  br i1 %has_p, label %do_scoop, label %try_pf
do_scoop:
  %s1 = call i32 @lml_str_copy(ptr %sc, i32 640, ptr %prof)
  %s2 = call i32 @lml_str_append(ptr %sc, i32 640, ptr @s_scoop_llvm)
  %ok_sc = call i32 @cli_try_dir_tool(ptr %sc, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_sc = icmp ne i32 %ok_sc, 0
  br i1 %is_sc, label %ret1, label %try_pf
try_pf:
  %ok_pf = call i32 @cli_try_dir_tool(ptr @s_pf_llvm, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_pf = icmp ne i32 %ok_pf, 0
  br i1 %is_pf, label %ret1, label %try_pf86
try_pf86:
  %ok_pf86 = call i32 @cli_try_dir_tool(ptr @s_pf86_llvm, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_pf86 = icmp ne i32 %ok_pf86, 0
  br i1 %is_pf86, label %ret1, label %try_vs1
try_vs1:
  %ok_v1 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm1, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_v1 = icmp ne i32 %ok_v1, 0
  br i1 %is_v1, label %ret1, label %try_vs2
try_vs2:
  %ok_v2 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm2, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_v2 = icmp ne i32 %ok_v2, 0
  br i1 %is_v2, label %ret1, label %try_vs3
try_vs3:
  %ok_v3 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm3, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_v3 = icmp ne i32 %ok_v3, 0
  br i1 %is_v3, label %ret1, label %try_vs4
try_vs4:
  %ok_v4 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm4, ptr %name_exe, ptr %out_path, i32 %cap)
  ret i32 %ok_v4
ret1:
  ret i32 1
}

; Finds latest Windows 10/11 SDK um\<arch> lib dir (x64 or arm64) and rc.exe.
define dso_local i32 @cli_find_winsdk(ptr %target_arch, ptr %out_lib_dir, i32 %lib_cap, ptr %out_rc_exe, i32 %rc_cap) minsize optsize nounwind {
entry:
  %pat = alloca [256 x i8], align 1
  %pw = alloca [256 x i16], align 2
  %fd = alloca [592 x i8], align 4
  %name = alloca [128 x i8], align 1
  %best = alloca [128 x i8], align 1
  %probe = alloca [512 x i8], align 1
  store i8 0, ptr %best, align 1
  %has_ta = icmp ne ptr %target_arch, null
  br i1 %has_ta, label %chk_arm, label %sel_um
chk_arm:
  %ea = call i32 @lml_str_eq(ptr %target_arch, ptr @s_arch_arm64)
  br label %sel_um
sel_um:
  %is_arm_i = phi i32 [ 0, %entry ], [ %ea, %chk_arm ]
  %is_arm = icmp ne i32 %is_arm_i, 0
  %um_sfx = select i1 %is_arm, ptr @s_sdk_um_arm64, ptr @s_sdk_um_x64
  %has_rc = icmp ne ptr %out_rc_exe, null
  br i1 %has_rc, label %z_rc, label %scan_start
z_rc:
  store i8 0, ptr %out_rc_exe, align 1
  br label %scan_start
scan_start:
  %c1 = call i32 @lml_str_copy(ptr %pat, i32 256, ptr @s_sdk_lib_base)
  %c2 = call i32 @lml_str_append(ptr %pat, i32 256, ptr @s_star)
  ; Remove double backslash from "...Lib\\" + "\\*" -> overwrite last 2 chars
  %pl0 = call i32 @lml_str_len(ptr %pat)
  %pl1 = sub i32 %pl0, 2
  %p_st = getelementptr i8, ptr %pat, i32 %pl1
  store i8 42, ptr %p_st, align 1 ; '*'
  %p_z = getelementptr i8, ptr %p_st, i64 1
  store i8 0, ptr %p_z, align 1
  %pl = call i32 @lml_str_len(ptr %pat)
  %w = call i32 @lml_utf8_to_utf16_buf(ptr %pat, i32 %pl, ptr %pw, i32 256)
  %hf = call ptr @FindFirstFileW(ptr %pw, ptr %fd)
  %bad = icmp eq ptr %hf, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %ret0, label %loop
loop:
  %attr = load i32, ptr %fd, align 4
  %dbit = and i32 %attr, 16
  %is_dir = icmp ne i32 %dbit, 0
  br i1 %is_dir, label %chk_name, label %next
chk_name:
  %fn_w = getelementptr i8, ptr %fd, i64 44
  %u = call i32 @lml_utf16_to_utf8_buf(ptr %fn_w, i32 -1, ptr %name, i32 128)
  %c0 = load i8, ptr %name, align 1
  %d1 = icmp uge i8 %c0, 48
  %d2 = icmp ule i8 %c0, 57
  %is_num = and i1 %d1, %d2
  br i1 %is_num, label %chk_k32, label %next
chk_k32:
  %p1 = call i32 @lml_str_copy(ptr %probe, i32 512, ptr @s_sdk_lib_base)
  %p2 = call i32 @lml_str_append(ptr %probe, i32 512, ptr %name)
  %p3 = call i32 @lml_str_append(ptr %probe, i32 512, ptr %um_sfx)
  %p4 = call i32 @lml_str_append(ptr %probe, i32 512, ptr @s_sdk_k32)
  %ex = call i32 @cli_file_exists(ptr %probe)
  %ok_k = icmp ne i32 %ex, 0
  br i1 %ok_k, label %cmp_best, label %next
cmp_best:
  %cmp = call i32 @lml_str_cmp(ptr %name, ptr %best)
  %gt = icmp sgt i32 %cmp, 0
  br i1 %gt, label %take_best, label %next
take_best:
  %cb = call i32 @lml_str_copy(ptr %best, i32 128, ptr %name)
  br label %next
next:
  %more = call i32 @FindNextFileW(ptr %hf, ptr %fd)
  %has_m = icmp ne i32 %more, 0
  br i1 %has_m, label %loop, label %close_f
close_f:
  %fc = call i32 @FindClose(ptr %hf)
  %b0 = load i8, ptr %best, align 1
  %found = icmp ne i8 %b0, 0
  br i1 %found, label %emit, label %ret0
emit:
  %e1 = call i32 @lml_str_copy(ptr %out_lib_dir, i32 %lib_cap, ptr @s_sdk_lib_base)
  %e2 = call i32 @lml_str_append(ptr %out_lib_dir, i32 %lib_cap, ptr %best)
  %e3 = call i32 @lml_str_append(ptr %out_lib_dir, i32 %lib_cap, ptr %um_sfx)
  br i1 %has_rc, label %find_rc, label %ret1
find_rc:
  %ha = call ptr @cli_host_arch()
  %ha_arm = call i32 @lml_str_eq(ptr %ha, ptr @s_arch_arm64)
  %use_arm_rc = icmp ne i32 %ha_arm, 0
  %rc_sfx = select i1 %use_arm_rc, ptr @s_sdk_rc_arm64, ptr @s_sdk_rc_x64
  %r1 = call i32 @lml_str_copy(ptr %out_rc_exe, i32 %rc_cap, ptr @s_sdk_bin_base)
  %r2 = call i32 @lml_str_append(ptr %out_rc_exe, i32 %rc_cap, ptr %best)
  %r3 = call i32 @lml_str_append(ptr %out_rc_exe, i32 %rc_cap, ptr %rc_sfx)
  %rc_ex = call i32 @cli_file_exists(ptr %out_rc_exe)
  %rc_ok = icmp ne i32 %rc_ex, 0
  br i1 %rc_ok, label %ret1, label %fallback_rc_x64
fallback_rc_x64:
  %rx1 = call i32 @lml_str_copy(ptr %out_rc_exe, i32 %rc_cap, ptr @s_sdk_bin_base)
  %rx2 = call i32 @lml_str_append(ptr %out_rc_exe, i32 %rc_cap, ptr %best)
  %rx3 = call i32 @lml_str_append(ptr %out_rc_exe, i32 %rc_cap, ptr @s_sdk_rc_x64)
  %rcx_ex = call i32 @cli_file_exists(ptr %out_rc_exe)
  %rcx_ok = icmp ne i32 %rcx_ex, 0
  br i1 %rcx_ok, label %ret1, label %fallback_rc
fallback_rc:
  store i8 0, ptr %out_rc_exe, align 1
  %fr = call i32 @cli_find_tool(ptr @s_rc_exe, ptr %out_rc_exe, i32 %rc_cap)
  br label %ret1
ret1:
  ret i32 1
ret0:
  ret i32 0
}
