; cli/os_common.ll -- CLI policies for tools, paths, file I/O and arguments.
; Platform-specific operations stay in the OS backends.

; Dynamic list of heap-allocated NUL-terminated UTF-8 strings
; 0: items (ptr to ptr*), 1: len (i32), 2: cap (i32)
%struct.LmlStrList = type { ptr, i32, i32 }

%struct.LmlFileInfo = type { i32, i32, i64, i64 }
%struct.LmlProcessResult = type { i32, i32, i32 }

declare void @lml_str_list_init(ptr)
declare void @lml_str_list_free(ptr)
declare i32 @lml_str_list_push_dup(ptr, ptr)
declare ptr @lml_str_list_get(ptr, i32)
declare i32 @lml_fs_stat(ptr, i32, ptr, ptr)
declare i32 @lml_fs_read_regular_append_to_buf(ptr, ptr, i32)
declare i32 @lml_fs_write_file_atomic(ptr, ptr, i32, i32, ptr)
declare i32 @lml_fs_write_file_exclusive(ptr, ptr, i32, i32, ptr)
declare i32 @lml_process_run(ptr, i32, ptr, ptr, ptr, i32, i32, i32, ptr)
declare i64 @lml_process_spawn(ptr, i32, ptr, ptr, ptr)
declare i64 @lml_process_wait_any(ptr, i32, ptr)
declare i32 @cli_find_tool(ptr, ptr, i32)
declare hidden void @cli_report_os_error(ptr, i32, i1)
declare hidden i1 @cli_output_path_ok(ptr)

