; cli/os_win.ll -- Windows OS, filesystem, path, process runner
; (with pipe capture), LLVM / Windows SDK discovery, and mainCRTStartup entry.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; lml/core imports
declare ptr @memset(ptr, i32, i64)
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @lml_alloc_zero(i64)
declare void @lml_free(ptr)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
declare i32 @lml_path_is_absolute(ptr)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_ascii_icase(ptr, ptr)
declare i32 @lml_str_cmp(ptr, ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare i32 @lml_str_append(ptr, i32, ptr)
declare ptr @lml_utf8_to_utf16_alloc(ptr, i32)
declare i32 @lml_utf16_to_utf8_buf(ptr, i32, ptr, i32)
declare ptr @lml_utf16_to_utf8_alloc(ptr, ptr)
declare hidden i32 @lml_win_expand_path(ptr, i32, ptr, i32)
declare hidden i32 @lml_win_write_std(i32, ptr, i32)
declare hidden i32 @lml_win_cpu_count()
declare i32 @lml_fs_exe_path(ptr, i32)
declare i32 @lml_cli_env_read(ptr, ptr, i32)
declare void @cli_err(ptr)
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare ptr @lml_arch_win_triple()
declare void @lml_exit(i32)

; Shared CLI imports
declare ptr @cli_host_arch()
declare void @cli_path_norm_slashes(ptr)
declare i32 @cli_path_is_abs(ptr)
declare void @cli_path_dirname(ptr, ptr, i32)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_mkdir_p(ptr)
declare i32 @cli_write_all(i64, ptr, i32)
declare void @cli_path_basename(ptr, ptr, i32)
declare void @cli_slist_init(ptr)
declare i32 @cli_slist_push(ptr, ptr)
declare ptr @cli_slist_get(ptr, i32)
declare i32 @cli_should_skip_dir(ptr)
declare i32 @cli_split_cmdline_checked(ptr, ptr)
declare void @cli_slist_rollback(ptr, i32)
declare void @cli_temp_name(ptr)
declare i1 @cli_child_fits(ptr, ptr)
declare i32 @cli_win_quote_argv(ptr, ptr)

; Entry point implemented by cli/cli_main.ll or tests/test_all.ll
declare i32 @lml_entry()

; Win32 kernel32 imports
declare dllimport ptr @GetCommandLineW()
declare dllimport i32 @GetCurrentProcessId()
declare dllimport i32 @SetSearchPathMode(i32)
declare dllimport ptr @GetStdHandle(i32)
declare dllimport i32 @WriteFile(ptr, ptr, i32, ptr, ptr)
declare dllimport i32 @ReadFile(ptr, ptr, i32, ptr, ptr)
declare dllimport ptr @CreateFileW(ptr, i32, i32, ptr, i32, i32, ptr)
declare dllimport i32 @CloseHandle(ptr)
declare dllimport i32 @GetLastError()
declare dllimport i32 @MultiByteToWideChar(i32, i32, ptr, i32, ptr, i32)
declare dllimport i32 @WideCharToMultiByte(i32, i32, ptr, i32, ptr, i32, ptr, ptr)
declare dllimport i32 @GetFileInformationByHandle(ptr, ptr)
declare dllimport i32 @GetFileInformationByHandleEx(ptr, i32, ptr, i32)
declare dllimport i32 @SetFileInformationByHandle(ptr, i32, ptr, i32)
declare dllimport i32 @GetFileType(ptr)
declare dllimport ptr @GetModuleHandleA(ptr)
declare dllimport ptr @GetProcAddress(ptr, ptr)
declare dllimport i32 @InitializeProcThreadAttributeList(ptr, i32, i32, ptr)
declare dllimport i32 @UpdateProcThreadAttribute(ptr, i32, i64, ptr, i64, ptr, ptr)
declare dllimport void @DeleteProcThreadAttributeList(ptr)
declare dllimport i32 @DeleteFileW(ptr)
declare dllimport i32 @MoveFileExW(ptr, ptr, i32)
declare dllimport ptr @FindFirstFileW(ptr, ptr)
declare dllimport i32 @FindNextFileW(ptr, ptr)
declare dllimport i32 @FindClose(ptr)
declare dllimport i32 @GetEnvironmentVariableW(ptr, ptr, i32)
declare dllimport i32 @CreatePipe(ptr, ptr, ptr, i32)
declare dllimport i32 @SetHandleInformation(ptr, i32, i32)
declare dllimport i32 @CreateProcessW(ptr, ptr, ptr, ptr, i32, i32, ptr, ptr, ptr, ptr)
declare dllimport i32 @WaitForMultipleObjects(i32, ptr, i32, i32)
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
@s_env_path_w = private unnamed_addr constant [5 x i16] [i16 80, i16 65, i16 84, i16 72, i16 0], align 2 ; L"PATH"
@s_scoop_llvm = private unnamed_addr constant [30 x i8] c"\\scoop\\apps\\llvm\\current\\bin\\\00", align 1
@s_pf_llvm = private unnamed_addr constant [27 x i8] c"C:\\Program Files\\LLVM\\bin\\\00", align 1
@s_pf86_llvm = private unnamed_addr constant [33 x i8] c"C:\\Program Files (x86)\\LLVM\\bin\\\00", align 1
@s_vs_llvm1 = private unnamed_addr constant [79 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Community\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1
@s_vs_llvm2 = private unnamed_addr constant [80 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Enterprise\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1
@s_vs_llvm3 = private unnamed_addr constant [82 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Professional\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1
@s_vs_llvm4 = private unnamed_addr constant [80 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\BuildTools\\VC\\Tools\\Llvm\\x64\\bin\\\00", align 1
@s_vs_llvm_a1 = private unnamed_addr constant [81 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Community\\VC\\Tools\\Llvm\\ARM64\\bin\\\00", align 1
@s_vs_llvm_a2 = private unnamed_addr constant [82 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Enterprise\\VC\\Tools\\Llvm\\ARM64\\bin\\\00", align 1
@s_vs_llvm_a3 = private unnamed_addr constant [84 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\Professional\\VC\\Tools\\Llvm\\ARM64\\bin\\\00", align 1
@s_vs_llvm_a4 = private unnamed_addr constant [82 x i8] c"C:\\Program Files\\Microsoft Visual Studio\\2022\\BuildTools\\VC\\Tools\\Llvm\\ARM64\\bin\\\00", align 1

@s_sdk_override = private unnamed_addr constant [15 x i8] c"LML_WINSDK_DIR\00"
@s_sdk_env = private unnamed_addr constant [14 x i8] c"WindowsSdkDir\00"
@s_pf32 = private unnamed_addr constant [18 x i8] c"ProgramFiles(x86)\00"
@s_kits = private unnamed_addr constant [17 x i8] c"\5CWindows Kits\5C10\00"
@s_sdk_lib = private unnamed_addr constant [6 x i8] c"\5CLib\5C\00"
@s_sdk_bin = private unnamed_addr constant [6 x i8] c"\5Cbin\5C\00"
@s_sdk_star = private unnamed_addr constant [2 x i8] c"*\00"
@s_k32_dll = private unnamed_addr constant [13 x i8] c"kernel32.dll\00"
@s_reg_get = private unnamed_addr constant [13 x i8] c"RegGetValueW\00"
@s_kits_key = private unnamed_addr constant [48 x i16] [i16 83, i16 79, i16 70, i16 84, i16 87, i16 65, i16 82, i16 69, i16 92, i16 77, i16 105, i16 99, i16 114, i16 111, i16 115, i16 111, i16 102, i16 116, i16 92, i16 87, i16 105, i16 110, i16 100, i16 111, i16 119, i16 115, i16 32, i16 75, i16 105, i16 116, i16 115, i16 92, i16 73, i16 110, i16 115, i16 116, i16 97, i16 108, i16 108, i16 101, i16 100, i16 32, i16 82, i16 111, i16 111, i16 116, i16 115, i16 0]
@s_kits_root = private unnamed_addr constant [11 x i16] [i16 75, i16 105, i16 116, i16 115, i16 82, i16 111, i16 111, i16 116, i16 49, i16 48, i16 0]
@s_sdk_um_x64 = private unnamed_addr constant [8 x i8] c"\\um\\x64\00", align 1
@s_sdk_um_arm64 = private unnamed_addr constant [10 x i8] c"\\um\\arm64\00", align 1
@s_sdk_k32 = private unnamed_addr constant [14 x i8] c"\\kernel32.lib\00", align 1
@s_sdk_rc_x64 = private unnamed_addr constant [12 x i8] c"\\x64\\rc.exe\00", align 1
@s_sdk_rc_arm64 = private unnamed_addr constant [14 x i8] c"\\arm64\\rc.exe\00", align 1
@s_rc_exe = private unnamed_addr constant [7 x i8] c"rc.exe\00", align 1

; ============================================================================
; Entry Point & Host Identity
; ============================================================================

define dso_local void @mainCRTStartup() nounwind {
entry:
  ; BASE_SEARCH_PATH_ENABLE_SAFE_SEARCHMODE (1) | BASE_SEARCH_PATH_PERMANENT (0x8000) = 32769
  %spm = call i32 @SetSearchPathMode(i32 32769)
  call void @win_drop_previous()
  %rc = call i32 @lml_entry()
  call void @lml_exit(i32 %rc)
  unreachable
}

define dso_local ptr @cli_host_os() nounwind memory(none) {
entry:
  ret ptr @s_host_os
}

define dso_local ptr @cli_host_triple() nounwind {
entry:
  %r = call ptr @lml_arch_win_triple()
  ret ptr %r
}

define dso_local i8 @cli_path_sep() nounwind memory(none) {
entry:
  ret i8 92
}

define dso_local i32 @cli_is_case_insensitive_fs() nounwind memory(none) {
entry:
  ret i32 1
}

; ============================================================================
; Process Arguments, Environment, Home & CWD
; ============================================================================

define dso_local i32 @cli_get_args_checked(ptr %out_list) nounwind {
entry:
  %wcmd = call ptr @GetCommandLineW()
  %u8 = call ptr @lml_utf16_to_utf8_alloc(ptr %wcmd, ptr null)
  %valid = icmp ne ptr %u8, null
  br i1 %valid, label %split, label %fail
fail:
  call void @cli_slist_init(ptr %out_list)
  ret i32 0
split:
  %ok = call i32 @cli_split_cmdline_checked(ptr %u8, ptr %out_list)
  call void @lml_free(ptr %u8)
  ret i32 %ok
}

define dso_local i32 @cli_get_pid() nounwind {
entry:
  %p = call i32 @GetCurrentProcessId()
  ret i32 %p
}

define dso_local i32 @cli_get_home(ptr %out_u8, i32 %cap) nounwind {
entry:
  %r = call i32 @cli_get_env(ptr @s_env_userprofile, ptr %out_u8, i32 %cap)
  ret i32 %r
}

define dso_local i32 @cli_get_env(ptr %name_u8, ptr %out_u8, i32 %cap) nounwind {
entry:
  %n = call i32 @lml_cli_env_read(ptr %name_u8, ptr %out_u8, i32 %cap)
  %fits = icmp slt i32 %n, %cap
  %nonempty = icmp sgt i32 %n, 0
  %ok = and i1 %fits, %nonempty
  br i1 %ok, label %done, label %fail
done:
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

; lml/fs accepts general UTF-8 paths. Preserve the CLI's strict conversion
; and 1024 UTF-16 unit limit (including NUL) before each lookup.
define hidden i1 @cli_native_path_ok(ptr %path) nounwind {
entry:
  %units = call i32 @MultiByteToWideChar(i32 65001, i32 8, ptr %path, i32 -1, ptr null, i32 0)
  %length = sub i32 %units, 1
  %valid = icmp ult i32 %length, 1024
  ret i1 %valid
}

; ============================================================================
; File & Directory Operations
; ============================================================================

; Preserve short Win32 paths and UTF-8 validation. Only long paths need the
; absolute extended namespace; the original path remains the diagnostic name.
define internal i32 @win_path(ptr %path, ptr %out, i32 %cap) nounwind {
entry:
  %buf = alloca [1056 x i16], align 2
  %n = call i32 @MultiByteToWideChar(i32 65001, i32 8, ptr %path, i32 -1, ptr %out, i32 %cap)
  %long = icmp ugt i32 %n, 240
  br i1 %long, label %expand, label %short
short:
  ret i32 %n
expand:
  %size = zext i32 %n to i64
  %bytes = shl i64 %size, 1
  %cp = call ptr @memcpy(ptr %buf, ptr %out, i64 %bytes)
  %converted = call i32 @lml_win_expand_path(ptr %buf, i32 %n, ptr %out, i32 %cap)
  ret i32 %converted
}

; Open the final component itself unless the caller requests target metadata.
define internal ptr @win_open(ptr %path, i32 %access, i32 %flags) nounwind {
entry:
  %wide = alloca [1024 x i16], align 2
  %n = call i32 @win_path(ptr %path, ptr %wide, i32 1024)
  %ok = icmp sgt i32 %n, 0
  br i1 %ok, label %open, label %fail
open:
  %h = call ptr @CreateFileW(ptr %wide, i32 %access, i32 7, ptr null, i32 3, i32 %flags, ptr null)
  ret ptr %h
fail:
  ret ptr inttoptr (i64 -1 to ptr)
}

; Identify the application by volume serial + file index, not spelling or case.
define internal i1 @win_file_info(ptr %path, ptr %info) nounwind {
entry:
  %h = call ptr @win_open(ptr %path, i32 0, i32 0)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %fail, label %query
query:
  %r = call i32 @GetFileInformationByHandle(ptr %h, ptr %info)
  %closed = call i32 @CloseHandle(ptr %h)
  %ok = icmp ne i32 %r, 0
  ret i1 %ok
fail:
  ret i1 false
}

define hidden i1 @cli_running_file(ptr %path) nounwind {
entry:
  %exe = alloca [1024 x i8], align 1
  %a = alloca [52 x i8], align 4
  %b = alloca [52 x i8], align 4
  %exists = call i1 @win_file_info(ptr %path, ptr %a)
  br i1 %exists, label %self, label %fail
self:
  %read = call i32 @lml_fs_exe_path(ptr %exe, i32 1024)
  %ok = icmp sgt i32 %read, 0
  br i1 %ok, label %open, label %fail
open:
  %current = call i1 @win_file_info(ptr %exe, ptr %b)
  br i1 %current, label %compare, label %fail
compare:
  %vol_a = getelementptr i8, ptr %a, i64 28
  %vol_b = getelementptr i8, ptr %b, i64 28
  %va = load i32, ptr %vol_a, align 4
  %vb = load i32, ptr %vol_b, align 4
  %volume = icmp eq i32 %va, %vb
  %id_a = getelementptr i8, ptr %a, i64 44
  %id_b = getelementptr i8, ptr %b, i64 44
  %ia = load i64, ptr %id_a, align 4
  %ib = load i64, ptr %id_b, align 4
  %index = icmp eq i64 %ia, %ib
  %same = and i1 %volume, %index
  ret i1 %same
fail:
  ret i1 false
}

@s_previous = private unnamed_addr constant [14 x i8] c".lml-previous\00"
@s_marker = private unnamed_addr constant [13 x i8] c":lml-rebuild\00"

; A running Windows image cannot be unlinked. Only a self-rebuild may
; mark the exact, exclusively reserved sibling. Store its identity on the
; file itself so replacing/renaming an unrelated file cannot inherit it.
define hidden i1 @cli_mark_previous(ptr %old) nounwind {
entry:
  %path = alloca [1056 x i8], align 1
  %info = alloca [52 x i8], align 4
  %written = alloca i32, align 4
  %w = alloca [1056 x i16], align 2
  %ok = call i1 @win_file_info(ptr %old, ptr %info)
  br i1 %ok, label %open, label %fail
open:
  %copy = call i32 @lml_str_copy(ptr %path, i32 1056, ptr %old)
  %suffix = call i32 @lml_str_append(ptr %path, i32 1056, ptr @s_marker)
  %n = call i32 @win_path(ptr %path, ptr %w, i32 1056)
  %valid = icmp ne i32 %n, 0
  br i1 %valid, label %create, label %fail
create:
  ; CREATE_NEW on the stream. Never replace a user file or another marker.
  %h = call ptr @CreateFileW(ptr %w, i32 1073741824, i32 7, ptr null, i32 1, i32 2097152, ptr null)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %fail, label %save
save:
  %index = getelementptr i8, ptr %info, i64 44
  %r = call i32 @WriteFile(ptr %h, ptr %index, i32 8, ptr %written, ptr null)
  %closed = call i32 @CloseHandle(ptr %h)
  %bytes = load i32, ptr %written, align 4
  %all = icmp eq i32 %bytes, 8
  %saved = icmp ne i32 %r, 0
  %done = and i1 %all, %saved
  ret i1 %done
fail:
  ret i1 false
}

; An unsupported stream, failed swap, missing marker, foreign identity or
; still-running image is left untouched. No globbing or paths from disk.
define internal void @win_drop_previous() nounwind {
entry:
  %path = alloca [1056 x i8], align 1
  %info = alloca [52 x i8], align 4
  %n = alloca i32, align 4
  %id = alloca i64, align 8
  %got = call i32 @lml_fs_exe_path(ptr %path, i32 1024)
  %found = icmp eq i32 %got, 1
  br i1 %found, label %open, label %done
open:
  %prev = call i32 @lml_str_append(ptr %path, i32 1056, ptr @s_previous)
  %fits = icmp ult i32 %prev, 1024
  br i1 %fits, label %pin, label %done
pin:
  %h = call ptr @win_open(ptr %path, i32 65664, i32 2097152) ; DELETE | READ_ATTRIBUTES, OPEN_REPARSE_POINT
  %absent = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %absent, label %done, label %check
check:
  %r = call i32 @GetFileInformationByHandle(ptr %h, ptr %info)
  %queried = icmp ne i32 %r, 0
  br i1 %queried, label %kind, label %close
kind:
  %attr = load i32, ptr %info, align 4
  %bits = and i32 %attr, 1040
  %plain = icmp eq i32 %bits, 0
  br i1 %plain, label %stream, label %close
stream:
  %suffix = call i32 @lml_str_append(ptr %path, i32 1056, ptr @s_marker)
  %in = call ptr @win_open(ptr %path, i32 -2147483648, i32 2097152)
  %invalid = icmp eq ptr %in, inttoptr (i64 -1 to ptr)
  br i1 %invalid, label %close, label %read
read:
  %read_ok = call i32 @ReadFile(ptr %in, ptr %id, i32 8, ptr %n, ptr null)
  %c = call i32 @CloseHandle(ptr %in)
  %bytes = load i32, ptr %n, align 4
  %all = icmp eq i32 %bytes, 8
  %success = icmp ne i32 %read_ok, 0
  %good = and i1 %all, %success
  br i1 %good, label %compare, label %close
compare:
  %index = getelementptr i8, ptr %info, i64 44
  %actual = load i64, ptr %index, align 4
  %saved = load i64, ptr %id, align 8
  %match = icmp eq i64 %actual, %saved
  br i1 %match, label %dispose, label %close
dispose:
  store i32 1, ptr %n, align 4
  %delete = call i32 @SetFileInformationByHandle(ptr %h, i32 4, ptr %n, i32 4)
  br label %close
close:
  %closed = call i32 @CloseHandle(ptr %h)
  br label %done
done:
  ret void
}

define dso_local i32 @cli_dir_is_case_insensitive(ptr %dir) nounwind {
entry:
  %flags = alloca i32
  %h = call ptr @win_open(ptr %dir, i32 128, i32 33554432)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %fail, label %query
query:
  ; FileCaseSensitiveInfo. Unknown policy requires exact matches.
  %rc = call i32 @GetFileInformationByHandleEx(ptr %h, i32 23, ptr %flags, i32 4)
  %close = call i32 @CloseHandle(ptr %h)
  %known = icmp ne i32 %rc, 0
  br i1 %known, label %read, label %fail
read:
  %f = load i32, ptr %flags
  %bit = and i32 %f, 1
  %r = xor i32 %bit, 1
  ret i32 %r
fail:
  ret i32 0
}

define dso_local i32 @cli_path_kind_nofollow(ptr %p) nounwind {
entry:
  %buf = alloca [1024 x i8], align 1
  %info = alloca [52 x i8], align 4
  %n = call i32 @lml_str_len(ptr %p)
  %fits = icmp ult i32 %n, 1024
  br i1 %fits, label %open, label %fail
open:
  %cp = call i32 @lml_str_copy(ptr %buf, i32 1024, ptr %p)
  call void @cli_path_norm_slashes(ptr %buf)
  ; FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS
  %h = call ptr @win_open(ptr %buf, i32 0, i32 35651584)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %error, label %type
error:
  %e = call i32 @GetLastError()
  switch i32 %e, label %fail [
    i32 2, label %absent
    i32 3, label %absent
    i32 267, label %absent
  ]
type:
  %t = call i32 @GetFileType(ptr %h)
  %disk = icmp eq i32 %t, 1
  br i1 %disk, label %stat, label %special
special:
  %cs = call i32 @CloseHandle(ptr %h)
  %unknown = icmp eq i32 %t, 0
  %kind = select i1 %unknown, i32 -1, i32 4
  ret i32 %kind
stat:
  %rc = call i32 @GetFileInformationByHandle(ptr %h, ptr %info)
  %close = call i32 @CloseHandle(ptr %h)
  %ok = icmp ne i32 %rc, 0
  br i1 %ok, label %classify, label %fail
classify:
  %attr = load i32, ptr %info
  %rp = and i32 %attr, 1024
  %db = and i32 %attr, 16
  %link = icmp ne i32 %rp, 0
  %dir = icmp ne i32 %db, 0
  %plain = select i1 %dir, i32 2, i32 1
  %r = select i1 %link, i32 3, i32 %plain
  ret i32 %r
absent:
  ret i32 0
fail:
  ret i32 -1
}

; Returns 64-bit FILETIME last-write timestamp, or 0 if file does not exist.
define dso_local i64 @cli_file_mtime(ptr %path_u8) nounwind {
entry:
  %fad = alloca [52 x i8], align 4
  %h = call ptr @win_open(ptr %path_u8, i32 0, i32 33554432)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %ret0, label %query
query:
  %ok = call i32 @GetFileInformationByHandle(ptr %h, ptr %fad)
  %closed = call i32 @CloseHandle(ptr %h)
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

define dso_local i64 @cli_file_size(ptr %path_u8) nounwind {
entry:
  %fad = alloca [52 x i8], align 4
  %h = call ptr @win_open(ptr %path_u8, i32 0, i32 33554432)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %ret0, label %query
query:
  %ok = call i32 @GetFileInformationByHandle(ptr %h, ptr %fad)
  %closed = call i32 @CloseHandle(ptr %h)
  %is_ok = icmp ne i32 %ok, 0
  br i1 %is_ok, label %load_sz, label %ret0
load_sz:
  %ph = getelementptr i8, ptr %fad, i64 32
  %pl = getelementptr i8, ptr %fad, i64 36
  %hi = load i32, ptr %ph, align 4
  %lo = load i32, ptr %pl, align 4
  %hi64 = zext i32 %hi to i64
  %lo64 = zext i32 %lo to i64
  %hish = shl i64 %hi64, 32
  %sz64 = or i64 %hish, %lo64
  ret i64 %sz64
ret0:
  ret i64 0
}

define dso_local i32 @cli_out_n_checked(ptr %buf, i32 %len) nounwind {
entry:
  %ok = call i32 @lml_win_write_std(i32 -11, ptr %buf, i32 %len)
  ret i32 %ok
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
  %tmp = alloca [1056 x i8], align 1
  %pw = alloca [1056 x i16], align 2
  %dest = alloca [1024 x i16], align 2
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
  %slash = icmp eq i8 %c, 47
  %bs = icmp eq i8 %c, 92
  %colon = icmp eq i8 %c, 58
  %drive = icmp eq i32 %i, 2
  %prefix = and i1 %drive, %colon
  %sep = or i1 %slash, %bs
  %boundary = or i1 %prefix, %sep
  br i1 %boundary, label %leaf, label %scan
leaf:
  %empty = icmp eq i32 %i, %n
  %base = getelementptr i8, ptr %path, i32 %i
  br i1 %empty, label %fail, label %parent
parent:
  %prefix_len = zext i32 %i to i64
  %cp = call ptr @memcpy(ptr %tmp, ptr %path, i64 %prefix_len)
  %suffix = getelementptr i8, ptr %tmp, i64 %prefix_len
  %wc = call i32 @win_path(ptr %path, ptr %dest, i32 1024)
  %ready = icmp sgt i32 %wc, 0
  br i1 %ready, label %choose, label %fail
choose:
  br i1 %exclusive, label %create, label %temporary
temporary:
  %attempt = phi i32 [ 0, %choose ], [ %next, %retry ]
  call void @cli_temp_name(ptr %suffix)
  %same = call i32 @lml_str_eq_ascii_icase(ptr %base, ptr %suffix)
  %conflict = icmp ne i32 %same, 0
  br i1 %conflict, label %retry, label %create
create:
  %tries = phi i32 [ 0, %choose ], [ %attempt, %temporary ]
  %name = phi ptr [ %path, %choose ], [ %tmp, %temporary ]
  %w = call i32 @win_path(ptr %name, ptr %pw, i32 1056)
  %converted = icmp sgt i32 %w, 0
  br i1 %converted, label %open, label %failed
open:
  ; CREATE_NEW | FILE_FLAG_OPEN_REPARSE_POINT
  %h = call ptr @CreateFileW(ptr %pw, i32 1073741824, i32 0, ptr null, i32 1, i32 2097280, ptr null)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %error, label %write
error:
  %errno = call i32 @GetLastError()
  %collision = icmp eq i32 %errno, 80
  %staging = xor i1 %exclusive, true
  %again = and i1 %collision, %staging
  br i1 %again, label %retry, label %diagnose
diagnose:
  br i1 %collision, label %failed, label %report
report:
  call void @win_report(ptr @m_file, ptr %name, i32 %errno)
  br label %failed
retry:
  %count = phi i32 [ %attempt, %temporary ], [ %tries, %error ]
  %next = add i32 %count, 1
  %more = icmp ult i32 %next, 64
  br i1 %more, label %temporary, label %failed
write:
  %write_fd = ptrtoint ptr %h to i64
  %written = call i32 @cli_write_all(i64 %write_fd, ptr %data, i32 %len)
  %rc = call i32 @CloseHandle(ptr %h)
  %closed = icmp ne i32 %rc, 0
  %full = icmp ne i32 %written, 0
  %ok = and i1 %full, %closed
  br i1 %ok, label %publish, label %cleanup
publish:
  br i1 %exclusive, label %success, label %rename
rename:
  %mv = call i32 @MoveFileExW(ptr %pw, ptr %dest, i32 1)
  %moved = icmp ne i32 %mv, 0
  br i1 %moved, label %success, label %cleanup
cleanup:
  %removed = call i32 @DeleteFileW(ptr %pw)
  br label %failed
failed:
  br label %finish
success:
  br label %finish
finish:
  %result = phi i32 [ 0, %failed ], [ 1, %success ]
  ret i32 %result
fail:
  ret i32 0
}

define dso_local i32 @cli_delete_file(ptr %path_u8) nounwind {
entry:
  %r = call i32 @win_remove_path(ptr %path_u8, i1 false, i1 false)
  ret i32 %r
}

; No replacement: used for both directories and staged executable files.
define dso_local i32 @cli_move_dir_atomic(ptr %src_u8, ptr %dst_u8) nounwind {
entry:
  %sw = alloca [1024 x i16], align 2
  %dw = alloca [1024 x i16], align 2
  %sw_len = call i32 @win_path(ptr %src_u8, ptr %sw, i32 1024)
  %dw_len = call i32 @win_path(ptr %dst_u8, ptr %dw, i32 1024)
  %from = icmp ne i32 %sw_len, 0
  %to = icmp ne i32 %dw_len, 0
  %valid = and i1 %from, %to
  br i1 %valid, label %move, label %fail
fail:
  ret i32 0
move:
  %r = call i32 @MoveFileExW(ptr %sw, ptr %dw, i32 0)
  %ok = icmp ne i32 %r, 0
  %res = zext i1 %ok to i32
  ret i32 %res
}

@ntdll = private constant [10 x i8] c"ntdll.dll\00"
@nt_open = private constant [11 x i8] c"NtOpenFile\00"

; Resolve the native handle-relative open through kernel32. No ntdll
; import library is required. All supported Windows targets are 64-bit.
%UnicodeString = type { i16, i16, ptr }
%ObjectAttributes = type { i32, ptr, ptr, i32, ptr, ptr }

define internal i1 @win_plain_handle(ptr %h, i1 %dir) nounwind {
entry:
  %info = alloca [52 x i8], align 4
  %rc = call i32 @GetFileInformationByHandle(ptr %h, ptr %info)
  %valid = icmp ne i32 %rc, 0
  br i1 %valid, label %check, label %fail
check:
  %attrs = load i32, ptr %info
  %bits = and i32 %attrs, 1040 ; DIRECTORY | REPARSE_POINT
  %expected = select i1 %dir, i32 16, i32 0
  %safe = icmp eq i32 %bits, %expected
  ret i1 %safe
fail:
  ret i1 false
}

define internal i32 @win_remove_path(ptr %path, i1 %dir, i1 %relative) nounwind {
entry:
  %buf = alloca [1024 x i8], align 1
  %parent = alloca [1024 x i8], align 1
  %name = alloca [1024 x i8], align 1
  %wide = alloca [1024 x i16], align 2
  %len = call i32 @lml_str_len(ptr %path)
  %bound = sub i32 %len, 1
  %fits = icmp ult i32 %bound, 1023
  br i1 %fits, label %resolve, label %fail
resolve:
  br i1 %relative, label %leaf, label %split
split:
  %cp = call i32 @lml_str_copy(ptr %buf, i32 1024, ptr %path)
  call void @cli_path_norm_slashes(ptr %buf)
  call void @cli_path_dirname(ptr %buf, ptr %parent, i32 1024)
  call void @cli_path_basename(ptr %buf, ptr %name, i32 1024)
  ; Refuse a UNC share root (its parent has no share).
  %abs = call i32 @cli_path_is_abs(ptr %buf)
  %par_abs = call i32 @cli_path_is_abs(ptr %parent)
  %root = icmp ugt i32 %abs, %par_abs
  br i1 %root, label %fail, label %leaf
leaf:
  %base = phi ptr [ %path, %resolve ], [ %name, %split ]
  %where = phi ptr [ @s_dot, %resolve ], [ %parent, %split ]
  %sep = call i32 @cli_has_win_path_sep(ptr %base)
  %single = icmp eq i32 %sep, 0
  %n = call i32 @lml_str_len(ptr %base)
  %nonempty = icmp ne i32 %n, 0
  %one = and i1 %single, %nonempty
  br i1 %one, label %check, label %fail
check:
  %i = sub i32 %n, 1
  %p = getelementptr i8, ptr %base, i32 %i
  %c = load i8, ptr %p
  %dot = icmp eq i8 %c, 46
  %space = icmp eq i8 %c, 32
  %unsafe = or i1 %dot, %space
  br i1 %unsafe, label %fail, label %convert
convert:
  %units = call i32 @MultiByteToWideChar(i32 65001, i32 8, ptr %base, i32 %n, ptr %wide, i32 1024)
  %bytes = shl i32 %units, 1
  %ok = icmp sgt i32 %units, 0
  %module = call ptr @GetModuleHandleA(ptr @ntdll)
  %loaded = icmp ne ptr %module, null
  %ready = and i1 %ok, %loaded
  br i1 %ready, label %lookup, label %fail
lookup:
  %open = call ptr @GetProcAddress(ptr %module, ptr @nt_open)
  %found = icmp ne ptr %open, null
  br i1 %found, label %pin, label %fail
pin:
  ; OPEN_REPARSE_POINT | BACKUP_SEMANTICS. Pin "." directly for clean.
  %h = call ptr @win_open(ptr %where, i32 160, i32 35651584)
  %bad = icmp eq ptr %h, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %fail, label %verify
verify:
  %plain = call i1 @win_plain_handle(ptr %h, i1 true)
  br i1 %plain, label %remove, label %close
remove:
  %deleted = call i1 @cli_remove_dir_recursive_depth(ptr %open, ptr %h, ptr %wide, i32 %bytes, i1 %dir, i32 0)
  br label %close
close:
  %success = phi i1 [ false, %verify ], [ %deleted, %remove ]
  %closed = call i32 @CloseHandle(ptr %h)
  %result = zext i1 %success to i32
  ret i32 %result
fail:
  ret i32 0
}

; NtOpenFile consumes one counted UTF-16 name relative to the live parent.
; Never reopen a checked child by path, including for final disposition.
define internal i1 @cli_remove_dir_recursive_depth(ptr %open, ptr %parent, ptr %name, i32 %bytes, i1 %dir, i32 %depth) nounwind {
entry:
  %oa = alloca %ObjectAttributes, align 8
  %str = alloca %UnicodeString, align 8
  %iosb = alloca [16 x i8], align 8
  %handle = alloca ptr
  %flags = alloca i32
  %deep = icmp uge i32 %depth, 64
  %limit = and i1 %deep, %dir
  br i1 %limit, label %fail, label %prepare
prepare:
  %size = trunc i32 %bytes to i16
  %max = getelementptr %UnicodeString, ptr %str, i32 0, i32 1
  %data = getelementptr %UnicodeString, ptr %str, i32 0, i32 2
  store i16 %size, ptr %str
  store i16 %size, ptr %max
  store ptr %name, ptr %data
  store %ObjectAttributes zeroinitializer, ptr %oa
  store i32 48, ptr %oa
  %root = getelementptr %ObjectAttributes, ptr %oa, i32 0, i32 1
  %obj = getelementptr %ObjectAttributes, ptr %oa, i32 0, i32 2
  store ptr %parent, ptr %root
  store ptr %str, ptr %obj
  ; DELETE | SYNCHRONIZE | READ_ATTRIBUTES, plus LIST_DIRECTORY for dirs.
  ; OPEN_REPARSE_POINT | SYNCHRONOUS_IO_NONALERT | DIRECTORY/NON_DIRECTORY.
  %access = select i1 %dir, i32 1114241, i32 1114240
  %options = select i1 %dir, i32 2097185, i32 2097248
  %status = call i32 %open(ptr %handle, i32 %access, ptr %oa, ptr %iosb, i32 3, i32 %options)
  %success = icmp eq i32 %status, 0
  br i1 %success, label %verify, label %fail
verify:
  %h = load ptr, ptr %handle
  %plain = call i1 @win_plain_handle(ptr %h, i1 %dir)
  br i1 %plain, label %route, label %close
route:
  br i1 %dir, label %walk, label %dispose
walk:
  %next = add i32 %depth, 1
  %empty = call i1 @win_empty_dir(ptr %open, ptr %h, i32 %next)
  br i1 %empty, label %dispose, label %close
dispose:
  ; FileDispositionInfoEx, DELETE | IGNORE_READONLY_ATTRIBUTE.
  store i32 17, ptr %flags
  %ex = call i32 @SetFileInformationByHandle(ptr %h, i32 21, ptr %flags, i32 4)
  %removed = icmp ne i32 %ex, 0
  br i1 %removed, label %close, label %fallback
fallback:
  store i32 1, ptr %flags
  %rc = call i32 @SetFileInformationByHandle(ptr %h, i32 4, ptr %flags, i32 4)
  %ok = icmp ne i32 %rc, 0
  br label %close
close:
  %result = phi i1 [ false, %verify ], [ false, %walk ], [ true, %dispose ], [ %ok, %fallback ]
  %c = call i32 @CloseHandle(ptr %h)
  %closed = icmp ne i32 %c, 0
  %r = and i1 %result, %closed
  ret i1 %r
fail:
  ret i1 false
}

define internal i1 @win_empty_dir(ptr %open, ptr %h, i32 %depth) nounwind {
entry:
  %buf = alloca [4096 x i8], align 8
  br label %read
read:
  ; FileFullDirectoryInfo records carry a byte length, no terminator.
  %rc = call i32 @GetFileInformationByHandleEx(ptr %h, i32 14, ptr %buf, i32 4096)
  %more = icmp ne i32 %rc, 0
  br i1 %more, label %record, label %end
record:
  %ent = phi ptr [ %buf, %read ], [ %next, %advance ]
  %offset = load i32, ptr %ent
  %ap = getelementptr i8, ptr %ent, i64 56
  %lp = getelementptr i8, ptr %ent, i64 60
  %name = getelementptr i8, ptr %ent, i64 68
  %attr = load i32, ptr %ap
  %bytes = load i32, ptr %lp
  %first = load i16, ptr %name
  %dot = icmp eq i16 %first, 46
  br i1 %dot, label %dots, label %check
dots:
  switch i32 %bytes, label %check [
    i32 2, label %advance
    i32 4, label %second
  ]
second:
  %p = getelementptr i16, ptr %name, i64 1
  %ch = load i16, ptr %p
  %dd = icmp eq i16 %ch, 46
  br i1 %dd, label %advance, label %check
check:
  %rp = and i32 %attr, 1024
  %link = icmp ne i32 %rp, 0
  br i1 %link, label %fail, label %remove
remove:
  %bit = and i32 %attr, 16
  %dir = icmp ne i32 %bit, 0
  %ok = call i1 @cli_remove_dir_recursive_depth(ptr %open, ptr %h, ptr %name, i32 %bytes, i1 %dir, i32 %depth)
  br i1 %ok, label %advance, label %fail
advance:
  %next = getelementptr i8, ptr %ent, i32 %offset
  %last = icmp eq i32 %offset, 0
  br i1 %last, label %read, label %record
end:
  %e = call i32 @GetLastError()
  %eof = icmp eq i32 %e, 18
  ret i1 %eof
fail:
  ret i1 false
}

define dso_local i32 @cli_remove_dir_recursive(ptr %dir_u8) nounwind {
entry:
  %r = call i32 @win_remove_path(ptr %dir_u8, i1 true, i1 false)
  ret i32 %r
}

define dso_local i32 @cli_remove_rel_dir_in_cwd(ptr %rel_name) nounwind {
entry:
  %r = call i32 @win_remove_path(ptr %rel_name, i1 true, i1 true)
  ret i32 %r
}

define internal i1 @cli_scan_files_ext_depth(ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist, i32 %depth) nounwind {
entry:
  %pat = alloca [1024 x i8], align 1
  %pw = alloca [1024 x i16], align 2
  %fd = alloca [592 x i8], align 4
  %name = alloca [784 x i8], align 1
  %child = alloca [1024 x i8], align 1
  %too_deep = icmp sge i32 %depth, 64
  br i1 %too_deep, label %fail, label %start
start:
  %len = call i32 @lml_str_len(ptr %dir_u8)
  %room = icmp ule i32 %len, 1021
  br i1 %room, label %pattern, label %fail
pattern:
  %c1 = call i32 @lml_str_copy(ptr %pat, i32 1024, ptr %dir_u8)
  %c2 = call i32 @lml_str_append(ptr %pat, i32 1024, ptr @s_star)
  %w1 = call i32 @win_path(ptr %pat, ptr %pw, i32 1024)
  %converted = icmp sgt i32 %w1, 0
  br i1 %converted, label %find, label %fail
find:
  %hf = call ptr @FindFirstFileW(ptr %pw, ptr %fd)
  %bad = icmp eq ptr %hf, inttoptr (i64 -1 to ptr)
  br i1 %bad, label %fail, label %loop
loop:
  %fn_w = getelementptr i8, ptr %fd, i64 44
  %u8n = call i32 @WideCharToMultiByte(i32 65001, i32 128, ptr %fn_w, i32 -1, ptr %name, i32 784, ptr null, ptr null)
  %valid = icmp sgt i32 %u8n, 0
  br i1 %valid, label %skip_dot, label %abort
skip_dot:
  %d1 = call i32 @lml_str_eq(ptr %name, ptr @s_dot)
  %d2 = call i32 @lml_str_eq(ptr %name, ptr @s_dotdot)
  %skip = or i32 %d1, %d2
  %is_sk = icmp ne i32 %skip, 0
  br i1 %is_sk, label %next, label %proc
proc:
  %fits = call i1 @cli_child_fits(ptr %dir_u8, ptr %name)
  br i1 %fits, label %join, label %abort
join:
  %j1 = call i32 @lml_str_copy(ptr %child, i32 1024, ptr %dir_u8)
  %j2 = call i32 @lml_str_append(ptr %child, i32 1024, ptr @s_bs)
  %j3 = call i32 @lml_str_append(ptr %child, i32 1024, ptr %name)
  %attr = load i32, ptr %fd, align 4
  %dbit = and i32 %attr, 16
  %rbit = and i32 %attr, 1024
  %is_dir = icmp ne i32 %dbit, 0
  %is_rep = icmp ne i32 %rbit, 0
  br i1 %is_dir, label %on_dir, label %on_file
on_dir:
  ; Never follow directory reparse points / junctions / symlinks
  br i1 %is_rep, label %next, label %chk_rec
chk_rec:
  %do_rec = icmp ne i32 %recursive, 0
  br i1 %do_rec, label %chk_skip, label %next
chk_skip:
  %skd = call i32 @cli_should_skip_dir(ptr %name)
  %is_skd = icmp ne i32 %skd, 0
  br i1 %is_skd, label %next, label %rec_call
rec_call:
  %depth1 = add i32 %depth, 1
  %sub = call i1 @cli_scan_files_ext_depth(ptr %child, ptr %ext_u8, i32 1, ptr %out_slist, i32 %depth1)
  br i1 %sub, label %next, label %abort
on_file:
  %ew = call i32 @lml_str_ends_with(ptr %name, ptr %ext_u8)
  %match = icmp ne i32 %ew, 0
  br i1 %match, label %push_f, label %next
push_f:
  %ps = call i32 @cli_slist_push(ptr %out_slist, ptr %child)
  %pushed = icmp ne i32 %ps, 0
  br i1 %pushed, label %next, label %abort
next:
  %more = call i32 @FindNextFileW(ptr %hf, ptr %fd)
  %has_m = icmp ne i32 %more, 0
  br i1 %has_m, label %loop, label %close_f
close_f:
  %e = call i32 @GetLastError()
  %eof = icmp eq i32 %e, 18 ; ERROR_NO_MORE_FILES
  %fc = call i32 @FindClose(ptr %hf)
  %closed = icmp ne i32 %fc, 0
  %ok = and i1 %closed, %eof
  ret i1 %ok
abort:
  %drop = call i32 @FindClose(ptr %hf)
  br label %fail
fail:
  ret i1 false
}

define dso_local i32 @cli_scan_files_ext_checked(ptr %dir, ptr %ext, i32 %recursive, ptr %out_list) nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %out_list, i64 0, i32 1
  %start = load i32, ptr %lp
  %ok = call i1 @cli_scan_files_ext_depth(ptr %dir, ptr %ext, i32 %recursive, ptr %out_list, i32 0)
  br i1 %ok, label %done, label %fail
fail:
  call void @cli_slist_rollback(ptr %out_list, i32 %start)
  ret i32 0
done:
  ret i32 1
}

; ============================================================================
; Process Runner (CreateProcessW + proper Win32 argv quoting + pipe capture)
; ============================================================================

define dso_local i32 @cli_run_argv(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code) nounwind {
entry:
  %r = call i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 false, ptr null)
  ret i32 %r
}

define dso_local i32 @cli_run_argv_stdout(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit) nounwind {
entry:
  %valid = icmp ne ptr %out_stdout, null
  br i1 %valid, label %run, label %fail
run:
  %r = call i32 @run_child(ptr %argv, ptr %cwd, ptr %out_stdout, ptr %out_exit, i1 true, ptr null)
  ret i32 %r
fail:
  ret i32 0
}

@nul_w = private constant [4 x i16] [i16 78, i16 85, i16 76, i16 0]
declare dllimport ptr @GetCurrentProcess()
declare dllimport i32 @DuplicateHandle(ptr, ptr, ptr, ptr, i32, i32, i32)

; Inherit only the pipe writer, a private copy of stdin and (for
; stdout-only capture) NUL. Never change the parent's standard handles.
define internal i32 @spawn_capture(ptr %exe, ptr %cmd, ptr %cwd, ptr %si, ptr %pi, ptr %sa, ptr %wr, i1 %only) nounwind {
entry:
  %list = alloca [3 x ptr], align 8
  %size = alloca i64
  %in = alloca ptr
  %self = call ptr @GetCurrentProcess()
  %stdin = call ptr @GetStdHandle(i32 -10)
  %dup = call i32 @DuplicateHandle(ptr %self, ptr %stdin, ptr %self, ptr %in, i32 0, i32 1, i32 2)
  %copied = icmp ne i32 %dup, 0
  br i1 %copied, label %prepare, label %no_stdin
no_stdin:
  %null_in = call ptr @CreateFileW(ptr @nul_w, i32 -2147483648, i32 3, ptr %sa, i32 3, i32 128, ptr null)
  %bad_in = icmp eq ptr %null_in, inttoptr (i64 -1 to ptr)
  store ptr %null_in, ptr %in
  br i1 %bad_in, label %fail, label %prepare
prepare:
  %input = load ptr, ptr %in
  br i1 %only, label %silence, label %configure
silence:
  %null_err = call ptr @CreateFileW(ptr @nul_w, i32 1073741824, i32 3, ptr %sa, i32 3, i32 128, ptr null)
  %bad_err = icmp eq ptr %null_err, inttoptr (i64 -1 to ptr)
  br i1 %bad_err, label %drop_in, label %configure
configure:
  %err = phi ptr [ %wr, %prepare ], [ %null_err, %silence ]
  %list1 = getelementptr ptr, ptr %list, i64 1
  %list2 = getelementptr ptr, ptr %list, i64 2
  store ptr %input, ptr %list
  store ptr %wr, ptr %list1
  store ptr %err, ptr %list2
  %length = select i1 %only, i64 24, i64 16
  store i64 0, ptr %size
  %query = call i32 @InitializeProcThreadAttributeList(ptr null, i32 1, i32 0, ptr %size)
  %needed = load i64, ptr %size
  %nonzero = icmp ne i64 %needed, 0
  br i1 %nonzero, label %alloc, label %finish
alloc:
  %attrs = call ptr @lml_alloc_zero(i64 %needed)
  %allocated = icmp ne ptr %attrs, null
  br i1 %allocated, label %init, label %finish
init:
  %init_rc = call i32 @InitializeProcThreadAttributeList(ptr %attrs, i32 1, i32 0, ptr %size)
  %initialized = icmp ne i32 %init_rc, 0
  br i1 %initialized, label %update, label %free
update:
  ; PROC_THREAD_ATTRIBUTE_HANDLE_LIST
  %rc = call i32 @UpdateProcThreadAttribute(ptr %attrs, i32 0, i64 131074, ptr %list, i64 %length, ptr null, ptr null)
  %set = icmp ne i32 %rc, 0
  br i1 %set, label %spawn, label %delete
spawn:
  store i32 112, ptr %si
  %flags = getelementptr i8, ptr %si, i64 60
  store i32 256, ptr %flags
  %handles = getelementptr i8, ptr %si, i64 80
  %cp = call ptr @memcpy(ptr %handles, ptr %list, i64 24)
  %ap = getelementptr i8, ptr %si, i64 104
  store ptr %attrs, ptr %ap
  %created = call i32 @CreateProcessW(ptr %exe, ptr %cmd, ptr null, ptr null, i32 1, i32 524288, ptr null, ptr %cwd, ptr %si, ptr %pi)
  br label %delete
delete:
  %result = phi i32 [ 0, %update ], [ %created, %spawn ]
  call void @DeleteProcThreadAttributeList(ptr %attrs)
  br label %free
free:
  %status = phi i32 [ 0, %init ], [ %result, %delete ]
  call void @lml_free(ptr %attrs)
  br label %finish
finish:
  %ok = phi i32 [ 0, %configure ], [ 0, %alloc ], [ %status, %free ]
  br i1 %only, label %drop_err, label %drop_in
drop_err:
  %ce = call i32 @CloseHandle(ptr %err)
  br label %drop_in
drop_in:
  %ret = phi i32 [ 0, %silence ], [ %ok, %finish ], [ %ok, %drop_err ]
  %ci = call i32 @CloseHandle(ptr %input)
  ret i32 %ret
fail:
  ret i32 0
}

define internal i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code, i1 %stdout_only, ptr %async_handle) nounwind {
entry:
  %exe_path = alloca [1024 x i8], align 1
  %exe_w = alloca [1056 x i16], align 2
  %cmd_buf = alloca %struct.LmlByteBuf, align 8
  %sa = alloca [24 x i8], align 8
  %si = alloca [112 x i8], align 8
  %pi = alloca [24 x i8], align 8
  %h_rd = alloca ptr, align 8
  %h_wr = alloca ptr, align 8
  %chunk = alloca [4096 x i8], align 1
  %rn = alloca i32, align 4
  %ec = alloca i32, align 4
  %cap_ok = alloca i32, align 4

  store i32 1, ptr %cap_ok, align 4
  store ptr null, ptr %h_rd, align 8
  store ptr null, ptr %h_wr, align 8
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
  %found = call i32 @cli_find_tool(ptr %prog0, ptr %exe_path, i32 1024)
  %ok_exe = icmp ne i32 %found, 0
  br i1 %ok_exe, label %quote_cmd, label %ret0
quote_cmd:
  call void @lml_buf_init(ptr %cmd_buf)
  %qok = call i32 @cli_win_quote_argv(ptr %argv_list, ptr %cmd_buf)
  %qbad = icmp eq i32 %qok, 0
  br i1 %qbad, label %fail_cbuf, label %alloc_wide
alloc_wide:
  %elen = call i32 @win_path(ptr %exe_path, ptr %exe_w, i32 1056)
  %cdp = getelementptr %struct.LmlByteBuf, ptr %cmd_buf, i64 0, i32 0
  %clp = getelementptr %struct.LmlByteBuf, ptr %cmd_buf, i64 0, i32 1
  %cs = load ptr, ptr %cdp, align 8
  %clen = load i32, ptr %clp, align 4
  %cmd_w = call ptr @lml_utf8_to_utf16_alloc(ptr %cs, i32 %clen)
  call void @lml_buf_free(ptr %cmd_buf)
  %e_ok = icmp ne i32 %elen, 0
  %c_ok = icmp ne ptr %cmd_w, null
  %both_w = and i1 %e_ok, %c_ok
  br i1 %both_w, label %chk_cwd, label %fail_wide
chk_cwd:
  %has_cwd = icmp ne ptr %cwd_u8, null
  br i1 %has_cwd, label %alloc_cwd, label %prep_si
alloc_cwd:
  %dlen = call i32 @lml_str_len(ptr %cwd_u8)
  %cwd_w0 = call ptr @lml_utf8_to_utf16_alloc(ptr %cwd_u8, i32 %dlen)
  %cw_ok = icmp ne ptr %cwd_w0, null
  br i1 %cw_ok, label %prep_si, label %fail_wide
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
  %shi = call i32 @SetHandleInformation(ptr %rd_h, i32 1, i32 0)
  %protected = icmp ne i32 %shi, 0
  br i1 %protected, label %capture, label %spawn_result
capture:
  %captured = call i32 @spawn_capture(ptr %exe_w, ptr %cmd_w, ptr %cwd_w, ptr %si, ptr %pi, ptr %sa, ptr %wr_h, i1 %stdout_only)
  br label %spawn_result
spawn:
  %plain = call i32 @CreateProcessW(ptr %exe_w, ptr %cmd_w, ptr null, ptr null, i32 0, i32 0, ptr null, ptr %cwd_w, ptr %si, ptr %pi)
  %created = icmp ne i32 %plain, 0
  br i1 %created, label %spawn_result, label %spawn_error
spawn_error:
  %err = call i32 @GetLastError()
  call void @win_report(ptr @m_create, ptr %exe_path, i32 %err)
  br label %fail_free
spawn_result:
  %ok = phi i32 [ 0, %cfg_pipe ], [ %captured, %capture ], [ %plain, %spawn ]
  %wr_close = load ptr, ptr %h_wr, align 8
  %has_wr = icmp ne ptr %wr_close, null
  br i1 %has_wr, label %close_wr, label %chk_spawn
close_wr:
  %cw_h = call i32 @CloseHandle(ptr %wr_close)
  store ptr null, ptr %h_wr, align 8
  br label %chk_spawn
chk_spawn:
  %sp_ok = icmp ne i32 %ok, 0
  br i1 %sp_ok, label %post_spawn, label %fail_pipe
post_spawn:
  %async = icmp ne ptr %async_handle, null
  br i1 %async, label %handoff, label %sync
handoff:
  ; The queue owns the process handle. No code needs the primary thread.
  %thread_slot = getelementptr i8, ptr %pi, i64 8
  %thread = load ptr, ptr %thread_slot
  %closed = call i32 @CloseHandle(ptr %thread)
  %process = load ptr, ptr %pi
  store ptr %process, ptr %async_handle
  br label %ok_free
sync:
  br i1 %do_cap, label %read_loop, label %wait_proc
read_loop:
  %rd_h2 = load ptr, ptr %h_rd, align 8
  store i32 0, ptr %rn, align 4
  %rok = call i32 @ReadFile(ptr %rd_h2, ptr %chunk, i32 4096, ptr %rn, ptr null)
  %r_good = icmp ne i32 %rok, 0
  %n = load i32, ptr %rn, align 4
  %n_pos = icmp sgt i32 %n, 0
  br i1 %r_good, label %read_count, label %read_failed
read_count:
  ; A successful zero-byte read can represent a zero-byte pipe write.
  br i1 %n_pos, label %push_cap, label %read_loop
read_failed:
  %error = call i32 @GetLastError()
  %eof = icmp eq i32 %error, 109 ; ERROR_BROKEN_PIPE
  br i1 %eof, label %close_rd, label %capture_failed
capture_failed:
  store i32 0, ptr %cap_ok
  br label %close_rd
push_cap:
  %co_cur = load i32, ptr %cap_ok, align 4
  %co_live = icmp ne i32 %co_cur, 0
  br i1 %co_live, label %push_cap_do, label %read_loop
push_cap_do:
  %pb = call i32 @lml_buf_push_bytes(ptr %capture_buf, ptr %chunk, i32 %n)
  %pb_ok = icmp ne i32 %pb, 0
  br i1 %pb_ok, label %read_loop, label %push_cap_oom
push_cap_oom:
  store i32 0, ptr %cap_ok, align 4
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
  %wf_ok = icmp eq i32 %wf, 0 ; WAIT_OBJECT_0
  %gec_ok = icmp ne i32 %gec, 0
  %w_good = and i1 %wf_ok, %gec_ok
  br i1 %w_good, label %chk_st_ec, label %fail_free
chk_st_ec:
  br i1 %has_ec, label %st_ec, label %ok_free
st_ec:
  %ecv = load i32, ptr %ec, align 4
  store i32 %ecv, ptr %out_exit_code, align 4
  br label %ok_free
ok_free:
  call void @lml_free(ptr %cmd_w)
  call void @lml_free(ptr %cwd_w)
  %co_fin = load i32, ptr %cap_ok, align 4
  %co_fin_ok = icmp ne i32 %co_fin, 0
  br i1 %co_fin_ok, label %ret1, label %ret0
ret1:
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
fail_wide:
  call void @lml_free(ptr %cmd_w)
  br label %ret0
fail_cbuf:
  call void @lml_buf_free(ptr %cmd_buf)
  br label %ret0
ret0:
  ret i32 0
}

; Only the single-threaded compiler driver owns this dense wait set. Its
; 64-job cap is also Windows MAXIMUM_WAIT_OBJECTS. Return opaque positive
; tokens, not array indices: moving the last handle must not rename a job.
@children = internal global [64 x ptr] zeroinitializer, align 8
@child_count = internal global i32 0, align 4

define dso_local i32 @cli_supports_parallel() nounwind memory(none) {
entry:
  ret i32 1
}

define dso_local i32 @cli_cpu_count() nounwind {
entry:
  %cpus = call i32 @lml_win_cpu_count()
  ret i32 %cpus
}

define dso_local i64 @cli_spawn_argv(ptr %argv_list, ptr %cwd_u8) nounwind {
entry:
  %n = load i32, ptr @child_count
  %room = icmp ult i32 %n, 64
  br i1 %room, label %launch, label %fail
launch:
  %slot = getelementptr ptr, ptr @children, i32 %n
  %r = call i32 @run_child(ptr %argv_list, ptr %cwd_u8, ptr null, ptr null, i1 false, ptr %slot)
  %ok = icmp ne i32 %r, 0
  br i1 %ok, label %started, label %fail
started:
  %count = add i32 %n, 1
  store i32 %count, ptr @child_count
  %h = load ptr, ptr %slot
  ; Win32 interoperable handles have 32 significant bits, even on Win64.
  %token = ptrtoaddr ptr %h to i64
  %id = and i64 %token, 4294967295
  ret i64 %id
fail:
  ret i64 0
}

define dso_local i64 @cli_wait_any(ptr %out_exit_code) nounwind {
entry:
  %ec = alloca i32, align 4
  %n = load i32, ptr @child_count
  %empty = icmp eq i32 %n, 0
  br i1 %empty, label %fail, label %wait
wait:
  %index = call i32 @WaitForMultipleObjects(i32 %n, ptr @children, i32 0, i32 -1)
  %signalled = icmp ult i32 %index, %n ; WAIT_OBJECT_0 + index
  br i1 %signalled, label %read_exit, label %drain_one
read_exit:
  %slot = getelementptr ptr, ptr @children, i32 %index
  %process = load ptr, ptr %slot
  store i32 -1, ptr %ec
  %got = call i32 @GetExitCodeProcess(ptr %process, ptr %ec)
  %ok = icmp ne i32 %got, 0
  %code = load i32, ptr %ec
  %exit = select i1 %ok, i32 %code, i32 -1
  br label %remove
drain_one:
  ; Don't leave the same failed wait set in place. Drain one child and
  ; report it as failed so the driver stops scheduling and drains the rest.
  %first = load ptr, ptr @children
  %waited = call i32 @WaitForSingleObject(ptr %first, i32 -1)
  br label %remove
remove:
  %pos = phi ptr [ %slot, %read_exit ], [ @children, %drain_one ]
  %h = phi ptr [ %process, %read_exit ], [ %first, %drain_one ]
  %result = phi i32 [ %exit, %read_exit ], [ -1, %drain_one ]
  %token = ptrtoaddr ptr %h to i64
  %id = and i64 %token, 4294967295
  %closed = call i32 @CloseHandle(ptr %h)
  %last = sub i32 %n, 1
  %tail = getelementptr ptr, ptr @children, i32 %last
  %other = load ptr, ptr %tail
  store ptr %other, ptr %pos
  store ptr null, ptr %tail
  store i32 %last, ptr @child_count
  %has_ec = icmp ne ptr %out_exit_code, null
  br i1 %has_ec, label %save, label %done
save:
  store i32 %result, ptr %out_exit_code
  br label %done
done:
  ret i64 %id
fail:
  ret i64 0
}

; ============================================================================
; Toolchain Discovery (Explicit PATH scan without CWD hijack + LLVM + WinSDK)
; ============================================================================

define internal i32 @cli_has_win_path_sep(ptr %s) nounwind {
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i1, %next ]
  %cp = getelementptr i8, ptr %s, i64 %i
  %c = load i8, ptr %cp, align 1
  %z = icmp eq i8 %c, 0
  br i1 %z, label %ret0, label %chk
chk:
  %c1 = icmp eq i8 %c, 92 ; '\'
  %c2 = icmp eq i8 %c, 47 ; '/'
  %c3 = icmp eq i8 %c, 58 ; ':'
  %ca = or i1 %c1, %c2
  %cb = or i1 %ca, %c3
  br i1 %cb, label %ret1, label %next
next:
  %i1 = add nuw i64 %i, 1
  br label %loop
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define internal i32 @cli_try_dir_tool(ptr %dir_prefix, ptr %exe_name, ptr %out_path, i32 %cap) nounwind {
entry:
  %bad_cap = icmp sle i32 %cap, 0
  br i1 %bad_cap, label %ret0, label %chk_len
chk_len:
  %dlen = call i32 @lml_str_len(ptr %dir_prefix)
  %elen = call i32 @lml_str_len(ptr %exe_name)
  %d64 = zext i32 %dlen to i64
  %e64 = zext i32 %elen to i64
  %c64 = zext i32 %cap to i64
  %tot = add i64 %d64, %e64
  %fits = icmp ult i64 %tot, %c64
  br i1 %fits, label %do_try, label %fail_trunc
do_try:
  %c1 = call i32 @lml_str_copy(ptr %out_path, i32 %cap, ptr %dir_prefix)
  %c2 = call i32 @lml_str_append(ptr %out_path, i32 %cap, ptr %exe_name)
  %ex = call i32 @cli_file_exists(ptr %out_path)
  ret i32 %ex
fail_trunc:
  store i8 0, ptr %out_path, align 1
  ret i32 0
ret0:
  ret i32 0
}

; Scans PATH explicitly via dynamic GetEnvironmentVariableW (immune to CWD hijacking
; and PATH length truncation), then known LLVM install directories (x64 & ARM64).
define dso_local i32 @cli_find_tool(ptr %name_u8, ptr %out_path, i32 %cap) nounwind {
entry:
  %name_exe = alloca [1024 x i8], align 1
  %cand = alloca [2048 x i8], align 1
  %prof = alloca [512 x i8], align 1
  %sc = alloca [640 x i8], align 1

  %bad_cap = icmp sle i32 %cap, 0
  br i1 %bad_cap, label %ret0, label %start
start:
  %nlen = call i32 @lml_str_len(ptr %name_u8)
  %hs = call i32 @cli_has_win_path_sep(ptr %name_u8)
  %is_direct = icmp ne i32 %hs, 0
  br i1 %is_direct, label %chk_direct, label %prep_exe
chk_direct:
  %dex = call i32 @cli_file_exists(ptr %name_u8)
  %dok = icmp ne i32 %dex, 0
  br i1 %dok, label %ret_direct, label %chk_direct_exe
ret_direct:
  %rd_fits = icmp slt i32 %nlen, %cap
  br i1 %rd_fits, label %ret_direct_ok, label %fail_trunc
ret_direct_ok:
  %cd1 = call i32 @lml_str_copy(ptr %out_path, i32 %cap, ptr %name_u8)
  ret i32 1
chk_direct_exe:
  %de_fits = icmp slt i32 %nlen, 1019
  br i1 %de_fits, label %chk_direct_exe_do, label %ret0
chk_direct_exe_do:
  %dn0 = call i32 @lml_str_copy(ptr %name_exe, i32 1024, ptr %name_u8)
  %dn1 = call i32 @lml_str_append(ptr %name_exe, i32 1024, ptr @s_exe_lo)
  %dex2 = call i32 @cli_file_exists(ptr %name_exe)
  %dok2 = icmp ne i32 %dex2, 0
  br i1 %dok2, label %ret_direct_exe, label %ret0
ret_direct_exe:
  %de_len = call i32 @lml_str_len(ptr %name_exe)
  %rde_fits = icmp slt i32 %de_len, %cap
  br i1 %rde_fits, label %ret_direct_exe_ok, label %fail_trunc
ret_direct_exe_ok:
  %cd2 = call i32 @lml_str_copy(ptr %out_path, i32 %cap, ptr %name_exe)
  ret i32 1

prep_exe:
  %pe_fits = icmp slt i32 %nlen, 1019
  br i1 %pe_fits, label %prep_exe_do, label %ret0
prep_exe_do:
  %n0 = call i32 @lml_str_copy(ptr %name_exe, i32 1024, ptr %name_u8)
  %e_lo = call i32 @lml_str_ends_with(ptr %name_exe, ptr @s_exe_lo)
  %e_hi = call i32 @lml_str_ends_with(ptr %name_exe, ptr @s_exe_hi)
  %has_ext = or i32 %e_lo, %e_hi
  %need_ext = icmp eq i32 %has_ext, 0
  br i1 %need_ext, label %add_ext, label %scan_path
add_ext:
  %a0 = call i32 @lml_str_append(ptr %name_exe, i32 1024, ptr @s_exe_lo)
  br label %scan_path

scan_path:
  %nelen = call i32 @lml_str_len(ptr %name_exe)
  %req_w = call i32 @GetEnvironmentVariableW(ptr @s_env_path_w, ptr null, i32 0)
  %has_pw = icmp ugt i32 %req_w, 1
  br i1 %has_pw, label %alloc_path, label %try_scoop
alloc_path:
  %req64 = zext i32 %req_w to i64
  %wbytes = shl i64 %req64, 1
  %pw_buf = call ptr @lml_alloc_zero(i64 %wbytes)
  %pw_ok = icmp ne ptr %pw_buf, null
  br i1 %pw_ok, label %read_path, label %try_scoop
read_path:
  %got_w = call i32 @GetEnvironmentVariableW(ptr @s_env_path_w, ptr %pw_buf, i32 %req_w)
  %nonzero = icmp ugt i32 %got_w, 0
  %complete = icmp ult i32 %got_w, %req_w
  %got_ok = and i1 %nonzero, %complete
  br i1 %got_ok, label %conv_path, label %free_pw
conv_path:
  %path_u8 = call ptr @lml_utf16_to_utf8_alloc(ptr %pw_buf, ptr null)
  call void @lml_free(ptr %pw_buf)
  %pu_ok = icmp ne ptr %path_u8, null
  br i1 %pu_ok, label %ploop_init, label %try_scoop
free_pw:
  call void @lml_free(ptr %pw_buf)
  br label %try_scoop
ploop_init:
  %plen = call i32 @lml_str_len(ptr %path_u8)
  br label %ploop
ploop:
  %pos = phi i32 [ 0, %ploop_init ], [ %next_pos, %pnext ]
  %done = icmp sge i32 %pos, %plen
  br i1 %done, label %free_pu, label %find_semi
find_semi:
  %quoted = phi i1 [ false, %ploop ], [ %quote_next, %semi_adv ]
  %q = phi i32 [ %pos, %ploop ], [ %q1, %semi_adv ]
  %qeof = icmp sge i32 %q, %plen
  br i1 %qeof, label %try_seg, label %chk_semi
chk_semi:
  %q64 = zext i32 %q to i64
  %qp = getelementptr i8, ptr %path_u8, i64 %q64
  %qc = load i8, ptr %qp, align 1
  %is_semi = icmp eq i8 %qc, 59 ; ';'
  %boundary = select i1 %quoted, i1 false, i1 %is_semi
  br i1 %boundary, label %try_seg, label %semi_adv
semi_adv:
  %quote = icmp eq i8 %qc, 34
  %quote_next = xor i1 %quoted, %quote
  %q1 = add i32 %q, 1
  br label %find_semi
try_seg:
  ; Trim surrounding quotes if PATH entry is quoted (e.g. "C:\Foo\bin")
  %seg_s0 = add i32 %pos, 0
  %seg_e0 = add i32 %q, 0
  %slen0 = sub i32 %seg_e0, %seg_s0
  %non_emp0 = icmp sgt i32 %slen0, 0
  br i1 %non_emp0, label %strip_q, label %pnext
strip_q:
  %s0_64 = zext i32 %seg_s0 to i64
  %s0p = getelementptr i8, ptr %path_u8, i64 %s0_64
  %s0c = load i8, ptr %s0p, align 1
  %lq = icmp eq i8 %s0c, 34
  %seg_s1 = add i32 %seg_s0, 1
  %seg_s = select i1 %lq, i32 %seg_s1, i32 %seg_s0
  %em1 = sub i32 %seg_e0, 1
  %e0_64 = zext i32 %em1 to i64
  %e0p = getelementptr i8, ptr %path_u8, i64 %e0_64
  %e0c = load i8, ptr %e0p, align 1
  %rq = icmp eq i8 %e0c, 34
  %seg_e = select i1 %rq, i32 %em1, i32 %seg_e0
  %slen = sub i32 %seg_e, %seg_s
  %non_empty = icmp sgt i32 %slen, 0
  %s64_chk = zext i32 %slen to i64
  %ne64_chk = zext i32 %nelen to i64
  %ctot1 = add i64 %s64_chk, 1
  %ctot2 = add i64 %ctot1, %ne64_chk
  %fits = icmp ult i64 %ctot2, 2048
  %ok_seg = and i1 %non_empty, %fits
  %balanced = select i1 %quoted, i1 false, i1 %ok_seg
  br i1 %balanced, label %build_cand, label %pnext
build_cand:
  %ss64 = zext i32 %seg_s to i64
  %ssp = getelementptr i8, ptr %path_u8, i64 %ss64
  %sl64 = zext i32 %slen to i64
  %mc = call ptr @memcpy(ptr %cand, ptr %ssp, i64 %sl64)
  %zp = getelementptr i8, ptr %cand, i64 %sl64
  store i8 0, ptr %zp, align 1
  %absolute = call i32 @cli_path_is_abs(ptr %cand)
  %rooted = icmp ne i32 %absolute, 0
  br i1 %rooted, label %append, label %pnext
append:
  %a1 = call i32 @lml_str_append(ptr %cand, i32 2048, ptr @s_bs)
  %a2 = call i32 @lml_str_append(ptr %cand, i32 2048, ptr %name_exe)
  %cex = call i32 @cli_file_exists(ptr %cand)
  %hit = icmp ne i32 %cex, 0
  br i1 %hit, label %found_in_path, label %pnext
found_in_path:
  %clen = call i32 @lml_str_len(ptr %cand)
  call void @lml_free(ptr %path_u8)
  %fp_fits = icmp slt i32 %clen, %cap
  br i1 %fp_fits, label %found_in_path_ok, label %fail_trunc
found_in_path_ok:
  %fc = call i32 @lml_str_copy(ptr %out_path, i32 %cap, ptr %cand)
  ret i32 1
pnext:
  %next_pos = add i32 %q, 1
  br label %ploop
free_pu:
  call void @lml_free(ptr %path_u8)
  br label %try_scoop

try_scoop:
  %pn = call i32 @cli_get_env(ptr @s_env_userprofile, ptr %prof, i32 512)
  %has_p1 = icmp sgt i32 %pn, 0
  %has_p2 = icmp slt i32 %pn, 600
  %has_p = and i1 %has_p1, %has_p2
  br i1 %has_p, label %do_scoop, label %try_pf
do_scoop:
  %pa = call i32 @cli_path_is_abs(ptr %prof)
  %full = icmp ne i32 %pa, 0
  br i1 %full, label %scoop, label %try_pf
scoop:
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
  %is_v4 = icmp ne i32 %ok_v4, 0
  br i1 %is_v4, label %ret1, label %try_vsa1
try_vsa1:
  %ok_va1 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm_a1, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_va1 = icmp ne i32 %ok_va1, 0
  br i1 %is_va1, label %ret1, label %try_vsa2
try_vsa2:
  %ok_va2 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm_a2, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_va2 = icmp ne i32 %ok_va2, 0
  br i1 %is_va2, label %ret1, label %try_vsa3
try_vsa3:
  %ok_va3 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm_a3, ptr %name_exe, ptr %out_path, i32 %cap)
  %is_va3 = icmp ne i32 %ok_va3, 0
  br i1 %is_va3, label %ret1, label %try_vsa4
try_vsa4:
  %ok_va4 = call i32 @cli_try_dir_tool(ptr @s_vs_llvm_a4, ptr %name_exe, ptr %out_path, i32 %cap)
  ret i32 %ok_va4
fail_trunc:
  store i8 0, ptr %out_path, align 1
  ret i32 0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Same order as bootstrap.ps1. Do not silently switch SDKs when an explicit
; configuration is invalid. Keep the CLI import table kernel32-only.
define internal i1 @sdk_root(ptr %root) nounwind {
entry:
  %value = alloca [512 x i16], align 2
  %bytes = alloca i32, align 4
  %override = call i32 @lml_cli_env_read(ptr @s_sdk_override, ptr %root, i32 512)
  %custom = icmp sgt i32 %override, 0
  br i1 %custom, label %check, label %env
env:
  %sdk = call i32 @lml_cli_env_read(ptr @s_sdk_env, ptr %root, i32 512)
  %preset = icmp sgt i32 %sdk, 0
  br i1 %preset, label %check, label %registry
registry:
  %kernel = call ptr @GetModuleHandleA(ptr @s_k32_dll)
  %module = icmp ne ptr %kernel, null
  br i1 %module, label %query_proc, label %fallback
query_proc:
  %read = call ptr @GetProcAddress(ptr %kernel, ptr @s_reg_get)
  %known = icmp ne ptr %read, null
  br i1 %known, label %get, label %fallback
get:
  store i32 1024, ptr %bytes, align 4
  ; HKLM, RRF_RT_REG_SZ, 64-bit registry view on either supported host.
  %err = call i32 %read(ptr inttoptr (i64 -2147483646 to ptr), ptr @s_kits_key, ptr @s_kits_root, i32 2, ptr null, ptr %value, ptr %bytes)
  %ok = icmp eq i32 %err, 0
  br i1 %ok, label %convert, label %fallback
convert:
  %len = call i32 @WideCharToMultiByte(i32 65001, i32 128, ptr %value, i32 -1, ptr %root, i32 512, ptr null, ptr null)
  %valid = icmp sgt i32 %len, 1
  br i1 %valid, label %check, label %fail
fallback:
  %pf = call i32 @lml_cli_env_read(ptr @s_pf32, ptr %root, i32 512)
  %limit = sub i32 %pf, 1
  %fits = icmp ult i32 %limit, 320
  br i1 %fits, label %append, label %fail
append:
  %kits = call i32 @lml_str_append(ptr %root, i32 512, ptr @s_kits)
  br label %check
check:
  %size = phi i32 [ %override, %entry ], [ %sdk, %env ], [ %len, %convert ], [ %kits, %append ]
  ; Allow for separator, Lib, version, architecture and kernel32.lib.
  %room = icmp ult i32 %size, 350
  br i1 %room, label %normalize, label %fail
normalize:
  call void @cli_path_norm_slashes(ptr %root)
  %absolute = call i32 @lml_path_is_absolute(ptr %root)
  %full = icmp ne i32 %absolute, 0
  ret i1 %full
fail:
  ret i1 false
}

; Finds latest Windows 10/11 SDK um\<arch> lib dir (x64 or arm64) and rc.exe.
define dso_local i32 @cli_find_winsdk(ptr %target_arch, ptr %out_lib_dir, i32 %lib_cap, ptr %out_rc_exe, i32 %rc_cap) nounwind {
entry:
  %root = alloca [512 x i8], align 1
  %lib = alloca [512 x i8], align 1
  %bin = alloca [512 x i8], align 1
  %pat = alloca [512 x i8], align 1
  %pw = alloca [1024 x i16], align 2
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
  %configured = call i1 @sdk_root(ptr %root)
  br i1 %configured, label %paths, label %ret0
paths:
  %lib0 = call i32 @lml_str_copy(ptr %lib, i32 512, ptr %root)
  %lib1 = call i32 @lml_str_append(ptr %lib, i32 512, ptr @s_sdk_lib)
  %bin0 = call i32 @lml_str_copy(ptr %bin, i32 512, ptr %root)
  %bin1 = call i32 @lml_str_append(ptr %bin, i32 512, ptr @s_sdk_bin)
  %c1 = call i32 @lml_str_copy(ptr %pat, i32 512, ptr %lib)
  %c2 = call i32 @lml_str_append(ptr %pat, i32 512, ptr @s_sdk_star)
  %w = call i32 @win_path(ptr %pat, ptr %pw, i32 1024)
  %pattern = icmp ne i32 %w, 0
  br i1 %pattern, label %scan, label %ret0
scan:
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
  %converted = icmp sgt i32 %u, 0
  br i1 %converted, label %numeric, label %next
numeric:
  %c0 = load i8, ptr %name, align 1
  %d1 = icmp uge i8 %c0, 48
  %d2 = icmp ule i8 %c0, 57
  %is_num = and i1 %d1, %d2
  br i1 %is_num, label %chk_k32, label %next
chk_k32:
  %p1 = call i32 @lml_str_copy(ptr %probe, i32 512, ptr %lib)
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
  %e1 = call i32 @lml_str_copy(ptr %out_lib_dir, i32 %lib_cap, ptr %lib)
  %e2 = call i32 @lml_str_append(ptr %out_lib_dir, i32 %lib_cap, ptr %best)
  %e3 = call i32 @lml_str_append(ptr %out_lib_dir, i32 %lib_cap, ptr %um_sfx)
  br i1 %has_rc, label %find_rc, label %ret1
find_rc:
  %ha = call ptr @cli_host_arch()
  %ha_arm = call i32 @lml_str_eq(ptr %ha, ptr @s_arch_arm64)
  %use_arm_rc = icmp ne i32 %ha_arm, 0
  %rc_sfx = select i1 %use_arm_rc, ptr @s_sdk_rc_arm64, ptr @s_sdk_rc_x64
  %r1 = call i32 @lml_str_copy(ptr %out_rc_exe, i32 %rc_cap, ptr %bin)
  %r2 = call i32 @lml_str_append(ptr %out_rc_exe, i32 %rc_cap, ptr %best)
  %r3 = call i32 @lml_str_append(ptr %out_rc_exe, i32 %rc_cap, ptr %rc_sfx)
  %rc_ex = call i32 @cli_file_exists(ptr %out_rc_exe)
  %rc_ok = icmp ne i32 %rc_ex, 0
  br i1 %rc_ok, label %ret1, label %fallback_rc_x64
fallback_rc_x64:
  %rx1 = call i32 @lml_str_copy(ptr %out_rc_exe, i32 %rc_cap, ptr %bin)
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

@m_create = private unnamed_addr constant [35 x i8] c"lml: CreateProcessW failed (Win32 \00"
@m_file = private unnamed_addr constant [35 x i8] c"lml: could not create file (Win32 \00"
@m_path = private unnamed_addr constant [4 x i8] c"): \00"
@m_eol = private unnamed_addr constant [2 x i8] c"\0A\00"

define internal void @win_report(ptr %prefix, ptr %path, i32 %error) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @cli_err(ptr %prefix)
  call void @lml_buf_init(ptr %buf)
  %printed = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %error)
  %ok = icmp ne i32 %printed, 0
  br i1 %ok, label %show, label %done
show:
  %digits = load ptr, ptr %buf, align 8
  call void @cli_err(ptr %digits)
  br label %done
done:
  call void @lml_buf_free(ptr %buf)
  call void @cli_err(ptr @m_path)
  call void @cli_err(ptr %path)
  call void @cli_err(ptr @m_eol)
  ret void
}
