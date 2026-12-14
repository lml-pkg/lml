; cli/os_common.ll -- Cross-platform CLI helpers: dynamic string list
; (LmlStrList), stdout/stderr output, OS-neutral path utilities, and quoted
; command-line tokenizer. Zero OS-specific imports.

%struct.LmlByteBuf = type { ptr, i32, i32 }
; Dynamic list of heap-allocated NUL-terminated UTF-8 strings
; 0: items (ptr to ptr*), 1: len (i32), 2: cap (i32)
%struct.LmlStrList = type { ptr, i32, i32 }

; lml/core imports
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @lml_alloc_zero(i64)
declare ptr @lml_realloc(ptr, i64)
declare void @lml_free(ptr)
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_u8(ptr, i8)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_icase(ptr, ptr)
declare i32 @lml_str_starts_with(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
declare void @lml_str_trim_inplace(ptr)
declare i8 @lml_ascii_lower(i8)
declare void @lml_stdout_write(ptr, i32)
declare void @lml_stderr_write(ptr, i32)

; Directory skip list for recursive `.ll` scanning
@s_skip_git = private unnamed_addr constant [5 x i8] c".git\00", align 1
@s_skip_build = private unnamed_addr constant [6 x i8] c"build\00", align 1
@s_skip_lml = private unnamed_addr constant [5 x i8] c".lml\00", align 1
@s_skip_target = private unnamed_addr constant [7 x i8] c"target\00", align 1
@s_skip_nm = private unnamed_addr constant [13 x i8] c"node_modules\00", align 1
@s_skip_priv = private unnamed_addr constant [8 x i8] c"private\00", align 1

; ============================================================================
; Dynamic String List (LmlStrList)
; ============================================================================

define dso_local void @cli_slist_init(ptr captures(none) %list) minsize optsize nounwind memory(argmem: write) {
entry:
  %p0 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 0
  %p1 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 1
  %p2 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 2
  store ptr null, ptr %p0, align 8
  store i32 0, ptr %p1, align 4
  store i32 0, ptr %p2, align 4
  ret void
}

define dso_local void @cli_slist_free(ptr %list) minsize optsize nounwind {
entry:
  %p0 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 0
  %p1 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 1
  %items = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %has = icmp ne ptr %items, null
  br i1 %has, label %chk_loop, label %done
chk_loop:
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %loop, label %free_arr
loop:
  %i = phi i32 [ 0, %chk_loop ], [ %i1, %loop ]
  %i64 = zext i32 %i to i64
  %ep = getelementptr ptr, ptr %items, i64 %i64
  %s = load ptr, ptr %ep, align 8
  call void @lml_free(ptr %s)
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %free_arr
free_arr:
  call void @lml_free(ptr %items)
  br label %done
done:
  call void @cli_slist_init(ptr %list)
  ret void
}

define dso_local i32 @cli_slist_push(ptr %list, ptr %str_u8) minsize optsize nounwind {
entry:
  %p0 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 0
  %p1 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 1
  %p2 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 2
  %items = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %cap = load i32, ptr %p2, align 4
  %full = icmp sge i32 %len, %cap
  br i1 %full, label %grow, label %dup_str
grow:
  %too_big = icmp sge i32 %cap, 536870912
  br i1 %too_big, label %fail, label %do_grow
do_grow:
  %has_cap = icmp sgt i32 %cap, 0
  %c2 = shl i32 %cap, 1
  %ncap = select i1 %has_cap, i32 %c2, i32 8
  %nc64 = zext i32 %ncap to i64
  %bytes = shl i64 %nc64, 3
  %nitems = call ptr @lml_realloc(ptr %items, i64 %bytes)
  %ok = icmp ne ptr %nitems, null
  br i1 %ok, label %save_grow, label %fail
save_grow:
  store ptr %nitems, ptr %p0, align 8
  store i32 %ncap, ptr %p2, align 4
  br label %dup_str
dup_str:
  %arr = phi ptr [ %items, %entry ], [ %nitems, %save_grow ]
  %slen = call i32 @lml_str_len(ptr %str_u8)
  %s_neg = icmp slt i32 %slen, 0
  %s_max = icmp sge i32 %slen, 2147483647
  %s_bad = or i1 %s_neg, %s_max
  br i1 %s_bad, label %fail, label %alloc_str
alloc_str:
  %s1 = add i32 %slen, 1
  %s64 = zext i32 %s1 to i64
  %cp = call ptr @lml_alloc_zero(i64 %s64)
  %cp_ok = icmp ne ptr %cp, null
  br i1 %cp_ok, label %store_s, label %fail
store_s:
  %m = call ptr @memcpy(ptr %cp, ptr %str_u8, i64 %s64)
  %l64 = zext i32 %len to i64
  %dst = getelementptr ptr, ptr %arr, i64 %l64
  store ptr %cp, ptr %dst, align 8
  %len1 = add i32 %len, 1
  store i32 %len1, ptr %p1, align 4
  ret i32 1
fail:
  ret i32 0
}

define dso_local ptr @cli_slist_get(ptr captures(none) %list, i32 %idx) minsize optsize nounwind memory(read) {
entry:
  %p0 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 0
  %p1 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 1
  %items = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %ok1 = icmp sge i32 %idx, 0
  %ok2 = icmp slt i32 %idx, %len
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %load_el, label %ret_null
load_el:
  %i64 = zext i32 %idx to i64
  %ep = getelementptr ptr, ptr %items, i64 %i64
  %s = load ptr, ptr %ep, align 8
  ret ptr %s
ret_null:
  ret ptr null
}

define dso_local i32 @cli_slist_contains(ptr captures(none) %list, ptr captures(address_is_null) %str_u8, i32 %icase) minsize optsize nounwind memory(read) {
entry:
  %p0 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 0
  %p1 = getelementptr %struct.LmlStrList, ptr %list, i64 0, i32 1
  %items = load ptr, ptr %p0, align 8
  %len = load i32, ptr %p1, align 4
  %any = icmp sgt i32 %len, 0
  br i1 %any, label %loop, label %ret0
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %i64 = zext i32 %i to i64
  %ep = getelementptr ptr, ptr %items, i64 %i64
  %cur = load ptr, ptr %ep, align 8
  %ic = icmp ne i32 %icase, 0
  br i1 %ic, label %cmp_ic, label %cmp_cs
cmp_ic:
  %e1 = call i32 @lml_str_eq_icase(ptr %cur, ptr %str_u8)
  br label %chk_eq
cmp_cs:
  %e2 = call i32 @lml_str_eq(ptr %cur, ptr %str_u8)
  br label %chk_eq
chk_eq:
  %eq = phi i32 [ %e1, %cmp_ic ], [ %e2, %cmp_cs ]
  %hit = icmp ne i32 %eq, 0
  br i1 %hit, label %ret1, label %next
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %len
  br i1 %more, label %loop, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define dso_local i32 @cli_slist_push_unique(ptr %list, ptr %str_u8, i32 %icase) minsize optsize nounwind {
entry:
  %has = call i32 @cli_slist_contains(ptr %list, ptr %str_u8, i32 %icase)
  %is_has = icmp ne i32 %has, 0
  br i1 %is_has, label %ret1, label %do_push
do_push:
  %r = call i32 @cli_slist_push(ptr %list, ptr %str_u8)
  ret i32 %r
ret1:
  ret i32 1
}

; ============================================================================
; Console Output (UTF-8 via lml/core)
; ============================================================================

define dso_local void @cli_out_n(ptr %s, i32 %len) minsize optsize nounwind {
entry:
  call void @lml_stdout_write(ptr %s, i32 %len)
  ret void
}

define dso_local void @cli_out(ptr %s) minsize optsize nounwind {
entry:
  %n = call i32 @lml_str_len(ptr %s)
  call void @lml_stdout_write(ptr %s, i32 %n)
  ret void
}

define dso_local void @cli_err(ptr %s) minsize optsize nounwind {
entry:
  %n = call i32 @lml_str_len(ptr %s)
  call void @lml_stderr_write(ptr %s, i32 %n)
  ret void
}

define dso_local void @cli_out_u32(i32 %v) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %ok = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %v)
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %d = load ptr, ptr %dp, align 8
  %l = load i32, ptr %lp, align 4
  call void @lml_stdout_write(ptr %d, i32 %l)
  call void @lml_buf_free(ptr %buf)
  ret void
}