; lml/core imports
declare ptr @lml_arch_name()
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_ends_with(ptr, ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_ascii_icase(ptr, ptr)
declare i32 @lml_str_starts_with(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare void @lml_str_trim_inplace(ptr)
declare i8 @lml_ascii_lower(i8)
declare void @lml_stdout_write(ptr, i32)
declare void @lml_stderr_write(ptr, i32)

; lml/fs and lml/cli imports
declare i32 @lml_fs_get_cwd(ptr, i32)
declare void @lml_path_normalize_separators_inplace(ptr captures(none)) nounwind memory(argmem: readwrite)
declare i32 @lml_path_is_absolute(ptr captures(none)) nounwind memory(argmem: read)
declare i32 @lml_path_resolve_lexical(ptr, ptr, ptr, i32)
declare void @lml_path_basename_into(ptr, ptr, i32)
declare void @lml_path_stem_into(ptr, ptr, i32)
declare i32 @lml_fs_is_dir(ptr)
declare i32 @lml_fs_is_file(ptr)
declare i32 @lml_fs_mkdir_p(ptr, i32)
declare i32 @lml_fs_rename(ptr, ptr)
declare i32 @lml_cli_split_windows(ptr, ptr, ptr)

; Backend imports
declare i32 @cli_get_args_checked(ptr)
declare i8 @cli_path_sep()
declare i1 @cli_native_path_ok(ptr)
declare i32 @cli_scan_files_ext_checked(ptr, ptr, i32, ptr)

; Directory skip list for recursive `.ll` scanning
@s_skip_git = private unnamed_addr constant [5 x i8] c".git\00", align 1
@s_skip_build = private unnamed_addr constant [6 x i8] c"build\00", align 1
@s_skip_lml = private unnamed_addr constant [5 x i8] c".lml\00", align 1
@s_skip_target = private unnamed_addr constant [7 x i8] c"target\00", align 1
@s_skip_nm = private unnamed_addr constant [13 x i8] c"node_modules\00", align 1
@s_skip_priv = private unnamed_addr constant [8 x i8] c"private\00", align 1

; ============================================================================
; Host and filesystem helpers
; ============================================================================

define dso_local ptr @cli_host_arch() nounwind {
entry:
  %r = call ptr @lml_arch_name()
  ret ptr %r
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

define dso_local void @cli_scan_files_ext(ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist) nounwind {
entry:
  %ok = call i32 @cli_scan_files_ext_checked(ptr %dir_u8, ptr %ext_u8, i32 %recursive, ptr %out_slist)
  ret void
}

define dso_local i32 @cli_file_exists(ptr %path) nounwind {
entry:
  %valid = call i1 @cli_native_path_ok(ptr %path)
  br i1 %valid, label %check, label %fail
check:
  %r = call i32 @lml_fs_is_file(ptr %path)
  ret i32 %r
fail:
  ret i32 0
}

define dso_local i32 @cli_dir_exists(ptr %path) nounwind {
entry:
  %valid = call i1 @cli_native_path_ok(ptr %path)
  br i1 %valid, label %check, label %fail
check:
  %r = call i32 @lml_fs_is_dir(ptr %path)
  ret i32 %r
fail:
  ret i32 0
}

define dso_local i32 @cli_mkdir_p(ptr %path) nounwind {
entry:
  %buf = alloca [1024 x i8], align 1
  %size = call i32 @lml_str_len(ptr %path)
  %fits = icmp ult i32 %size, 1024
  br i1 %fits, label %check, label %fail
check:
  %valid = call i1 @cli_native_path_ok(ptr %path)
  br i1 %valid, label %make, label %fail
make:
  %copied = call i32 @lml_str_copy(ptr %buf, i32 1024, ptr %path)
  call void @lml_path_normalize_separators_inplace(ptr %buf)
  %ok = call i32 @lml_fs_mkdir_p(ptr %buf, i32 493) ; 0755
  ret i32 %ok
fail:
  ret i32 0
}

define dso_local i32 @cli_move_file_replace(ptr %src, ptr %dst) nounwind {
entry:
  %a = call i1 @cli_native_path_ok(ptr %src)
  %b = call i1 @cli_native_path_ok(ptr %dst)
  %valid = and i1 %a, %b
  br i1 %valid, label %move, label %fail
move:
  %r = call i32 @lml_fs_rename(ptr %src, ptr %dst)
  ret i32 %r
fail:
  ret i32 0
}

; Preserve CLI limits and error policy. Platform metadata and trailing
; separator handling are shared with the other standard library consumers.
define dso_local i32 @cli_path_kind_nofollow(ptr %path) nounwind {
entry:
  %info = alloca %struct.LmlFileInfo, align 8
  %sep = call i8 @cli_path_sep()
  %windows = icmp eq i8 %sep, 92
  %cap = select i1 %windows, i32 1024, i32 4096
  %n = call i32 @lml_str_len(ptr %path)
  %fits = icmp ult i32 %n, %cap
  br i1 %fits, label %query, label %fail
query:
  %status = call i32 @lml_fs_stat(ptr %path, i32 0, ptr %info, ptr null)
  %ok = icmp eq i32 %status, 1
  br i1 %ok, label %kind, label %missing
kind:
  %type = load i32, ptr %info, align 4
  ret i32 %type
missing:
  ret i32 %status
fail:
  ret i32 -1
}

; Unsigned comparisons order full signed seconds and fractional nanoseconds.
; Bias the seconds field across the sign bit and reserve zero for a failed
; query. This also distinguishes the Unix epoch from a missing file.
define hidden i128 @cli_file_time_key(ptr %path) nounwind {
entry:
  %info = alloca %struct.LmlFileInfo, align 8
  %valid = call i1 @cli_native_path_ok(ptr %path)
  br i1 %valid, label %query, label %fail
query:
  %status = call i32 @lml_fs_stat(ptr %path, i32 1, ptr %info, ptr null)
  %ok = icmp eq i32 %status, 1
  br i1 %ok, label %read, label %fail
read:
  %np = getelementptr %struct.LmlFileInfo, ptr %info, i32 0, i32 1
  %sp = getelementptr %struct.LmlFileInfo, ptr %info, i32 0, i32 3
  %ns = load i32, ptr %np, align 4
  %sec = load i64, ptr %sp, align 8
  %known = icmp ult i32 %ns, 1000000000
  %bias = xor i64 %sec, -9223372036854775808
  %high = zext i64 %bias to i128
  %hi = shl i128 %high, 32
  %positive = add i32 %ns, 1
  %lo = zext i32 %positive to i128
  %key = or i128 %hi, %lo
  %result = select i1 %known, i128 %key, i128 0
  ret i128 %result
fail:
  ret i128 0
}

define dso_local i64 @cli_file_size(ptr %path) nounwind {
entry:
  %info = alloca %struct.LmlFileInfo, align 8
  %valid = call i1 @cli_native_path_ok(ptr %path)
  br i1 %valid, label %query, label %fail
query:
  %status = call i32 @lml_fs_stat(ptr %path, i32 1, ptr %info, ptr null)
  %ok = icmp eq i32 %status, 1
  br i1 %ok, label %read, label %fail
read:
  %sp = getelementptr %struct.LmlFileInfo, ptr %info, i32 0, i32 2
  %size = load i64, ptr %sp, align 8
  %known = icmp sge i64 %size, 0
  %result = select i1 %known, i64 %size, i64 0
  ret i64 %result
fail:
  ret i64 0
}

; Accept regular files only, retaining the existing prefix on any failure.
define dso_local i32 @cli_read_file(ptr %path, ptr %out) nounwind {
entry:
  %valid = call i1 @cli_native_path_ok(ptr %path)
  br i1 %valid, label %open, label %fail
open:
  %r = call i32 @lml_fs_read_regular_append_to_buf(ptr %path, ptr %out, i32 134217727)
  ret i32 %r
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

; The driver owns path limits, parent creation and diagnostics. The library
; owns exclusive creation, complete writes, staging and failure cleanup.
define internal i32 @write_path(ptr %path, ptr %data, i32 %len, i1 %exclusive) nounwind {
entry:
  %dir = alloca [1024 x i8], align 1
  %err = alloca i32, align 4
  %n = call i32 @lml_str_len(ptr %path)
  %bound = add i32 %n, -1
  %fits = icmp ult i32 %bound, 1023
  %positive = icmp sge i32 %len, 0
  %valid = and i1 %fits, %positive
  br i1 %valid, label %native, label %fail
native:
  %allowed = call i1 @cli_output_path_ok(ptr %path)
  br i1 %allowed, label %prepare, label %fail
prepare:
  call void @cli_path_dirname(ptr %path, ptr %dir, i32 1024)
  %mk = call i32 @cli_mkdir_p(ptr %dir)
  %exists = icmp ne i32 %mk, 0
  br i1 %exists, label %choose, label %fail
choose:
  br i1 %exclusive, label %create, label %replace
create:
  %new = call i32 @lml_fs_write_file_exclusive(ptr %path, ptr %data, i32 %len, i32 0, ptr %err)
  br label %check
replace:
  %saved = call i32 @lml_fs_write_file_atomic(ptr %path, ptr %data, i32 %len, i32 0, ptr %err)
  br label %check
check:
  %status = phi i32 [ %new, %create ], [ %saved, %replace ]
  %ok = icmp ne i32 %status, 0
  br i1 %ok, label %success, label %report
report:
  %error = load i32, ptr %err, align 4
  call void @cli_report_os_error(ptr %path, i32 %error, i1 true)
  br label %fail
success:
  ret i32 1
fail:
  ret i32 0
}

declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1 immarg)

; Scan into a separate 1024-byte path. Keep the original prefix verbatim.
; Reuse both measured lengths instead of re-scanning the prefix on append.
define hidden i1 @cli_join_child(ptr captures(none) %child, ptr %dir, ptr %name) nounwind {
entry:
  %a = call i32 @lml_str_len(ptr %dir)
  %b = call i32 @lml_str_len(ptr %name)
  %prefix = zext i32 %a to i64
  %leaf = zext i32 %b to i64
  %sum = add i64 %prefix, %leaf
  %fits = icmp ule i64 %sum, 1022 ; separator and NUL
  br i1 %fits, label %join, label %done
join:
  %sep = call i8 @cli_path_sep()
  call void @llvm.memcpy.p0.p0.i64(ptr %child, ptr %dir, i64 %prefix, i1 false)
  %cut = getelementptr i8, ptr %child, i64 %prefix
  store i8 %sep, ptr %cut, align 1
  %dst = getelementptr i8, ptr %cut, i64 1
  %bytes = add i64 %leaf, 1
  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %name, i64 %bytes, i1 false)
  br label %done
done:
  ret i1 %fits
}

; Finds tool %tool_name alongside %ref_exe first (matching toolchain version),
; then falls back to @cli_find_tool. Delegates through @cli_find_tool so Windows
; appends .exe and POSIX enforces X_OK. Returns 1 if found, 0 otherwise.
define hidden i32 @cli_find_sibling_tool(ptr %ref_exe, ptr %tool_name, ptr %out_path, i32 %cap) nounwind {
entry:
  %dir = alloca [1024 x i8], align 1
  %cand = alloca [1024 x i8], align 1
  %has_ref = icmp ne ptr %ref_exe, null
  br i1 %has_ref, label %chk_sep_init, label %fallback
chk_sep_init:
  %sep = call i8 @cli_path_sep()
  br label %chk_sep
chk_sep:
  %i = phi i64 [ 0, %chk_sep_init ], [ %i1, %chk_sep_next ]
  %p = getelementptr i8, ptr %ref_exe, i64 %i
  %c = load i8, ptr %p, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %fallback, label %chk_sep_ch
chk_sep_ch:
  %is_fs = icmp eq i8 %c, 47
  %is_nat = icmp eq i8 %c, %sep
  %is_sep = or i1 %is_fs, %is_nat
  br i1 %is_sep, label %try_sib, label %chk_sep_next
chk_sep_next:
  %i1 = add nuw i64 %i, 1
  br label %chk_sep
try_sib:
  call void @cli_path_dirname(ptr %ref_exe, ptr %dir, i32 1024)
  %d0 = load i8, ptr %dir, align 1
  %has_d = icmp ne i8 %d0, 0
  br i1 %has_d, label %join_sib, label %fallback
join_sib:
  %jok = call i32 @cli_path_join(ptr %dir, ptr %tool_name, ptr %cand, i32 1024)
  %j_good = icmp ne i32 %jok, 0
  br i1 %j_good, label %find_sib, label %fallback
find_sib:
  %sib = call i32 @cli_find_tool(ptr %cand, ptr %out_path, i32 %cap)
  %sib_ok = icmp ne i32 %sib, 0
  br i1 %sib_ok, label %ret1, label %fallback
fallback:
  %ft = call i32 @cli_find_tool(ptr %tool_name, ptr %out_path, i32 %cap)
  ret i32 %ft
ret1:
  ret i32 1
}

; Returns true for 2..4 dot-separated decimal segments (matching Windows SDK / .NET [version]).
define hidden i1 @cli_is_dotted_version(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %nonnull = icmp ne ptr %s, null
  br i1 %nonnull, label %loop, label %fail
loop:
  %p = phi ptr [ %s, %entry ], [ %next, %step ]
  %segs = phi i32 [ 1, %entry ], [ %segs_n, %step ]
  %has_d = phi i1 [ false, %entry ], [ %has_d_n, %step ]
  %c = load i8, ptr %p, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %finish, label %chk
chk:
  %d = sub i8 %c, 48
  %is_d = icmp ult i8 %d, 10
  br i1 %is_d, label %digit, label %chk_dot
digit:
  br label %step
chk_dot:
  %is_dot = icmp eq i8 %c, 46
  %under_max = icmp slt i32 %segs, 4
  %dot_a = and i1 %is_dot, %has_d
  %dot_ok = and i1 %dot_a, %under_max
  br i1 %dot_ok, label %dot, label %fail
dot:
  %segs1 = add i32 %segs, 1
  br label %step
step:
  %segs_n = phi i32 [ %segs, %digit ], [ %segs1, %dot ]
  %has_d_n = phi i1 [ true, %digit ], [ false, %dot ]
  %next = getelementptr i8, ptr %p, i64 1
  br label %loop
finish:
  %ge2 = icmp sge i32 %segs, 2
  %ok = and i1 %has_d, %ge2
  ret i1 %ok
fail:
  ret i1 false
}

; Overflow-free numeric comparison for dotted version strings (e.g. Windows SDK versions).
; Returns >0 if a > b, <0 if a < b, 0 if equal. Non-empty beats empty/null.
define hidden i32 @cli_cmp_dotted_version(ptr captures(address_is_null) %a, ptr captures(address_is_null) %b) nounwind memory(read) {
entry:
  %a_nn = icmp ne ptr %a, null
  br i1 %a_nn, label %chk_a0, label %a_empty_set
chk_a0:
  %ac0 = load i8, ptr %a, align 1
  %a_z = icmp eq i8 %ac0, 0
  br label %chk_b
a_empty_set:
  br label %chk_b
chk_b:
  %a_emp = phi i1 [ %a_z, %chk_a0 ], [ true, %a_empty_set ]
  %b_nn = icmp ne ptr %b, null
  br i1 %b_nn, label %chk_b0, label %b_empty_set
chk_b0:
  %bc0 = load i8, ptr %b, align 1
  %b_z = icmp eq i8 %bc0, 0
  br label %chk_both
b_empty_set:
  br label %chk_both
chk_both:
  %b_emp = phi i1 [ %b_z, %chk_b0 ], [ true, %b_empty_set ]
  %both_emp = and i1 %a_emp, %b_emp
  br i1 %both_emp, label %ret0, label %chk_one
chk_one:
  br i1 %a_emp, label %ret_lt, label %chk_b_emp
chk_b_emp:
  br i1 %b_emp, label %ret_gt, label %seg_loop

seg_loop:
  %pa = phi ptr [ %a, %chk_b_emp ], [ %pa_next, %seg_next ]
  %pb = phi ptr [ %b, %chk_b_emp ], [ %pb_next, %seg_next ]
  br label %a_zero
a_zero:
  %az = phi ptr [ %pa, %seg_loop ], [ %az_n, %a_zero_step ]
  %azc = load i8, ptr %az, align 1
  %is_az = icmp eq i8 %azc, 48
  br i1 %is_az, label %a_zero_step, label %a_dig
a_zero_step:
  %az_n = getelementptr i8, ptr %az, i64 1
  br label %a_zero
a_dig:
  %ae = phi ptr [ %az, %a_zero ], [ %ae_n, %a_dig_step ]
  %alen = phi i64 [ 0, %a_zero ], [ %alen1, %a_dig_step ]
  %aec = load i8, ptr %ae, align 1
  %aed = sub i8 %aec, 48
  %ae_is_d = icmp ult i8 %aed, 10
  br i1 %ae_is_d, label %a_dig_step, label %b_zero
a_dig_step:
  %ae_n = getelementptr i8, ptr %ae, i64 1
  %alen1 = add nuw i64 %alen, 1
  br label %a_dig

b_zero:
  %bz = phi ptr [ %pb, %a_dig ], [ %bz_n, %b_zero_step ]
  %bzc = load i8, ptr %bz, align 1
  %is_bz = icmp eq i8 %bzc, 48
  br i1 %is_bz, label %b_zero_step, label %b_dig
b_zero_step:
  %bz_n = getelementptr i8, ptr %bz, i64 1
  br label %b_zero
b_dig:
  %be = phi ptr [ %bz, %b_zero ], [ %be_n, %b_dig_step ]
  %blen = phi i64 [ 0, %b_zero ], [ %blen1, %b_dig_step ]
  %bec = load i8, ptr %be, align 1
  %bed = sub i8 %bec, 48
  %be_is_d = icmp ult i8 %bed, 10
  br i1 %be_is_d, label %b_dig_step, label %cmp_len
b_dig_step:
  %be_n = getelementptr i8, ptr %be, i64 1
  %blen1 = add nuw i64 %blen, 1
  br label %b_dig

cmp_len:
  %gt_l = icmp ugt i64 %alen, %blen
  br i1 %gt_l, label %ret_gt, label %chk_lt_l
chk_lt_l:
  %lt_l = icmp ult i64 %alen, %blen
  br i1 %lt_l, label %ret_lt, label %cmp_digs

cmp_digs:
  %k = phi i64 [ 0, %chk_lt_l ], [ %k1, %cmp_dig_eq ]
  %k_done = icmp eq i64 %k, %alen
  br i1 %k_done, label %chk_delim, label %cmp_dig_rd
cmp_dig_rd:
  %kap = getelementptr i8, ptr %az, i64 %k
  %kbp = getelementptr i8, ptr %bz, i64 %k
  %kac = load i8, ptr %kap, align 1
  %kbc = load i8, ptr %kbp, align 1
  %k_eq = icmp eq i8 %kac, %kbc
  br i1 %k_eq, label %cmp_dig_eq, label %cmp_dig_diff
cmp_dig_diff:
  %k_gt = icmp ugt i8 %kac, %kbc
  br i1 %k_gt, label %ret_gt, label %ret_lt
cmp_dig_eq:
  %k1 = add nuw i64 %k, 1
  br label %cmp_digs

chk_delim:
  %a_nul = icmp eq i8 %aec, 0
  %b_nul = icmp eq i8 %bec, 0
  %both_nul = and i1 %a_nul, %b_nul
  br i1 %both_nul, label %ret0, label %chk_dot_delim
chk_dot_delim:
  %a_dot = icmp eq i8 %aec, 46
  %b_dot = icmp eq i8 %bec, 46
  %a_ok = or i1 %a_dot, %a_nul
  %b_ok = or i1 %b_dot, %b_nul
  %both_ok = and i1 %a_ok, %b_ok
  br i1 %both_ok, label %seg_next, label %tail_cmp
seg_next:
  %ae_p1 = getelementptr i8, ptr %ae, i64 1
  %be_p1 = getelementptr i8, ptr %be, i64 1
  %pa_next = select i1 %a_dot, ptr %ae_p1, ptr %ae
  %pb_next = select i1 %b_dot, ptr %be_p1, ptr %be
  br label %seg_loop

tail_cmp:
  %ta = phi ptr [ %ae, %chk_dot_delim ], [ %ta_n, %tail_step ]
  %tb = phi ptr [ %be, %chk_dot_delim ], [ %tb_n, %tail_step ]
  %tac = load i8, ptr %ta, align 1
  %tbc = load i8, ptr %tb, align 1
  %t_eq = icmp eq i8 %tac, %tbc
  br i1 %t_eq, label %tail_eq, label %tail_diff
tail_eq:
  %t_end = icmp eq i8 %tac, 0
  br i1 %t_end, label %ret0, label %tail_step
tail_step:
  %ta_n = getelementptr i8, ptr %ta, i64 1
  %tb_n = getelementptr i8, ptr %tb, i64 1
  br label %tail_cmp
tail_diff:
  %t_gt = icmp ugt i8 %tac, %tbc
  br i1 %t_gt, label %ret_gt, label %ret_lt

ret_gt:
  ret i32 1
ret_lt:
  ret i32 -1
ret0:
  ret i32 0
}

; ============================================================================
; Resolve tools in the CLI. lml/process owns launch, pipes and child lifetime.
; ============================================================================

define internal i1 @resolve_command(ptr %args, ptr %exe) nounwind {
entry:
  %valid = icmp ne ptr %args, null
  br i1 %valid, label %first, label %fail
first:
  %name = call ptr @lml_str_list_get(ptr %args, i32 0)
  %present = icmp ne ptr %name, null
  br i1 %present, label %lookup, label %fail
lookup:
  %sep = call i8 @cli_path_sep()
  %windows = icmp eq i8 %sep, 92
  %cap = select i1 %windows, i32 1024, i32 4096
  %found = call i32 @cli_find_tool(ptr %name, ptr %exe, i32 %cap)
  %ok = icmp ne i32 %found, 0
  ret i1 %ok
fail:
  ret i1 false
}

; Shell-compatible signal translation is a CLI convention.
define internal void @save_exit(ptr captures(address_is_null) %out, ptr captures(none) %result) nounwind memory(argmem: readwrite) {
entry:
  %want = icmp ne ptr %out, null
  br i1 %want, label %store, label %done
store:
  %sp = getelementptr %struct.LmlProcessResult, ptr %result, i32 0, i32 1
  %signal = load i32, ptr %sp, align 4
  %normal = icmp eq i32 %signal, 0
  %code = load i32, ptr %result, align 4
  %killed = add i32 %signal, 128
  %ec = select i1 %normal, i32 %code, i32 %killed
  store i32 %ec, ptr %out, align 4
  br label %done
done:
  ret void
}

define internal void @report_launch(ptr %exe, ptr captures(none) %result) nounwind {
entry:
  %ep = getelementptr %struct.LmlProcessResult, ptr %result, i32 0, i32 2
  %err = load i32, ptr %ep, align 4
  %known = icmp ne i32 %err, 0
  br i1 %known, label %show, label %done
show:
  call void @cli_report_os_error(ptr %exe, i32 %err, i1 false)
  br label %done
done:
  ret void
}

define internal i32 @run_command(ptr %args, ptr %cwd, ptr %capture, ptr %out, i32 %only) nounwind {
entry:
  %exe = alloca [4096 x i8], align 8
  %result = alloca %struct.LmlProcessResult, align 4
  %want = icmp ne ptr %out, null
  br i1 %want, label %reset, label %resolve
reset:
  store i32 -1, ptr %out, align 4
  br label %resolve
resolve:
  %found = call i1 @resolve_command(ptr %args, ptr %exe)
  br i1 %found, label %run, label %fail
run:
  %lp = getelementptr %struct.LmlStrList, ptr %args, i32 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %items = load ptr, ptr %args, align 8
  %status = call i32 @lml_process_run(ptr %exe, i32 %argc, ptr %items, ptr %cwd, ptr %capture, i32 %only, i32 134217727, i32 0, ptr %result)
  switch i32 %status, label %fail [ i32 1, label %done
                                     i32 0, label %launch_error ]
launch_error:
  call void @report_launch(ptr %exe, ptr %result)
  br label %fail
done:
  call void @save_exit(ptr %out, ptr %result)
  ret i32 1
fail:
  ret i32 0
}

define dso_local i32 @cli_run_argv(ptr %args, ptr %cwd, ptr %capture, ptr %out) nounwind {
entry:
  %rc = call i32 @run_command(ptr %args, ptr %cwd, ptr %capture, ptr %out, i32 0)
  ret i32 %rc
}

define dso_local i32 @cli_run_argv_stdout(ptr %args, ptr %cwd, ptr %capture, ptr %out) nounwind {
entry:
  %missing = icmp eq ptr %capture, null
  br i1 %missing, label %fail, label %run
run:
  %rc = call i32 @run_command(ptr %args, ptr %cwd, ptr %capture, ptr %out, i32 1)
  ret i32 %rc
fail:
  ret i32 0
}

define dso_local i64 @cli_spawn_argv(ptr %args, ptr %cwd) nounwind {
entry:
  %exe = alloca [4096 x i8], align 8
  %result = alloca %struct.LmlProcessResult, align 4
  %found = call i1 @resolve_command(ptr %args, ptr %exe)
  br i1 %found, label %spawn, label %fail
spawn:
  %lp = getelementptr %struct.LmlStrList, ptr %args, i32 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %items = load ptr, ptr %args, align 8
  %child = call i64 @lml_process_spawn(ptr %exe, i32 %argc, ptr %items, ptr %cwd, ptr %result)
  %started = icmp ne i64 %child, 0
  br i1 %started, label %done, label %error
error:
  call void @report_launch(ptr %exe, ptr %result)
  br label %fail
done:
  ret i64 %child
fail:
  ret i64 0
}

define hidden i64 @cli_wait_any(ptr %tokens, i32 %count, ptr %out) nounwind {
entry:
  %result = alloca %struct.LmlProcessResult, align 4
  %token = call i64 @lml_process_wait_any(ptr %tokens, i32 %count, ptr %result)
  call void @save_exit(ptr %out, ptr %result)
  ret i64 %token
}

; ============================================================================
; Console Output (UTF-8 via lml/core)
; ============================================================================

define dso_local void @cli_out_n(ptr %s, i32 %len) nounwind {
entry:
  call void @lml_stdout_write(ptr %s, i32 %len)
  ret void
}

define dso_local void @cli_out(ptr %s) nounwind {
entry:
  %n = call i32 @lml_str_len(ptr %s)
  call void @lml_stdout_write(ptr %s, i32 %n)
  ret void
}

define dso_local void @cli_err(ptr %s) nounwind {
entry:
  %n = call i32 @lml_str_len(ptr %s)
  call void @lml_stderr_write(ptr %s, i32 %n)
  ret void
}

define dso_local void @cli_out_u32(i32 %v) nounwind {
entry:
  %w = zext i32 %v to i64
  call void @cli_out_u64(i64 %w)
  ret void
}

define dso_local void @cli_out_u64(i64 %v) nounwind {
entry:
  %tmp = alloca [24 x i8], align 1
  %is_z = icmp eq i64 %v, 0
  br i1 %is_z, label %zero, label %loop
zero:
  store i8 48, ptr %tmp, align 1
  call void @lml_stdout_write(ptr %tmp, i32 1)
  ret void
loop:
  %cur = phi i64 [ %v, %entry ], [ %q, %loop ]
  %pos = phi i32 [ 24, %entry ], [ %pos1, %loop ]
  %q = udiv i64 %cur, 10
  %r = urem i64 %cur, 10
  %r8 = trunc i64 %r to i8
  %ch = add i8 %r8, 48
  %pos1 = sub i32 %pos, 1
  %p64 = zext i32 %pos1 to i64
  %dp = getelementptr i8, ptr %tmp, i64 %p64
  store i8 %ch, ptr %dp, align 1
  %more = icmp ne i64 %q, 0
  br i1 %more, label %loop, label %emit
emit:
  %len = sub i32 24, %pos1
  %sp = getelementptr i8, ptr %tmp, i64 %p64
  call void @lml_stdout_write(ptr %sp, i32 %len)
  ret void
}

; ============================================================================
; 64-bit Non-Cryptographic Hash (FNV-1a + SplitMix64 finalizer)
; ============================================================================

define dso_local i64 @cli_hash64(ptr captures(address_is_null) %data, i32 %len) nounwind memory(read) {
entry:
  %ok = icmp sgt i32 %len, 0
  %nonnull = icmp ne ptr %data, null
  %run = and i1 %ok, %nonnull
  br i1 %run, label %loop, label %fin
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %loop ]
  %h = phi i64 [ -3750763034362895579, %entry ], [ %h2, %loop ]
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %data, i64 %i64
  %b = load i8, ptr %p, align 1
  %b64 = zext i8 %b to i64
  %h1 = xor i64 %h, %b64
  %h2 = mul i64 %h1, 1099511628211
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %fin
fin:
  %hf0 = phi i64 [ -3750763034362895579, %entry ], [ %h2, %loop ]
  %s1 = lshr i64 %hf0, 30
  %x1 = xor i64 %hf0, %s1
  %m1 = mul i64 %x1, -4658895280553007687 ; 0xbf58476d1ce4e5b9
  %s2 = lshr i64 %m1, 27
  %x2 = xor i64 %m1, %s2
  %m2 = mul i64 %x2, -7723592293110705685 ; 0x94d049bb133111eb
  %s3 = lshr i64 %m2, 31
  %res = xor i64 %m2, %s3
  ret i64 %res
}

define dso_local i64 @cli_hash_cstr(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %empty, label %go
empty:
  %rz = call i64 @cli_hash64(ptr null, i32 0)
  ret i64 %rz
go:
  %n = call i32 @lml_str_len(ptr %s)
  %r = call i64 @cli_hash64(ptr %s, i32 %n)
  ret i64 %r
}

; ============================================================================
; Host paths and argument lists
; ============================================================================

; Use native path semantics for filesystem operations. Basename and stem are
; display helpers: they understand both separators, including on POSIX.
define dso_local i32 @cli_get_cwd(ptr %out, i32 %cap) nounwind {
entry:
  %n = call i32 @lml_fs_get_cwd(ptr %out, i32 %cap)
  ret i32 %n
}

define dso_local void @cli_path_norm_slashes(ptr %path) nounwind {
entry:
  call void @lml_path_normalize_separators_inplace(ptr %path)
  ret void
}

define dso_local i32 @cli_path_is_abs(ptr captures(none) %path) nounwind memory(argmem: read) {
entry:
  %r = call i32 @lml_path_is_absolute(ptr %path)
  ret i32 %r
}

define dso_local i32 @cli_path_join(ptr %base, ptr %rel, ptr %out, i32 %cap) nounwind {
entry:
  %ok = call i32 @lml_path_resolve_lexical(ptr %base, ptr %rel, ptr %out, i32 %cap)
  ret i32 %ok
}

define dso_local void @cli_path_basename(ptr %path, ptr %out, i32 %cap) nounwind {
entry:
  call void @lml_path_basename_into(ptr %path, ptr %out, i32 %cap)
  ret void
}

define dso_local void @cli_path_stem(ptr %path, ptr %out, i32 %cap) nounwind {
entry:
  call void @lml_path_stem_into(ptr %path, ptr %out, i32 %cap)
  ret void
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
  %sep = call i8 @cli_path_sep()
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
  %is_sep = icmp eq i8 %c, %sep
  br i1 %is_sep, label %cut, label %scan
cut:
  %is_z = icmp eq i32 %im1, 0
  br i1 %is_z, label %keep_sep, label %chk_drv_root
keep_sep:
  %p1 = getelementptr i8, ptr %out, i64 1
  store i8 0, ptr %p1, align 1
  ret void
chk_drv_root:
  %is_idx2 = icmp eq i32 %im1, 2
  %windows = icmp eq i8 %sep, 92
  %maybe_drive = and i1 %windows, %is_idx2
  br i1 %maybe_drive, label %chk_col, label %cut_here
chk_col:
  %dp1 = getelementptr i8, ptr %out, i64 1
  %dc1 = load i8, ptr %dp1, align 1
  %is_drv = icmp eq i8 %dc1, 58 ; ':'
  br i1 %is_drv, label %keep_root, label %cut_here
keep_root:
  %p3 = getelementptr i8, ptr %out, i64 3
  store i8 0, ptr %p3, align 1
  ret void
cut_here:
  store i8 0, ptr %cp, align 1
  ret void
use_dot:
  %cd = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr @oc_dot)
  ret void
}

