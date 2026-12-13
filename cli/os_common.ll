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
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_eq_icase(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)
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

define dso_local void @cli_slist_init(ptr %list) minsize optsize nounwind {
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

define dso_local ptr @cli_slist_get(ptr %list, i32 %idx) minsize optsize nounwind {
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

define dso_local i32 @cli_slist_contains(ptr %list, ptr %str_u8, i32 %icase) minsize optsize nounwind {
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

; ============================================================================
; OS-Neutral Path Utilities & Command-Line Tokenizer
; ============================================================================

define dso_local void @cli_path_basename(ptr %path, ptr %out, i32 %cap) minsize optsize nounwind {
entry:
  %len = call i32 @lml_str_len(ptr %path)
  br label %scan
scan:
  %i = phi i32 [ %len, %entry ], [ %im1, %chk ]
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
  %s64 = zext i32 %start to i64
  %sp = getelementptr i8, ptr %path, i64 %s64
  %r = call i32 @lml_str_copy(ptr %out, i32 %cap, ptr %sp)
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
  %lim = sub i32 %cap, 1
  %bad = icmp sle i32 %lim, 0
  br i1 %bad, label %done, label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %store_c ]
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

define dso_local i32 @cli_should_skip_dir(ptr %name) minsize optsize nounwind {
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

; Splits a UTF-8 command line string respecting double quotes into out_args.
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
  %is_q = icmp eq i8 %jc, 34
  br i1 %is_q, label %tog_q, label %chk_sp
tog_q:
  %inv = xor i32 %inq, 1
  %jq = add i32 %j, 1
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
  %jc_n = add i32 %j, 1
  br label %tstep
tstep:
  %j_n = phi i32 [ %jq, %tog_q ], [ %jc_n, %push_ch ]
  %inq_n = phi i32 [ %inv, %tog_q ], [ %inq, %push_ch ]
  br label %tloop
push_tok:
  %tdp = getelementptr %struct.LmlByteBuf, ptr %tok, i64 0, i32 0
  %ts0 = load ptr, ptr %tdp, align 8
  %has_ts = icmp ne ptr %ts0, null
  br i1 %has_ts, label %do_push, label %push_empty
do_push:
  %ps1 = call i32 @cli_slist_push(ptr %out_args, ptr %ts0)
  br label %next_tok
push_empty:
  %pe0 = call i32 @lml_buf_push_u8(ptr %tok, i8 0)
  %ts1 = load ptr, ptr %tdp, align 8
  %ps2 = call i32 @cli_slist_push(ptr %out_args, ptr %ts1)
  br label %next_tok
next_tok:
  %i_next = add i32 %j, 0
  br label %loop
done:
  call void @lml_buf_free(ptr %tok)
  ret void
}