define dso_local void @cli_out_u64(i64 %v) minsize optsize nounwind {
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

define dso_local i64 @cli_hash64(ptr captures(address_is_null) %data, i32 %len) minsize optsize nounwind memory(read) {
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

define dso_local i64 @cli_hash_cstr(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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
; OS-Neutral Path Utilities & Command-Line Tokenizer / Quoter
; ============================================================================

define dso_local void @cli_path_basename(ptr %path, ptr %out, i32 %cap) minsize optsize nounwind {
entry:
  %bad_cap = icmp sle i32 %cap, 0
  br i1 %bad_cap, label %done, label %init
init:
  store i8 0, ptr %out, align 1
  %len = call i32 @lml_str_len(ptr %path)
  %is_emp = icmp sle i32 %len, 0
  br i1 %is_emp, label %done, label %trim_loop
trim_loop:
  %end = phi i32 [ %len, %init ], [ %em1, %trim_chk ]
  %e_gt0 = icmp sgt i32 %end, 0
  br i1 %e_gt0, label %trim_chk, label %all_sep
trim_chk:
  %em1 = sub i32 %end, 1
  %e64 = zext i32 %em1 to i64
  %ep = getelementptr i8, ptr %path, i64 %e64
  %ec = load i8, ptr %ep, align 1
  %eb = icmp eq i8 %ec, 92
  %ef = icmp eq i8 %ec, 47
  %esep = or i1 %eb, %ef
  br i1 %esep, label %trim_loop, label %scan
all_sep:
  %has2 = icmp sge i32 %cap, 2
  br i1 %has2, label %put_root, label %done
put_root:
  %r0 = load i8, ptr %path, align 1
  store i8 %r0, ptr %out, align 1
  %op1 = getelementptr i8, ptr %out, i64 1
  store i8 0, ptr %op1, align 1
  ret void
scan:
  %i = phi i32 [ %end, %trim_chk ], [ %im1, %chk ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %chk, label %copy_from
chk:
  %im1 = sub i32 %i, 1
  %i64 = zext i32 %im1 to i64
  %cp = getelementptr i8, ptr %path, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_bs = icmp eq i8 %c, 92
  %is_fs = icmp eq i8 %c, 47
  %sep = or i1 %is_bs, %is_fs
  br i1 %sep, label %copy_from, label %scan
copy_from:
  %start = phi i32 [ 0, %scan ], [ %i, %chk ]
  %raw_n = sub i32 %end, %start
  %lim = sub i32 %cap, 1
  %fits = icmp sle i32 %raw_n, %lim
  %cpy_n = select i1 %fits, i32 %raw_n, i32 %lim
  %has_n = icmp sgt i32 %cpy_n, 0
  br i1 %has_n, label %do_cpy, label %done
do_cpy:
  %s64 = zext i32 %start to i64
  %cn64 = zext i32 %cpy_n to i64
  %sp = getelementptr i8, ptr %path, i64 %s64
  %m = call ptr @memcpy(ptr %out, ptr %sp, i64 %cn64)
  %zp = getelementptr i8, ptr %out, i64 %cn64
  store i8 0, ptr %zp, align 1
  br label %done
done:
  ret void
}

define dso_local void @cli_path_stem(ptr %path, ptr %out, i32 %cap) minsize optsize nounwind {
entry:
  call void @cli_path_basename(ptr %path, ptr %out, i32 %cap)
  %len = call i32 @lml_str_len(ptr %out)
  br label %scan
scan:
  %i = phi i32 [ %len, %entry ], [ %im1, %chk ]
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %chk, label %done
chk:
  %im1 = sub i32 %i, 1
  %i64 = zext i32 %im1 to i64
  %cp = getelementptr i8, ptr %out, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_dot = icmp eq i8 %c, 46
  br i1 %is_dot, label %cut, label %scan
cut:
  store i8 0, ptr %cp, align 1
  br label %done
done:
  ret void
}

; Sanitizes arbitrary string/path into safe filename token (alnum, '-', '_' only)
define dso_local void @cli_path_sanitize_id(ptr %src, ptr %out, i32 %cap) minsize optsize nounwind {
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

define dso_local i32 @cli_should_skip_dir(ptr captures(address_is_null) %name) minsize optsize nounwind memory(read) {
entry:
  %s1 = call i32 @lml_str_eq_icase(ptr %name, ptr @s_skip_git)
  %s2 = call i32 @lml_str_eq_icase(ptr %name, ptr @s_skip_build)
  %s3 = call i32 @lml_str_eq_icase(ptr %name, ptr @s_skip_lml)
  %s4 = call i32 @lml_str_eq_icase(ptr %name, ptr @s_skip_target)
  %s5 = call i32 @lml_str_eq_icase(ptr %name, ptr @s_skip_nm)
  %s6 = call i32 @lml_str_eq_icase(ptr %name, ptr @s_skip_priv)
  %a1 = or i32 %s1, %s2
  %a2 = or i32 %s3, %s4
  %a3 = or i32 %s5, %s6
  %b1 = or i32 %a1, %a2
  %b2 = or i32 %b1, %a3
  ret i32 %b2
}

; Helper: push %n copies of byte %ch into LmlByteBuf.
define internal i32 @buf_push_rep(ptr %buf, i8 %ch, i32 %n) minsize optsize nounwind {
entry:
  %pos = icmp sgt i32 %n, 0
  br i1 %pos, label %loop, label %ok
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %step ]
  %r = call i32 @lml_buf_push_u8(ptr %buf, i8 %ch)
  %bad = icmp eq i32 %r, 0
  br i1 %bad, label %fail, label %step
step:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %n
  br i1 %more, label %loop, label %ok
ok:
  ret i32 1
fail:
  ret i32 0
}

; Quotes an argv LmlStrList into a Windows CommandLineToArgvW-compatible UTF-8
; command line in %out_buf. Returns 1 on success, 0 on OOM.
define dso_local i32 @cli_win_quote_argv(ptr %argv_list, ptr %out_buf) minsize optsize nounwind {
entry:
  %lp = getelementptr %struct.LmlStrList, ptr %argv_list, i64 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %argc, 0
  br i1 %any, label %arg_loop, label %ok
arg_loop:
  %ai = phi i32 [ 0, %entry ], [ %ai1, %arg_next ]
  %gt0 = icmp sgt i32 %ai, 0
  br i1 %gt0, label %push_sp, label %get_arg
push_sp:
  %ps = call i32 @lml_buf_push_u8(ptr %out_buf, i8 32)
  %ps_bad = icmp eq i32 %ps, 0
  br i1 %ps_bad, label %fail, label %get_arg
get_arg:
  %arg = call ptr @cli_slist_get(ptr %argv_list, i32 %ai)
  %alen = call i32 @lml_str_len(ptr %arg)
  %is_emp = icmp eq i32 %alen, 0
  br i1 %is_emp, label %quote_arg, label %chk_need_q
chk_need_q:
  %qi = phi i32 [ 0, %get_arg ], [ %qi1, %chk_nq_step ]
  %qdone = icmp sge i32 %qi, %alen
  br i1 %qdone, label %raw_arg, label %chk_nq_rd
chk_nq_rd:
  %qi64 = zext i32 %qi to i64
  %qp = getelementptr i8, ptr %arg, i64 %qi64
  %qc = load i8, ptr %qp, align 1
  %c_sp = icmp eq i8 %qc, 32
  %c_tb = icmp eq i8 %qc, 9
  %c_qt = icmp eq i8 %qc, 34
  %c_nl = icmp eq i8 %qc, 10
  %c_cr = icmp eq i8 %qc, 13
  %ca = or i1 %c_sp, %c_tb
  %cb = or i1 %c_qt, %c_nl
  %cc = or i1 %ca, %cb
  %need = or i1 %cc, %c_cr
  br i1 %need, label %quote_arg, label %chk_nq_step
chk_nq_step:
  %qi1 = add i32 %qi, 1
  br label %chk_need_q
raw_arg:
  %pr = call i32 @lml_buf_push_bytes(ptr %out_buf, ptr %arg, i32 %alen)
  %pr_bad = icmp eq i32 %pr, 0
  br i1 %pr_bad, label %fail, label %arg_next
quote_arg:
  %qo = call i32 @lml_buf_push_u8(ptr %out_buf, i8 34)
  %qo_bad = icmp eq i32 %qo, 0
  br i1 %qo_bad, label %fail, label %qloop
qloop:
  %k = phi i32 [ 0, %quote_arg ], [ %k1, %qstep ]
  %bs = phi i32 [ 0, %quote_arg ], [ %bs_n, %qstep ]
  %kend = icmp sge i32 %k, %alen
  br i1 %kend, label %qclose, label %qrd
qrd:
  %k64 = zext i32 %k to i64
  %kp = getelementptr i8, ptr %arg, i64 %k64
  %kc = load i8, ptr %kp, align 1
  %is_bs = icmp eq i8 %kc, 92
  br i1 %is_bs, label %q_bs, label %q_chk_qt
q_bs:
  %bs_inc = add i32 %bs, 1
  br label %qstep
q_chk_qt:
  %is_qt = icmp eq i8 %kc, 34
  br i1 %is_qt, label %q_qt, label %q_other
q_qt:
  %bs2 = shl i32 %bs, 1
  %bs2p1 = add i32 %bs2, 1
  %r1 = call i32 @buf_push_rep(ptr %out_buf, i8 92, i32 %bs2p1)
  %r1_bad = icmp eq i32 %r1, 0
  br i1 %r1_bad, label %fail, label %q_qt2
q_qt2:
  %r2 = call i32 @lml_buf_push_u8(ptr %out_buf, i8 34)
  %r2_bad = icmp eq i32 %r2, 0
  br i1 %r2_bad, label %fail, label %qstep
q_other:
  %r3 = call i32 @buf_push_rep(ptr %out_buf, i8 92, i32 %bs)
  %r3_bad = icmp eq i32 %r3, 0
  br i1 %r3_bad, label %fail, label %q_oth2
q_oth2:
  %r4 = call i32 @lml_buf_push_u8(ptr %out_buf, i8 %kc)
  %r4_bad = icmp eq i32 %r4, 0
  br i1 %r4_bad, label %fail, label %qstep
qstep:
  %bs_n = phi i32 [ %bs_inc, %q_bs ], [ 0, %q_qt2 ], [ 0, %q_oth2 ]
  %k1 = add i32 %k, 1
  br label %qloop
qclose:
  %ebs2 = shl i32 %bs, 1
  %r5 = call i32 @buf_push_rep(ptr %out_buf, i8 92, i32 %ebs2)
  %r5_bad = icmp eq i32 %r5, 0
  br i1 %r5_bad, label %fail, label %qclose2
qclose2:
  %r6 = call i32 @lml_buf_push_u8(ptr %out_buf, i8 34)
  %r6_bad = icmp eq i32 %r6, 0
  br i1 %r6_bad, label %fail, label %arg_next
arg_next:
  %ai1 = add i32 %ai, 1
  %more = icmp slt i32 %ai1, %argc
  br i1 %more, label %arg_loop, label %ok
ok:
  ret i32 1
fail:
  ret i32 0
}

; Splits a UTF-8 command line string respecting Windows CommandLineToArgvW
; double-quote and backslash-before-quote escaping rules into out_args.
define dso_local void @cli_split_cmdline(ptr %cmdline_u8, ptr %out_args) minsize optsize nounwind {
entry:
  %tok = alloca %struct.LmlByteBuf, align 8
  call void @cli_slist_init(ptr %out_args)
  call void @lml_buf_init(ptr %tok)
  %is_null = icmp eq ptr %cmdline_u8, null
  br i1 %is_null, label %done, label %prep
prep:
  %len = call i32 @lml_str_len(ptr %cmdline_u8)
  br label %loop
loop:
  %i = phi i32 [ 0, %prep ], [ %i_next, %next_tok ]
  br label %skip_ws
skip_ws:
  %p = phi i32 [ %i, %loop ], [ %p1, %sw_step ]
  %eof = icmp sge i32 %p, %len
  br i1 %eof, label %done, label %sw_rd
sw_rd:
  %p64 = zext i32 %p to i64
  %cp = getelementptr i8, ptr %cmdline_u8, i64 %p64
  %c = load i8, ptr %cp, align 1
  %s1 = icmp eq i8 %c, 32
  %s2 = icmp eq i8 %c, 9
  %ws = or i1 %s1, %s2
  br i1 %ws, label %sw_step, label %read_tok
sw_step:
  %p1 = add i32 %p, 1
  br label %skip_ws
read_tok:
  call void @lml_buf_free(ptr %tok)
  call void @lml_buf_init(ptr %tok)
  br label %tloop
tloop:
  %j = phi i32 [ %p, %read_tok ], [ %j_n, %tstep ]
  %inq = phi i32 [ 0, %read_tok ], [ %inq_n, %tstep ]
  %teof = icmp sge i32 %j, %len
  br i1 %teof, label %push_tok, label %trd
trd:
  %j64 = zext i32 %j to i64
  %jp = getelementptr i8, ptr %cmdline_u8, i64 %j64
  %jc = load i8, ptr %jp, align 1
  %is_bs = icmp eq i8 %jc, 92
  br i1 %is_bs, label %cnt_bs, label %chk_q
cnt_bs:
  %bj = phi i32 [ %j, %trd ], [ %bj1, %cnt_bs_step ]
  %beof = icmp sge i32 %bj, %len
  br i1 %beof, label %bs_done, label %cnt_bs_rd
cnt_bs_rd:
  %bj64 = zext i32 %bj to i64
  %bjp = getelementptr i8, ptr %cmdline_u8, i64 %bj64
  %bjc = load i8, ptr %bjp, align 1
  %still_bs = icmp eq i8 %bjc, 92
  br i1 %still_bs, label %cnt_bs_step, label %bs_done
cnt_bs_step:
  %bj1 = add i32 %bj, 1
  br label %cnt_bs
bs_done:
  %nb = sub i32 %bj, %j
  %has_next = icmp slt i32 %bj, %len
  br i1 %has_next, label %bs_chk_qt, label %bs_plain
bs_chk_qt:
  %bq64 = zext i32 %bj to i64
  %bqp = getelementptr i8, ptr %cmdline_u8, i64 %bq64
  %bqc = load i8, ptr %bqp, align 1
  %next_qt = icmp eq i8 %bqc, 34
  br i1 %next_qt, label %bs_before_qt, label %bs_plain
bs_before_qt:
  %half = lshr i32 %nb, 1
  %pr_h = call i32 @buf_push_rep(ptr %tok, i8 92, i32 %half)
  %pr_h_ok = icmp ne i32 %pr_h, 0
  br i1 %pr_h_ok, label %bs_after_rep, label %oom
bs_after_rep:
  %odd = and i32 %nb, 1
  %is_odd = icmp ne i32 %odd, 0
  %bj_p1 = add i32 %bj, 1
  br i1 %is_odd, label %bs_lit_qt, label %handle_quote
bs_lit_qt:
  %plq = call i32 @lml_buf_push_u8(ptr %tok, i8 34)
  %plq_ok = icmp ne i32 %plq, 0
  br i1 %plq_ok, label %tstep, label %oom
bs_plain:
  %pr_p = call i32 @buf_push_rep(ptr %tok, i8 92, i32 %nb)
  %pr_p_ok = icmp ne i32 %pr_p, 0
  br i1 %pr_p_ok, label %tstep, label %oom
chk_q:
  %is_q = icmp eq i8 %jc, 34
  br i1 %is_q, label %handle_quote, label %chk_sp
handle_quote:
  ; Modern UCRT CommandLineToArgvW rule: "" inside quotes yields literal '"' and stays in quotes.
  %qpos = phi i32 [ %bj, %bs_after_rep ], [ %j, %chk_q ]
  %qnext = add i32 %qpos, 1
  %in_q_now = icmp ne i32 %inq, 0
  %has_qnext = icmp slt i32 %qnext, %len
  %chk_dbl = and i1 %in_q_now, %has_qnext
  br i1 %chk_dbl, label %chk_dbl_rd, label %tog_q
chk_dbl_rd:
  %qn64 = zext i32 %qnext to i64
  %qnp = getelementptr i8, ptr %cmdline_u8, i64 %qn64
  %qnc = load i8, ptr %qnp, align 1
  %is_dbl_q = icmp eq i8 %qnc, 34
  br i1 %is_dbl_q, label %emit_dbl_q, label %tog_q
emit_dbl_q:
  %pdq = call i32 @lml_buf_push_u8(ptr %tok, i8 34)
  %pdq_ok = icmp ne i32 %pdq, 0
  %qnext2 = add i32 %qpos, 2
  br i1 %pdq_ok, label %tstep, label %oom
tog_q:
  %inv = xor i32 %inq, 1
  br label %tstep
chk_sp:
  %not_q = icmp eq i32 %inq, 0
  %sp1 = icmp eq i8 %jc, 32
  %sp2 = icmp eq i8 %jc, 9
  %is_sp = or i1 %sp1, %sp2
  %stop = and i1 %not_q, %is_sp
  br i1 %stop, label %push_tok, label %push_ch
push_ch:
  %pb = call i32 @lml_buf_push_u8(ptr %tok, i8 %jc)
  %pb_ok = icmp ne i32 %pb, 0
  %jc_n = add i32 %j, 1
  br i1 %pb_ok, label %tstep, label %oom
tstep:
  %j_n = phi i32 [ %bj_p1, %bs_lit_qt ], [ %bj, %bs_plain ], [ %qnext2, %emit_dbl_q ], [ %qnext, %tog_q ], [ %jc_n, %push_ch ]
  %inq_n = phi i32 [ %inq, %bs_lit_qt ], [ %inq, %bs_plain ], [ 1, %emit_dbl_q ], [ %inv, %tog_q ], [ %inq, %push_ch ]
  br label %tloop
push_tok:
  %tdp = getelementptr %struct.LmlByteBuf, ptr %tok, i64 0, i32 0
  %ts0 = load ptr, ptr %tdp, align 8
  %has_ts = icmp ne ptr %ts0, null
  br i1 %has_ts, label %do_push, label %push_empty
do_push:
  %ps1 = call i32 @cli_slist_push(ptr %out_args, ptr %ts0)
  %ps1_ok = icmp ne i32 %ps1, 0
  br i1 %ps1_ok, label %next_tok, label %oom
push_empty:
  %ps2 = call i32 @cli_slist_push(ptr %out_args, ptr @oc_empty)
  %ps2_ok = icmp ne i32 %ps2, 0
  br i1 %ps2_ok, label %next_tok, label %oom
next_tok:
  %i_next = add i32 %j, 0
  br label %loop
oom:
  call void @cli_slist_free(ptr %out_args)
  br label %done
done:
  call void @lml_buf_free(ptr %tok)
  ret void
}

; ============================================================================
; Shared Security Validators, Opt Parser, & Zero-CRT Verifier Parser (C2 / H2 / M5 / M6)
; ============================================================================

@oc_empty = private unnamed_addr constant [1 x i8] c"\00", align 1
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
@oc_vp_libsys = private unnamed_addr constant [27 x i8] c"/usr/lib/libsystem.b.dylib\00", align 1
@oc_vp_sysfw = private unnamed_addr constant [28 x i8] c"/system/library/frameworks/\00", align 1
@oc_vp_libobjc = private unnamed_addr constant [18 x i8] c"/usr/lib/libobjc.\00", align 1

@oc_crt_1 = private unnamed_addr constant [5 x i8] c"ucrt\00", align 1
@oc_crt_2 = private unnamed_addr constant [10 x i8] c"vcruntime\00", align 1
@oc_crt_3 = private unnamed_addr constant [7 x i8] c"msvcrt\00", align 1
@oc_crt_4 = private unnamed_addr constant [15 x i8] c"api-ms-win-crt\00", align 1
@oc_crt_5 = private unnamed_addr constant [6 x i8] c"msvcr\00", align 1
@oc_crt_6 = private unnamed_addr constant [6 x i8] c"msvcp\00", align 1
@oc_crt_7 = private unnamed_addr constant [7 x i8] c"concrt\00", align 1
@oc_mcrt_1 = private unnamed_addr constant [7 x i8] c"libc++\00", align 1
@oc_mcrt_2 = private unnamed_addr constant [10 x i8] c"libstdc++\00", align 1
@oc_mcrt_3 = private unnamed_addr constant [7 x i8] c"libgcc\00", align 1
@oc_mcrt_4 = private unnamed_addr constant [14 x i8] c"/opt/homebrew\00", align 1
@oc_mcrt_5 = private unnamed_addr constant [11 x i8] c"/usr/local\00", align 1
@oc_mcrt_6 = private unnamed_addr constant [9 x i8] c"libswift\00", align 1
@oc_err_crt = private unnamed_addr constant [55 x i8] c"lml: ERROR: binary imports forbidden CRT/libc! Found: \00", align 1
@oc_err_crt_parse = private unnamed_addr constant [58 x i8] c"lml: ERROR: zero-CRT verifier produced unexpected output\0A\00", align 1

define internal i1 @oc_is_alnum(i8 %c) minsize optsize nounwind memory(none) {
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

define dso_local i32 @cli_validate_cpu_arg(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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

define dso_local i32 @cli_validate_entry_sym(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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
  br i1 %b2, label %bad, label %loop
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

define dso_local i32 @cli_validate_proj_name(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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
  ret i32 1
bad:
  ret i32 0
}

define internal i32 @oc_is_valid_dash_l(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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

define internal i32 @oc_is_valid_fw_name(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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

define internal i32 @oc_is_valid_win_lib(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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

define dso_local i32 @cli_validate_lib_entries(ptr captures(none) %libs, i32 %os_kind) minsize optsize nounwind memory(read) {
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
  %s = call ptr @cli_slist_get(ptr %libs, i32 %i)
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
  %fw = call ptr @cli_slist_get(ptr %libs, i32 %ip1)
  %vfw = call i32 @oc_is_valid_fw_name(ptr %fw)
  %bfw = icmp ne i32 %vfw, 0
  %im2 = add i32 %i, 2
  br i1 %bfw, label %step_ok, label %bad
chk_m_l:
  %vml = call i32 @oc_is_valid_dash_l(ptr %s)
  %bml = icmp ne i32 %vml, 0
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

define dso_local i32 @cli_parse_opt_mode(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ret_oz, label %chk_empty
chk_empty:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %ret_oz, label %chk_oz
chk_oz:
  %ez = call i32 @lml_str_eq_icase(ptr %s, ptr @oc_opt_oz)
  %bz = icmp ne i32 %ez, 0
  br i1 %bz, label %ret_oz, label %chk_o3
chk_o3:
  %e3 = call i32 @lml_str_eq_icase(ptr %s, ptr @oc_opt_o3)
  %b3 = icmp ne i32 %e3, 0
  br i1 %b3, label %ret_o3, label %chk_o2
chk_o2:
  %e2 = call i32 @lml_str_eq_icase(ptr %s, ptr @oc_opt_o2)
  %b2 = icmp ne i32 %e2, 0
  br i1 %b2, label %ret_o2, label %chk_o1
chk_o1:
  %e1 = call i32 @lml_str_eq_icase(ptr %s, ptr @oc_opt_o1)
  %b1 = icmp ne i32 %e1, 0
  br i1 %b1, label %ret_o1, label %chk_o0
chk_o0:
  %e0 = call i32 @lml_str_eq_icase(ptr %s, ptr @oc_opt_o0)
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
define dso_local i32 @cli_parse_lto_mode(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
entry:
  %is_null = icmp eq ptr %s, null
  br i1 %is_null, label %ret_full, label %chk_empty
chk_empty:
  %c0 = load i8, ptr %s, align 1
  %emp = icmp eq i8 %c0, 0
  br i1 %emp, label %ret_full, label %chk_full
chk_full:
  %ef = call i32 @lml_str_eq_icase(ptr %s, ptr @oc_lto_full)
  %bf = icmp ne i32 %ef, 0
  br i1 %bf, label %ret_full, label %chk_thin
chk_thin:
  %et = call i32 @lml_str_eq_icase(ptr %s, ptr @oc_lto_thin)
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
define dso_local i32 @cli_parse_pos_int(ptr captures(address_is_null) %s) minsize optsize nounwind memory(read) {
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

define internal i32 @oc_reject_if_contains(ptr captures(address_is_null) %hay, ptr captures(address_is_null) %needle) minsize optsize nounwind memory(read) {
entry:
  %f = call i32 @lml_str_find(ptr %hay, ptr %needle)
  %hit = icmp sge i32 %f, 0
  %r = select i1 %hit, i32 0, i32 1
  ret i32 %r
}

define internal i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %pos, ptr %out_line) minsize optsize nounwind {
entry:
  br label %loop
loop:
  %i = phi i32 [ %pos, %entry ], [ %i1, %after_st ]
  %o = phi i32 [ 0, %entry ], [ %o_n, %after_st ]
  %eof = icmp sge i32 %i, %len
  br i1 %eof, label %done, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %data, i64 %i64
  %c = load i8, ptr %p, align 1
  %is_nl = icmp eq i8 %c, 10
  br i1 %is_nl, label %done_nl, label %store_ch
store_ch:
  %is_cr = icmp eq i8 %c, 13
  %room = icmp slt i32 %o, 511
  %not_cr = xor i1 %is_cr, true
  %do_st = and i1 %not_cr, %room
  br i1 %do_st, label %put, label %skip
put:
  %lo = call i8 @lml_ascii_lower(i8 %c)
  %o64 = zext i32 %o to i64
  %op = getelementptr i8, ptr %out_line, i64 %o64
  store i8 %lo, ptr %op, align 1
  %o1 = add i32 %o, 1
  br label %after_st
skip:
  br label %after_st
after_st:
  %o_n = phi i32 [ %o1, %put ], [ %o, %skip ]
  %i1 = add i32 %i, 1
  br label %loop
done_nl:
  %next_p = add i32 %i, 1
  br label %fin
done:
  br label %fin
fin:
  %ret_p = phi i32 [ %next_p, %done_nl ], [ %i, %done ]
  %o64f = zext i32 %o to i64
  %ep = getelementptr i8, ptr %out_line, i64 %o64f
  store i8 0, ptr %ep, align 1
  call void @lml_str_trim_inplace(ptr %out_line)
  ret i32 %ret_p
}

define dso_local i32 @cli_verify_zero_crt_output(ptr %data, i32 %len, i32 %os_kind, i32 %has_libs, i32 %quiet) minsize optsize nounwind {
entry:
  %line = alloca [512 x i8], align 1
  %tok = alloca [512 x i8], align 1
  %is_null = icmp eq ptr %data, null
  %emp = icmp sle i32 %len, 0
  %bad_in = or i1 %is_null, %emp
  br i1 %bad_in, label %err_parse, label %dispatch

dispatch:
  %is_l = icmp eq i32 %os_kind, 1
  %is_m = icmp eq i32 %os_kind, 2
  br i1 %is_l, label %elf_loop, label %chk_m_disp
chk_m_disp:
  br i1 %is_m, label %mac_loop, label %win_loop

elf_loop:
  %epos = phi i32 [ 0, %dispatch ], [ %epos1, %elf_next ]
  %in_need = phi i32 [ 0, %dispatch ], [ %in_need_n, %elf_next ]
  %saw_sec = phi i32 [ 0, %dispatch ], [ %saw_sec_n, %elf_next ]
  %saw_cls = phi i32 [ 0, %dispatch ], [ %saw_cls_n, %elf_next ]
  %edone = icmp sge i32 %epos, %len
  br i1 %edone, label %elf_eof, label %elf_rd
elf_rd:
  %epos1 = call i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %epos, ptr %line)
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
  br i1 %is_nh, label %elf_found_hdr, label %elf_skip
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

win_loop:
  %wpos = phi i32 [ 0, %chk_m_disp ], [ %wpos1, %win_next ]
  %saw_file = phi i32 [ 0, %chk_m_disp ], [ %saw_file_n, %win_next ]
  %wdone = icmp sge i32 %wpos, %len
  br i1 %wdone, label %win_eof, label %win_rd
win_rd:
  %wpos1 = call i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %wpos, ptr %line)
  %sw_f = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_file)
  %is_f = icmp ne i32 %sw_f, 0
  br i1 %is_f, label %win_got_file, label %win_chk_name
win_got_file:
  br label %win_next
win_chk_name:
  %sw_n = call i32 @lml_str_starts_with(ptr %line, ptr @oc_vp_name)
  %is_n = icmp ne i32 %sw_n, 0
  br i1 %is_n, label %win_scan_name, label %win_skip
win_scan_name:
  %val_p = getelementptr i8, ptr %line, i64 5
  %cp_v = call i32 @lml_str_copy(ptr %tok, i32 512, ptr %val_p)
  call void @lml_str_trim_inplace(ptr %tok)
  %w1 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_crt_1)
  %w2 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_crt_2)
  %w3 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_crt_3)
  %w4 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_crt_4)
  %w5 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_crt_5)
  %w6 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_crt_6)
  %w7 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_crt_7)
  %wa = and i32 %w1, %w2
  %wb = and i32 %w3, %w4
  %wc = and i32 %w5, %w6
  %wd = and i32 %wa, %wb
  %we = and i32 %wc, %w7
  %wok = and i32 %wd, %we
  %w_good = icmp ne i32 %wok, 0
  br i1 %w_good, label %win_skip, label %err_crt_tok
win_skip:
  br label %win_next
win_next:
  %saw_file_n = phi i32 [ 1, %win_got_file ], [ %saw_file, %win_skip ]
  br label %win_loop
win_eof:
  %w_ok = icmp ne i32 %saw_file, 0
  br i1 %w_ok, label %ret1, label %err_parse

mac_loop:
  %mpos = phi i32 [ 0, %chk_m_disp ], [ %mpos1, %mac_next ]
  %saw_hdr = phi i32 [ 0, %chk_m_disp ], [ %saw_hdr_n, %mac_next ]
  %mdone = icmp sge i32 %mpos, %len
  br i1 %mdone, label %mac_eof, label %mac_rd
mac_rd:
  %mpos1 = call i32 @oc_next_lower_line(ptr %data, i32 %len, i32 %mpos, ptr %line)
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
  br label %mac_next
mac_entry:
  %no_hdr_yet = icmp eq i32 %saw_hdr, 0
  br i1 %no_hdr_yet, label %err_parse, label %mac_extract
mac_extract:
  br label %mt_loop
mt_loop:
  %ti = phi i32 [ 0, %mac_extract ], [ %ti1, %mt_put ]
  %t_lim = icmp sge i32 %ti, 511
  br i1 %t_lim, label %mt_done, label %mt_rd
mt_rd:
  %ti64 = zext i32 %ti to i64
  %lp_t = getelementptr i8, ptr %line, i64 %ti64
  %tc = load i8, ptr %lp_t, align 1
  %t0 = icmp eq i8 %tc, 0
  %t1 = icmp eq i8 %tc, 32
  %t2 = icmp eq i8 %tc, 9
  %t3 = icmp eq i8 %tc, 40
  %ta = or i1 %t0, %t1
  %tb = or i1 %t2, %t3
  %tstop = or i1 %ta, %tb
  br i1 %tstop, label %mt_done, label %mt_put
mt_put:
  %tp_t = getelementptr i8, ptr %tok, i64 %ti64
  store i8 %tc, ptr %tp_t, align 1
  %ti1 = add i32 %ti, 1
  br label %mt_loop
mt_done:
  %te64 = zext i32 %ti to i64
  %tep = getelementptr i8, ptr %tok, i64 %te64
  store i8 0, ptr %tep, align 1
  %m1 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_mcrt_1)
  %m2 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_mcrt_2)
  %m3 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_mcrt_3)
  %m4 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_mcrt_4)
  %m5 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_mcrt_5)
  %m6 = call i32 @oc_reject_if_contains(ptr %tok, ptr @oc_mcrt_6)
  %ma = and i32 %m1, %m2
  %mb = and i32 %m3, %m4
  %mc = and i32 %m5, %m6
  %md = and i32 %ma, %mb
  %mok = and i32 %md, %mc
  %m_clean = icmp ne i32 %mok, 0
  br i1 %m_clean, label %mac_allow, label %err_crt_tok