; Sanitizes arbitrary string/path into safe filename token (alnum, '-', '_' only)
define dso_local void @cli_path_sanitize_id(ptr %src, ptr %out, i32 %cap) nounwind {
entry:
  %bad = icmp sle i32 %cap, 0
  br i1 %bad, label %done, label %prep
prep:
  %lim = sub i32 %cap, 1
  br label %loop
loop:
  %i = phi i32 [ 0, %prep ], [ %i1, %store_c ]
  %at_lim = icmp sge i32 %i, %lim
  br i1 %at_lim, label %term, label %read
read:
  %i64 = zext i32 %i to i64
  %sp = getelementptr i8, ptr %src, i64 %i64
  %c = load i8, ptr %sp, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %term, label %map
map:
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %is_d = and i1 %d1, %d2
  %u1 = icmp uge i8 %c, 65
  %u2 = icmp ule i8 %c, 90
  %is_u = and i1 %u1, %u2
  %l1 = icmp uge i8 %c, 97
  %l2 = icmp ule i8 %c, 122
  %is_l = and i1 %l1, %l2
  %is_dash = icmp eq i8 %c, 45
  %a1 = or i1 %is_d, %is_u
  %a2 = or i1 %is_l, %is_dash
  %ok = or i1 %a1, %a2
  %oc = select i1 %ok, i8 %c, i8 95 ; '_'
  br label %store_c
store_c:
  %dp = getelementptr i8, ptr %out, i64 %i64
  store i8 %oc, ptr %dp, align 1
  %i1 = add i32 %i, 1
  br label %loop
term:
  %t64 = zext i32 %i to i64
  %tp = getelementptr i8, ptr %out, i64 %t64
  store i8 0, ptr %tp, align 1
  br label %done
done:
  ret void
}

define dso_local i32 @cli_should_skip_dir(ptr captures(address_is_null) %name) nounwind memory(read) {
entry:
  %s1 = call i32 @lml_str_eq_ascii_icase(ptr %name, ptr @s_skip_git)
  %s2 = call i32 @lml_str_eq_ascii_icase(ptr %name, ptr @s_skip_build)
  %s3 = call i32 @lml_str_eq_ascii_icase(ptr %name, ptr @s_skip_lml)
  %s4 = call i32 @lml_str_eq_ascii_icase(ptr %name, ptr @s_skip_target)
  %s5 = call i32 @lml_str_eq_ascii_icase(ptr %name, ptr @s_skip_nm)
  %s6 = call i32 @lml_str_eq_ascii_icase(ptr %name, ptr @s_skip_priv)
  %a1 = or i32 %s1, %s2
  %a2 = or i32 %s3, %s4
  %a3 = or i32 %s5, %s6
  %b1 = or i32 %a1, %a2
  %b2 = or i32 %b1, %a3
  ret i32 %b2
}

define dso_local void @cli_get_args(ptr %out_args) nounwind {
entry:
  %ok = call i32 @cli_get_args_checked(ptr %out_args)
  ret void
}

define dso_local void @cli_split_cmdline(ptr %cmdline_u8, ptr %out_args) nounwind {
entry:
  %ok = call i32 @cli_split_cmdline_checked(ptr %cmdline_u8, ptr %out_args)
  ret void
}

; Tokens are borrowed during the callback; lml_str_list_push_dup copies each one.
define hidden i32 @cli_split_cmdline_checked(ptr %cmdline_u8, ptr %out_args) nounwind {
entry:
  call void @lml_str_list_init(ptr %out_args)
  %r = call i32 @lml_cli_split_windows(ptr %cmdline_u8, ptr @lml_str_list_push_dup, ptr %out_args)
  %ok = icmp ne i32 %r, 0
  br i1 %ok, label %done, label %rollback
rollback:
  call void @lml_str_list_free(ptr %out_args)
  br label %done
done:
  ret i32 %r
}

define dso_local i32 @cli_run_proc(ptr %cmdline_u8, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code) nounwind {
entry:
  %args = alloca %struct.LmlStrList, align 8
  call void @cli_split_cmdline(ptr %cmdline_u8, ptr %args)
  %r = call i32 @cli_run_argv(ptr %args, ptr %cwd_u8, ptr %capture_buf, ptr %out_exit_code)
  call void @lml_str_list_free(ptr %args)
  ret i32 %r
}

; ============================================================================
; Shared Security Validators, Opt Parser, & Zero-CRT Verifier Parser (C2 / H2 / M5 / M6)
; ============================================================================

@oc_dot = private unnamed_addr constant [2 x i8] c".\00", align 1
@oc_dotdot = private unnamed_addr constant [3 x i8] c"..\00", align 1
@oc_framework = private unnamed_addr constant [11 x i8] c"-framework\00", align 1
@oc_opt_oz = private unnamed_addr constant [3 x i8] c"Oz\00", align 1
@oc_opt_o0 = private unnamed_addr constant [3 x i8] c"O0\00", align 1
@oc_opt_o1 = private unnamed_addr constant [3 x i8] c"O1\00", align 1
@oc_opt_o2 = private unnamed_addr constant [3 x i8] c"O2\00", align 1
@oc_opt_o3 = private unnamed_addr constant [3 x i8] c"O3\00", align 1
@oc_lto_full = private unnamed_addr constant [5 x i8] c"full\00", align 1
@oc_lto_thin = private unnamed_addr constant [5 x i8] c"thin\00", align 1
@oc_nl = private unnamed_addr constant [2 x i8] c"\0A\00", align 1

@oc_vp_needed = private unnamed_addr constant [16 x i8] c"neededlibraries\00", align 1
@oc_vp_rbrack = private unnamed_addr constant [2 x i8] c"]\00", align 1
@oc_vp_file = private unnamed_addr constant [6 x i8] c"file:\00", align 1
@oc_vp_name = private unnamed_addr constant [6 x i8] c"name:\00", align 1
@oc_vp_libsys = private unnamed_addr constant [27 x i8] c"/usr/lib/libSystem.B.dylib\00", align 1
@oc_vp_sysfw = private unnamed_addr constant [28 x i8] c"/System/Library/Frameworks/\00", align 1
@oc_vp_libobjc = private unnamed_addr constant [18 x i8] c"/usr/lib/libobjc.\00", align 1

@oc_fmt = private unnamed_addr constant [8 x i8] c"format:\00"
@oc_elf_x = private unnamed_addr constant [21 x i8] c"format: elf64-x86-64\00"
@oc_elf_a = private unnamed_addr constant [28 x i8] c"format: elf64-littleaarch64\00"
@oc_interp = private unnamed_addr constant [7 x i8] c"interp\00"
@oc_etype = private unnamed_addr constant [6 x i8] c"type:\00"
@oc_pt = private unnamed_addr constant [10 x i8] c"type: pt_\00"
@oc_exe = private unnamed_addr constant [17 x i8] c"type: executable\00"
@oc_coffx = private unnamed_addr constant [20 x i8] c"format: coff-x86-64\00"
@oc_coffa = private unnamed_addr constant [19 x i8] c"format: coff-arm64\00"
@oc_imp = private unnamed_addr constant [9 x i8] c"import {\00"
@oc_delay = private unnamed_addr constant [14 x i8] c"delayimport {\00"
@oc_end = private unnamed_addr constant [2 x i8] c"}\00"
@oc_kernel = private unnamed_addr constant [13 x i8] c"kernel32.dll\00"
@oc_x64 = private unnamed_addr constant [13 x i8] c"arch: x86_64\00"
@oc_arm = private unnamed_addr constant [14 x i8] c"arch: aarch64\00"
@oc_width = private unnamed_addr constant [19 x i8] c"addresssize: 64bit\00"
@oc_compat = private unnamed_addr constant [25 x i8] c" (compatibility version \00"
@oc_current = private unnamed_addr constant [19 x i8] c", current version \00"
@oc_up = private unnamed_addr constant [5 x i8] c"/../\00"
@oc_upend = private unnamed_addr constant [4 x i8] c"/..\00"
@oc_dylib = private unnamed_addr constant [7 x i8] c".dylib\00"
@oc_slash = private unnamed_addr constant [2 x i8] c"/\00"
@oc_colon = private unnamed_addr constant [2 x i8] c":\00"
@oc_dlls1 = private unnamed_addr constant [11 x i8] c"user32.dll\00"
@oc_dlls2 = private unnamed_addr constant [13 x i8] c"advapi32.dll\00"
@oc_dlls3 = private unnamed_addr constant [12 x i8] c"shell32.dll\00"
@oc_dlls4 = private unnamed_addr constant [10 x i8] c"ole32.dll\00"
@oc_dlls5 = private unnamed_addr constant [13 x i8] c"oleaut32.dll\00"
@oc_dlls6 = private unnamed_addr constant [11 x i8] c"ws2_32.dll\00"
@oc_dlls7 = private unnamed_addr constant [10 x i8] c"gdi32.dll\00"
@oc_dlls8 = private unnamed_addr constant [13 x i8] c"comdlg32.dll\00"
@oc_dlls9 = private unnamed_addr constant [13 x i8] c"comctl32.dll\00"
@oc_dlls10 = private unnamed_addr constant [11 x i8] c"bcrypt.dll\00"
@oc_dlls11 = private unnamed_addr constant [12 x i8] c"crypt32.dll\00"
@oc_dlls12 = private unnamed_addr constant [10 x i8] c"ntdll.dll\00"
@oc_dlls13 = private unnamed_addr constant [15 x i8] c"kernelbase.dll\00"
@oc_dlls14 = private unnamed_addr constant [12 x i8] c"shlwapi.dll\00"
@oc_dlls15 = private unnamed_addr constant [12 x i8] c"version.dll\00"
@oc_dlls16 = private unnamed_addr constant [10 x i8] c"winmm.dll\00"
@oc_dlls17 = private unnamed_addr constant [12 x i8] c"winhttp.dll\00"
@oc_dlls18 = private unnamed_addr constant [12 x i8] c"wininet.dll\00"
@oc_dlls19 = private unnamed_addr constant [11 x i8] c"rpcrt4.dll\00"
@oc_dlls20 = private unnamed_addr constant [12 x i8] c"secur32.dll\00"
@oc_dlls21 = private unnamed_addr constant [13 x i8] c"setupapi.dll\00"
@oc_dlls22 = private unnamed_addr constant [13 x i8] c"iphlpapi.dll\00"
@oc_dlls23 = private unnamed_addr constant [11 x i8] c"dnsapi.dll\00"
@oc_dlls24 = private unnamed_addr constant [12 x i8] c"userenv.dll\00"
@oc_dlls25 = private unnamed_addr constant [10 x i8] c"psapi.dll\00"
@oc_dlls26 = private unnamed_addr constant [13 x i8] c"normaliz.dll\00"
@oc_dlls27 = private unnamed_addr constant [12 x i8] c"dbghelp.dll\00"
@oc_dlls28 = private unnamed_addr constant [10 x i8] c"imm32.dll\00"
@oc_dlls29 = private unnamed_addr constant [11 x i8] c"dwmapi.dll\00"
@oc_dlls30 = private unnamed_addr constant [12 x i8] c"uxtheme.dll\00"
@oc_dlls31 = private unnamed_addr constant [13 x i8] c"opengl32.dll\00"
@oc_dlls32 = private unnamed_addr constant [10 x i8] c"d3d11.dll\00"
@oc_dlls33 = private unnamed_addr constant [9 x i8] c"dxgi.dll\00"
@oc_dlls34 = private unnamed_addr constant [11 x i8] c"shcore.dll\00"
@oc_dlls35 = private unnamed_addr constant [37 x i8] c"api-ms-win-shcore-scaling-l1-1-1.dll\00"
@oc_dlls36 = private unnamed_addr constant [10 x i8] c"dxva2.dll\00"
@oc_dlls = private constant [38 x ptr] [
  ptr @oc_kernel, ptr @oc_dlls1, ptr @oc_dlls2, ptr @oc_dlls3, ptr @oc_dlls4,
  ptr @oc_dlls5, ptr @oc_dlls6, ptr @oc_dlls7, ptr @oc_dlls8, ptr @oc_dlls9,
  ptr @oc_dlls10, ptr @oc_dlls11, ptr @oc_dlls12, ptr @oc_dlls13, ptr @oc_dlls14,
  ptr @oc_dlls15, ptr @oc_dlls16, ptr @oc_dlls17, ptr @oc_dlls18, ptr @oc_dlls19,
  ptr @oc_dlls20, ptr @oc_dlls21, ptr @oc_dlls22, ptr @oc_dlls23, ptr @oc_dlls24,
  ptr @oc_dlls25, ptr @oc_dlls26, ptr @oc_dlls27, ptr @oc_dlls28, ptr @oc_dlls29,
  ptr @oc_dlls30, ptr @oc_dlls31, ptr @oc_dlls32, ptr @oc_dlls33, ptr @oc_dlls34,
  ptr @oc_dlls35, ptr @oc_dlls36, ptr null
]