mac_allow:
  %is_sys = call i32 @lml_str_eq(ptr %tok, ptr @oc_vp_libsys)
  %b_sys = icmp ne i32 %is_sys, 0
  br i1 %b_sys, label %mac_skip, label %mac_chk_libs
mac_chk_libs:
  %allow_extra = icmp ne i32 %has_libs, 0
  br i1 %allow_extra, label %mac_allow_sys, label %err_crt_tok
mac_allow_sys:
  %is_fw = call i32 @lml_str_starts_with(ptr %tok, ptr @oc_vp_sysfw)
  %is_ob = call i32 @lml_str_starts_with(ptr %tok, ptr @oc_vp_libobjc)
  %ok_ex = or i32 %is_fw, %is_ob
  %b_ex = icmp ne i32 %ok_ex, 0
  br i1 %b_ex, label %mac_skip, label %err_crt_tok
mac_skip:
  br label %mac_next
mac_next:
  %saw_hdr_n = phi i32 [ 1, %mac_got_hdr ], [ %saw_hdr, %mac_skip ]
  br label %mac_loop
mac_eof:
  %m_ok = icmp ne i32 %saw_hdr, 0
  br i1 %m_ok, label %ret1, label %err_parse

err_crt_line:
  %q1 = icmp ne i32 %quiet, 0
  br i1 %q1, label %ret0, label %pr_crt_line
pr_crt_line:
  call void @cli_err(ptr @oc_err_crt)
  call void @cli_err(ptr %line)
  call void @cli_err(ptr @oc_nl)
  ret i32 0

err_crt_tok:
  %q2 = icmp ne i32 %quiet, 0
  br i1 %q2, label %ret0, label %pr_crt_tok
pr_crt_tok:
  call void @cli_err(ptr @oc_err_crt)
  call void @cli_err(ptr %tok)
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