@oc_field0 = private unnamed_addr constant [21 x i8] c"importlookuptablerva\00"
@oc_field1 = private unnamed_addr constant [22 x i8] c"importaddresstablerva\00"
@oc_field2 = private unnamed_addr constant [7 x i8] c"symbol\00"
@oc_field3 = private unnamed_addr constant [11 x i8] c"attributes\00"
@oc_field4 = private unnamed_addr constant [13 x i8] c"modulehandle\00"
@oc_field5 = private unnamed_addr constant [19 x i8] c"importaddresstable\00"
@oc_field6 = private unnamed_addr constant [16 x i8] c"importnametable\00"
@oc_field7 = private unnamed_addr constant [22 x i8] c"bounddelayimporttable\00"
@oc_field8 = private unnamed_addr constant [23 x i8] c"unloaddelayimporttable\00"
@oc_field9 = private unnamed_addr constant [8 x i8] c"address\00"
@oc_fields = private constant [11 x ptr] [
  ptr @oc_field0, ptr @oc_field1, ptr @oc_field2, ptr @oc_field3, ptr @oc_field4,
  ptr @oc_field5, ptr @oc_field6, ptr @oc_field7, ptr @oc_field8, ptr @oc_field9,
  ptr null
]

@oc_mcrt_1 = private unnamed_addr constant [7 x i8] c"libc++\00", align 1
@oc_mcrt_2 = private unnamed_addr constant [10 x i8] c"libstdc++\00", align 1
@oc_mcrt_3 = private unnamed_addr constant [7 x i8] c"libgcc\00", align 1
@oc_mcrt_4 = private unnamed_addr constant [14 x i8] c"/opt/homebrew\00", align 1
@oc_mcrt_5 = private unnamed_addr constant [11 x i8] c"/usr/local\00", align 1
@oc_mcrt_6 = private unnamed_addr constant [9 x i8] c"libswift\00", align 1
@oc_err_crt = private unnamed_addr constant [55 x i8] c"lml: ERROR: binary imports forbidden CRT/libc! Found: \00", align 1
@oc_err_crt_parse = private unnamed_addr constant [58 x i8] c"lml: ERROR: zero-CRT verifier produced unexpected output\0A\00", align 1

@oc_darwin0 = private unnamed_addr constant [8 x i8] c"-lazy-l\00"
@oc_darwin1 = private unnamed_addr constant [7 x i8] c"-lazy_\00"
@oc_darwin2 = private unnamed_addr constant [7 x i8] c"-load_\00"
@oc_darwin3 = private unnamed_addr constant [6 x i8] c"-lto_\00"
@oc_darwin4 = private unnamed_addr constant [6 x i8] c"-lto-\00"
@oc_darwin5 = private unnamed_addr constant [5 x i8] c"-ld_\00"
@oc_darwin6 = private unnamed_addr constant [6 x i8] c"-ld64\00"
@oc_darwin7 = private unnamed_addr constant [9 x i8] c"-linker_\00"
@oc_darwin_pfx = private constant [9 x ptr] [
  ptr @oc_darwin0, ptr @oc_darwin1, ptr @oc_darwin2, ptr @oc_darwin3,
  ptr @oc_darwin4, ptr @oc_darwin5, ptr @oc_darwin6, ptr @oc_darwin7,
  ptr null
]

define internal i1 @oc_starts_with_any(ptr %s, ptr %table) nounwind memory(read) {
entry:
  br label %loop
loop:
  %p = phi ptr [ %table, %entry ], [ %next, %check ]
  %v = load ptr, ptr %p
  %end = icmp eq ptr %v, null
  br i1 %end, label %no, label %check
check:
  %sw = call i32 @lml_str_starts_with(ptr %s, ptr %v)
  %match = icmp ne i32 %sw, 0
  %next = getelementptr ptr, ptr %p, i64 1
  br i1 %match, label %yes, label %loop
yes:
  ret i1 true
no:
  ret i1 false
}

define internal i1 @oc_member(ptr %s, ptr %table) nounwind memory(read) {
entry:
  br label %loop
loop:
  %p = phi ptr [ %table, %entry ], [ %next, %check ]
  %v = load ptr, ptr %p
  %end = icmp eq ptr %v, null
  br i1 %end, label %no, label %check
check:
  %eq = call i32 @lml_str_eq(ptr %s, ptr %v)
  %match = icmp ne i32 %eq, 0
  %next = getelementptr ptr, ptr %p, i64 1
  br i1 %match, label %yes, label %loop
yes:
  ret i1 true
no:
  ret i1 false
}

; DOS device names remain reserved with an extension. Fold only ASCII
; and stop at the first dot. The caller has already validated the alphabet.
define internal i1 @oc_device(ptr %s) nounwind memory(read) {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %next, %add ]
  %key = phi i32 [ 0, %entry ], [ %updated, %add ]
  %p = getelementptr i8, ptr %s, i32 %i
  %c = load i8, ptr %p
  %dot = icmp eq i8 %c, 46
  %nul = icmp eq i8 %c, 0
  %end = or i1 %dot, %nul
  br i1 %end, label %match, label %check
check:
  %long = icmp eq i32 %i, 4
  br i1 %long, label %no, label %add
add:
  %lc = call i8 @lml_ascii_lower(i8 %c)
  %byte = zext i8 %lc to i32
  %shift = shl i32 %key, 8
  %updated = or i32 %shift, %byte
  %next = add i32 %i, 1
  br label %loop
match:
  switch i32 %key, label %numbered [
    i32 6516590, label %yes ; con
    i32 7369326, label %yes ; prn
    i32 6387064, label %yes ; aux
    i32 7239020, label %yes ; nul
  ]
numbered:
  %prefix = lshr i32 %key, 8
  %com = icmp eq i32 %prefix, 6516589
  %lpt = icmp eq i32 %prefix, 7106676
  %port = or i1 %com, %lpt
  %last = trunc i32 %key to i8
  %n = sub i8 %last, 49
  %digit = icmp ult i8 %n, 9
  %reserved = and i1 %port, %digit
  ret i1 %reserved
yes:
  ret i1 true
no:
  ret i1 false
}

define internal i1 @oc_is_alnum(i8 %c) nounwind memory(none) {
entry:
  %a1 = icmp uge i8 %c, 65
  %a2 = icmp ule i8 %c, 90
  %ua = and i1 %a1, %a2
  %b1 = icmp uge i8 %c, 97
  %b2 = icmp ule i8 %c, 122
  %la = and i1 %b1, %b2
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %dg = and i1 %d1, %d2
  %ab = or i1 %ua, %la
  %r = or i1 %ab, %dg
  ret i1 %r
}

define dso_local i32 @cli_validate_cpu_arg(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ok, label %chk_len
chk_len:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %ok, label %chk_first
chk_first:
  %bad_d = icmp eq i8 %c0, 45
  %bad_a = icmp eq i8 %c0, 64
  %bad_p = icmp eq i8 %c0, 46
  %b0 = or i1 %bad_d, %bad_a
  %b1 = or i1 %b0, %bad_p
  br i1 %b1, label %bad, label %loop
loop:
  %i = phi i32 [ 0, %chk_first ], [ %i1, %next ]
  %too = icmp sgt i32 %i, 63
  br i1 %too, label %bad, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %ok, label %chk_ch
chk_ch:
  %an = call i1 @oc_is_alnum(i8 %c)
  %is_dot = icmp eq i8 %c, 46
  %is_us = icmp eq i8 %c, 95
  %is_pl = icmp eq i8 %c, 43
  %is_mn = icmp eq i8 %c, 45
  %x1 = or i1 %an, %is_dot
  %x2 = or i1 %is_us, %is_pl
  %x3 = or i1 %x1, %x2
  %good = or i1 %x3, %is_mn
  br i1 %good, label %next, label %bad
next:
  %i1 = add i32 %i, 1
  br label %loop
ok:
  ret i32 1
bad:
  ret i32 0
}

define dso_local i32 @cli_validate_entry_sym(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ok, label %chk_emp
chk_emp:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %ok, label %chk_first
chk_first:
  %bad_d = icmp eq i8 %c0, 45
  %bad_s = icmp eq i8 %c0, 47
  %bad_a = icmp eq i8 %c0, 64
  %bad_p = icmp eq i8 %c0, 46
  %b0 = or i1 %bad_d, %bad_s
  %b1 = or i1 %bad_a, %bad_p
  %b2 = or i1 %b0, %b1
  %val = sub i8 %c0, 48
  %digit = icmp ult i8 %val, 10
  %reject = or i1 %b2, %digit
  br i1 %reject, label %bad, label %loop
loop:
  %i = phi i32 [ 0, %chk_first ], [ %i1, %next ]
  %too = icmp sgt i32 %i, 63
  br i1 %too, label %bad, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %ok, label %chk_ch
chk_ch:
  %an = call i1 @oc_is_alnum(i8 %c)
  %is_us = icmp eq i8 %c, 95
  %is_dot = icmp eq i8 %c, 46
  %is_dol = icmp eq i8 %c, 36
  %is_at = icmp eq i8 %c, 64
  %gt0 = icmp sgt i32 %i, 0
  %ok_at = and i1 %is_at, %gt0
  %x1 = or i1 %an, %is_us
  %x2 = or i1 %is_dot, %is_dol
  %x3 = or i1 %x1, %x2
  %good = or i1 %x3, %ok_at
  br i1 %good, label %next, label %bad
next:
  %i1 = add i32 %i, 1
  br label %loop
ok:
  ret i32 1
bad:
  ret i32 0
}

define dso_local i32 @cli_validate_proj_name(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %bad, label %chk_emp
chk_emp:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %bad, label %chk_dots
chk_dots:
  %ed1 = call i32 @lml_str_eq(ptr %s, ptr @oc_dot)
  %ed2 = call i32 @lml_str_eq(ptr %s, ptr @oc_dotdot)
  %ed = or i32 %ed1, %ed2
  %is_dot = icmp ne i32 %ed, 0
  %is_dash = icmp eq i8 %c0, 45
  %bad0 = or i1 %is_dot, %is_dash
  br i1 %bad0, label %bad, label %loop
loop:
  %i = phi i32 [ 0, %chk_dots ], [ %i1, %next ]
  %too = icmp sgt i32 %i, 127
  br i1 %too, label %bad, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %ok, label %chk_ch
chk_ch:
  %an = call i1 @oc_is_alnum(i8 %c)
  %is_dot2 = icmp eq i8 %c, 46
  %is_us = icmp eq i8 %c, 95
  %is_mn = icmp eq i8 %c, 45
  %x1 = or i1 %an, %is_dot2
  %x2 = or i1 %is_us, %is_mn
  %good = or i1 %x1, %x2
  br i1 %good, label %next, label %bad
next:
  %i1 = add i32 %i, 1
  br label %loop
ok:
  %last = getelementptr i8, ptr %p, i64 -1
  %byte = load i8, ptr %last
  %trailing = icmp eq i8 %byte, 46
  %device = call i1 @oc_device(ptr %s)
  %reject = or i1 %device, %trailing
  %result = select i1 %reject, i32 0, i32 1
  ret i32 %result
bad:
  ret i32 0
}

define internal i32 @oc_is_valid_dash_l(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %len = call i32 @lml_str_len(ptr %s)
  %lo = icmp slt i32 %len, 3
  %hi = icmp sgt i32 %len, 127
  %bad_l = or i1 %lo, %hi
  br i1 %bad_l, label %bad, label %chk_pfx
chk_pfx:
  %c0 = load i8, ptr %s, align 1
  %p1 = getelementptr i8, ptr %s, i64 1
  %c1 = load i8, ptr %p1, align 1
  %p2 = getelementptr i8, ptr %s, i64 2
  %c2 = load i8, ptr %p2, align 1
  %is_m = icmp eq i8 %c0, 45
  %is_l = icmp eq i8 %c1, 108
  %not_d = icmp ne i8 %c2, 45
  %not_p = icmp ne i8 %c2, 46
  %a1 = and i1 %is_m, %is_l
  %a2 = and i1 %not_d, %not_p
  %a3 = and i1 %a1, %a2
  br i1 %a3, label %loop, label %bad
loop:
  %i = phi i32 [ 2, %chk_pfx ], [ %i1, %next ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %ok, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %an = call i1 @oc_is_alnum(i8 %c)
  %is_dot = icmp eq i8 %c, 46
  %is_us = icmp eq i8 %c, 95
  %is_pl = icmp eq i8 %c, 43
  %is_mn = icmp eq i8 %c, 45
  %x1 = or i1 %an, %is_dot
  %x2 = or i1 %is_us, %is_pl
  %x3 = or i1 %x1, %x2
  %good = or i1 %x3, %is_mn
  br i1 %good, label %next, label %bad
next:
  %i1 = add i32 %i, 1
  br label %loop
ok:
  ret i32 1
bad:
  ret i32 0
}

define internal i32 @oc_is_valid_fw_name(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %len = call i32 @lml_str_len(ptr %s)
  %lo = icmp sle i32 %len, 0
  %hi = icmp sgt i32 %len, 127
  %bad_l = or i1 %lo, %hi
  br i1 %bad_l, label %bad, label %chk0
chk0:
  %c0 = load i8, ptr %s, align 1
  %not_d = icmp ne i8 %c0, 45
  %not_p = icmp ne i8 %c0, 46
  %ok0 = and i1 %not_d, %not_p
  br i1 %ok0, label %loop, label %bad
loop:
  %i = phi i32 [ 0, %chk0 ], [ %i1, %next ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %ok, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %an = call i1 @oc_is_alnum(i8 %c)
  %is_dot = icmp eq i8 %c, 46
  %is_us = icmp eq i8 %c, 95
  %is_pl = icmp eq i8 %c, 43
  %is_mn = icmp eq i8 %c, 45
  %x1 = or i1 %an, %is_dot
  %x2 = or i1 %is_us, %is_pl
  %x3 = or i1 %x1, %x2
  %good = or i1 %x3, %is_mn
  br i1 %good, label %next, label %bad
next:
  %i1 = add i32 %i, 1
  br label %loop
ok:
  ret i32 1
bad:
  ret i32 0
}

define internal i32 @oc_is_valid_win_lib(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %len = call i32 @lml_str_len(ptr %s)
  %lo = icmp slt i32 %len, 5
  %hi = icmp sgt i32 %len, 127
  %bad_l = or i1 %lo, %hi
  br i1 %bad_l, label %bad, label %chk0
chk0:
  %c0 = load i8, ptr %s, align 1
  %not_d = icmp ne i8 %c0, 45
  %not_p = icmp ne i8 %c0, 46
  %ok0 = and i1 %not_d, %not_p
  br i1 %ok0, label %chk_dd, label %bad
chk_dd:
  %dd = call i32 @lml_str_find(ptr %s, ptr @oc_dotdot)
  %has_dd = icmp sge i32 %dd, 0
  br i1 %has_dd, label %bad, label %chk_ext
chk_ext:
  %i_dot = sub i32 %len, 4
  %i_l = sub i32 %len, 3
  %i_i = sub i32 %len, 2
  %i_b = sub i32 %len, 1
  %pd = getelementptr i8, ptr %s, i32 %i_dot
  %pl = getelementptr i8, ptr %s, i32 %i_l
  %pi = getelementptr i8, ptr %s, i32 %i_i
  %pb = getelementptr i8, ptr %s, i32 %i_b
  %cd = load i8, ptr %pd, align 1
  %cl = load i8, ptr %pl, align 1
  %ci = load i8, ptr %pi, align 1
  %cb = load i8, ptr %pb, align 1
  %ll = call i8 @lml_ascii_lower(i8 %cl)
  %li = call i8 @lml_ascii_lower(i8 %ci)
  %lb = call i8 @lml_ascii_lower(i8 %cb)
  %ed = icmp eq i8 %cd, 46
  %el = icmp eq i8 %ll, 108
  %ei = icmp eq i8 %li, 105
  %eb = icmp eq i8 %lb, 98
  %e1 = and i1 %ed, %el
  %e2 = and i1 %ei, %eb
  %eok = and i1 %e1, %e2
  br i1 %eok, label %loop, label %bad
loop:
  %i = phi i32 [ 0, %chk_ext ], [ %i1, %next ]
  %end = icmp sge i32 %i, %len
  br i1 %end, label %ok, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %an = call i1 @oc_is_alnum(i8 %c)
  %is_dot = icmp eq i8 %c, 46
  %is_us = icmp eq i8 %c, 95
  %is_mn = icmp eq i8 %c, 45
  %x1 = or i1 %an, %is_dot
  %x2 = or i1 %is_us, %is_mn
  %good = or i1 %x1, %x2
  br i1 %good, label %next, label %bad
next:
  %i1 = add i32 %i, 1
  br label %loop
ok:
  ret i32 1
bad:
  ret i32 0
}

define dso_local i32 @cli_validate_lib_entries(ptr captures(none) %libs, i32 %os_kind) nounwind memory(read) {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %libs, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %ok
loop:
  %i = phi i32 [ 0, %entry ], [ %i_next, %step_ok ]
  %done = icmp sge i32 %i, %cnt
  br i1 %done, label %ok, label %rd
rd:
  %s = call ptr @lml_str_list_get(ptr %libs, i32 %i)
  %is_w = icmp eq i32 %os_kind, 0
  br i1 %is_w, label %chk_w, label %chk_l_or_m
chk_w:
  %vw = call i32 @oc_is_valid_win_lib(ptr %s)
  %bw = icmp ne i32 %vw, 0
  %iw1 = add i32 %i, 1
  br i1 %bw, label %step_ok, label %bad
chk_l_or_m:
  %is_m = icmp eq i32 %os_kind, 2
  br i1 %is_m, label %chk_m, label %chk_l
chk_l:
  %vl = call i32 @oc_is_valid_dash_l(ptr %s)
  %bl = icmp ne i32 %vl, 0
  %il1 = add i32 %i, 1
  br i1 %bl, label %step_ok, label %bad
chk_m:
  %efw = call i32 @lml_str_eq(ptr %s, ptr @oc_framework)
  %is_fw = icmp ne i32 %efw, 0
  br i1 %is_fw, label %chk_fw_arg, label %chk_m_l
chk_fw_arg:
  %ip1 = add i32 %i, 1
  %has_n = icmp slt i32 %ip1, %cnt
  br i1 %has_n, label %chk_fw_nm, label %bad
chk_fw_nm:
  %fw = call ptr @lml_str_list_get(ptr %libs, i32 %ip1)
  %vfw = call i32 @oc_is_valid_fw_name(ptr %fw)
  %bfw = icmp ne i32 %vfw, 0
  %im2 = add i32 %i, 2
  br i1 %bfw, label %step_ok, label %bad
chk_m_l:
  %vml = call i32 @oc_is_valid_dash_l(ptr %s)
  %lib = icmp ne i32 %vml, 0
  %option = call i1 @oc_starts_with_any(ptr %s, ptr @oc_darwin_pfx)
  %bml = select i1 %option, i1 false, i1 %lib
  %im1 = add i32 %i, 1
  br i1 %bml, label %step_ok, label %bad
step_ok:
  %i_next = phi i32 [ %iw1, %chk_w ], [ %il1, %chk_l ], [ %im2, %chk_fw_nm ], [ %im1, %chk_m_l ]
  br label %loop
ok:
  ret i32 -1
bad:
  ret i32 %i
}

define dso_local i32 @cli_parse_opt_mode(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ret_oz, label %chk_empty
chk_empty:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %ret_oz, label %chk_oz
chk_oz:
  %ez = call i32 @lml_str_eq_ascii_icase(ptr %s, ptr @oc_opt_oz)
  %bz = icmp ne i32 %ez, 0
  br i1 %bz, label %ret_oz, label %chk_o3
chk_o3:
  %e3 = call i32 @lml_str_eq_ascii_icase(ptr %s, ptr @oc_opt_o3)
  %b3 = icmp ne i32 %e3, 0
  br i1 %b3, label %ret_o3, label %chk_o2
chk_o2:
  %e2 = call i32 @lml_str_eq_ascii_icase(ptr %s, ptr @oc_opt_o2)
  %b2 = icmp ne i32 %e2, 0
  br i1 %b2, label %ret_o2, label %chk_o1
chk_o1:
  %e1 = call i32 @lml_str_eq_ascii_icase(ptr %s, ptr @oc_opt_o1)
  %b1 = icmp ne i32 %e1, 0
  br i1 %b1, label %ret_o1, label %chk_o0
chk_o0:
  %e0 = call i32 @lml_str_eq_ascii_icase(ptr %s, ptr @oc_opt_o0)
  %b0 = icmp ne i32 %e0, 0
  br i1 %b0, label %ret_o0, label %ret_bad
ret_o3:
  ret i32 4
ret_o2:
  ret i32 3
ret_o1:
  ret i32 2
ret_o0:
  ret i32 1
ret_oz:
  ret i32 0
ret_bad:
  ret i32 -1
}

; Parses LTO mode: null/""/"full" -> 0, "thin" -> 1, invalid -> -1.
define dso_local i32 @cli_parse_lto_mode(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ret_full, label %chk_empty
chk_empty:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %ret_full, label %chk_full
chk_full:
  %ef = call i32 @lml_str_eq_ascii_icase(ptr %s, ptr @oc_lto_full)
  %bf = icmp ne i32 %ef, 0
  br i1 %bf, label %ret_full, label %chk_thin
chk_thin:
  %et = call i32 @lml_str_eq_ascii_icase(ptr %s, ptr @oc_lto_thin)
  %bt = icmp ne i32 %et, 0
  br i1 %bt, label %ret_thin, label %ret_bad
ret_full:
  ret i32 0
ret_thin:
  ret i32 1
ret_bad:
  ret i32 -1
}

; Parses a positive decimal integer (1..65536). Returns -1 on invalid/0/overflow.
define dso_local i32 @cli_parse_pos_int(ptr captures(address_is_null) %s) nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %bad, label %chk_emp
chk_emp:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %bad, label %loop
loop:
  %i = phi i64 [ 0, %chk_emp ], [ %i1, %step ]
  %acc = phi i32 [ 0, %chk_emp ], [ %acc2, %step ]
  %p = getelementptr i8, ptr %s, i64 %i
  %c = load i8, ptr %p, align 1
  %end = icmp eq i8 %c, 0
  br i1 %end, label %fin, label %chk_dig
chk_dig:
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %is_d = and i1 %d1, %d2
  br i1 %is_d, label %step, label %bad
step:
  %dig8 = sub i8 %c, 48
  %dig = zext i8 %dig8 to i32
  %acc1 = mul i32 %acc, 10
  %acc2 = add i32 %acc1, %dig
  %too = icmp sgt i32 %acc2, 65536
  %i1 = add nuw i64 %i, 1
  br i1 %too, label %bad, label %loop
fin:
  %ok = icmp sgt i32 %acc, 0
  br i1 %ok, label %ret_val, label %bad
ret_val:
  ret i32 %acc
bad:
  ret i32 -1
}

define internal i32 @oc_reject_if_contains(ptr captures(address_is_null) %hay, ptr captures(address_is_null) %needle) nounwind memory(read) {
entry:
  %f = call i32 @lml_str_find(ptr %hay, ptr %needle)
  %hit = icmp sge i32 %f, 0
  %r = select i1 %hit, i32 0, i32 1
  ret i32 %r
}

; Length is authoritative. Reject embedded NUL, lone CR, and overlong
; lines before trimming. Mach-O install names retain their original case.
define internal i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %pos, ptr %out, i1 %preserve) nounwind {
entry:
  br label %loop
loop:
  %i = phi i32 [ %pos, %entry ], [ %next, %put ]
  %used = sub i32 %i, %pos
  %at_end = icmp eq i32 %i, %len
  br i1 %at_end, label %done, label %read
read:
  %p = getelementptr i8, ptr %data, i32 %i
  %c = load i8, ptr %p
  %next = add i32 %i, 1
  switch i8 %c, label %check [
    i8 0, label %fail
    i8 10, label %done
    i8 13, label %cr
  ]
cr:
  %more = icmp slt i32 %next, %len
  br i1 %more, label %crlf, label %fail
crlf:
  %q = getelementptr i8, ptr %data, i32 %next
  %lf = load i8, ptr %q
  %newline = icmp eq i8 %lf, 10
  %after = add i32 %next, 1
  br i1 %newline, label %done, label %fail
check:
  %room = icmp ult i32 %used, 511
  br i1 %room, label %put, label %fail
put:
  %lo = call i8 @lml_ascii_lower(i8 %c)
  %byte = select i1 %preserve, i8 %c, i8 %lo
  %dst = getelementptr i8, ptr %out, i32 %used
  store i8 %byte, ptr %dst
  br label %loop
done:
  %ret = phi i32 [ %i, %loop ], [ %next, %read ], [ %after, %crlf ]
  %end = getelementptr i8, ptr %out, i32 %used
  store i8 0, ptr %end
  call void @lml_str_trim_inplace(ptr %out)
  ret i32 %ret
fail:
  ret i32 -1
}

; Consume a dotted decimal version, returning the first byte after it.
define internal ptr @oc_version(ptr %s) nounwind {
entry:
  br label %loop
loop:
  %p = phi ptr [ %s, %entry ], [ %next, %step ]
  %need_digit = phi i1 [ true, %entry ], [ %dot, %step ]
  %c = load i8, ptr %p
  %v = sub i8 %c, 48
  %digit = icmp ult i8 %v, 10
  %dot = icmp eq i8 %c, 46
  %bad = select i1 %digit, i1 false, i1 %need_digit
  br i1 %bad, label %fail, label %step
step:
  %next = getelementptr i8, ptr %p, i64 1
  %more = or i1 %digit, %dot
  br i1 %more, label %loop, label %done
done:
  ret ptr %p
fail:
  ret ptr null
}

define internal i1 @oc_strip_version(ptr %line) nounwind {
entry:
  %at = call i32 @lml_str_find(ptr %line, ptr @oc_compat)
  %found = icmp sge i32 %at, 0
  br i1 %found, label %compat, label %done
compat:
  %cut = getelementptr i8, ptr %line, i32 %at
  %start = getelementptr i8, ptr %cut, i64 24
  %end = call ptr @oc_version(ptr %start)
  %valid = icmp ne ptr %end, null
  br i1 %valid, label %current, label %fail
current:
  %cur = call i32 @lml_str_starts_with(ptr %end, ptr @oc_current)
  %has = icmp ne i32 %cur, 0
  br i1 %has, label %parse, label %tail
parse:
  %v = getelementptr i8, ptr %end, i64 18
  %p = call ptr @oc_version(ptr %v)
  %ok = icmp ne ptr %p, null
  br i1 %ok, label %tail, label %fail
tail:
  %q = phi ptr [ %end, %current ], [ %p, %parse ]
  %c = load i8, ptr %q
  %close = icmp eq i8 %c, 41
  br i1 %close, label %check, label %fail
check:
  %r = getelementptr i8, ptr %q, i64 1
  %last = load i8, ptr %r
  %nul = icmp eq i8 %last, 0
  br i1 %nul, label %strip, label %fail
strip:
  store i8 0, ptr %cut
  br label %done
done:
  ret i1 true
fail:
  ret i1 false
}

define dso_local i32 @cli_verify_zero_crt_output(ptr %data, i32 %len, i32 %os_kind, i32 %has_libs, i32 %quiet) nounwind {
entry:
  %line = alloca [512 x i8], align 1
  %folded = alloca [512 x i8], align 1
  %system = alloca i1
  %format = alloca i32
  %block = alloca i32
  %named = alloca i1
  %file = alloca i1
  store i1 false, ptr %system
  store i1 false, ptr %file
  store i1 false, ptr %named
  store i32 0, ptr %format
  store i32 0, ptr %block
  %is_null = icmp eq ptr %data, null
  %emp = icmp sle i32 %len, 0
  %bad_in = or i1 %is_null, %emp
  br i1 %bad_in, label %err_parse, label %dispatch

dispatch:
  %is_l = icmp eq i32 %os_kind, 1
  %is_m = icmp eq i32 %os_kind, 2
  br i1 %is_l, label %elf_loop, label %chk_m_disp
chk_m_disp:
  br i1 %is_m, label %mac_loop, label %chk_win
chk_win:
  %is_w = icmp eq i32 %os_kind, 0
  br i1 %is_w, label %win_loop, label %err_parse

elf_loop:
  %epos = phi i32 [ 0, %dispatch ], [ %epos1, %elf_next ]
  %in_need = phi i32 [ 0, %dispatch ], [ %in_need_n, %elf_next ]
  %saw_sec = phi i32 [ 0, %dispatch ], [ %saw_sec_n, %elf_next ]
  %saw_cls = phi i32 [ 0, %dispatch ], [ %saw_cls_n, %elf_next ]
  %edone = icmp sge i32 %epos, %len
  br i1 %edone, label %elf_eof, label %elf_rd
elf_rd:
  %epos1 = call i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %epos, ptr %line, i1 false)
  %eerr = icmp slt i32 %epos1, 0
  br i1 %eerr, label %err_parse, label %e_valid
e_valid:
  %ec0 = load i8, ptr %line, align 1
  %el_emp = icmp eq i8 %ec0, 0
  br i1 %el_emp, label %elf_skip, label %elf_chk_state
elf_skip:
  br label %elf_next
elf_chk_state:
  %inside = icmp ne i32 %in_need, 0
  br i1 %inside, label %elf_in_sec, label %elf_look_hdr
elf_look_hdr:
  %sw_nh = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_needed)
  %is_nh = icmp ne i32 %sw_nh, 0
  br i1 %is_nh, label %elf_unique, label %elf_metadata
elf_unique:
  %first = icmp eq i32 %saw_sec, 0
  br i1 %first, label %elf_found_hdr, label %err_parse
elf_metadata:
  %fmt = call i32 @lml_str_starts_with(ptr %line, ptr @oc_fmt)
  %elf_x = call i32 @lml_str_eq(ptr %line, ptr @oc_elf_x)
  %elf_a = call i32 @lml_str_eq(ptr %line, ptr @oc_elf_a)
  %elf = or i32 %elf_x, %elf_a
  %wrong = icmp ne i32 %fmt, %elf
  %type = call i32 @lml_str_starts_with(ptr %line, ptr @oc_etype)
  %pt = call i32 @lml_str_starts_with(ptr %line, ptr @oc_pt)
  %exe = call i32 @lml_str_starts_with(ptr %line, ptr @oc_exe)
  %allowed = or i32 %pt, %exe
  %bad_type = icmp ne i32 %type, %allowed
  %bad_meta = or i1 %wrong, %bad_type
  %ip = call i32 @lml_str_find(ptr %line, ptr @oc_interp)
  %interp = icmp sge i32 %ip, 0
  %file_line = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_file)
  %is_file = icmp ne i32 %file_line, 0
  %invalid = select i1 %is_file, i1 false, i1 %interp
  %reject = or i1 %bad_meta, %invalid
  br i1 %reject, label %err_parse, label %elf_skip
elf_found_hdr:
  ; Strictly validate "neededlibraries" followed by optional ws, '[', optional ws, then either NUL (multiline) or ']' + NUL (empty single-line)
  br label %elf_ws1
elf_ws1:
  %h1 = phi i32 [ 15, %elf_found_hdr ], [ %h1n, %elf_ws1_step ]
  %h1_64 = zext i32 %h1 to i64
  %hp1 = getelementptr i8, ptr %line, i64 %h1_64
  %hc1 = load i8, ptr %hp1, align 1
  %h1_sp = icmp eq i8 %hc1, 32
  %h1_tb = icmp eq i8 %hc1, 9
  %h1_ws = or i1 %h1_sp, %h1_tb
  br i1 %h1_ws, label %elf_ws1_step, label %elf_chk_lb
elf_ws1_step:
  %h1n = add i32 %h1, 1
  br label %elf_ws1
elf_chk_lb:
  %is_lb = icmp eq i8 %hc1, 91 ; '['
  br i1 %is_lb, label %elf_ws2_start, label %err_parse
elf_ws2_start:
  %h2_0 = add i32 %h1, 1
  br label %elf_ws2
elf_ws2:
  %h2 = phi i32 [ %h2_0, %elf_ws2_start ], [ %h2n, %elf_ws2_step ]
  %h2_64 = zext i32 %h2 to i64
  %hp2 = getelementptr i8, ptr %line, i64 %h2_64
  %hc2 = load i8, ptr %hp2, align 1
  %h2_sp = icmp eq i8 %hc2, 32
  %h2_tb = icmp eq i8 %hc2, 9
  %h2_ws = or i1 %h2_sp, %h2_tb
  br i1 %h2_ws, label %elf_ws2_step, label %elf_chk_after_lb
elf_ws2_step:
  %h2n = add i32 %h2, 1
  br label %elf_ws2
elf_chk_after_lb:
  %is_end_open = icmp eq i8 %hc2, 0
  br i1 %is_end_open, label %elf_hdr_open, label %elf_chk_close_1l
elf_chk_close_1l:
  %is_rb1 = icmp eq i8 %hc2, 93 ; ']'
  br i1 %is_rb1, label %elf_chk_trail, label %err_crt_line
elf_chk_trail:
  %h3 = add i32 %h2, 1
  %h3_64 = zext i32 %h3 to i64
  %hp3 = getelementptr i8, ptr %line, i64 %h3_64
  %hc3 = load i8, ptr %hp3, align 1
  %is_end_1l = icmp eq i8 %hc3, 0
  br i1 %is_end_1l, label %elf_hdr_1l, label %err_parse
elf_hdr_1l:
  br label %elf_next
elf_hdr_open:
  br label %elf_next
elf_in_sec:
  %eq_rb = call i32 @lml_str_eq(ptr %line, ptr @oc_vp_rbrack)
  %is_rb = icmp ne i32 %eq_rb, 0
  br i1 %is_rb, label %elf_close, label %err_crt_line
elf_close:
  br label %elf_next
elf_next:
  %in_need_n = phi i32 [ %in_need, %elf_skip ], [ 0, %elf_hdr_1l ], [ 1, %elf_hdr_open ], [ 0, %elf_close ]
  %saw_sec_n = phi i32 [ %saw_sec, %elf_skip ], [ 1, %elf_hdr_1l ], [ 1, %elf_hdr_open ], [ %saw_sec, %elf_close ]
  %saw_cls_n = phi i32 [ %saw_cls, %elf_skip ], [ 1, %elf_hdr_1l ], [ %saw_cls, %elf_hdr_open ], [ 1, %elf_close ]
  br label %elf_loop
elf_eof:
  %e_ok1 = icmp ne i32 %saw_sec, 0
  %e_ok2 = icmp ne i32 %saw_cls, 0
  %e_ok = and i1 %e_ok1, %e_ok2
  br i1 %e_ok, label %ret1, label %err_parse

; llvm-readobj --coff-imports. A complete named import is PE evidence
; absent from plain COFF objects. State 0 outside, 1 regular, 2 delay,
; 3 a symbol record nested within a delay import.
win_loop:
  %wpos = phi i32 [ 0, %chk_win ], [ %wpos1, %win_next ]
  %state = load i32, ptr %block
  %outside = icmp eq i32 %state, 0
  %done = icmp eq i32 %wpos, %len
  br i1 %done, label %win_eof, label %win_rd
win_rd:
  %wpos1 = call i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %wpos, ptr %line, i1 false)
  %werr = icmp slt i32 %wpos1, 0
  br i1 %werr, label %err_parse, label %win_valid
win_valid:
  %c = load i8, ptr %line
  %empty = icmp eq i8 %c, 0
  br i1 %empty, label %win_next, label %win_dispatch
win_dispatch:
  %imp = call i32 @lml_str_eq(ptr %line, ptr @oc_imp)
  %delay = call i32 @lml_str_eq(ptr %line, ptr @oc_delay)
  %start = or i32 %imp, %delay
  %opening = icmp ne i32 %start, 0
  %is_named = load i1, ptr %named
  %machine = load i32, ptr %format
  %ready = icmp ne i32 %machine, 0
  br i1 %opening, label %win_open, label %win_other
win_open:
  br i1 %outside, label %win_top, label %win_nested
win_top:
  %which = add i32 %delay, 1
  store i32 %which, ptr %block
  store i1 false, ptr %named
  br i1 %ready, label %win_next, label %err_parse
win_nested:
  %outer = icmp eq i32 %state, 2
  %regular = icmp eq i32 %imp, 1
  %nested = and i1 %outer, %regular
  %valid_nested = and i1 %nested, %is_named
  store i32 3, ptr %block
  br i1 %valid_nested, label %win_next, label %err_parse
win_other:
  br i1 %outside, label %win_header, label %win_field
win_header:
  %file_seen = load i1, ptr %file
  %isfile = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_file)
  %file_header = icmp ne i32 %isfile, 0
  br i1 %file_header, label %win_file, label %win_format
win_file:
  %flen = call i32 @lml_str_len(ptr %line)
  %short = icmp ule i32 %flen, 5
  %invalid_file = or i1 %short, %file_seen
  store i1 true, ptr %file
  br i1 %invalid_file, label %err_parse, label %win_next
win_format:
  %x = call i32 @lml_str_eq(ptr %line, ptr @oc_coffx)
  %a = call i32 @lml_str_eq(ptr %line, ptr @oc_coffa)
  %xf = sub i32 %x, %a
  %known = icmp ne i32 %xf, 0
  br i1 %known, label %win_set, label %win_arch
win_set:
  store i32 %xf, ptr %format
  %order = select i1 %ready, i1 false, i1 %file_seen
  br i1 %order, label %win_next, label %err_parse
win_arch:
  %ax = call i32 @lml_str_eq(ptr %line, ptr @oc_x64)
  %aa = call i32 @lml_str_eq(ptr %line, ptr @oc_arm)
  %arch = sub i32 %ax, %aa
  %same = icmp eq i32 %arch, %machine
  %width = call i32 @lml_str_eq(ptr %line, ptr @oc_width)
  %wide = icmp ne i32 %width, 0
  %metadata = or i1 %same, %wide
  %valid_header = and i1 %ready, %metadata
  br i1 %valid_header, label %win_next, label %err_parse
win_field:
  %brace = call i32 @lml_str_eq(ptr %line, ptr @oc_end)
  %closing = icmp ne i32 %brace, 0
  br i1 %closing, label %win_close, label %win_name
win_close:
  %inner = icmp eq i32 %state, 3
  %new_state = select i1 %inner, i32 2, i32 0
  store i32 %new_state, ptr %block
  br i1 %is_named, label %win_next, label %err_parse
win_name:
  %name = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_name)
  %is_name = icmp ne i32 %name, 0
  br i1 %is_name, label %win_check, label %win_info
win_info:
  %colon = call i32 @lml_str_find(ptr %line, ptr @oc_colon)
  %field = icmp sgt i32 %colon, 0
  %info = and i1 %field, %is_named
  br i1 %info, label %win_key, label %err_parse
win_key:
  ; Only accept fields emitted by --coff-imports, never a second
  ; format, file or misspelled name inside an import block.
  %separator = getelementptr i8, ptr %line, i32 %colon
  store i8 0, ptr %separator
  %recognized = call i1 @oc_member(ptr %line, ptr @oc_fields)
  %value = getelementptr i8, ptr %separator, i64 1
  %first_byte = load i8, ptr %value
  %has_value = icmp ne i8 %first_byte, 0
  %valid_info = and i1 %recognized, %has_value
  br i1 %valid_info, label %win_next, label %err_parse
win_check:
  %dll = getelementptr i8, ptr %line, i64 5
  call void @lml_str_trim_inplace(ptr %dll)
  ; Exact membership excludes every CRT family, paths, and empty names.
  %member = call i1 @oc_member(ptr %dll, ptr @oc_dlls)
  %unique = select i1 %is_named, i1 false, i1 %member
  br i1 %unique, label %win_accept, label %err_crt_line
win_accept:
  store i1 true, ptr %named
  %k = call i32 @lml_str_eq(ptr %dll, ptr @oc_kernel)
  %kernel = icmp ne i32 %k, 0
  %previous = load i1, ptr %system
  %have = or i1 %previous, %kernel
  store i1 %have, ptr %system
  br label %win_next
win_next:
  br label %win_loop
win_eof:
  %required = load i1, ptr %system
  %complete = and i1 %required, %outside
  br i1 %complete, label %ret1, label %err_parse

mac_loop:
  %mpos = phi i32 [ 0, %chk_m_disp ], [ %mpos1, %mac_next ]
  %saw_hdr = phi i32 [ 0, %chk_m_disp ], [ %saw_hdr_n, %mac_next ]
  %mdone = icmp sge i32 %mpos, %len
  br i1 %mdone, label %mac_eof, label %mac_rd
mac_rd:
  %mpos1 = call i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %mpos, ptr %line, i1 true)
  %merr = icmp slt i32 %mpos1, 0
  br i1 %merr, label %err_parse, label %m_valid
m_valid:
  %mc0 = load i8, ptr %line, align 1
  %ml_emp = icmp eq i8 %mc0, 0
  br i1 %ml_emp, label %mac_skip, label %mac_chk_hdr
mac_chk_hdr:
  %mlen = call i32 @lml_str_len(ptr %line)
  %mlm1 = sub i32 %mlen, 1
  %last_p = getelementptr i8, ptr %line, i32 %mlm1
  %last_c = load i8, ptr %last_p, align 1
  %is_hdr = icmp eq i8 %last_c, 58
  br i1 %is_hdr, label %mac_got_hdr, label %mac_entry
mac_got_hdr:
  %initial = icmp eq i32 %saw_hdr, 0
  %nonempty = icmp ugt i32 %mlen, 1
  %header_ok = and i1 %initial, %nonempty
  br i1 %header_ok, label %mac_next, label %err_parse
mac_entry:
  %no_hdr_yet = icmp eq i32 %saw_hdr, 0
  br i1 %no_hdr_yet, label %err_parse, label %mac_extract
mac_extract:
  %version_ok = call i1 @oc_strip_version(ptr %line)
  %safe = call i32 @oc_reject_if_contains(ptr %line, ptr @oc_up)
  %suffix = call i32 @lml_str_ends_with(ptr %line, ptr @oc_upend)
  %trail = call i32 @lml_str_ends_with(ptr %line, ptr @oc_slash)
  %bad_end = or i32 %suffix, %trail
  %path_ok = icmp ugt i32 %safe, %bad_end
  %install_ok = and i1 %version_ok, %path_ok
  br i1 %install_ok, label %mac_validate, label %err_parse
mac_validate:
  br label %mac_fold
mac_fold:
  %idx = phi i32 [ 0, %mac_validate ], [ %inc, %mac_fold ]
  %src = getelementptr i8, ptr %line, i32 %idx
  %dst = getelementptr i8, ptr %folded, i32 %idx
  %byte = load i8, ptr %src
  %lower = call i8 @lml_ascii_lower(i8 %byte)
  store i8 %lower, ptr %dst
  %inc = add i32 %idx, 1
  %end = icmp eq i8 %byte, 0
  br i1 %end, label %mac_deny, label %mac_fold
mac_deny:
  %m1 = call i32 @oc_reject_if_contains(ptr %folded, ptr @oc_mcrt_1)
  %m2 = call i32 @oc_reject_if_contains(ptr %folded, ptr @oc_mcrt_2)
  %m3 = call i32 @oc_reject_if_contains(ptr %folded, ptr @oc_mcrt_3)
  %m4 = call i32 @oc_reject_if_contains(ptr %folded, ptr @oc_mcrt_4)
  %m5 = call i32 @oc_reject_if_contains(ptr %folded, ptr @oc_mcrt_5)
  %m6 = call i32 @oc_reject_if_contains(ptr %folded, ptr @oc_mcrt_6)
  %ma = and i32 %m1, %m2
  %mb = and i32 %m3, %m4
  %mc = and i32 %m5, %m6
  %md = and i32 %ma, %mb
  %mok = and i32 %md, %mc
  %m_clean = icmp ne i32 %mok, 0
  br i1 %m_clean, label %mac_allow, label %err_crt_line
mac_allow:
  %is_sys = call i32 @lml_str_eq(ptr %line, ptr @oc_vp_libsys)
  %b_sys = icmp ne i32 %is_sys, 0
  br i1 %b_sys, label %mac_system, label %mac_chk_libs
mac_system:
  store i1 true, ptr %system
  br label %mac_skip
mac_chk_libs:
  %allow_extra = icmp ne i32 %has_libs, 0
  br i1 %allow_extra, label %mac_allow_sys, label %err_crt_line
mac_allow_sys:
  %is_fw = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_sysfw)
  %is_ob = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_libobjc)
  %objc = icmp ne i32 %is_ob, 0
  br i1 %objc, label %mac_objc, label %mac_framework
mac_objc:
  %tail = getelementptr i8, ptr %line, i64 17
  %simple = call i32 @oc_reject_if_contains(ptr %tail, ptr @oc_slash)
  %dylib = call i32 @lml_str_ends_with(ptr %line, ptr @oc_dylib)
  %ob_ok = and i32 %simple, %dylib
  br label %mac_framework
mac_framework:
  %ok_ex = phi i32 [ %is_fw, %mac_allow_sys ], [ %ob_ok, %mac_objc ]
  %b_ex = icmp ne i32 %ok_ex, 0
  br i1 %b_ex, label %mac_skip, label %err_crt_line
mac_skip:
  br label %mac_next
mac_next:
  %saw_hdr_n = phi i32 [ 1, %mac_got_hdr ], [ %saw_hdr, %mac_skip ]
  br label %mac_loop
mac_eof:
  %m_ok = load i1, ptr %system
  br i1 %m_ok, label %ret1, label %err_parse

err_crt_line:
  %q1 = icmp ne i32 %quiet, 0
  br i1 %q1, label %ret0, label %pr_crt_line
pr_crt_line:
  call void @cli_err(ptr @oc_err_crt)
  call void @cli_err(ptr %line)
  call void @cli_err(ptr @oc_nl)
  ret i32 0

err_parse:
  %q3 = icmp ne i32 %quiet, 0
  br i1 %q3, label %ret0, label %pr_parse
pr_parse:
  call void @cli_err(ptr @oc_err_crt_parse)
  ret i32 0

ret1:
  ret i32 1
ret0:
  ret i32 0
}
