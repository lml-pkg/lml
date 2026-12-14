; cli/lint_decls.ll -- Native LLVM 23 IR linter (exact float literal check
; including 0x/f0x/C99 hex/+inf/+qnan/+nan/+snan, entry-only alloca check,
; deprecated pre-LLVM-23 attributes, and removed LLVM intrinsics/types)
; and automatic `declare` generator (`lml decls`).

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }

; lml/core imports
declare void @lml_buf_init(ptr)
declare void @lml_buf_clear(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_buf_push_u8(ptr, i8)
declare i32 @lml_buf_push_bytes(ptr, ptr, i32)
declare i32 @lml_buf_push_cstr(ptr, ptr)
declare i32 @lml_buf_push_u32_dec(ptr, i32)
declare i32 @lml_buf_push_u64_hex16(ptr, i64)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_starts_with(ptr, ptr)
declare i32 @lml_str_copy(ptr, i32, ptr)

; cli/os_* imports
declare void @cli_slist_init(ptr)
declare void @cli_slist_free(ptr)
declare i32 @cli_slist_push_unique(ptr, ptr, i32)
declare ptr @cli_slist_get(ptr, i32)
declare void @cli_out(ptr)
declare void @cli_out_n(ptr, i32)
declare void @cli_err(ptr)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare void @cli_scan_files_ext(ptr, ptr, i32, ptr)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_dir_exists(ptr)

; Constants
@s_ext_ll = private unnamed_addr constant [4 x i8] c".ll\00", align 1
@s_define = private unnamed_addr constant [8 x i8] c"define \00", align 1
@s_declare = private unnamed_addr constant [9 x i8] c"declare \00", align 1
@s_attributes = private unnamed_addr constant [12 x i8] c"attributes \00", align 1
@s_eq_type = private unnamed_addr constant [8 x i8] c" = type\00", align 1

; LLVM 23 lint keyword constants
@kw_readonly = private unnamed_addr constant [9 x i8] c"readonly\00", align 1
@kw_readnone = private unnamed_addr constant [9 x i8] c"readnone\00", align 1
@kw_writeonly = private unnamed_addr constant [10 x i8] c"writeonly\00", align 1
@kw_nocapture = private unnamed_addr constant [10 x i8] c"nocapture\00", align 1
@kw_x86_mmx = private unnamed_addr constant [8 x i8] c"x86_mmx\00", align 1
@kw_to_fp16 = private unnamed_addr constant [22 x i8] c"@llvm.convert.to.fp16\00", align 1
@kw_from_fp16 = private unnamed_addr constant [24 x i8] c"@llvm.convert.from.fp16\00", align 1
@kw_inf = private unnamed_addr constant [4 x i8] c"inf\00", align 1
@kw_qnan = private unnamed_addr constant [5 x i8] c"qnan\00", align 1
@kw_nan = private unnamed_addr constant [4 x i8] c"nan\00", align 1
@kw_snan = private unnamed_addr constant [5 x i8] c"snan\00", align 1
@kw_nan_pfx = private unnamed_addr constant [7 x i8] c"nan(0x\00", align 1
@kw_snan_pfx = private unnamed_addr constant [8 x i8] c"snan(0x\00", align 1

; Linkage / preemption / visibility tokens for `lml decls`
@kw_internal = private unnamed_addr constant [9 x i8] c"internal\00", align 1
@kw_private = private unnamed_addr constant [8 x i8] c"private\00", align 1
@kw_dso_local = private unnamed_addr constant [10 x i8] c"dso_local\00", align 1
@kw_dso_pre = private unnamed_addr constant [16 x i8] c"dso_preemptable\00", align 1
@kw_external = private unnamed_addr constant [9 x i8] c"external\00", align 1
@kw_weak = private unnamed_addr constant [5 x i8] c"weak\00", align 1
@kw_weak_odr = private unnamed_addr constant [9 x i8] c"weak_odr\00", align 1
@kw_linkonce = private unnamed_addr constant [9 x i8] c"linkonce\00", align 1
@kw_linkonce_odr = private unnamed_addr constant [13 x i8] c"linkonce_odr\00", align 1
@kw_avail_ext = private unnamed_addr constant [21 x i8] c"available_externally\00", align 1
@kw_default = private unnamed_addr constant [8 x i8] c"default\00", align 1
@kw_hidden = private unnamed_addr constant [7 x i8] c"hidden\00", align 1
@kw_protected = private unnamed_addr constant [10 x i8] c"protected\00", align 1
@kw_dllexport = private unnamed_addr constant [10 x i8] c"dllexport\00", align 1
@kw_dllimport = private unnamed_addr constant [10 x i8] c"dllimport\00", align 1
@kw_unnamed = private unnamed_addr constant [13 x i8] c"unnamed_addr\00", align 1
@kw_loc_unnamed = private unnamed_addr constant [19 x i8] c"local_unnamed_addr\00", align 1

@m_err_alloca = private unnamed_addr constant [43 x i8] c": error: alloca outside entry basic block\0A\00", align 1
@m_err_float1 = private unnamed_addr constant [46 x i8] c": error: non-exact float literal (LLVM 23+): \00", align 1
@m_err_float2 = private unnamed_addr constant [11 x i8] c" -> use 0x\00", align 1
@m_err_float_oor = private unnamed_addr constant [38 x i8] c": error: out-of-range float literal: \00", align 1
@m_err_hex1 = private unnamed_addr constant [45 x i8] c": error: invalid hex float literal for f32: \00", align 1
@m_err_f0x = private unnamed_addr constant [56 x i8] c": error: invalid f0x float literal (need f0x + 8 hex): \00", align 1
@m_err_c99 = private unnamed_addr constant [57 x i8] c": error: invalid/inexact C99 hex float literal for f32: \00", align 1
@m_err_spec = private unnamed_addr constant [49 x i8] c": error: invalid LLVM 23 float special literal: \00", align 1
@m_err_hex_bad = private unnamed_addr constant [64 x i8] c": error: invalid hex float literal for f32 (need 0x + 16 hex): \00", align 1
@m_err_attr_ro = private unnamed_addr constant [67 x i8] c": error: deprecated LLVM attribute 'readonly' -> use memory(read)\0A\00", align 1
@m_err_attr_rn = private unnamed_addr constant [67 x i8] c": error: deprecated LLVM attribute 'readnone' -> use memory(none)\0A\00", align 1
@m_err_attr_wo = private unnamed_addr constant [69 x i8] c": error: deprecated LLVM attribute 'writeonly' -> use memory(write)\0A\00", align 1
@m_err_attr_nc = private unnamed_addr constant [70 x i8] c": error: deprecated LLVM attribute 'nocapture' -> use captures(none)\0A\00", align 1
@m_err_rm_to16 = private unnamed_addr constant [97 x i8] c": error: removed LLVM intrinsic '@llvm.convert.to.fp16' -> use fptrunc to half + bitcast to i16\0A\00", align 1
@m_err_rm_fr16 = private unnamed_addr constant [94 x i8] c": error: removed LLVM intrinsic '@llvm.convert.from.fp16' -> use bitcast i16 to half + fpext\0A\00", align 1
@m_err_rm_mmx = private unnamed_addr constant [62 x i8] c": error: removed LLVM type 'x86_mmx' -> use <N x iM> vectors\0A\00", align 1
@m_err_read_lint = private unnamed_addr constant [29 x i8] c"lml lint: cannot read file: \00", align 1
@m_err_notf_lint = private unnamed_addr constant [27 x i8] c"lml lint: path not found: \00", align 1
@m_err_read_decl = private unnamed_addr constant [30 x i8] c"lml decls: cannot read file: \00", align 1
@m_err_wr_decl = private unnamed_addr constant [34 x i8] c"lml decls: failed to write file: \00", align 1
@m_nl = private unnamed_addr constant [2 x i8] c"\0A\00", align 1
@m_col = private unnamed_addr constant [2 x i8] c":\00", align 1
@m_comma_sp = private unnamed_addr constant [3 x i8] c", \00", align 1
@m_close_decl = private unnamed_addr constant [3 x i8] c")\0A\00", align 1
@m_decls_hdr = private unnamed_addr constant [63 x i8] c"; Generated by `lml decls` -- do not edit manually if synced\0A\0A\00", align 1
@m_lint_ok1 = private unnamed_addr constant [11 x i8] c"lml lint: \00", align 1
@m_lint_ok2 = private unnamed_addr constant [24 x i8] c" files checked, 0 errs\0A\00", align 1
@m_lint_fail1 = private unnamed_addr constant [11 x i8] c"lml lint: \00", align 1
@m_lint_fail2 = private unnamed_addr constant [17 x i8] c" files checked, \00", align 1
@m_lint_fail3 = private unnamed_addr constant [11 x i8] c" error(s)\0A\00", align 1

; ============================================================================
; Character & Number Parsing Helpers
; ============================================================================

define internal i32 @is_ws(i8 %c) minsize optsize nounwind memory(none) {
entry:
  %a = icmp eq i8 %c, 32
  %b = icmp eq i8 %c, 9
  %d = icmp eq i8 %c, 13
  %ab = or i1 %a, %b
  %abd = or i1 %ab, %d
  %r = zext i1 %abd to i32
  ret i32 %r
}

define internal i32 @is_ws_or_nl(i8 %c) minsize optsize nounwind memory(none) {
entry:
  %w = call i32 @is_ws(i8 %c)
  %is_w = icmp ne i32 %w, 0
  %is_n = icmp eq i8 %c, 10
  %ok = or i1 %is_w, %is_n
  %r = zext i1 %ok to i32
  ret i32 %r
}

define internal i32 @is_ident_ch(i8 %c) minsize optsize nounwind memory(none) {
entry:
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %is_d = and i1 %d1, %d2
  %u1 = icmp uge i8 %c, 65
  %u2 = icmp ule i8 %c, 90
  %is_u = and i1 %u1, %u2
  %l1 = icmp uge i8 %c, 97
  %l2 = icmp ule i8 %c, 122
  %is_l = and i1 %l1, %l2
  %is_us = icmp eq i8 %c, 95
  %is_dot = icmp eq i8 %c, 46
  %is_dol = icmp eq i8 %c, 36
  %a1 = or i1 %is_d, %is_u
  %a2 = or i1 %is_l, %is_us
  %a3 = or i1 %is_dot, %is_dol
  %b1 = or i1 %a1, %a2
  %b2 = or i1 %b1, %a3
  %r = zext i1 %b2 to i32
  ret i32 %r
}

define internal i8 @ascii_lower(i8 %c) minsize optsize nounwind memory(none) {
entry:
  %u1 = icmp uge i8 %c, 65
  %u2 = icmp ule i8 %c, 90
  %is_u = and i1 %u1, %u2
  %lo = add i8 %c, 32
  %r = select i1 %is_u, i8 %lo, i8 %c
  ret i8 %r
}

define internal i32 @hex_nibble(i8 %c) minsize optsize nounwind memory(none) {
entry:
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %is_d = and i1 %d1, %d2
  br i1 %is_d, label %ret_d, label %chk_u
ret_d:
  %dv = sub i8 %c, 48
  %dr = zext i8 %dv to i32
  ret i32 %dr
chk_u:
  %u1 = icmp uge i8 %c, 65
  %u2 = icmp ule i8 %c, 70
  %is_u = and i1 %u1, %u2
  br i1 %is_u, label %ret_u, label %chk_l
ret_u:
  %uv0 = sub i8 %c, 65
  %uv = add i8 %uv0, 10
  %ur = zext i8 %uv to i32
  ret i32 %ur
chk_l:
  %l1 = icmp uge i8 %c, 97
  %l2 = icmp ule i8 %c, 102
  %is_l = and i1 %l1, %l2
  br i1 %is_l, label %ret_l, label %bad
ret_l:
  %lv0 = sub i8 %c, 97
  %lv = add i8 %lv0, 10
  %lr = zext i8 %lv to i32
  ret i32 %lr
bad:
  ret i32 -1
}

; Bounds-safe exact slice comparison against NUL-terminated cstr.
define internal i32 @slice_eq_cstr(ptr captures(none) %s, i32 %len, ptr captures(none) %cstr) minsize optsize nounwind memory(read) {
entry:
  %neg = icmp slt i32 %len, 0
  br i1 %neg, label %ret0, label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %step ]
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %cstr, i64 %i64
  %cc = load i8, ptr %cp, align 1
  %at_len = icmp sge i32 %i, %len
  br i1 %at_len, label %chk_end, label %cmp_ch
chk_end:
  %is_nul = icmp eq i8 %cc, 0
  %r = zext i1 %is_nul to i32
  ret i32 %r
cmp_ch:
  %sp = getelementptr i8, ptr %s, i64 %i64
  %sc = load i8, ptr %sp, align 1
  %eq = icmp eq i8 %sc, %cc
  br i1 %eq, label %step, label %ret0
step:
  %i1 = add i32 %i, 1
  br label %loop
ret0:
  ret i32 0
}

; Bounds-safe case-insensitive exact slice comparison against lowercase NUL-terminated cstr.
define internal i32 @slice_eq_cstr_icase(ptr captures(none) %s, i32 %len, ptr captures(none) %cstr) minsize optsize nounwind memory(read) {
entry:
  %neg = icmp slt i32 %len, 0
  br i1 %neg, label %ret0, label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %step ]
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %cstr, i64 %i64
  %cc = load i8, ptr %cp, align 1
  %at_len = icmp sge i32 %i, %len
  br i1 %at_len, label %chk_end, label %cmp_ch
chk_end:
  %is_nul = icmp eq i8 %cc, 0
  %r = zext i1 %is_nul to i32
  ret i32 %r
cmp_ch:
  %sp = getelementptr i8, ptr %s, i64 %i64
  %sc = load i8, ptr %sp, align 1
  %slo = call i8 @ascii_lower(i8 %sc)
  %eq = icmp eq i8 %slo, %cc
  br i1 %eq, label %step, label %ret0
step:
  %i1 = add i32 %i, 1
  br label %loop
ret0:
  ret i32 0
}

; Bounds-safe prefix check of slice s[0..len) against NUL-terminated pfx.
define internal i32 @slice_starts_with(ptr captures(none) %s, i32 %len, ptr captures(none) %pfx) minsize optsize nounwind memory(read) {
entry:
  %neg = icmp slt i32 %len, 0
  br i1 %neg, label %ret0, label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %step ]
  %i64 = zext i32 %i to i64
  %pp = getelementptr i8, ptr %pfx, i64 %i64
  %pc = load i8, ptr %pp, align 1
  %end_p = icmp eq i8 %pc, 0
  br i1 %end_p, label %ret1, label %chk_len
chk_len:
  %oob = icmp sge i32 %i, %len
  br i1 %oob, label %ret0, label %cmp_ch
cmp_ch:
  %sp = getelementptr i8, ptr %s, i64 %i64
  %sc = load i8, ptr %sp, align 1
  %eq = icmp eq i8 %sc, %pc
  br i1 %eq, label %step, label %ret0
step:
  %i1 = add i32 %i, 1
  br label %loop
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Parses a decimal floating-point literal (s[0..len)) to double.
; Returns:
;   0 = not a decimal float literal
;   1 = valid decimal float literal, value written to *out_d
;   2 = valid decimal float literal whose magnitude overflows/underflows float (|exp10| > 300, non-zero)
define internal i32 @parse_decimal_double(ptr captures(none) %s, i32 %len, ptr captures(none) %out_d) minsize optsize nounwind memory(argmem: readwrite) {
entry:
  %bad = icmp sle i32 %len, 0
  br i1 %bad, label %ret0, label %chk_sign
chk_sign:
  %c0 = load i8, ptr %s, align 1
  %is_neg = icmp eq i8 %c0, 45
  %is_pos = icmp eq i8 %c0, 43
  %has_s = or i1 %is_neg, %is_pos
  %idx0 = select i1 %has_s, i32 1, i32 0
  br label %int_loop
int_loop:
  %i = phi i32 [ %idx0, %chk_sign ], [ %i1, %int_step ]
  %mant = phi i64 [ 0, %chk_sign ], [ %mant_n, %int_step ]
  %ndig = phi i32 [ 0, %chk_sign ], [ %ndig_n, %int_step ]
  %exp_adj = phi i32 [ 0, %chk_sign ], [ %exp_n, %int_step ]
  %end1 = icmp sge i32 %i, %len
  br i1 %end1, label %after_frac, label %int_rd
int_rd:
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %cp, align 1
  %d1 = icmp uge i8 %c, 48
  %d2 = icmp ule i8 %c, 57
  %is_d = and i1 %d1, %d2
  br i1 %is_d, label %int_dig, label %chk_dot
int_dig:
  %dv = sub i8 %c, 48
  %dv64 = zext i8 %dv to i64
  %room = icmp ult i64 %mant, 1000000000000000000 ; 1e18
  %m10 = mul i64 %mant, 10
  %madd = add i64 %m10, %dv64
  %mant_n = select i1 %room, i64 %madd, i64 %mant
  %ea_ok = icmp slt i32 %exp_adj, 100000
  %ea1 = add i32 %exp_adj, 1
  %ea_cl = select i1 %ea_ok, i32 %ea1, i32 %exp_adj
  %exp_n = select i1 %room, i32 %exp_adj, i32 %ea_cl
  %ndig_n = add i32 %ndig, 1
  br label %int_step
int_step:
  %i1 = add i32 %i, 1
  br label %int_loop

chk_dot:
  %is_dot = icmp eq i8 %c, 46 ; '.'
  br i1 %is_dot, label %frac_start, label %chk_exp_only
frac_start:
  %fi0 = add i32 %i, 1
  br label %frac_loop
frac_loop:
  %fi = phi i32 [ %fi0, %frac_start ], [ %fi1, %frac_step ]
  %fmant = phi i64 [ %mant, %frac_start ], [ %fmant_n, %frac_step ]
  %fndig = phi i32 [ %ndig, %frac_start ], [ %fndig_n, %frac_step ]
  %fexp = phi i32 [ %exp_adj, %frac_start ], [ %fexp_n, %frac_step ]
  %fend = icmp sge i32 %fi, %len
  br i1 %fend, label %after_frac, label %frac_rd
frac_rd:
  %fi64 = zext i32 %fi to i64
  %fcp = getelementptr i8, ptr %s, i64 %fi64
  %fc = load i8, ptr %fcp, align 1
  %fd1 = icmp uge i8 %fc, 48
  %fd2 = icmp ule i8 %fc, 57
  %fis_d = and i1 %fd1, %fd2
  br i1 %fis_d, label %frac_dig, label %after_frac
frac_dig:
  %fdv = sub i8 %fc, 48
  %fdv64 = zext i8 %fdv to i64
  %froom = icmp ult i64 %fmant, 1000000000000000000
  %fm10 = mul i64 %fmant, 10
  %fmadd = add i64 %fm10, %fdv64
  %fmant_n = select i1 %froom, i64 %fmadd, i64 %fmant
  %fe_ok = icmp sgt i32 %fexp, -100000
  %fe1 = sub i32 %fexp, 1
  %fe_cl = select i1 %fe_ok, i32 %fe1, i32 %fexp
  %fexp_n = select i1 %froom, i32 %fe_cl, i32 %fexp
  %fndig_n = add i32 %fndig, 1
  br label %frac_step
frac_step:
  %fi1 = add i32 %fi, 1
  br label %frac_loop

chk_exp_only:
  br label %after_frac

after_frac:
  %pos = phi i32 [ %i, %int_loop ], [ %fi, %frac_loop ], [ %fi, %frac_rd ], [ %i, %chk_exp_only ]
  %amant = phi i64 [ %mant, %int_loop ], [ %fmant, %frac_loop ], [ %fmant, %frac_rd ], [ %mant, %chk_exp_only ]
  %andig = phi i32 [ %ndig, %int_loop ], [ %fndig, %frac_loop ], [ %fndig, %frac_rd ], [ %ndig, %chk_exp_only ]
  %aexp = phi i32 [ %exp_adj, %int_loop ], [ %fexp, %frac_loop ], [ %fexp, %frac_rd ], [ %exp_adj, %chk_exp_only ]
  %had_dot = phi i32 [ 0, %int_loop ], [ 1, %frac_loop ], [ 1, %frac_rd ], [ 0, %chk_exp_only ]
  %no_dig = icmp eq i32 %andig, 0
  br i1 %no_dig, label %ret0, label %chk_e
chk_e:
  %at_end = icmp sge i32 %pos, %len
  br i1 %at_end, label %finalize_no_e, label %read_e
read_e:
  %p64 = zext i32 %pos to i64
  %ep = getelementptr i8, ptr %s, i64 %p64
  %ec = load i8, ptr %ep, align 1
  %is_e1 = icmp eq i8 %ec, 101 ; 'e'
  %is_e2 = icmp eq i8 %ec, 69  ; 'E'
  %is_e = or i1 %is_e1, %is_e2
  br i1 %is_e, label %parse_e, label %ret0
parse_e:
  %ei0 = add i32 %pos, 1
  %e_oob = icmp sge i32 %ei0, %len
  br i1 %e_oob, label %ret0, label %e_sign
e_sign:
  %ei0_64 = zext i32 %ei0 to i64
  %esp = getelementptr i8, ptr %s, i64 %ei0_64
  %esc = load i8, ptr %esp, align 1
  %eneg = icmp eq i8 %esc, 45
  %epos = icmp eq i8 %esc, 43
  %ehas = or i1 %eneg, %epos
  %ei_st = select i1 %ehas, i32 1, i32 0
  %ei_s = add i32 %ei0, %ei_st
  br label %eloop
eloop:
  %ei = phi i32 [ %ei_s, %e_sign ], [ %ei1, %eloop_step ]
  %ev = phi i32 [ 0, %e_sign ], [ %ev_n, %eloop_step ]
  %ecnt = phi i32 [ 0, %e_sign ], [ %ecnt1, %eloop_step ]
  %e_end = icmp sge i32 %ei, %len
  br i1 %e_end, label %edone, label %erd
erd:
  %ei64 = zext i32 %ei to i64
  %ecp = getelementptr i8, ptr %s, i64 %ei64
  %edc = load i8, ptr %ecp, align 1
  %ed1 = icmp uge i8 %edc, 48
  %ed2 = icmp ule i8 %edc, 57
  %eis_d = and i1 %ed1, %ed2
  br i1 %eis_d, label %eloop_step, label %ret0
eloop_step:
  %edv = sub i8 %edc, 48
  %edv32 = zext i8 %edv to i32
  ; Clamp ev at 100000 to prevent signed i32 overflow (H9)
  %ev_ok = icmp slt i32 %ev, 100000
  %ev10 = mul i32 %ev, 10
  %ev_add = add i32 %ev10, %edv32
  %ev_n = select i1 %ev_ok, i32 %ev_add, i32 100000
  %ecnt1 = add i32 %ecnt, 1
  %ei1 = add i32 %ei, 1
  br label %eloop
edone:
  %no_ed = icmp eq i32 %ecnt, 0
  br i1 %no_ed, label %ret0, label %apply_e
apply_e:
  %ev_neg = sub i32 0, %ev
  %ev_s = select i1 %eneg, i32 %ev_neg, i32 %ev
  %tot_e = add i32 %aexp, %ev_s
  br label %build_d

finalize_no_e:
  ; Must have had a '.' to be a valid LLVM float literal
  %no_dot = icmp eq i32 %had_dot, 0
  br i1 %no_dot, label %ret0, label %build_d

build_d:
  %exp10 = phi i32 [ %tot_e, %apply_e ], [ %aexp, %finalize_no_e ]
  %is_zero = icmp eq i64 %amant, 0
  br i1 %is_zero, label %ret_zero, label %scale_d
ret_zero:
  %zd = select i1 %is_neg, double -0.0, double 0.0
  store double %zd, ptr %out_d, align 8
  ret i32 1
scale_d:
  %d0 = uitofp i64 %amant to double
  %neg_e = icmp slt i32 %exp10, 0
  %abse0 = sub i32 0, %exp10
  %abse = select i1 %neg_e, i32 %abse0, i32 %exp10
  ; Non-zero decimal with |exp10| > 300 cannot fit in exact f32 -> return 2 (out-of-range error, H9)
  %too_big = icmp sgt i32 %abse, 300
  br i1 %too_big, label %ret2, label %pow_loop
pow_loop:
  %pe = phi i32 [ %abse, %scale_d ], [ %pe_next, %pow_step ]
  %p10 = phi double [ 1.0, %scale_d ], [ %p10_next, %pow_step ]
  %base = phi double [ 1.000000e+01, %scale_d ], [ %base_next, %pow_step ]
  %pdone = icmp eq i32 %pe, 0
  br i1 %pdone, label %pow_done, label %pow_step
pow_step:
  %bit = and i32 %pe, 1
  %has_bit = icmp ne i32 %bit, 0
  %p_mul = fmul double %p10, %base
  %p10_next = select i1 %has_bit, double %p_mul, double %p10
  %base_next = fmul double %base, %base
  %pe_next = lshr i32 %pe, 1
  br label %pow_loop
pow_done:
  %d_div = fdiv double %d0, %p10
  %d_mul = fmul double %d0, %p10
  %d_mag = select i1 %neg_e, double %d_div, double %d_mul
  %d_neg = fneg double %d_mag
  %d_fin = select i1 %is_neg, double %d_neg, double %d_mag
  store double %d_fin, ptr %out_d, align 8
  ret i32 1
ret2:
  ret i32 2
ret0:
  ret i32 0
}

; ============================================================================
; Native LLVM IR Linter
; ============================================================================

define internal void @emit_lint_loc(ptr captures(none) %filename, i32 %line_no) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %a = call i32 @lml_buf_push_cstr(ptr %buf, ptr %filename)
  %b = call i32 @lml_buf_push_cstr(ptr %buf, ptr @m_col)
  %c = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %line_no)
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %d = load ptr, ptr %dp, align 8
  call void @cli_err(ptr %d)
  call void @lml_buf_free(ptr %buf)
  ret void
}

define internal void @emit_lint_msg(ptr captures(none) %filename, i32 %line_no, ptr captures(none) %msg, i32 %quiet) minsize optsize nounwind {
entry:
  %q = icmp ne i32 %quiet, 0
  br i1 %q, label %done, label %pr
pr:
  call void @emit_lint_loc(ptr %filename, i32 %line_no)
  call void @cli_err(ptr %msg)
  br label %done
done:
  ret void
}

define internal void @emit_lint_tok_err(ptr captures(none) %filename, i32 %line_no, ptr captures(none) %msg, ptr captures(none) %tp, i32 %tlen, i32 %quiet) minsize optsize nounwind {
entry:
  %tok = alloca [128 x i8], align 1
  %q = icmp ne i32 %quiet, 0
  br i1 %q, label %done, label %pr
pr:
  call void @emit_lint_loc(ptr %filename, i32 %line_no)
  call void @cli_err(ptr %msg)
  %has_c = icmp sgt i32 %tlen, 0
  br i1 %has_c, label %cp_loop, label %cp_end
cp_loop:
  %i = phi i32 [ 0, %pr ], [ %i1, %cp_loop ]
  %i64 = zext i32 %i to i64
  %sp = getelementptr i8, ptr %tp, i64 %i64
  %dp = getelementptr i8, ptr %tok, i64 %i64
  %v = load i8, ptr %sp, align 1
  store i8 %v, ptr %dp, align 1
  %i1 = add i32 %i, 1
  %m = icmp slt i32 %i1, %tlen
  br i1 %m, label %cp_loop, label %cp_end
cp_end:
  %tl64 = zext i32 %tlen to i64
  %zp = getelementptr i8, ptr %tok, i64 %tl64
  store i8 0, ptr %zp, align 1
  call void @cli_err(ptr %tok)
  call void @cli_err(ptr @m_nl)
  br label %done
done:
  ret void
}

; Validates LLVM 23 C99 hex float literal `[+-]?0x<hex>.<hex>*[pP][+-]?<dec>`
; for exact IEEE-754 binary32 representability (hi <= 127, lo >= -149, hi - lo <= 23).
; Returns 1 if valid and exact for f32, 0 otherwise.
define internal i32 @check_c99_hex_float(ptr captures(none) %tp, i32 %tlen) minsize optsize nounwind memory(read) {
entry:
  %short = icmp slt i32 %tlen, 6
  br i1 %short, label %ret0, label %chk_sign
chk_sign:
  %c0 = load i8, ptr %tp, align 1
  %is_p = icmp eq i8 %c0, 43
  %is_m = icmp eq i8 %c0, 45
  %has_s = or i1 %is_p, %is_m
  %pos0 = select i1 %has_s, i32 1, i32 0
  %need = add i32 %pos0, 2
  %has_pfx = icmp slt i32 %need, %tlen
  br i1 %has_pfx, label %chk_pfx, label %ret0
chk_pfx:
  %p0_64 = zext i32 %pos0 to i64
  %pp0 = getelementptr i8, ptr %tp, i64 %p0_64
  %pp1 = getelementptr i8, ptr %pp0, i64 1
  %pc0 = load i8, ptr %pp0, align 1
  %pc1 = load i8, ptr %pp1, align 1
  %ok0 = icmp eq i8 %pc0, 48  ; '0'
  %ok1 = icmp eq i8 %pc1, 120 ; 'x' (LLVM 23 requires lowercase 'x')
  %okp = and i1 %ok0, %ok1
  br i1 %okp, label %int_init, label %ret0
int_init:
  %i0 = add i32 %pos0, 2
  br label %int_loop
int_loop:
  %i = phi i32 [ %i0, %int_init ], [ %i1, %int_step ]
  %idigs = phi i32 [ 0, %int_init ], [ %idigs1, %int_step ]
  %didx = phi i32 [ 0, %int_init ], [ %didx1, %int_step ]
  %snz = phi i32 [ 0, %int_init ], [ %snz_n, %int_step ]
  %hir = phi i32 [ 0, %int_init ], [ %hir_n, %int_step ]
  %lor = phi i32 [ 0, %int_init ], [ %lor_n, %int_step ]
  %ieof = icmp sge i32 %i, %tlen
  br i1 %ieof, label %ret0, label %int_rd
int_rd:
  %i64 = zext i32 %i to i64
  %ip = getelementptr i8, ptr %tp, i64 %i64
  %ic = load i8, ptr %ip, align 1
  %in = call i32 @hex_nibble(i8 %ic)
  %ibad = icmp slt i32 %in, 0
  br i1 %ibad, label %chk_dot, label %int_step
int_step:
  %inz = icmp ne i32 %in, 0
  %im8 = icmp sge i32 %in, 8
  %im4 = icmp sge i32 %in, 4
  %im2 = icmp sge i32 %in, 2
  %imsb0 = select i1 %im2, i32 1, i32 0
  %imsb1 = select i1 %im4, i32 2, i32 %imsb0
  %imsb = select i1 %im8, i32 3, i32 %imsb1
  %il1 = and i32 %in, 1
  %il2 = and i32 %in, 2
  %il4 = and i32 %in, 4
  %il1b = icmp ne i32 %il1, 0
  %il2b = icmp ne i32 %il2, 0
  %il4b = icmp ne i32 %il4, 0
  %ilsb0 = select i1 %il4b, i32 2, i32 3
  %ilsb1 = select i1 %il2b, i32 1, i32 %ilsb0
  %ilsb = select i1 %il1b, i32 0, i32 %ilsb1
  %dsh = shl i32 %didx, 2
  %base = sub i32 0, %dsh
  %bhi = add i32 %base, %imsb
  %blo = add i32 %base, %ilsb
  %no_nz_yet = icmp eq i32 %snz, 0
  %first_nz = and i1 %inz, %no_nz_yet
  %hir_n = select i1 %first_nz, i32 %bhi, i32 %hir
  %lor_n = select i1 %inz, i32 %blo, i32 %lor
  %snz_n = select i1 %inz, i32 1, i32 %snz
  %idigs1 = add i32 %idigs, 1
  %didx1 = add i32 %didx, 1
  %i1 = add i32 %i, 1
  br label %int_loop
chk_dot:
  %has_id = icmp sgt i32 %idigs, 0
  %is_dot = icmp eq i8 %ic, 46 ; '.' (required by LLVM 23 C99 hex float)
  %dot_ok = and i1 %has_id, %is_dot
  br i1 %dot_ok, label %frac_init, label %ret0
frac_init:
  %fi0 = add i32 %i, 1
  br label %frac_loop
frac_loop:
  %fi = phi i32 [ %fi0, %frac_init ], [ %fi1, %frac_step ]
  %fdidx = phi i32 [ %didx, %frac_init ], [ %fdidx1, %frac_step ]
  %fsnz = phi i32 [ %snz, %frac_init ], [ %fsnz_n, %frac_step ]
  %fhir = phi i32 [ %hir, %frac_init ], [ %fhir_n, %frac_step ]
  %flor = phi i32 [ %lor, %frac_init ], [ %flor_n, %frac_step ]
  %feof = icmp sge i32 %fi, %tlen
  br i1 %feof, label %ret0, label %frac_rd
frac_rd:
  %fi64 = zext i32 %fi to i64
  %fip = getelementptr i8, ptr %tp, i64 %fi64
  %fic = load i8, ptr %fip, align 1
  %fn = call i32 @hex_nibble(i8 %fic)
  %fbad = icmp slt i32 %fn, 0
  br i1 %fbad, label %chk_p, label %frac_step
frac_step:
  %fnz = icmp ne i32 %fn, 0
  %fm8 = icmp sge i32 %fn, 8
  %fm4 = icmp sge i32 %fn, 4
  %fm2 = icmp sge i32 %fn, 2
  %fmsb0 = select i1 %fm2, i32 1, i32 0
  %fmsb1 = select i1 %fm4, i32 2, i32 %fmsb0
  %fmsb = select i1 %fm8, i32 3, i32 %fmsb1
  %fl1 = and i32 %fn, 1
  %fl2 = and i32 %fn, 2
  %fl4 = and i32 %fn, 4
  %fl1b = icmp ne i32 %fl1, 0
  %fl2b = icmp ne i32 %fl2, 0
  %fl4b = icmp ne i32 %fl4, 0
  %flsb0 = select i1 %fl4b, i32 2, i32 3
  %flsb1 = select i1 %fl2b, i32 1, i32 %flsb0
  %flsb = select i1 %fl1b, i32 0, i32 %flsb1
  %fdsh = shl i32 %fdidx, 2
  %fbase = sub i32 0, %fdsh
  %fbhi = add i32 %fbase, %fmsb
  %fblo = add i32 %fbase, %flsb
  %fno_nz = icmp eq i32 %fsnz, 0
  %ffirst = and i1 %fnz, %fno_nz
  %fhir_n = select i1 %ffirst, i32 %fbhi, i32 %fhir
  %flor_n = select i1 %fnz, i32 %fblo, i32 %flor
  %fsnz_n = select i1 %fnz, i32 1, i32 %fsnz
  %fdidx1 = add i32 %fdidx, 1
  %fi1 = add i32 %fi, 1
  br label %frac_loop
chk_p:
  %is_p1 = icmp eq i8 %fic, 112 ; 'p'
  %is_p2 = icmp eq i8 %fic, 80  ; 'P'
  %is_pp = or i1 %is_p1, %is_p2
  br i1 %is_pp, label %p_sign, label %ret0
p_sign:
  %ei0 = add i32 %fi, 1
  %e_oob = icmp sge i32 %ei0, %tlen
  br i1 %e_oob, label %ret0, label %p_rd_sign
p_rd_sign:
  %ei0_64 = zext i32 %ei0 to i64
  %esp = getelementptr i8, ptr %tp, i64 %ei0_64
  %esc = load i8, ptr %esp, align 1
  %eneg = icmp eq i8 %esc, 45
  %epos = icmp eq i8 %esc, 43
  %ehas = or i1 %eneg, %epos
  %eoff = select i1 %ehas, i32 1, i32 0
  %es = add i32 %ei0, %eoff
  br label %eloop
eloop:
  %ei = phi i32 [ %es, %p_rd_sign ], [ %ei1, %eloop_step ]
  %ev = phi i32 [ 0, %p_rd_sign ], [ %ev_n, %eloop_step ]
  %ecnt = phi i32 [ 0, %p_rd_sign ], [ %ecnt1, %eloop_step ]
  %e_end = icmp sge i32 %ei, %tlen
  br i1 %e_end, label %edone, label %erd
erd:
  %ei64 = zext i32 %ei to i64
  %ecp = getelementptr i8, ptr %tp, i64 %ei64
  %edc = load i8, ptr %ecp, align 1
  %ed1 = icmp uge i8 %edc, 48
  %ed2 = icmp ule i8 %edc, 57
  %eis_d = and i1 %ed1, %ed2
  br i1 %eis_d, label %eloop_step, label %ret0
eloop_step:
  %edv = sub i8 %edc, 48
  %edv32 = zext i8 %edv to i32
  %ev_ok = icmp slt i32 %ev, 100000
  %ev10 = mul i32 %ev, 10
  %ev_add = add i32 %ev10, %edv32
  %ev_n = select i1 %ev_ok, i32 %ev_add, i32 100000
  %ecnt1 = add i32 %ecnt, 1
  %ei1 = add i32 %ei, 1
  br label %eloop
edone:
  %no_ed = icmp eq i32 %ecnt, 0
  br i1 %no_ed, label %ret0, label %chk_zero
chk_zero:
  %is_z = icmp eq i32 %fsnz, 0
  br i1 %is_z, label %ret1, label %chk_f32
chk_f32:
  %ev_neg = sub i32 0, %ev
  %pexp = select i1 %eneg, i32 %ev_neg, i32 %ev
  %idm1 = sub i32 %idigs, 1
  %ish = shl i32 %idm1, 2
  %shift = add i32 %ish, %pexp
  %hi = add i32 %fhir, %shift
  %lo = add i32 %flor, %shift
  %span = sub i32 %hi, %lo
  %ok_hi = icmp sle i32 %hi, 127
  %ok_lo = icmp sge i32 %lo, -149
  %ok_sp = icmp sle i32 %span, 23
  %ok12 = and i1 %ok_hi, %ok_lo
  %ok_all = and i1 %ok12, %ok_sp
  %res = zext i1 %ok_all to i32
  ret i32 %res
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Validates LLVM 23 special float tokens:
;   +inf, -inf, +qnan, -qnan, +nan(0x<hex>), -nan(0x<hex>), +snan(0x<hex>), -snan(0x<hex>).
; Returns:
;   0 = not a special float candidate
;   1 = valid LLVM 23 special float literal
;   2 = invalid special float literal (e.g. Inf, NaN, +Inf, +nan, +nan(), +snan(0x))
define internal i32 @check_special_float(ptr captures(none) %tp, i32 %tlen) minsize optsize nounwind memory(read) {
entry:
  %emp = icmp sle i32 %tlen, 0
  br i1 %emp, label %ret0, label %chk_sign
chk_sign:
  %c0 = load i8, ptr %tp, align 1
  %is_p = icmp eq i8 %c0, 43
  %is_m = icmp eq i8 %c0, 45
  %has_s = or i1 %is_p, %is_m
  br i1 %has_s, label %signed_chk, label %unsigned_chk
signed_chk:
  %lt2 = icmp slt i32 %tlen, 2
  br i1 %lt2, label %ret0, label %signed_alpha
signed_alpha:
  %rest = getelementptr i8, ptr %tp, i64 1
  %c1 = load i8, ptr %rest, align 1
  %lo1 = call i8 @ascii_lower(i8 %c1)
  %a1 = icmp uge i8 %lo1, 97
  %a2 = icmp ule i8 %lo1, 122
  %is_a = and i1 %a1, %a2
  br i1 %is_a, label %signed_match, label %ret0
signed_match:
  %rlen = sub i32 %tlen, 1
  %m_inf = call i32 @slice_eq_cstr(ptr %rest, i32 %rlen, ptr @kw_inf)
  %m_qnan = call i32 @slice_eq_cstr(ptr %rest, i32 %rlen, ptr @kw_qnan)
  %m_iq = or i32 %m_inf, %m_qnan
  %ok_iq = icmp ne i32 %m_iq, 0
  br i1 %ok_iq, label %ret1, label %chk_nan_pay
chk_nan_pay:
  %p_nan = call i32 @slice_starts_with(ptr %rest, i32 %rlen, ptr @kw_nan_pfx)
  %is_np = icmp ne i32 %p_nan, 0
  br i1 %is_np, label %pay_scan_n, label %chk_snan_pay
pay_scan_n:
  br label %pay_verify
chk_snan_pay:
  %p_snan = call i32 @slice_starts_with(ptr %rest, i32 %rlen, ptr @kw_snan_pfx)
  %is_sp = icmp ne i32 %p_snan, 0
  br i1 %is_sp, label %pay_scan_s, label %ret2
pay_scan_s:
  br label %pay_verify
pay_verify:
  %pstart = phi i32 [ 6, %pay_scan_n ], [ 7, %pay_scan_s ]
  %pend = sub i32 %rlen, 1
  %has_dig = icmp slt i32 %pstart, %pend
  br i1 %has_dig, label %chk_rp, label %ret2
chk_rp:
  %pe64 = zext i32 %pend to i64
  %rpp = getelementptr i8, ptr %rest, i64 %pe64
  %rpc = load i8, ptr %rpp, align 1
  %is_rp = icmp eq i8 %rpc, 41 ; ')'
  br i1 %is_rp, label %pay_loop, label %ret2
pay_loop:
  %pi = phi i32 [ %pstart, %chk_rp ], [ %pi1, %pay_step ]
  %pdone = icmp sge i32 %pi, %pend
  br i1 %pdone, label %ret1, label %pay_rd
pay_rd:
  %pi64 = zext i32 %pi to i64
  %pip = getelementptr i8, ptr %rest, i64 %pi64
  %pic = load i8, ptr %pip, align 1
  %pn = call i32 @hex_nibble(i8 %pic)
  %pbad = icmp slt i32 %pn, 0
  br i1 %pbad, label %ret2, label %pay_step
pay_step:
  %pi1 = add i32 %pi, 1
  br label %pay_loop

unsigned_chk:
  %u1 = call i32 @slice_eq_cstr_icase(ptr %tp, i32 %tlen, ptr @kw_inf)
  %u2 = call i32 @slice_eq_cstr_icase(ptr %tp, i32 %tlen, ptr @kw_nan)
  %u3 = call i32 @slice_eq_cstr_icase(ptr %tp, i32 %tlen, ptr @kw_qnan)
  %u4 = call i32 @slice_eq_cstr_icase(ptr %tp, i32 %tlen, ptr @kw_snan)
  %ua = or i32 %u1, %u2
  %ub = or i32 %u3, %u4
  %uany = or i32 %ua, %ub
  %is_u = icmp ne i32 %uany, 0
  br i1 %is_u, label %ret2, label %ret0
ret1:
  ret i32 1
ret2:
  ret i32 2
ret0:
  ret i32 0
}

; Checks a single candidate float literal token `tp[0..tlen)`.
; Supports LLVM 23: exact decimals, 0x<16 hex> double-encoded, f0x<8 hex>,
; exact C99 hex floats [+-]?0x<h>.<h>*p[+-]?<d>, and +inf/-inf/+qnan/-qnan/+nan(0x...)/+snan(0x...).
; Returns 1 if an error was found, 0 if valid or not a float literal.
define internal i32 @lint_check_float_tok(ptr captures(none) %filename, i32 %line_no, ptr captures(none) %tp, i32 %tlen, i32 %quiet) minsize optsize nounwind {
entry:
  %dval = alloca double, align 8
  %tok = alloca [128 x i8], align 1
  %hex_buf = alloca %struct.LmlByteBuf, align 8
  %ok1 = icmp sgt i32 %tlen, 0
  %ok2 = icmp slt i32 %tlen, 120
  %ok = and i1 %ok1, %ok2
  br i1 %ok, label %inspect, label %ret0
inspect:
  %tc0 = load i8, ptr %tp, align 1
  ; 1. Check LLVM 23 f0x<8 hex> raw binary32 literal (and reject malformed f0x/F0x/f0X)
  %ge3 = icmp sge i32 %tlen, 3
  %f0_lo = icmp eq i8 %tc0, 102 ; 'f'
  %f0_hi = icmp eq i8 %tc0, 70  ; 'F'
  %is_f0 = or i1 %f0_lo, %f0_hi
  %try_f0x = and i1 %ge3, %is_f0
  br i1 %try_f0x, label %chk_f0x_pfx, label %chk_spec
chk_f0x_pfx:
  %fp1 = getelementptr i8, ptr %tp, i64 1
  %fp2 = getelementptr i8, ptr %tp, i64 2
  %fc1 = load i8, ptr %fp1, align 1
  %fc2 = load i8, ptr %fp2, align 1
  %f_zero = icmp eq i8 %fc1, 48
  %fx_lo = icmp eq i8 %fc2, 120 ; 'x'
  %fx_hi = icmp eq i8 %fc2, 88  ; 'X'
  %f_x = or i1 %fx_lo, %fx_hi
  %is_f0x_cand = and i1 %f_zero, %f_x
  br i1 %is_f0x_cand, label %val_f0x, label %chk_spec
val_f0x:
  %f_case_ok = and i1 %f0_lo, %fx_lo
  %f_len_ok = icmp eq i32 %tlen, 11
  %f_hdr_ok = and i1 %f_case_ok, %f_len_ok
  br i1 %f_hdr_ok, label %f0x_loop, label %err_f0x
f0x_loop:
  %fi = phi i32 [ 3, %val_f0x ], [ %fi1, %f0x_step ]
  %fdone = icmp sge i32 %fi, 11
  br i1 %fdone, label %ret0, label %f0x_rd
f0x_rd:
  %fi64 = zext i32 %fi to i64
  %fcp = getelementptr i8, ptr %tp, i64 %fi64
  %fch = load i8, ptr %fcp, align 1
  %fnib = call i32 @hex_nibble(i8 %fch)
  %fnbad = icmp slt i32 %fnib, 0
  br i1 %fnbad, label %err_f0x, label %f0x_step
f0x_step:
  %fi1 = add i32 %fi, 1
  br label %f0x_loop
err_f0x:
  call void @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_f0x, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1

chk_spec:
  ; 2. Check LLVM 23 special float tokens (+inf, -inf, +qnan, -qnan, +nan(0x...), +snan(0x...))
  %sp = call i32 @check_special_float(ptr %tp, i32 %tlen)
  %sp_ok = icmp eq i32 %sp, 1
  br i1 %sp_ok, label %ret0, label %chk_spec_err
chk_spec_err:
  %sp_bad = icmp eq i32 %sp, 2
  br i1 %sp_bad, label %err_spec, label %chk_0x
err_spec:
  call void @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_spec, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1

chk_0x:
  ; 3. Check 0x... (either C99 hex float `[+-]?0x<h>.<h>*p<e>` or 64-bit double-encoded `0x<16 hex>`)
  %s_p = icmp eq i8 %tc0, 43
  %s_m = icmp eq i8 %tc0, 45
  %has_sg = or i1 %s_p, %s_m
  %xoff = select i1 %has_sg, i32 1, i32 0
  %xneed = add i32 %xoff, 2
  %has_x2 = icmp sle i32 %xneed, %tlen
  br i1 %has_x2, label %chk_0x_chars, label %try_dec
chk_0x_chars:
  %xo64 = zext i32 %xoff to i64
  %xp0 = getelementptr i8, ptr %tp, i64 %xo64
  %xp1 = getelementptr i8, ptr %xp0, i64 1
  %xc0 = load i8, ptr %xp0, align 1
  %xc1 = load i8, ptr %xp1, align 1
  %x_is0 = icmp eq i8 %xc0, 48
  %x_lo = icmp eq i8 %xc1, 120 ; 'x'
  %x_hi = icmp eq i8 %xc1, 88  ; 'X'
  %x_isx = or i1 %x_lo, %x_hi
  %is_0x = and i1 %x_is0, %x_isx
  br i1 %is_0x, label %classify_0x, label %try_dec
classify_0x:
  ; Signed `[+-]0x...` is always C99 hex float candidate; otherwise scan for '.' / 'p' / 'P'
  br i1 %has_sg, label %do_c99, label %scan_c99
scan_c99:
  %si = phi i32 [ 2, %classify_0x ], [ %si1, %scan_c99_step ]
  %sdone = icmp sge i32 %si, %tlen
  br i1 %sdone, label %chk_dbl_hex, label %scan_c99_rd
scan_c99_rd:
  %si64 = zext i32 %si to i64
  %sip = getelementptr i8, ptr %tp, i64 %si64
  %sic = load i8, ptr %sip, align 1
  %is_dt = icmp eq i8 %sic, 46
  %is_pl = icmp eq i8 %sic, 112
  %is_pu = icmp eq i8 %sic, 80
  %p_or = or i1 %is_pl, %is_pu
  %is_c99_m = or i1 %is_dt, %p_or
  br i1 %is_c99_m, label %do_c99, label %scan_c99_step
scan_c99_step:
  %si1 = add i32 %si, 1
  br label %scan_c99
do_c99:
  %c99_ok = call i32 @check_c99_hex_float(ptr %tp, i32 %tlen)
  %is_c99_ok = icmp ne i32 %c99_ok, 0
  br i1 %is_c99_ok, label %ret0, label %err_c99
err_c99:
  call void @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_c99, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1

chk_dbl_hex:
  ; Raw 64-bit double-encoded hex for float: must be lowercase `0x` + exactly 16 hex digits
  %len18 = icmp eq i32 %tlen, 18
  %dh_hdr = and i1 %x_lo, %len18
  br i1 %dh_hdr, label %parse_hex, label %err_hex_bad
err_hex_bad:
  call void @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_hex_bad, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1
parse_hex:
  br label %hloop
hloop:
  %hi = phi i32 [ 2, %parse_hex ], [ %hi1, %hstep ]
  %hval = phi i64 [ 0, %parse_hex ], [ %hval_n, %hstep ]
  %hdone = icmp sge i32 %hi, 18
  br i1 %hdone, label %chk_hex_bits, label %hrd
hrd:
  %hi64 = zext i32 %hi to i64
  %hcp = getelementptr i8, ptr %tp, i64 %hi64
  %hc = load i8, ptr %hcp, align 1
  %nib = call i32 @hex_nibble(i8 %hc)
  %nbad = icmp slt i32 %nib, 0
  br i1 %nbad, label %err_hex_bad, label %hstep
hstep:
  %hsh = shl i64 %hval, 4
  %n64 = zext i32 %nib to i64
  %hval_n = or i64 %hsh, %n64
  %hi1 = add i32 %hi, 1
  br label %hloop
chk_hex_bits:
  ; Full IEEE-754 f32 representability check (H9):
  ; - Inf/NaN (exp == 0x7ff): valid iff lower 29 bits == 0
  ; - Finite (including +/-0, normals, subnormals): valid iff bitcast(fpext(fptrunc(bitcast(hval)))) == hval
  %hexp_sh = lshr i64 %hval, 52
  %hexp = and i64 %hexp_sh, 2047
  %is_spec = icmp eq i64 %hexp, 2047
  br i1 %is_spec, label %chk_hex_spec, label %chk_hex_fin
chk_hex_spec:
  %low29 = and i64 %hval, 536870911
  %bad_sp = icmp ne i64 %low29, 0
  br i1 %bad_sp, label %err_hex, label %ret0
chk_hex_fin:
  %hd_raw = bitcast i64 %hval to double
  %hf_r = fptrunc double %hd_raw to float
  %hd_fix = fpext float %hf_r to double
  %hfix_i = bitcast double %hd_fix to i64
  %bad_h = icmp ne i64 %hval, %hfix_i
  br i1 %bad_h, label %err_hex, label %ret0
err_hex:
  %q_h = icmp ne i32 %quiet, 0
  br i1 %q_h, label %ret1, label %print_err_h
print_err_h:
  call void @emit_lint_loc(ptr %filename, i32 %line_no)
  call void @cli_err(ptr @m_err_hex1)
  br label %cp_htok
cp_htok:
  %ci = phi i32 [ 0, %print_err_h ], [ %ci1, %cp_htok ]
  %ci64 = zext i32 %ci to i64
  %csp = getelementptr i8, ptr %tp, i64 %ci64
  %cdp = getelementptr i8, ptr %tok, i64 %ci64
  %cv = load i8, ptr %csp, align 1
  store i8 %cv, ptr %cdp, align 1
  %ci1 = add i32 %ci, 1
  %cm = icmp slt i32 %ci1, %tlen
  br i1 %cm, label %cp_htok, label %cp_htok_end
cp_htok_end:
  %tl64 = zext i32 %tlen to i64
  %tzp = getelementptr i8, ptr %tok, i64 %tl64
  store i8 0, ptr %tzp, align 1
  call void @cli_err(ptr %tok)
  call void @cli_err(ptr @m_err_float2)
  %hd_e = bitcast i64 %hval to double
  %hf_e = fptrunc double %hd_e to float
  %hd_f = fpext float %hf_e to double
  %hfix_e = bitcast double %hd_f to i64
  call void @lml_buf_init(ptr %hex_buf)
  %phx = call i32 @lml_buf_push_u64_hex16(ptr %hex_buf, i64 %hfix_e)
  %hbp = getelementptr %struct.LmlByteBuf, ptr %hex_buf, i64 0, i32 0
  %hbs = load ptr, ptr %hbp, align 8
  call void @cli_err(ptr %hbs)
  call void @lml_buf_free(ptr %hex_buf)
  call void @cli_err(ptr @m_nl)
  ret i32 1

try_dec:
  %pd = call i32 @parse_decimal_double(ptr %tp, i32 %tlen, ptr %dval)
  %is_oor = icmp eq i32 %pd, 2
  br i1 %is_oor, label %err_dec_oor, label %chk_is_dec
chk_is_dec:
  %is_dec = icmp eq i32 %pd, 1
  br i1 %is_dec, label %chk_dec_exact, label %ret0
chk_dec_exact:
  %d = load double, ptr %dval, align 8
  ; Reject if double itself overflowed to Inf/NaN
  %dbits = bitcast double %d to i64
  %dexp_sh = lshr i64 %dbits, 52
  %dexp = and i64 %dexp_sh, 2047
  %d_nonfin = icmp eq i64 %dexp, 2047
  br i1 %d_nonfin, label %err_dec_oor, label %chk_dec_rt
chk_dec_rt:
  %f = fptrunc double %d to float
  %d2 = fpext float %f to double
  %inexact = fcmp une double %d, %d2
  br i1 %inexact, label %err_dec, label %ret0
err_dec_oor:
  call void @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_float_oor, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1
err_dec:
  %q_d = icmp ne i32 %quiet, 0
  br i1 %q_d, label %ret1, label %print_err_d
print_err_d:
  call void @emit_lint_loc(ptr %filename, i32 %line_no)
  call void @cli_err(ptr @m_err_float1)
  br label %cp_dtok
cp_dtok:
  %di = phi i32 [ 0, %print_err_d ], [ %di1, %cp_dtok ]
  %di64 = zext i32 %di to i64
  %dsp = getelementptr i8, ptr %tp, i64 %di64
  %ddp = getelementptr i8, ptr %tok, i64 %di64
  %dv = load i8, ptr %dsp, align 1
  store i8 %dv, ptr %ddp, align 1
  %di1 = add i32 %di, 1
  %dm = icmp slt i32 %di1, %tlen
  br i1 %dm, label %cp_dtok, label %cp_dtok_end
cp_dtok_end:
  %dtl64 = zext i32 %tlen to i64
  %dtzp = getelementptr i8, ptr %tok, i64 %dtl64
  store i8 0, ptr %dtzp, align 1
  call void @cli_err(ptr %tok)
  call void @cli_err(ptr @m_err_float2)
  %dfix_i = bitcast double %d2 to i64
  call void @lml_buf_init(ptr %hex_buf)
  %pdx = call i32 @lml_buf_push_u64_hex16(ptr %hex_buf, i64 %dfix_i)
  %dbp = getelementptr %struct.LmlByteBuf, ptr %hex_buf, i64 0, i32 0
  %dbs = load ptr, ptr %dbp, align 8
  call void @cli_err(ptr %dbs)
  call void @lml_buf_free(ptr %hex_buf)
  call void @cli_err(ptr @m_nl)
  ret i32 1
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Scans a token end index starting at %start in line[0..code_len).
; Tracks balanced `(...)` so LLVM 23 `+nan(0x1)` / `+snan(0x1)` are scanned intact,
; while still stopping at enclosing call `)` and vector delimiter `>`.
define internal i32 @scan_tok_end(ptr captures(none) %line, i32 %start, i32 %code_len) minsize optsize nounwind memory(read) {
entry:
  br label %loop
loop:
  %k = phi i32 [ %start, %entry ], [ %k1, %adv ]
  %pdep = phi i32 [ 0, %entry ], [ %pdep_n, %adv ]
  %end = icmp sge i32 %k, %code_len
  br i1 %end, label %done, label %rd
rd:
  %k64 = zext i32 %k to i64
  %kp = getelementptr i8, ptr %line, i64 %k64
  %kc = load i8, ptr %kp, align 1
  %is_lp = icmp eq i8 %kc, 40 ; '('
  br i1 %is_lp, label %on_lp, label %chk_rp
on_lp:
  %pd_inc = add i32 %pdep, 1
  br label %adv
chk_rp:
  %is_rp = icmp eq i8 %kc, 41 ; ')'
  br i1 %is_rp, label %on_rp, label %chk_del
on_rp:
  %in_p = icmp sgt i32 %pdep, 0
  %pd_dec = sub i32 %pdep, 1
  br i1 %in_p, label %adv, label %done
chk_del:
  %top = icmp eq i32 %pdep, 0
  br i1 %top, label %chk_top_del, label %adv
chk_top_del:
  %kws = call i32 @is_ws(i8 %kc)
  %is_kws = icmp ne i32 %kws, 0
  %d_cm = icmp eq i8 %kc, 44  ; ','
  %d_rb = icmp eq i8 %kc, 93  ; ']'
  %d_rc = icmp eq i8 %kc, 125 ; '}'
  %d_gt = icmp eq i8 %kc, 62  ; '>'
  %d_sc = icmp eq i8 %kc, 59  ; ';'
  %da = or i1 %is_kws, %d_cm
  %db = or i1 %d_rb, %d_rc
  %dc = or i1 %d_gt, %d_sc
  %d1 = or i1 %da, %db
  %is_del = or i1 %d1, %dc
  br i1 %is_del, label %done, label %adv
adv:
  %pdep_n = phi i32 [ %pd_inc, %on_lp ], [ %pd_dec, %on_rp ], [ %pdep, %chk_del ], [ %pdep, %chk_top_del ]
  %k1 = add i32 %k, 1
  br label %loop
done:
  ret i32 %k
}

; Returns 1 if line[pos..code_len) starts with a float literal token candidate
; (digit, '+', '-', or `f0x`/`f0X`/`F0x`/`F0X` — never matching keyword `float`).
define internal i32 @is_float_lit_start(ptr captures(none) %line, i32 %pos, i32 %code_len) minsize optsize nounwind memory(read) {
entry:
  %oob = icmp sge i32 %pos, %code_len
  br i1 %oob, label %ret0, label %rd0
rd0:
  %p64 = zext i32 %pos to i64
  %p0 = getelementptr i8, ptr %line, i64 %p64
  %c0 = load i8, ptr %p0, align 1
  %d1 = icmp uge i8 %c0, 48
  %d2 = icmp ule i8 %c0, 57
  %is_d = and i1 %d1, %d2
  %is_m = icmp eq i8 %c0, 45
  %is_p = icmp eq i8 %c0, 43
  %s1 = or i1 %is_d, %is_m
  %s2 = or i1 %s1, %is_p
  br i1 %s2, label %ret1, label %chk_f0x
chk_f0x:
  %fl = icmp eq i8 %c0, 102
  %fu = icmp eq i8 %c0, 70
  %isf = or i1 %fl, %fu
  %rem = sub i32 %code_len, %pos
  %ge3 = icmp sge i32 %rem, 3
  %try = and i1 %isf, %ge3
  br i1 %try, label %rd12, label %ret0
rd12:
  %p1 = getelementptr i8, ptr %p0, i64 1
  %p2 = getelementptr i8, ptr %p0, i64 2
  %c1 = load i8, ptr %p1, align 1
  %c2 = load i8, ptr %p2, align 1
  %z1 = icmp eq i8 %c1, 48
  %xl = icmp eq i8 %c2, 120
  %xu = icmp eq i8 %c2, 88
  %ix = or i1 %xl, %xu
  %ok = and i1 %z1, %ix
  %r = zext i1 %ok to i32
  ret i32 %r
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Checks a single line's code portion (comment stripped, len = code_len) for
; `float <op1>` and `float <op1>, <op2>` IEEE-754 exactness.
define internal i32 @lint_line_floats(ptr %filename, i32 %line_no, ptr %line, i32 %code_len, i32 %quiet) minsize optsize nounwind {
entry:
  br label %scan
scan:
  %i = phi i32 [ 0, %entry ], [ %i_next, %step ]
  %in_str = phi i32 [ 0, %entry ], [ %in_str_n, %step ]
  %errs = phi i32 [ 0, %entry ], [ %errs_n, %step ]
  %done = icmp sge i32 %i, %code_len
  br i1 %done, label %ret_errs, label %read
read:
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %line, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_q = icmp eq i8 %c, 34 ; '"'
  br i1 %is_q, label %toggle_str, label %chk_in_str
toggle_str:
  %inv = xor i32 %in_str, 1
  %i_q = add i32 %i, 1
  br label %step_merge
chk_in_str:
  %s_on = icmp ne i32 %in_str, 0
  br i1 %s_on, label %skip_one, label %chk_f
chk_f:
  %is_f = icmp eq i8 %c, 102 ; 'f'
  %rem = sub i32 %code_len, %i
  %enough = icmp sge i32 %rem, 7
  %try_kw = and i1 %is_f, %enough
  br i1 %try_kw, label %match_float, label %skip_one
match_float:
  %gt0 = icmp sgt i32 %i, 0
  br i1 %gt0, label %chk_prev, label %cmp_kw
chk_prev:
  %im1 = sub i32 %i, 1
  %im1_64 = zext i32 %im1 to i64
  %pp = getelementptr i8, ptr %line, i64 %im1_64
  %pc = load i8, ptr %pp, align 1
  %pid = call i32 @is_ident_ch(i8 %pc)
  %pbad = icmp ne i32 %pid, 0
  br i1 %pbad, label %skip_one, label %cmp_kw
cmp_kw:
  %c1p = getelementptr i8, ptr %cp, i64 1
  %c2p = getelementptr i8, ptr %cp, i64 2
  %c3p = getelementptr i8, ptr %cp, i64 3
  %c4p = getelementptr i8, ptr %cp, i64 4
  %c5p = getelementptr i8, ptr %cp, i64 5
  %c1 = load i8, ptr %c1p, align 1
  %c2 = load i8, ptr %c2p, align 1
  %c3 = load i8, ptr %c3p, align 1
  %c4 = load i8, ptr %c4p, align 1
  %c5 = load i8, ptr %c5p, align 1
  %k1 = icmp eq i8 %c1, 108
  %k2 = icmp eq i8 %c2, 111
  %k3 = icmp eq i8 %c3, 97
  %k4 = icmp eq i8 %c4, 116
  %w5 = call i32 @is_ws(i8 %c5) ; space, tab, or CR (H9)
  %k5 = icmp ne i32 %w5, 0
  %ka = and i1 %k1, %k2
  %kb = and i1 %k3, %k4
  %kc = and i1 %ka, %kb
  %kd = and i1 %kc, %k5
  br i1 %kd, label %skip_sp_start, label %skip_one
skip_sp_start:
  %j0 = add i32 %i, 6
  br label %skip_sp
skip_sp:
  %j = phi i32 [ %j0, %skip_sp_start ], [ %j1, %skip_sp_next ]
  %jend = icmp sge i32 %j, %code_len
  br i1 %jend, label %skip_one, label %skip_sp_rd
skip_sp_rd:
  %j64 = zext i32 %j to i64
  %jp = getelementptr i8, ptr %line, i64 %j64
  %jc = load i8, ptr %jp, align 1
  %jws = call i32 @is_ws(i8 %jc)
  %is_jws = icmp ne i32 %jws, 0
  br i1 %is_jws, label %skip_sp_next, label %check_op1
skip_sp_next:
  %j1 = add i32 %j, 1
  br label %skip_sp

check_op1:
  ; Handle `phi float [ <v>, %bb ], [ <v2>, %bb2 ]`
  %is_lb = icmp eq i8 %jc, 91 ; '['
  br i1 %is_lb, label %phi_scan_init, label %op1_regular

phi_scan_init:
  br label %phi_loop
phi_loop:
  %pi = phi i32 [ %j, %phi_scan_init ], [ %pi_next, %phi_step ]
  %perrs = phi i32 [ %errs, %phi_scan_init ], [ %perrs_n, %phi_step ]
  %p_eof = icmp sge i32 %pi, %code_len
  br i1 %p_eof, label %phi_done, label %phi_rd
phi_rd:
  %pi64 = zext i32 %pi to i64
  %pip = getelementptr i8, ptr %line, i64 %pi64
  %pic = load i8, ptr %pip, align 1
  %is_open = icmp eq i8 %pic, 91
  br i1 %is_open, label %phi_skip_ws, label %phi_adv1
phi_skip_ws:
  %ps0 = add i32 %pi, 1
  br label %phi_ws
phi_ws:
  %ps = phi i32 [ %ps0, %phi_skip_ws ], [ %ps1, %phi_ws_step ]
  %ps_e = icmp sge i32 %ps, %code_len
  br i1 %ps_e, label %phi_done, label %phi_ws_rd
phi_ws_rd:
  %ps64 = zext i32 %ps to i64
  %psp = getelementptr i8, ptr %line, i64 %ps64
  %psc = load i8, ptr %psp, align 1
  %pws = call i32 @is_ws(i8 %psc)
  %ispw = icmp ne i32 %pws, 0
  br i1 %ispw, label %phi_ws_step, label %phi_chk_val
phi_ws_step:
  %ps1 = add i32 %ps, 1
  br label %phi_ws
phi_chk_val:
  %pe = call i32 @scan_tok_end(ptr %line, i32 %ps, i32 %code_len)
  %plen = sub i32 %pe, %ps
  %per = call i32 @lint_check_float_tok(ptr %filename, i32 %line_no, ptr %psp, i32 %plen, i32 %quiet)
  %perrs_v = add i32 %perrs, %per
  br label %phi_step
phi_adv1:
  %pi_a1 = add i32 %pi, 1
  br label %phi_step
phi_step:
  %pi_next = phi i32 [ %pe, %phi_chk_val ], [ %pi_a1, %phi_adv1 ]
  %perrs_n = phi i32 [ %perrs_v, %phi_chk_val ], [ %perrs, %phi_adv1 ]
  br label %phi_loop
phi_done:
  br label %step

op1_regular:
  %k = call i32 @scan_tok_end(ptr %line, i32 %j, i32 %code_len)
  %tlen = sub i32 %k, %j
  %e1 = call i32 @lint_check_float_tok(ptr %filename, i32 %line_no, ptr %jp, i32 %tlen, i32 %quiet)
  %errs1 = add i32 %errs, %e1

  ; Check for binary instruction 2nd operand: `, <literal>` (e.g. `fcmp ogt float %x, 2.200000e+00`)
  br label %sp2
sp2:
  %m = phi i32 [ %k, %op1_regular ], [ %m1, %sp2_step ]
  %m_e = icmp sge i32 %m, %code_len
  br i1 %m_e, label %no_op2, label %sp2_rd
sp2_rd:
  %m64 = zext i32 %m to i64
  %mp = getelementptr i8, ptr %line, i64 %m64
  %mc = load i8, ptr %mp, align 1
  %mws = call i32 @is_ws(i8 %mc)
  %ismw = icmp ne i32 %mws, 0
  br i1 %ismw, label %sp2_step, label %chk_cm2
sp2_step:
  %m1 = add i32 %m, 1
  br label %sp2
chk_cm2:
  %is_cm2 = icmp eq i8 %mc, 44 ; ','
  br i1 %is_cm2, label %sp3_init, label %no_op2
sp3_init:
  %n0 = add i32 %m, 1
  br label %sp3
sp3:
  %n = phi i32 [ %n0, %sp3_init ], [ %n1, %sp3_step ]
  %n_e = icmp sge i32 %n, %code_len
  br i1 %n_e, label %no_op2, label %sp3_rd
sp3_rd:
  %n64 = zext i32 %n to i64
  %np = getelementptr i8, ptr %line, i64 %n64
  %nc = load i8, ptr %np, align 1
  %nws = call i32 @is_ws(i8 %nc)
  %isnw = icmp ne i32 %nws, 0
  br i1 %isnw, label %sp3_step, label %chk_lit2
sp3_step:
  %n1 = add i32 %n, 1
  br label %sp3
chk_lit2:
  %fls = call i32 @is_float_lit_start(ptr %line, i32 %n, i32 %code_len)
  %is_lit2 = icmp ne i32 %fls, 0
  br i1 %is_lit2, label %do_op2, label %no_op2
do_op2:
  %tok2_end = call i32 @scan_tok_end(ptr %line, i32 %n, i32 %code_len)
  %tlen2 = sub i32 %tok2_end, %n
  %e2 = call i32 @lint_check_float_tok(ptr %filename, i32 %line_no, ptr %np, i32 %tlen2, i32 %quiet)
  %errs2 = add i32 %errs1, %e2
  br label %step
no_op2:
  br label %step

skip_one:
  %i_s = add i32 %i, 1
  br label %step_merge
step_merge:
  %i_m = phi i32 [ %i_q, %toggle_str ], [ %i_s, %skip_one ]
  %is_m = phi i32 [ %inv, %toggle_str ], [ %in_str, %skip_one ]
  br label %step
step:
  %i_next = phi i32 [ %i_m, %step_merge ], [ %code_len, %phi_done ], [ %tok2_end, %do_op2 ], [ %k, %no_op2 ]
  %in_str_n = phi i32 [ %is_m, %step_merge ], [ 0, %phi_done ], [ 0, %do_op2 ], [ 0, %no_op2 ]
  %errs_n = phi i32 [ %errs, %step_merge ], [ %perrs, %phi_done ], [ %errs2, %do_op2 ], [ %errs1, %no_op2 ]
  br label %scan
ret_errs:
  ret i32 %errs
}

; Checks if trimmed code line starts with `alloca` opcode (either at col 0 or
; immediately after the first unquoted `=`). Eliminates `%alloca` / string false positives (H9).
define internal i32 @match_alloca_at(ptr captures(none) %s, i32 %len, i32 %off) minsize optsize nounwind memory(read) {
entry:
  %rem = sub i32 %len, %off
  %ge6 = icmp sge i32 %rem, 6
  br i1 %ge6, label %cmp, label %ret0
cmp:
  %o64 = zext i32 %off to i64
  %p = getelementptr i8, ptr %s, i64 %o64
  %p1 = getelementptr i8, ptr %p, i64 1
  %p2 = getelementptr i8, ptr %p, i64 2
  %p3 = getelementptr i8, ptr %p, i64 3
  %p4 = getelementptr i8, ptr %p, i64 4
  %p5 = getelementptr i8, ptr %p, i64 5
  %c0 = load i8, ptr %p, align 1
  %c1 = load i8, ptr %p1, align 1
  %c2 = load i8, ptr %p2, align 1
  %c3 = load i8, ptr %p3, align 1
  %c4 = load i8, ptr %p4, align 1
  %c5 = load i8, ptr %p5, align 1
  %m0 = icmp eq i8 %c0, 97  ; 'a'
  %m1 = icmp eq i8 %c1, 108 ; 'l'
  %m2 = icmp eq i8 %c2, 108 ; 'l'
  %m3 = icmp eq i8 %c3, 111 ; 'o'
  %m4 = icmp eq i8 %c4, 99  ; 'c'
  %m5 = icmp eq i8 %c5, 97  ; 'a'
  %a1 = and i1 %m0, %m1
  %a2 = and i1 %m2, %m3
  %a3 = and i1 %m4, %m5
  %b1 = and i1 %a1, %a2
  %all = and i1 %b1, %a3
  br i1 %all, label %chk_after, label %ret0
chk_after:
  %end_i = add i32 %off, 6
  %at_end = icmp sge i32 %end_i, %len
  br i1 %at_end, label %ret1, label %chk_ws
chk_ws:
  %e64 = zext i32 %end_i to i64
  %ep = getelementptr i8, ptr %s, i64 %e64
  %ec = load i8, ptr %ep, align 1
  %ws = call i32 @is_ws(i8 %ec)
  %is_w = icmp ne i32 %ws, 0
  br i1 %is_w, label %ret1, label %ret0
ret1:
  ret i32 1
ret0:
  ret i32 0
}

define internal i32 @line_has_alloca(ptr captures(none) %s, i32 %len) minsize optsize nounwind memory(read) {
entry:
  %short = icmp slt i32 %len, 6
  br i1 %short, label %ret0, label %chk_direct
chk_direct:
  %d0 = call i32 @match_alloca_at(ptr %s, i32 %len, i32 0)
  %is_d0 = icmp ne i32 %d0, 0
  br i1 %is_d0, label %ret1, label %find_eq
find_eq:
  ; Only an assignment line (%lhs = opcode ...) has '=' before the opcode
  %c0 = load i8, ptr %s, align 1
  %is_pct = icmp eq i8 %c0, 37 ; '%'
  br i1 %is_pct, label %eq_loop, label %ret0
eq_loop:
  %i = phi i32 [ 1, %find_eq ], [ %i1, %eq_step ]
  %inq = phi i32 [ 0, %find_eq ], [ %inq_n, %eq_step ]
  %eof = icmp sge i32 %i, %len
  br i1 %eof, label %ret0, label %eq_rd
eq_rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %is_q = icmp eq i8 %c, 34
  %not_q = icmp eq i32 %inq, 0
  %is_eq = icmp eq i8 %c, 61 ; '='
  %hit_eq = and i1 %not_q, %is_eq
  br i1 %hit_eq, label %after_eq, label %eq_step
eq_step:
  %qt = xor i32 %inq, 1
  %inq_n = select i1 %is_q, i32 %qt, i32 %inq
  %i1 = add i32 %i, 1
  br label %eq_loop
after_eq:
  %j0 = add i32 %i, 1
  br label %ws_loop
ws_loop:
  %j = phi i32 [ %j0, %after_eq ], [ %j1, %ws_step ]
  %jeof = icmp sge i32 %j, %len
  br i1 %jeof, label %ret0, label %ws_rd
ws_rd:
  %j64 = zext i32 %j to i64
  %jp = getelementptr i8, ptr %s, i64 %j64
  %jc = load i8, ptr %jp, align 1
  %jw = call i32 @is_ws(i8 %jc)
  %is_jw = icmp ne i32 %jw, 0
  br i1 %is_jw, label %ws_step, label %chk_op
ws_step:
  %j1 = add i32 %j, 1
  br label %ws_loop
chk_op:
  %r = call i32 @match_alloca_at(ptr %s, i32 %len, i32 %j)
  ret i32 %r
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Checks if trimmed code line contains an unquoted '{' (for multiline `define` headers, H9).
define internal i32 @line_has_unquoted_lbrace(ptr captures(none) %s, i32 %len) minsize optsize nounwind memory(read) {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %step ]
  %inq = phi i32 [ 0, %entry ], [ %inq_n, %step ]
  %eof = icmp sge i32 %i, %len
  br i1 %eof, label %ret0, label %rd
rd:
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %s, i64 %i64
  %c = load i8, ptr %p, align 1
  %is_q = icmp eq i8 %c, 34
  %not_q = icmp eq i32 %inq, 0
  %is_lb = icmp eq i8 %c, 123 ; '{'
  %hit = and i1 %not_q, %is_lb
  br i1 %hit, label %ret1, label %step
step:
  %qt = xor i32 %inq, 1
  %inq_n = select i1 %is_q, i32 %qt, i32 %inq
  %i1 = add i32 %i, 1
  br label %loop
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Helper: returns 1 if char %c can precede a standalone LLVM keyword (not ident/sigil/dash).
define internal i32 @is_kw_prev_ok(i8 %c) minsize optsize nounwind memory(none) {
entry:
  %id = call i32 @is_ident_ch(i8 %c)
  %is_id = icmp ne i32 %id, 0
  %is_pct = icmp eq i8 %c, 37 ; '%'
  %is_at = icmp eq i8 %c, 64  ; '@'
  %is_hsh = icmp eq i8 %c, 35 ; '#'
  %is_dsh = icmp eq i8 %c, 45 ; '-'
  %b1 = or i1 %is_id, %is_pct
  %b2 = or i1 %is_at, %is_hsh
  %b3 = or i1 %b1, %b2
  %bad = or i1 %b3, %is_dsh
  %ok = xor i1 %bad, true
  %r = zext i1 %ok to i32
  ret i32 %r
}

; Scans a single trimmed code line for removed pre-LLVM-23 constructs:
;   @llvm.convert.to.fp16, @llvm.convert.from.fp16, x86_mmx
define internal i32 @lint_line_removed(ptr captures(none) %filename, i32 %line_no, ptr captures(none) %line, i32 %len, i32 %quiet) minsize optsize nounwind {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i_next, %step ]
  %in_str = phi i32 [ 0, %entry ], [ %in_str_n, %step ]
  %errs = phi i32 [ 0, %entry ], [ %errs_n, %step ]
  %eof = icmp sge i32 %i, %len
  br i1 %eof, label %done, label %rd
rd:
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %line, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_q = icmp eq i8 %c, 34
  br i1 %is_q, label %tog_q, label %chk_q
tog_q:
  %inv = xor i32 %in_str, 1
  %iq = add i32 %i, 1
  br label %step
chk_q:
  %sq = icmp ne i32 %in_str, 0
  br i1 %sq, label %adv1, label %chk_at
chk_at:
  %is_at = icmp eq i8 %c, 64 ; '@'
  br i1 %is_at, label %try_fp16, label %chk_mmx
try_fp16:
  %rem = sub i32 %len, %i
  %m_to = call i32 @slice_starts_with(ptr %cp, i32 %rem, ptr @kw_to_fp16)
  %is_to = icmp ne i32 %m_to, 0
  br i1 %is_to, label %chk_to_end, label %try_from
chk_to_end:
  %te = add i32 %i, 21
  %te_eof = icmp sge i32 %te, %len
  br i1 %te_eof, label %hit_to, label %chk_to_ch
chk_to_ch:
  %te64 = zext i32 %te to i64
  %tep = getelementptr i8, ptr %line, i64 %te64
  %tec = load i8, ptr %tep, align 1
  %te_dot = icmp eq i8 %tec, 46
  %te_id = call i32 @is_ident_ch(i8 %tec)
  %te_noid = icmp eq i32 %te_id, 0
  %te_ok = or i1 %te_dot, %te_noid
  br i1 %te_ok, label %hit_to, label %adv1
hit_to:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_rm_to16, i32 %quiet)
  %e_to = add i32 %errs, 1
  br label %step
try_from:
  %m_fr = call i32 @slice_starts_with(ptr %cp, i32 %rem, ptr @kw_from_fp16)
  %is_fr = icmp ne i32 %m_fr, 0
  br i1 %is_fr, label %chk_fr_end, label %adv1
chk_fr_end:
  %fe = add i32 %i, 23
  %fe_eof = icmp sge i32 %fe, %len
  br i1 %fe_eof, label %hit_fr, label %chk_fr_ch
chk_fr_ch:
  %fe64 = zext i32 %fe to i64
  %fep = getelementptr i8, ptr %line, i64 %fe64
  %fec = load i8, ptr %fep, align 1
  %fe_dot = icmp eq i8 %fec, 46
  %fe_id = call i32 @is_ident_ch(i8 %fec)
  %fe_noid = icmp eq i32 %fe_id, 0
  %fe_ok = or i1 %fe_dot, %fe_noid
  br i1 %fe_ok, label %hit_fr, label %adv1
hit_fr:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_rm_fr16, i32 %quiet)
  %e_fr = add i32 %errs, 1
  br label %step

chk_mmx:
  %is_x = icmp eq i8 %c, 120 ; 'x'
  %mrem = sub i32 %len, %i
  %mge7 = icmp sge i32 %mrem, 7
  %try_m = and i1 %is_x, %mge7
  br i1 %try_m, label %chk_mmx_prev, label %adv1
chk_mmx_prev:
  %mgt0 = icmp sgt i32 %i, 0
  br i1 %mgt0, label %mmx_prev_rd, label %mmx_cmp
mmx_prev_rd:
  %mim1 = sub i32 %i, 1
  %mim64 = zext i32 %mim1 to i64
  %mpp = getelementptr i8, ptr %line, i64 %mim64
  %mpc = load i8, ptr %mpp, align 1
  %mpok = call i32 @is_kw_prev_ok(i8 %mpc)
  %is_mpok = icmp ne i32 %mpok, 0
  br i1 %is_mpok, label %mmx_cmp, label %adv1
mmx_cmp:
  %m_mmx = call i32 @slice_starts_with(ptr %cp, i32 %mrem, ptr @kw_x86_mmx)
  %is_mmx = icmp ne i32 %m_mmx, 0
  br i1 %is_mmx, label %chk_mmx_end, label %adv1
chk_mmx_end:
  %me = add i32 %i, 7
  %me_eof = icmp sge i32 %me, %len
  br i1 %me_eof, label %hit_mmx, label %chk_mmx_ch
chk_mmx_ch:
  %me64 = zext i32 %me to i64
  %mep = getelementptr i8, ptr %line, i64 %me64
  %mec = load i8, ptr %mep, align 1
  %me_id = call i32 @is_ident_ch(i8 %mec)
  %me_isid = icmp ne i32 %me_id, 0
  %me_dsh = icmp eq i8 %mec, 45
  %me_col = icmp eq i8 %mec, 58
  %mb1 = or i1 %me_isid, %me_dsh
  %mbad = or i1 %mb1, %me_col
  br i1 %mbad, label %adv1, label %hit_mmx
hit_mmx:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_rm_mmx, i32 %quiet)
  %e_mmx = add i32 %errs, 1
  br label %step

adv1:
  %i_a1 = add i32 %i, 1
  br label %step
step:
  %i_next = phi i32 [ %iq, %tog_q ], [ %te, %hit_to ], [ %fe, %hit_fr ], [ %me, %hit_mmx ], [ %i_a1, %adv1 ]
  %in_str_n = phi i32 [ %inv, %tog_q ], [ 0, %hit_to ], [ 0, %hit_fr ], [ 0, %hit_mmx ], [ %in_str, %adv1 ]
  %errs_n = phi i32 [ %errs, %tog_q ], [ %e_to, %hit_to ], [ %e_fr, %hit_fr ], [ %e_mmx, %hit_mmx ], [ %errs, %adv1 ]
  br label %loop
done:
  ret i32 %errs
}

; Scans a `define`/`declare` header line (or `attributes #N = { ... }` line) for
; deprecated pre-LLVM-23 attributes:
;   - `nocapture` anywhere in header -> use `captures(none)`
;   - `readonly`, `readnone`, `writeonly` in function-attribute position
;     (after closing `)` of param list, or inside `attributes #N = { ... }`)
;     -> use `memory(read)` / `memory(none)` / `memory(write)`
; Valid LLVM 23 parameter attributes (`ptr readonly`, `ptr writeonly`) inside `(...)` are accepted.
; stage: 0 = before '@', 1 = saw '@', 2 = inside param '(...)', 3 = after param ')'.
define internal i32 @lint_header_attrs(ptr captures(none) %filename, i32 %line_no, ptr captures(none) %line, i32 %len, i32 %quiet, i32 %is_attr_grp, ptr captures(none) %io_stage, ptr captures(none) %io_pdep) minsize optsize nounwind {
entry:
  %st0 = load i32, ptr %io_stage, align 4
  %pd0 = load i32, ptr %io_pdep, align 4
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i_next, %step ]
  %in_str = phi i32 [ 0, %entry ], [ %in_str_n, %step ]
  %st = phi i32 [ %st0, %entry ], [ %st_n, %step ]
  %pd = phi i32 [ %pd0, %entry ], [ %pd_n, %step ]
  %errs = phi i32 [ 0, %entry ], [ %errs_n, %step ]
  %eof = icmp sge i32 %i, %len
  br i1 %eof, label %done, label %rd
rd:
  %i64 = zext i32 %i to i64
  %cp = getelementptr i8, ptr %line, i64 %i64
  %c = load i8, ptr %cp, align 1
  %is_q = icmp eq i8 %c, 34
  br i1 %is_q, label %tog_q, label %chk_q
tog_q:
  %inv = xor i32 %in_str, 1
  %iq = add i32 %i, 1
  br label %step
chk_q:
  %sq = icmp ne i32 %in_str, 0
  br i1 %sq, label %adv1, label %chk_struct
chk_struct:
  %s_is0 = icmp eq i32 %st, 0
  %c_at = icmp eq i8 %c, 64 ; '@'
  %hit_at = and i1 %s_is0, %c_at
  br i1 %hit_at, label %on_at, label %chk_open
on_at:
  %iat = add i32 %i, 1
  br label %step
chk_open:
  %c_lp = icmp eq i8 %c, 40 ; '('
  br i1 %c_lp, label %chk_lp_st, label %chk_close
chk_lp_st:
  %s_is1 = icmp eq i32 %st, 1
  br i1 %s_is1, label %on_lp1, label %chk_lp2
on_lp1:
  %ilp1 = add i32 %i, 1
  br label %step
chk_lp2:
  %s_is2 = icmp eq i32 %st, 2
  br i1 %s_is2, label %on_lp2, label %adv1
on_lp2:
  %pd_inc = add i32 %pd, 1
  %ilp2 = add i32 %i, 1
  br label %step
chk_close:
  %s2_cl = icmp eq i32 %st, 2
  %c_rp = icmp eq i8 %c, 41 ; ')'
  %hit_rp = and i1 %s2_cl, %c_rp
  br i1 %hit_rp, label %on_rp, label %chk_lbrace
on_rp:
  %pd_dec = sub i32 %pd, 1
  %closed = icmp sle i32 %pd_dec, 0
  %st_rp = select i1 %closed, i32 3, i32 2
  %pd_rp = select i1 %closed, i32 0, i32 %pd_dec
  %irp = add i32 %i, 1
  br label %step
chk_lbrace:
  %s_is3 = icmp eq i32 %st, 3
  %not_ag = icmp eq i32 %is_attr_grp, 0
  %c_lb = icmp eq i8 %c, 123 ; '{'
  %lb1 = and i1 %s_is3, %not_ag
  %stop_lb = and i1 %lb1, %c_lb
  br i1 %stop_lb, label %done, label %chk_word

chk_word:
  %w_lo = icmp uge i8 %c, 97
  %w_hi = icmp ule i8 %c, 122
  %is_w0 = and i1 %w_lo, %w_hi
  br i1 %is_w0, label %chk_wprev, label %adv1
chk_wprev:
  %wgt0 = icmp sgt i32 %i, 0
  br i1 %wgt0, label %wprev_rd, label %scan_w
wprev_rd:
  %wim1 = sub i32 %i, 1
  %wim64 = zext i32 %wim1 to i64
  %wpp = getelementptr i8, ptr %line, i64 %wim64
  %wpc = load i8, ptr %wpp, align 1
  %wpok = call i32 @is_kw_prev_ok(i8 %wpc)
  %is_wpok = icmp ne i32 %wpok, 0
  br i1 %is_wpok, label %scan_w, label %adv1
scan_w:
  %w = phi i32 [ %i, %chk_wprev ], [ %i, %wprev_rd ], [ %w1, %scan_w_step ]
  %weof = icmp sge i32 %w, %len
  br i1 %weof, label %got_word, label %scan_w_rd
scan_w_rd:
  %w64 = zext i32 %w to i64
  %wcp = getelementptr i8, ptr %line, i64 %w64
  %wc = load i8, ptr %wcp, align 1
  %wid = call i32 @is_ident_ch(i8 %wc)
  %is_wid = icmp ne i32 %wid, 0
  %is_wdsh = icmp eq i8 %wc, 45
  %wcont = or i1 %is_wid, %is_wdsh
  br i1 %wcont, label %scan_w_step, label %chk_w_col
scan_w_step:
  %w1 = add i32 %w, 1
  br label %scan_w
chk_w_col:
  %is_wcol = icmp eq i8 %wc, 58 ; ':' label
  br i1 %is_wcol, label %word_clean, label %got_word
got_word:
  %wlen = sub i32 %w, %i
  %m_nc = call i32 @slice_eq_cstr(ptr %cp, i32 %wlen, ptr @kw_nocapture)
  %is_nc = icmp ne i32 %m_nc, 0
  br i1 %is_nc, label %hit_nc, label %chk_fn_attrs
hit_nc:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_attr_nc, i32 %quiet)
  %e_nc = add i32 %errs, 1
  br label %step
chk_fn_attrs:
  %in_fn_attr = icmp eq i32 %st, 3
  br i1 %in_fn_attr, label %chk_ro, label %word_clean
chk_ro:
  %m_ro = call i32 @slice_eq_cstr(ptr %cp, i32 %wlen, ptr @kw_readonly)
  %is_ro = icmp ne i32 %m_ro, 0
  br i1 %is_ro, label %hit_ro, label %chk_rn
hit_ro:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_attr_ro, i32 %quiet)
  %e_ro = add i32 %errs, 1
  br label %step
chk_rn:
  %m_rn = call i32 @slice_eq_cstr(ptr %cp, i32 %wlen, ptr @kw_readnone)
  %is_rn = icmp ne i32 %m_rn, 0
  br i1 %is_rn, label %hit_rn, label %chk_wo
hit_rn:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_attr_rn, i32 %quiet)
  %e_rn = add i32 %errs, 1
  br label %step
chk_wo:
  %m_wo = call i32 @slice_eq_cstr(ptr %cp, i32 %wlen, ptr @kw_writeonly)
  %is_wo = icmp ne i32 %m_wo, 0
  br i1 %is_wo, label %hit_wo, label %word_clean
hit_wo:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_attr_wo, i32 %quiet)
  %e_wo = add i32 %errs, 1
  br label %step
word_clean:
  br label %step

adv1:
  %i_a1 = add i32 %i, 1
  br label %step
step:
  %i_next = phi i32 [ %iq, %tog_q ], [ %iat, %on_at ], [ %ilp1, %on_lp1 ], [ %ilp2, %on_lp2 ], [ %irp, %on_rp ], [ %w, %hit_nc ], [ %w, %hit_ro ], [ %w, %hit_rn ], [ %w, %hit_wo ], [ %w, %word_clean ], [ %i_a1, %adv1 ]
  %in_str_n = phi i32 [ %inv, %tog_q ], [ 0, %on_at ], [ 0, %on_lp1 ], [ 0, %on_lp2 ], [ 0, %on_rp ], [ 0, %hit_nc ], [ 0, %hit_ro ], [ 0, %hit_rn ], [ 0, %hit_wo ], [ 0, %word_clean ], [ %in_str, %adv1 ]
  %st_n = phi i32 [ %st, %tog_q ], [ 1, %on_at ], [ 2, %on_lp1 ], [ 2, %on_lp2 ], [ %st_rp, %on_rp ], [ %st, %hit_nc ], [ %st, %hit_ro ], [ %st, %hit_rn ], [ %st, %hit_wo ], [ %st, %word_clean ], [ %st, %adv1 ]
  %pd_n = phi i32 [ %pd, %tog_q ], [ %pd, %on_at ], [ 1, %on_lp1 ], [ %pd_inc, %on_lp2 ], [ %pd_rp, %on_rp ], [ %pd, %hit_nc ], [ %pd, %hit_ro ], [ %pd, %hit_rn ], [ %pd, %hit_wo ], [ %pd, %word_clean ], [ %pd, %adv1 ]
  %errs_n = phi i32 [ %errs, %tog_q ], [ %errs, %on_at ], [ %errs, %on_lp1 ], [ %errs, %on_lp2 ], [ %errs, %on_rp ], [ %e_nc, %hit_nc ], [ %e_ro, %hit_ro ], [ %e_rn, %hit_rn ], [ %e_wo, %hit_wo ], [ %errs, %word_clean ], [ %errs, %adv1 ]
  br label %loop
done:
  store i32 %st, ptr %io_stage, align 4
  store i32 %pd, ptr %io_pdep, align 4
  ret i32 %errs
}

; Lints an LLVM IR source buffer in memory. Returns total error count.
; Pass quiet=1 in unit tests to suppress stderr messages.
; func_state: 0 = outside function, 1 = multiline `define` header before '{',
;             2 = inside body, 3 = multiline `declare` header before param ')'.
define dso_local i32 @cli_lint_buffer(ptr %filename, ptr %data, i32 %len, i32 %quiet) minsize optsize nounwind {
entry:
  %hdr_stage = alloca i32, align 4
  %hdr_pdep = alloca i32, align 4
  store i32 0, ptr %hdr_stage, align 4
  store i32 0, ptr %hdr_pdep, align 4
  br label %line_loop
line_loop:
  %pos = phi i32 [ 0, %entry ], [ %next_pos, %line_next ]
  %line_no = phi i32 [ 1, %entry ], [ %line_no1, %line_next ]
  %func_state = phi i32 [ 0, %entry ], [ %fstate_n, %line_next ]
  %in_entry = phi i32 [ 1, %entry ], [ %in_entry_n, %line_next ]
  %saw_inst = phi i32 [ 0, %entry ], [ %saw_inst_n, %line_next ]
  %errs = phi i32 [ 0, %entry ], [ %errs_n, %line_next ]
  %eof = icmp sge i32 %pos, %len
  br i1 %eof, label %done, label %find_eol

find_eol:
  %e = phi i32 [ %pos, %line_loop ], [ %e1, %eol_step ]
  %e_end = icmp sge i32 %e, %len
  br i1 %e_end, label %have_line, label %eol_rd
eol_rd:
  %e64 = zext i32 %e to i64
  %ep = getelementptr i8, ptr %data, i64 %e64
  %ec = load i8, ptr %ep, align 1
  %is_nl = icmp eq i8 %ec, 10
  br i1 %is_nl, label %have_line, label %eol_step
eol_step:
  %e1 = add i32 %e, 1
  br label %find_eol

have_line:
  %raw_len = sub i32 %e, %pos
  %p64 = zext i32 %pos to i64
  %line_p = getelementptr i8, ptr %data, i64 %p64
  ; Strip comment starting at unquoted ';'
  br label %strip_cm
strip_cm:
  %ci = phi i32 [ 0, %have_line ], [ %ci1, %cm_step ]
  %cq = phi i32 [ 0, %have_line ], [ %cq_n, %cm_step ]
  %cdone = icmp sge i32 %ci, %raw_len
  br i1 %cdone, label %have_code, label %cm_rd
cm_rd:
  %ci64 = zext i32 %ci to i64
  %ccp = getelementptr i8, ptr %line_p, i64 %ci64
  %cc = load i8, ptr %ccp, align 1
  %is_q = icmp eq i8 %cc, 34
  %is_sc = icmp eq i8 %cc, 59
  %not_q = icmp eq i32 %cq, 0
  %stop_cm = and i1 %is_sc, %not_q
  br i1 %stop_cm, label %have_code, label %cm_step
cm_step:
  %q_t = xor i32 %cq, 1
  %cq_n = select i1 %is_q, i32 %q_t, i32 %cq
  %ci1 = add i32 %ci, 1
  br label %strip_cm

have_code:
  %code_len = phi i32 [ %raw_len, %strip_cm ], [ %ci, %cm_rd ]
  br label %trim_l
trim_l:
  %ts = phi i32 [ 0, %have_code ], [ %ts1, %trim_l_step ]
  %tl_end = icmp sge i32 %ts, %code_len
  br i1 %tl_end, label %trim_r_init, label %trim_l_rd
trim_l_rd:
  %ts64 = zext i32 %ts to i64
  %tsp = getelementptr i8, ptr %line_p, i64 %ts64
  %tsc = load i8, ptr %tsp, align 1
  %tws = call i32 @is_ws(i8 %tsc)
  %is_tws = icmp ne i32 %tws, 0
  br i1 %is_tws, label %trim_l_step, label %trim_r_init
trim_l_step:
  %ts1 = add i32 %ts, 1
  br label %trim_l

trim_r_init:
  br label %trim_r
trim_r:
  %te = phi i32 [ %code_len, %trim_r_init ], [ %te1, %trim_r_step ]
  %tr_end = icmp sle i32 %te, %ts
  br i1 %tr_end, label %trimmed, label %trim_r_rd
trim_r_rd:
  %te1 = sub i32 %te, 1
  %te64 = zext i32 %te1 to i64
  %tep = getelementptr i8, ptr %line_p, i64 %te64
  %tec = load i8, ptr %tep, align 1
  %rws = call i32 @is_ws(i8 %tec)
  %is_rws = icmp ne i32 %rws, 0
  br i1 %is_rws, label %trim_r_step, label %trimmed
trim_r_step:
  br label %trim_r

trimmed:
  %tlen = sub i32 %te, %ts
  %empty_line = icmp sle i32 %tlen, 0
  br i1 %empty_line, label %line_skip, label %analyze_line

analyze_line:
  %ts_64 = zext i32 %ts to i64
  %tp = getelementptr i8, ptr %line_p, i64 %ts_64
  ; 1. Run float literal & removed pre-LLVM-23 construct checks on this line
  %ferr = call i32 @lint_line_floats(ptr %filename, i32 %line_no, ptr %tp, i32 %tlen, i32 %quiet)
  %rerr = call i32 @lint_line_removed(ptr %filename, i32 %line_no, ptr %tp, i32 %tlen, i32 %quiet)
  %errs0 = add i32 %errs, %ferr
  %errs1 = add i32 %errs0, %rerr

  ; 2. Track function/declare headers, deprecated LLVM attributes, & entry block state
  %fc0 = load i8, ptr %tp, align 1
  %in_body_st = icmp eq i32 %func_state, 2
  %is_close_br = icmp eq i8 %fc0, 125 ; '}'
  %hit_fend = and i1 %in_body_st, %is_close_br
  br i1 %hit_fend, label %func_end, label %chk_in_hdr
func_end:
  br label %line_next_state

chk_in_hdr:
  %in_hdr = icmp eq i32 %func_state, 1
  br i1 %in_hdr, label %hdr_wait_brace, label %chk_in_decl_hdr
hdr_wait_brace:
  %ha_err = call i32 @lint_header_attrs(ptr %filename, i32 %line_no, ptr %tp, i32 %tlen, i32 %quiet, i32 0, ptr %hdr_stage, ptr %hdr_pdep)
  %errs_hdr = add i32 %errs1, %ha_err
  %hb = call i32 @line_has_unquoted_lbrace(ptr %tp, i32 %tlen)
  %has_hb = icmp ne i32 %hb, 0
  %fs_hdr = select i1 %has_hb, i32 2, i32 1
  br label %line_next_state

chk_in_decl_hdr:
  %in_dhdr = icmp eq i32 %func_state, 3
  br i1 %in_dhdr, label %dhdr_cont, label %chk_func_start
dhdr_cont:
  %dha_err = call i32 @lint_header_attrs(ptr %filename, i32 %line_no, ptr %tp, i32 %tlen, i32 %quiet, i32 0, ptr %hdr_stage, ptr %hdr_pdep)
  %errs_dhdr = add i32 %errs1, %dha_err
  %dst = load i32, ptr %hdr_stage, align 4
  %dhdr_done = icmp sge i32 %dst, 3
  %fs_dhdr = select i1 %dhdr_done, i32 0, i32 3
  br label %line_next_state

chk_func_start:
  %is_def_sw = call i32 @slice_starts_with(ptr %tp, i32 %tlen, ptr @s_define)
  %is_def = icmp ne i32 %is_def_sw, 0
  br i1 %is_def, label %func_begin, label %chk_decl_start
func_begin:
  store i32 0, ptr %hdr_stage, align 4
  store i32 0, ptr %hdr_pdep, align 4
  %da_err = call i32 @lint_header_attrs(ptr %filename, i32 %line_no, ptr %tp, i32 %tlen, i32 %quiet, i32 0, ptr %hdr_stage, ptr %hdr_pdep)
  %errs_def = add i32 %errs1, %da_err
  %db = call i32 @line_has_unquoted_lbrace(ptr %tp, i32 %tlen)
  %has_db = icmp ne i32 %db, 0
  %fs_def = select i1 %has_db, i32 2, i32 1
  br label %line_next_state

chk_decl_start:
  %is_dcl_sw = call i32 @slice_starts_with(ptr %tp, i32 %tlen, ptr @s_declare)
  %is_dcl = icmp ne i32 %is_dcl_sw, 0
  br i1 %is_dcl, label %decl_begin, label %chk_attr_grp
decl_begin:
  store i32 0, ptr %hdr_stage, align 4
  store i32 0, ptr %hdr_pdep, align 4
  %cla_err = call i32 @lint_header_attrs(ptr %filename, i32 %line_no, ptr %tp, i32 %tlen, i32 %quiet, i32 0, ptr %hdr_stage, ptr %hdr_pdep)
  %errs_dcl = add i32 %errs1, %cla_err
  %cl_st = load i32, ptr %hdr_stage, align 4
  %cl_pd = load i32, ptr %hdr_pdep, align 4
  %cl_open1 = icmp slt i32 %cl_st, 3
  %cl_open2 = icmp sgt i32 %cl_pd, 0
  %cl_ml = and i1 %cl_open1, %cl_open2
  %fs_dcl = select i1 %cl_ml, i32 3, i32 0
  br label %line_next_state

chk_attr_grp:
  %is_ag_sw = call i32 @slice_starts_with(ptr %tp, i32 %tlen, ptr @s_attributes)
  %is_ag = icmp ne i32 %is_ag_sw, 0
  br i1 %is_ag, label %attr_grp_chk, label %chk_inside
attr_grp_chk:
  store i32 3, ptr %hdr_stage, align 4
  store i32 0, ptr %hdr_pdep, align 4
  %ag_err = call i32 @lint_header_attrs(ptr %filename, i32 %line_no, ptr %tp, i32 %tlen, i32 %quiet, i32 1, ptr %hdr_stage, ptr %hdr_pdep)
  %errs_ag = add i32 %errs1, %ag_err
  br label %line_next_state

chk_inside:
  br i1 %in_body_st, label %chk_label, label %keep_state

chk_label:
  %last_i = sub i32 %tlen, 1
  %last_64 = zext i32 %last_i to i64
  %last_p = getelementptr i8, ptr %tp, i64 %last_64
  %last_c = load i8, ptr %last_p, align 1
  %ends_col = icmp eq i8 %last_c, 58 ; ':'
  %not_pct = icmp ne i8 %fc0, 37 ; '%'
  %not_at = icmp ne i8 %fc0, 64  ; '@'
  %c_lbl0 = and i1 %ends_col, %not_pct
  %c_lbl = and i1 %c_lbl0, %not_at
  br i1 %c_lbl, label %verify_lbl, label %chk_inst
verify_lbl:
  br label %vl_loop
vl_loop:
  %vi = phi i32 [ 0, %verify_lbl ], [ %vi1, %vl_step ]
  %vdone = icmp sge i32 %vi, %last_i
  br i1 %vdone, label %is_label, label %vl_rd
vl_rd:
  %vi64 = zext i32 %vi to i64
  %vp = getelementptr i8, ptr %tp, i64 %vi64
  %vc = load i8, ptr %vp, align 1
  %vws = call i32 @is_ws(i8 %vc)
  %is_vws = icmp ne i32 %vws, 0
  %is_veq = icmp eq i8 %vc, 61 ; '='
  %vbad = or i1 %is_vws, %is_veq
  br i1 %vbad, label %chk_inst, label %vl_step
vl_step:
  %vi1 = add i32 %vi, 1
  br label %vl_loop
is_label:
  %had_i = icmp ne i32 %saw_inst, 0
  %ie_lbl = select i1 %had_i, i32 0, i32 %in_entry
  br label %line_next_state

chk_inst:
  %has_al = call i32 @line_has_alloca(ptr %tp, i32 %tlen)
  %is_al = icmp ne i32 %has_al, 0
  %not_ent = icmp eq i32 %in_entry, 0
  %bad_al = and i1 %is_al, %not_ent
  br i1 %bad_al, label %err_alloca, label %mark_inst
err_alloca:
  call void @emit_lint_msg(ptr %filename, i32 %line_no, ptr @m_err_alloca, i32 %quiet)
  %errs_al = add i32 %errs1, 1
  br label %mark_inst
mark_inst:
  %errs_inst = phi i32 [ %errs1, %chk_inst ], [ %errs_al, %err_alloca ]
  br label %line_next_state

keep_state:
  br label %line_next_state
line_skip:
  br label %line_next_state

line_next_state:
  %fstate_n = phi i32 [ 0, %func_end ], [ %fs_hdr, %hdr_wait_brace ], [ %fs_dhdr, %dhdr_cont ], [ %fs_def, %func_begin ], [ %fs_dcl, %decl_begin ], [ 0, %attr_grp_chk ], [ 2, %is_label ], [ 2, %mark_inst ], [ %func_state, %keep_state ], [ %func_state, %line_skip ]
  %in_entry_n = phi i32 [ 1, %func_end ], [ 1, %hdr_wait_brace ], [ 1, %dhdr_cont ], [ 1, %func_begin ], [ 1, %decl_begin ], [ 1, %attr_grp_chk ], [ %ie_lbl, %is_label ], [ %in_entry, %mark_inst ], [ %in_entry, %keep_state ], [ %in_entry, %line_skip ]
  %saw_inst_n = phi i32 [ 0, %func_end ], [ 0, %hdr_wait_brace ], [ 0, %dhdr_cont ], [ 0, %func_begin ], [ 0, %decl_begin ], [ 0, %attr_grp_chk ], [ %saw_inst, %is_label ], [ 1, %mark_inst ], [ %saw_inst, %keep_state ], [ %saw_inst, %line_skip ]
  %errs_n = phi i32 [ %errs1, %func_end ], [ %errs_hdr, %hdr_wait_brace ], [ %errs_dhdr, %dhdr_cont ], [ %errs_def, %func_begin ], [ %errs_dcl, %decl_begin ], [ %errs_ag, %attr_grp_chk ], [ %errs1, %is_label ], [ %errs_inst, %mark_inst ], [ %errs1, %keep_state ], [ %errs, %line_skip ]
  br label %line_next

line_next:
  %has_nl = icmp slt i32 %e, %len
  %e_plus = add i32 %e, 1
  %next_pos = select i1 %has_nl, i32 %e_plus, i32 %len
  %line_no1 = add i32 %line_no, 1
  br label %line_loop

done:
  ret i32 %errs
}

define dso_local i32 @cli_lint_file(ptr %path_u8, i32 %quiet) minsize optsize nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %rd = call i32 @cli_read_file(ptr %path_u8, ptr %buf)
  %ok = icmp ne i32 %rd, 0
  br i1 %ok, label %run, label %read_err
run:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %lp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 1
  %data = load ptr, ptr %dp, align 8
  %len = load i32, ptr %lp, align 4
  %errs = call i32 @cli_lint_buffer(ptr %path_u8, ptr %data, i32 %len, i32 %quiet)
  call void @lml_buf_free(ptr %buf)
  ret i32 %errs
read_err:
  call void @lml_buf_free(ptr %buf)
  %is_q = icmp ne i32 %quiet, 0
  br i1 %is_q, label %ret1, label %pr_err
pr_err:
  call void @cli_err(ptr @m_err_read_lint)
  call void @cli_err(ptr %path_u8)
  call void @cli_err(ptr @m_nl)
  br label %ret1
ret1:
  ret i32 1
}

; Runs `lml lint` on a target file or directory. Returns 0 if clean, 1 on errors or missing path (H9).
define dso_local i32 @cli_cmd_lint(ptr %target_u8) minsize optsize nounwind {
entry:
  %files = alloca %struct.LmlStrList, align 8
  %msg = alloca %struct.LmlByteBuf, align 8
  call void @cli_slist_init(ptr %files)
  %is_f = call i32 @cli_file_exists(ptr %target_u8)
  %bf = icmp ne i32 %is_f, 0
  br i1 %bf, label %one_file, label %chk_dir
chk_dir:
  %is_d = call i32 @cli_dir_exists(ptr %target_u8)
  %bd = icmp ne i32 %is_d, 0
  br i1 %bd, label %scan_dir, label %not_found
not_found:
  call void @cli_slist_free(ptr %files)
  call void @cli_err(ptr @m_err_notf_lint)
  call void @cli_err(ptr %target_u8)
  call void @cli_err(ptr @m_nl)
  ret i32 1
one_file:
  %p1 = call i32 @cli_slist_push_unique(ptr %files, ptr %target_u8, i32 1)
  br label %run_all
scan_dir:
  call void @cli_scan_files_ext(ptr %target_u8, ptr @s_ext_ll, i32 1, ptr %files)
  br label %run_all
run_all:
  %lp = getelementptr %struct.LmlStrList, ptr %files, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %summary
loop:
  %i = phi i32 [ 0, %run_all ], [ %i1, %loop ]
  %tot = phi i32 [ 0, %run_all ], [ %tot1, %loop ]
  %fpath = call ptr @cli_slist_get(ptr %files, i32 %i)
  %fe = call i32 @cli_lint_file(ptr %fpath, i32 0)
  %tot1 = add i32 %tot, %fe
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %cnt
  br i1 %more, label %loop, label %summary
summary:
  %total_errs = phi i32 [ 0, %run_all ], [ %tot1, %loop ]
  call void @cli_slist_free(ptr %files)
  call void @lml_buf_init(ptr %msg)
  %clean = icmp eq i32 %total_errs, 0
  br i1 %clean, label %ok_msg, label %fail_msg
ok_msg:
  %o1 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_ok1)
  %o2 = call i32 @lml_buf_push_u32_dec(ptr %msg, i32 %cnt)
  %o3 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_ok2)
  %op = getelementptr %struct.LmlByteBuf, ptr %msg, i64 0, i32 0
  %os = load ptr, ptr %op, align 8
  call void @cli_out(ptr %os)
  call void @lml_buf_free(ptr %msg)
  ret i32 0
fail_msg:
  %f1 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_fail1)
  %f2 = call i32 @lml_buf_push_u32_dec(ptr %msg, i32 %cnt)
  %f3 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_fail2)
  %f4 = call i32 @lml_buf_push_u32_dec(ptr %msg, i32 %total_errs)
  %f5 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_fail3)
  %fp = getelementptr %struct.LmlByteBuf, ptr %msg, i64 0, i32 0
  %fs = load ptr, ptr %fp, align 8
  call void @cli_err(ptr %fs)
  call void @lml_buf_free(ptr %msg)
  ret i32 1
}

; ============================================================================
; Automatic `declare` Header Generator (`lml decls`)
; ============================================================================

; Helper: pushes slice [0..n) normalizing embedded newlines/tabs/CR into single spaces.
define internal void @emit_normalized_slice(ptr %out, ptr %src, i32 %n) minsize optsize nounwind {
entry:
  %pos = icmp sgt i32 %n, 0
  br i1 %pos, label %loop, label %done
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %step ]
  %prev_sp = phi i32 [ 0, %entry ], [ %prev_sp_n, %step ]
  %i64 = zext i32 %i to i64
  %p = getelementptr i8, ptr %src, i64 %i64
  %c = load i8, ptr %p, align 1
  %ws = call i32 @is_ws_or_nl(i8 %c)
  %is_w = icmp ne i32 %ws, 0
  br i1 %is_w, label %on_ws, label %on_ch
on_ws:
  %had = icmp ne i32 %prev_sp, 0
  br i1 %had, label %step, label %put_sp
put_sp:
  %ps = call i32 @lml_buf_push_u8(ptr %out, i8 32)
  br label %step
on_ch:
  %pc = call i32 @lml_buf_push_u8(ptr %out, i8 %c)
  br label %step
step:
  %prev_sp_n = phi i32 [ 1, %on_ws ], [ 1, %put_sp ], [ 0, %on_ch ]
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %n
  br i1 %more, label %loop, label %done
done:
  ret void
}

; Strips top-level parameter name (`%foo`) from a single parameter slice and appends its type.
; Tracks bracket nesting depth so unnamed structs `{ %struct.A, i32 }` are never corrupted (H10).
define internal void @emit_param_type(ptr %out, ptr %param, i32 %plen) minsize optsize nounwind {
entry:
  br label %tl
tl:
  %s = phi i32 [ 0, %entry ], [ %s1, %tl_step ]
  %tl_e = icmp sge i32 %s, %plen
  br i1 %tl_e, label %done, label %tl_rd
tl_rd:
  %s64 = zext i32 %s to i64
  %sp = getelementptr i8, ptr %param, i64 %s64
  %sc = load i8, ptr %sp, align 1
  %sw = call i32 @is_ws_or_nl(i8 %sc)
  %isw = icmp ne i32 %sw, 0
  br i1 %isw, label %tl_step, label %find_pct
tl_step:
  %s1 = add i32 %s, 1
  br label %tl

find_pct:
  ; Scan backwards tracking {}/<>/()/[] nesting depth; only strip '%' at depth 0 preceded by ws
  br label %fp_loop
fp_loop:
  %k = phi i32 [ %plen, %find_pct ], [ %km1, %fp_adv ]
  %dep = phi i32 [ 0, %find_pct ], [ %dep_n, %fp_adv ]
  %gt_s = icmp sgt i32 %k, %s
  br i1 %gt_s, label %fp_chk, label %use_end
fp_chk:
  %km1 = sub i32 %k, 1
  %k64 = zext i32 %km1 to i64
  %kp = getelementptr i8, ptr %param, i64 %k64
  %kc = load i8, ptr %kp, align 1
  ; Closing delimiters increment depth (scanning backwards); opening delimiters decrement
  %c1 = icmp eq i8 %kc, 125 ; '}'
  %c2 = icmp eq i8 %kc, 62  ; '>'
  %c3 = icmp eq i8 %kc, 41  ; ')'
  %c4 = icmp eq i8 %kc, 93  ; ']'
  %ca = or i1 %c1, %c2
  %cb = or i1 %c3, %c4
  %is_cl = or i1 %ca, %cb
  %o1 = icmp eq i8 %kc, 123 ; '{'
  %o2 = icmp eq i8 %kc, 60  ; '<'
  %o3 = icmp eq i8 %kc, 40  ; '('
  %o4 = icmp eq i8 %kc, 91  ; '['
  %oa = or i1 %o1, %o2
  %ob = or i1 %o3, %o4
  %is_op = or i1 %oa, %ob
  %d_inc = add i32 %dep, 1
  %d_dec = sub i32 %dep, 1
  %d1 = select i1 %is_cl, i32 %d_inc, i32 %dep
  %dep_n = select i1 %is_op, i32 %d_dec, i32 %d1
  %at_top = icmp eq i32 %dep, 0
  %is_pct = icmp eq i8 %kc, 37 ; '%'
  %try_pct = and i1 %at_top, %is_pct
  br i1 %try_pct, label %chk_pct_sp, label %fp_adv
chk_pct_sp:
  %gt_s1 = icmp sgt i32 %km1, %s
  br i1 %gt_s1, label %chk_prev_ws, label %use_end
chk_prev_ws:
  %pm1 = sub i32 %km1, 1
  %pm64 = zext i32 %pm1 to i64
  %pp = getelementptr i8, ptr %param, i64 %pm64
  %pc = load i8, ptr %pp, align 1
  %pws = call i32 @is_ws_or_nl(i8 %pc)
  %ispw = icmp ne i32 %pws, 0
  br i1 %ispw, label %trim_r, label %fp_adv
fp_adv:
  br label %fp_loop
use_end:
  br label %trim_r

trim_r:
  %e = phi i32 [ %km1, %chk_prev_ws ], [ %plen, %use_end ], [ %e1, %tr_step ]
  %tr_done = icmp sle i32 %e, %s
  br i1 %tr_done, label %emit, label %tr_rd
tr_rd:
  %e1 = sub i32 %e, 1
  %e64 = zext i32 %e1 to i64
  %ep = getelementptr i8, ptr %param, i64 %e64
  %ec = load i8, ptr %ep, align 1
  %ew = call i32 @is_ws_or_nl(i8 %ec)
  %isew = icmp ne i32 %ew, 0
  br i1 %isew, label %tr_step, label %emit
tr_step:
  br label %trim_r

emit:
  %elen = sub i32 %e, %s
  %pos = icmp sgt i32 %elen, 0
  br i1 %pos, label %do_emit, label %done
do_emit:
  %es64 = zext i32 %s to i64
  %srcp = getelementptr i8, ptr %param, i64 %es64
  call void @emit_normalized_slice(ptr %out, ptr %srcp, i32 %elen)
  br label %done
done:
  ret void
}

; Classifies a leading keyword after `define `:
;   2 = internal/private (do NOT export)
;   1 = skippable linkage/preemption/visibility/DLL/unnamed_addr modifier
;   0 = not a skippable modifier (start of return type / calling convention / attr)
define internal i32 @classify_def_kw(ptr captures(none) %tok) minsize optsize nounwind memory(read) {
entry:
  %p1 = call i32 @lml_str_eq(ptr %tok, ptr @kw_internal)
  %p2 = call i32 @lml_str_eq(ptr %tok, ptr @kw_private)
  %priv = or i32 %p1, %p2
  %is_priv = icmp ne i32 %priv, 0
  br i1 %is_priv, label %ret2, label %chk_skip
chk_skip:
  %s1 = call i32 @lml_str_eq(ptr %tok, ptr @kw_dso_local)
  %s2 = call i32 @lml_str_eq(ptr %tok, ptr @kw_dso_pre)
  %s3 = call i32 @lml_str_eq(ptr %tok, ptr @kw_external)
  %s4 = call i32 @lml_str_eq(ptr %tok, ptr @kw_weak)
  %s5 = call i32 @lml_str_eq(ptr %tok, ptr @kw_weak_odr)
  %s6 = call i32 @lml_str_eq(ptr %tok, ptr @kw_linkonce)
  %s7 = call i32 @lml_str_eq(ptr %tok, ptr @kw_linkonce_odr)
  %s8 = call i32 @lml_str_eq(ptr %tok, ptr @kw_avail_ext)
  %s9 = call i32 @lml_str_eq(ptr %tok, ptr @kw_default)
  %s10 = call i32 @lml_str_eq(ptr %tok, ptr @kw_hidden)
  %s11 = call i32 @lml_str_eq(ptr %tok, ptr @kw_protected)
  %s12 = call i32 @lml_str_eq(ptr %tok, ptr @kw_dllexport)
  %s13 = call i32 @lml_str_eq(ptr %tok, ptr @kw_dllimport)
  %s14 = call i32 @lml_str_eq(ptr %tok, ptr @kw_unnamed)
  %s15 = call i32 @lml_str_eq(ptr %tok, ptr @kw_loc_unnamed)
  %a1 = or i32 %s1, %s2
  %a2 = or i32 %s3, %s4
  %a3 = or i32 %s5, %s6
  %a4 = or i32 %s7, %s8
  %a5 = or i32 %s9, %s10
  %a6 = or i32 %s11, %s12
  %a7 = or i32 %s13, %s14
  %b1 = or i32 %a1, %a2
  %b2 = or i32 %a3, %a4
  %b3 = or i32 %a5, %a6
  %b4 = or i32 %a7, %s15
  %c1 = or i32 %b1, %b2
  %c2 = or i32 %b3, %b4
  %any = or i32 %c1, %c2
  %is_sk = icmp ne i32 %any, 0
  br i1 %is_sk, label %ret1, label %ret0
ret2:
  ret i32 2
ret1:
  ret i32 1
ret0:
  ret i32 0
}

; Extracts `%Name = type ...` (arbitrary RHS including opaque, arrays, packed/multiline structs)
; and all external-linkage `define ...` (single-line or multiline) -> `declare ...`
; from an LLVM IR buffer, deduplicating types via %seen_types (LmlStrList).
define dso_local void @cli_decls_extract_buffer(ptr %data, i32 %len, ptr %seen_types, ptr %out_types, ptr %out_decls) minsize optsize nounwind {
entry:
  %tname = alloca [128 x i8], align 1
  %kw = alloca [32 x i8], align 1
  br label %line_loop
line_loop:
  %pos = phi i32 [ 0, %entry ], [ %next_pos, %line_next ]
  %eof = icmp sge i32 %pos, %len
  br i1 %eof, label %done, label %find_eol
find_eol:
  %e = phi i32 [ %pos, %line_loop ], [ %e1, %eol_step ]
  %e_end = icmp sge i32 %e, %len
  br i1 %e_end, label %have_line, label %eol_rd
eol_rd:
  %e64 = zext i32 %e to i64
  %ep = getelementptr i8, ptr %data, i64 %e64
  %ec = load i8, ptr %ep, align 1
  %is_nl = icmp eq i8 %ec, 10
  br i1 %is_nl, label %have_line, label %eol_step
eol_step:
  %e1 = add i32 %e, 1
  br label %find_eol

have_line:
  %llen0 = sub i32 %e, %pos
  %p64 = zext i32 %pos to i64
  %lp = getelementptr i8, ptr %data, i64 %p64
  %gt0 = icmp sgt i32 %llen0, 0
  br i1 %gt0, label %chk_cr, label %line_next_def
chk_cr:
  %lm1 = sub i32 %llen0, 1
  %lm64 = zext i32 %lm1 to i64
  %lmp = getelementptr i8, ptr %lp, i64 %lm64
  %lmc = load i8, ptr %lmp, align 1
  %is_cr = icmp eq i8 %lmc, 13
  %llen = select i1 %is_cr, i32 %lm1, i32 %llen0
  %has_c = icmp sgt i32 %llen, 0
  br i1 %has_c, label %dispatch_line, label %line_next_def
dispatch_line:
  %c0 = load i8, ptr %lp, align 1
  %is_pct = icmp eq i8 %c0, 37 ; '%'
  br i1 %is_pct, label %chk_struct, label %chk_def

chk_struct:
  br label %tn_loop
tn_loop:
  %ti = phi i32 [ 0, %chk_struct ], [ %ti1, %tn_step ]
  %tn_end1 = icmp sge i32 %ti, %llen
  %tn_end2 = icmp sge i32 %ti, 126
  %tn_end = or i1 %tn_end1, %tn_end2
  br i1 %tn_end, label %line_next_def, label %tn_rd
tn_rd:
  %ti64 = zext i32 %ti to i64
  %tp = getelementptr i8, ptr %lp, i64 %ti64
  %tc = load i8, ptr %tp, align 1
  %is_sp = icmp eq i8 %tc, 32
  br i1 %is_sp, label %tn_got, label %tn_step
tn_step:
  %tdp = getelementptr i8, ptr %tname, i64 %ti64
  store i8 %tc, ptr %tdp, align 1
  %ti1 = add i32 %ti, 1
  br label %tn_loop
tn_got:
  %tg64 = zext i32 %ti to i64
  %tzp = getelementptr i8, ptr %tname, i64 %tg64
  store i8 0, ptr %tzp, align 1
  %rem_t = sub i32 %llen, %ti
  %ge7 = icmp sge i32 %rem_t, 7
  br i1 %ge7, label %chk_eq_type, label %line_next_def
chk_eq_type:
  %eqp = getelementptr i8, ptr %lp, i64 %tg64
  %sw_t = call i32 @lml_str_starts_with(ptr %eqp, ptr @s_eq_type)
  %is_t = icmp ne i32 %sw_t, 0
  br i1 %is_t, label %emit_type, label %line_next_def
emit_type:
  %seen_lp = getelementptr %struct.LmlStrList, ptr %seen_types, i64 0, i32 1
  %old_cnt = load i32, ptr %seen_lp, align 4
  %pu = call i32 @cli_slist_push_unique(ptr %seen_types, ptr %tname, i32 0)
  %new_cnt = load i32, ptr %seen_lp, align 4
  %was_new = icmp sgt i32 %new_cnt, %old_cnt
  br i1 %was_new, label %inspect_type_rhs, label %line_next_def
inspect_type_rhs:
  ; Skip whitespace after " = type" to see if RHS starts with '{' or '<{' (H10)
  %rhs0 = add i32 %ti, 7
  br label %rhs_ws
rhs_ws:
  %ri_t = phi i32 [ %rhs0, %inspect_type_rhs ], [ %ri_t1, %rhs_ws_step ]
  %rend = icmp sge i32 %ri_t, %llen
  br i1 %rend, label %copy_type_single, label %rhs_rd
rhs_rd:
  %rt64 = zext i32 %ri_t to i64
  %rtp = getelementptr i8, ptr %lp, i64 %rt64
  %rtc = load i8, ptr %rtp, align 1
  %rtw = call i32 @is_ws(i8 %rtc)
  %is_rtw = icmp ne i32 %rtw, 0
  br i1 %is_rtw, label %rhs_ws_step, label %chk_rhs_brace
rhs_ws_step:
  %ri_t1 = add i32 %ri_t, 1
  br label %rhs_ws
chk_rhs_brace:
  %is_lb = icmp eq i8 %rtc, 123 ; '{'
  br i1 %is_lb, label %copy_type_brace, label %chk_rhs_packed
chk_rhs_packed:
  %is_lt = icmp eq i8 %rtc, 60 ; '<'
  %rp_next = add i32 %ri_t, 1
  %has_p1 = icmp slt i32 %rp_next, %llen
  %try_pk = and i1 %is_lt, %has_p1
  br i1 %try_pk, label %chk_pk2, label %copy_type_single
chk_pk2:
  %rp64 = zext i32 %rp_next to i64
  %rpp = getelementptr i8, ptr %lp, i64 %rp64
  %rpc = load i8, ptr %rpp, align 1
  %is_pk_lb = icmp eq i8 %rpc, 123
  br i1 %is_pk_lb, label %copy_type_brace, label %copy_type_single

copy_type_single:
  ; Non-struct RHS (opaque, [4 x i32], ptr, etc.): emit only the current line!
  %ps_t = call i32 @lml_buf_push_bytes(ptr %out_types, ptr %lp, i32 %llen)
  %pnl_s = call i32 @lml_buf_push_u8(ptr %out_types, i8 10)
  br label %line_next_def

copy_type_brace:
  %is_packed = phi i32 [ 0, %chk_rhs_brace ], [ 1, %chk_pk2 ]
  br label %tb_loop
tb_loop:
  %bi = phi i32 [ %pos, %copy_type_brace ], [ %bi1, %tb_step ]
  %depth = phi i32 [ 0, %copy_type_brace ], [ %depth_n, %tb_step ]
  %saw_open = phi i32 [ 0, %copy_type_brace ], [ %saw_open_n, %tb_step ]
  %b_eof = icmp sge i32 %bi, %len
  br i1 %b_eof, label %tb_done, label %tb_rd
tb_rd:
  %bi64 = zext i32 %bi to i64
  %bp = getelementptr i8, ptr %data, i64 %bi64
  %bc = load i8, ptr %bp, align 1
  %is_o = icmp eq i8 %bc, 123 ; '{'
  %is_c = icmp eq i8 %bc, 125 ; '}'
  %d_inc = add i32 %depth, 1
  %d_dec = sub i32 %depth, 1
  %d1 = select i1 %is_o, i32 %d_inc, i32 %depth
  %depth_n = select i1 %is_c, i32 %d_dec, i32 %d1
  %saw_open_n = select i1 %is_o, i32 1, i32 %saw_open
  %is_cr2 = icmp eq i8 %bc, 13
  br i1 %is_cr2, label %tb_skip_cr, label %tb_push
tb_push:
  %pb_t = call i32 @lml_buf_push_u8(ptr %out_types, i8 %bc)
  br label %tb_skip_cr
tb_skip_cr:
  %closed1 = icmp ne i32 %saw_open_n, 0
  %closed2 = icmp sle i32 %depth_n, 0
  %done_blk = and i1 %closed1, %closed2
  br i1 %done_blk, label %tb_chk_packed, label %tb_step
tb_step:
  %bi1 = add i32 %bi, 1
  br label %tb_loop
tb_chk_packed:
  %pk_b = icmp ne i32 %is_packed, 0
  %bi_p1 = add i32 %bi, 1
  %has_gt = icmp slt i32 %bi_p1, %len
  %try_gt = and i1 %pk_b, %has_gt
  br i1 %try_gt, label %tb_rd_gt, label %tb_done
tb_rd_gt:
  %bg64 = zext i32 %bi_p1 to i64
  %bgp = getelementptr i8, ptr %data, i64 %bg64
  %bgc = load i8, ptr %bgp, align 1
  %is_gt2 = icmp eq i8 %bgc, 62 ; '>'
  br i1 %is_gt2, label %tb_push_gt, label %tb_done
tb_push_gt:
  %pgt = call i32 @lml_buf_push_u8(ptr %out_types, i8 62)
  br label %tb_done
tb_done:
  %tb_end = phi i32 [ %bi, %tb_loop ], [ %bi, %tb_chk_packed ], [ %bi, %tb_rd_gt ], [ %bi_p1, %tb_push_gt ]
  %pnl = call i32 @lml_buf_push_u8(ptr %out_types, i8 10)
  ; Advance past the end of the line containing tb_end so multiline structs aren't re-parsed
  br label %tb_adv_eol
tb_adv_eol:
  %te_i = phi i32 [ %tb_end, %tb_done ], [ %te_i1, %tb_adv_step ]
  %te_end = icmp sge i32 %te_i, %len
  br i1 %te_end, label %line_next_from_tb, label %tb_adv_rd
tb_adv_rd:
  %te64 = zext i32 %te_i to i64
  %tep = getelementptr i8, ptr %data, i64 %te64
  %tec = load i8, ptr %tep, align 1
  %te_nl = icmp eq i8 %tec, 10
  br i1 %te_nl, label %line_next_from_tb, label %tb_adv_step
tb_adv_step:
  %te_i1 = add i32 %te_i, 1
  br label %tb_adv_eol
line_next_from_tb:
  br label %line_next

chk_def:
  ; Match ANY `define ` line (not just `define dso_local `, H10)
  %ge7_d = icmp sge i32 %llen, 7
  br i1 %ge7_d, label %chk_def_kw, label %line_next_def
chk_def_kw:
  %sw_d = call i32 @lml_str_starts_with(ptr %lp, ptr @s_define)
  %is_def = icmp ne i32 %sw_d, 0
  br i1 %is_def, label %parse_def, label %line_next_def

parse_def:
  ; Skip leading linkage/preemption/visibility keywords; reject internal/private
  %cur0 = add i32 %pos, 7
  br label %kw_skip_ws
kw_skip_ws:
  %cur = phi i32 [ %cur0, %parse_def ], [ %cur_ws1, %kw_ws_step ], [ %kw_end, %kw_is_skip ]
  %k_eof = icmp sge i32 %cur, %len
  br i1 %k_eof, label %line_next_def, label %kw_ws_rd
kw_ws_rd:
  %c64 = zext i32 %cur to i64
  %cp_d = getelementptr i8, ptr %data, i64 %c64
  %cc_d = load i8, ptr %cp_d, align 1
  %cw = call i32 @is_ws_or_nl(i8 %cc_d)
  %is_cw = icmp ne i32 %cw, 0
  br i1 %is_cw, label %kw_ws_step, label %kw_scan
kw_ws_step:
  %cur_ws1 = add i32 %cur, 1
  br label %kw_skip_ws
kw_scan:
  ; Read whitespace-delimited token into %kw[0..31]
  br label %kw_loop
kw_loop:
  %ki = phi i32 [ 0, %kw_scan ], [ %ki1, %kw_step ]
  %kp_idx = add i32 %cur, %ki
  %ke1 = icmp sge i32 %kp_idx, %len
  %ke2 = icmp sge i32 %ki, 30
  %ke = or i1 %ke1, %ke2
  br i1 %ke, label %kw_term, label %kw_rd
kw_rd:
  %kpi64 = zext i32 %kp_idx to i64
  %kp_p = getelementptr i8, ptr %data, i64 %kpi64
  %kc = load i8, ptr %kp_p, align 1
  %kw_is_w = call i32 @is_ws_or_nl(i8 %kc)
  %stop_kw = icmp ne i32 %kw_is_w, 0
  %is_lp_k = icmp eq i8 %kc, 40
  %stop_all = or i1 %stop_kw, %is_lp_k
  br i1 %stop_all, label %kw_term, label %kw_step
kw_step:
  %ki64 = zext i32 %ki to i64
  %kdp = getelementptr i8, ptr %kw, i64 %ki64
  store i8 %kc, ptr %kdp, align 1
  %ki1 = add i32 %ki, 1
  br label %kw_loop
kw_term:
  %kt64 = zext i32 %ki to i64
  %ktp = getelementptr i8, ptr %kw, i64 %kt64
  store i8 0, ptr %ktp, align 1
  %cls = call i32 @classify_def_kw(ptr %kw)
  %is_priv = icmp eq i32 %cls, 2
  br i1 %is_priv, label %line_next_def, label %chk_kw_skip
chk_kw_skip:
  %is_skip = icmp eq i32 %cls, 1
  %kw_end = add i32 %cur, %ki
  br i1 %is_skip, label %kw_is_skip, label %find_lp_start
kw_is_skip:
  br label %kw_skip_ws

find_lp_start:
  ; %cur is start of return type / calling conv / attrs; scan forward across newlines for '('
  ; (must appear after '@', so function pointer return types aren't misparsed!)
  br label %find_lp
find_lp:
  %pi = phi i32 [ %cur, %find_lp_start ], [ %pi1, %flp_step ]
  %saw_at = phi i32 [ 0, %find_lp_start ], [ %saw_at_n, %flp_step ]
  %flp_e = icmp sge i32 %pi, %len
  br i1 %flp_e, label %line_next_def, label %flp_rd
flp_rd:
  %pi64 = zext i32 %pi to i64
  %plp = getelementptr i8, ptr %data, i64 %pi64
  %plc = load i8, ptr %plp, align 1
  %is_at = icmp eq i8 %plc, 64 ; '@'
  %saw_at_n = select i1 %is_at, i32 1, i32 %saw_at
  %has_at = icmp ne i32 %saw_at_n, 0
  %is_lp = icmp eq i8 %plc, 40 ; '('
  %hit_lp = and i1 %has_at, %is_lp
  br i1 %hit_lp, label %found_lp, label %flp_chk_brace
flp_chk_brace:
  ; Abort if we hit '{' without finding '@...(' (not a valid define header)
  %is_lbr = icmp eq i8 %plc, 123
  %no_at = xor i1 %has_at, true
  %abort_lp = and i1 %is_lbr, %no_at
  br i1 %abort_lp, label %line_next_def, label %flp_step
flp_step:
  %pi1 = add i32 %pi, 1
  br label %find_lp

found_lp:
  ; Find matching ')' (can span multiple lines!)
  %rp_start = add i32 %pi, 1
  br label %find_rp
find_rp:
  %ri = phi i32 [ %rp_start, %found_lp ], [ %ri1, %frp_step ]
  %rdep = phi i32 [ 1, %found_lp ], [ %rdep_n, %frp_step ]
  %frp_e = icmp sge i32 %ri, %len
  br i1 %frp_e, label %line_next_def, label %frp_rd
frp_rd:
  %ri64 = zext i32 %ri to i64
  %prp = getelementptr i8, ptr %data, i64 %ri64
  %prc = load i8, ptr %prp, align 1
  %is_o2 = icmp eq i8 %prc, 40
  %is_c2 = icmp eq i8 %prc, 41
  %rd1 = add i32 %rdep, 1
  %rd2 = sub i32 %rdep, 1
  %rd3 = select i1 %is_o2, i32 %rd1, i32 %rdep
  %rdep_n = select i1 %is_c2, i32 %rd2, i32 %rd3
  %hit_rp = icmp eq i32 %rdep_n, 0
  br i1 %hit_rp, label %emit_decl, label %frp_step
frp_step:
  %ri1 = add i32 %ri, 1
  br label %find_rp

emit_decl:
  ; Emit "declare " + normalized slice[cur..pi) + "("
  %ed1 = call i32 @lml_buf_push_cstr(ptr %out_decls, ptr @s_declare)
  %hdr_len = sub i32 %pi, %cur
  %cur64 = zext i32 %cur to i64
  %hdr_p = getelementptr i8, ptr %data, i64 %cur64
  call void @emit_normalized_slice(ptr %out_decls, ptr %hdr_p, i32 %hdr_len)
  %ed3 = call i32 @lml_buf_push_u8(ptr %out_decls, i8 40)
  ; Split params [rp_start .. ri) by top-level ','
  %has_params = icmp slt i32 %rp_start, %ri
  br i1 %has_params, label %param_loop, label %close_decl
param_loop:
  %ps = phi i32 [ %rp_start, %emit_decl ], [ %ps_next, %param_sep ]
  %pidx = phi i32 [ 0, %emit_decl ], [ %pidx1, %param_sep ]
  br label %scan_cm
scan_cm:
  %si = phi i32 [ %ps, %param_loop ], [ %si1, %scm_step ]
  %sdep = phi i32 [ 0, %param_loop ], [ %sdep_n, %scm_step ]
  %s_end = icmp sge i32 %si, %ri
  br i1 %s_end, label %got_param, label %scm_rd
scm_rd:
  %si64 = zext i32 %si to i64
  %sp = getelementptr i8, ptr %data, i64 %si64
  %sc = load i8, ptr %sp, align 1
  %so1 = icmp eq i8 %sc, 40
  %so2 = icmp eq i8 %sc, 123
  %so3 = icmp eq i8 %sc, 91
  %so4 = icmp eq i8 %sc, 60
  %soa = or i1 %so1, %so2
  %sob = or i1 %so3, %so4
  %is_so = or i1 %soa, %sob
  %sc1 = icmp eq i8 %sc, 41
  %sc2 = icmp eq i8 %sc, 125
  %sc3 = icmp eq i8 %sc, 93
  %sc4 = icmp eq i8 %sc, 62
  %sca = or i1 %sc1, %sc2
  %scb = or i1 %sc3, %sc4
  %is_sc2 = or i1 %sca, %scb
  %sd_inc = add i32 %sdep, 1
  %sd_dec = sub i32 %sdep, 1
  %sd1 = select i1 %is_so, i32 %sd_inc, i32 %sdep
  %sdep_n = select i1 %is_sc2, i32 %sd_dec, i32 %sd1
  %is_cm = icmp eq i8 %sc, 44
  %top_cm = icmp eq i32 %sdep, 0
  %split_here = and i1 %is_cm, %top_cm
  br i1 %split_here, label %got_param, label %scm_step
scm_step:
  %si1 = add i32 %si, 1
  br label %scan_cm

got_param:
  %need_cm = icmp sgt i32 %pidx, 0
  br i1 %need_cm, label %emit_cm, label %emit_pt
emit_cm:
  %ecm = call i32 @lml_buf_push_cstr(ptr %out_decls, ptr @m_comma_sp)
  br label %emit_pt
emit_pt:
  %ps64 = zext i32 %ps to i64
  %param_p = getelementptr i8, ptr %data, i64 %ps64
  %param_len = sub i32 %si, %ps
  call void @emit_param_type(ptr %out_decls, ptr %param_p, i32 %param_len)
  %more_p = icmp slt i32 %si, %ri
  br i1 %more_p, label %param_sep, label %close_decl
param_sep:
  %ps_next = add i32 %si, 1
  %pidx1 = add i32 %pidx, 1
  br label %param_loop

close_decl:
  %cd = call i32 @lml_buf_push_cstr(ptr %out_decls, ptr @m_close_decl)
  ; Advance outer loop to end of line containing ')'
  br label %def_adv_eol
def_adv_eol:
  %de_i = phi i32 [ %ri, %close_decl ], [ %de_i1, %def_adv_step ]
  %de_end = icmp sge i32 %de_i, %len
  br i1 %de_end, label %line_next_from_def, label %def_adv_rd
def_adv_rd:
  %de64 = zext i32 %de_i to i64
  %dep_p = getelementptr i8, ptr %data, i64 %de64
  %dec = load i8, ptr %dep_p, align 1
  %de_nl = icmp eq i8 %dec, 10
  br i1 %de_nl, label %line_next_from_def, label %def_adv_step
def_adv_step:
  %de_i1 = add i32 %de_i, 1
  br label %def_adv_eol
line_next_from_def:
  br label %line_next

line_next_def:
  br label %line_next
line_next:
  %end_ref = phi i32 [ %e, %line_next_def ], [ %te_i, %line_next_from_tb ], [ %de_i, %line_next_from_def ]
  %has_nl = icmp slt i32 %end_ref, %len
  %e_plus = add i32 %end_ref, 1
  %next_pos = select i1 %has_nl, i32 %e_plus, i32 %len
  br label %line_loop

done:
  ret void
}

; Generates combined declarations from a list of .ll file paths (`src_list`).
; Writes to `out_file` if non-null, otherwise prints to stdout. Returns 0 on success (L2 errors).
define dso_local i32 @cli_cmd_decls(ptr %src_list, ptr %out_file) minsize optsize nounwind {
entry:
  %seen = alloca %struct.LmlStrList, align 8
  %types = alloca %struct.LmlByteBuf, align 8
  %decls = alloca %struct.LmlByteBuf, align 8
  %fbuf = alloca %struct.LmlByteBuf, align 8
  %final = alloca %struct.LmlByteBuf, align 8
  call void @cli_slist_init(ptr %seen)
  call void @lml_buf_init(ptr %types)
  call void @lml_buf_init(ptr %decls)
  call void @lml_buf_init(ptr %fbuf)
  call void @lml_buf_init(ptr %final)

  %lp = getelementptr %struct.LmlStrList, ptr %src_list, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %assemble
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %next ]
  %fp = call ptr @cli_slist_get(ptr %src_list, i32 %i)
  call void @lml_buf_clear(ptr %fbuf)
  %rd = call i32 @cli_read_file(ptr %fp, ptr %fbuf)
  %ok = icmp ne i32 %rd, 0
  br i1 %ok, label %extract, label %err_read
err_read:
  call void @cli_err(ptr @m_err_read_decl)
  call void @cli_err(ptr %fp)
  call void @cli_err(ptr @m_nl)
  br label %fail_cleanup
extract:
  %fdp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 0
  %flp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 1
  %fdata = load ptr, ptr %fdp, align 8
  %flen = load i32, ptr %flp, align 4
  call void @cli_decls_extract_buffer(ptr %fdata, i32 %flen, ptr %seen, ptr %types, ptr %decls)
  br label %next
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %cnt
  br i1 %more, label %loop, label %assemble

assemble:
  %h = call i32 @lml_buf_push_cstr(ptr %final, ptr @m_decls_hdr)
  %tlp = getelementptr %struct.LmlByteBuf, ptr %types, i64 0, i32 1
  %tlen = load i32, ptr %tlp, align 4
  %has_t = icmp sgt i32 %tlen, 0
  br i1 %has_t, label %add_t, label %chk_d
add_t:
  %tdp = getelementptr %struct.LmlByteBuf, ptr %types, i64 0, i32 0
  %tdata = load ptr, ptr %tdp, align 8
  %pt = call i32 @lml_buf_push_bytes(ptr %final, ptr %tdata, i32 %tlen)
  %pn = call i32 @lml_buf_push_u8(ptr %final, i8 10)
  br label %chk_d
chk_d:
  %dlp = getelementptr %struct.LmlByteBuf, ptr %decls, i64 0, i32 1
  %dlen = load i32, ptr %dlp, align 4
  %has_d = icmp sgt i32 %dlen, 0
  br i1 %has_d, label %add_d, label %output
add_d:
  %ddp = getelementptr %struct.LmlByteBuf, ptr %decls, i64 0, i32 0
  %ddata = load ptr, ptr %ddp, align 8
  %pd = call i32 @lml_buf_push_bytes(ptr %final, ptr %ddata, i32 %dlen)
  br label %output
output:
  %odp = getelementptr %struct.LmlByteBuf, ptr %final, i64 0, i32 0
  %olp = getelementptr %struct.LmlByteBuf, ptr %final, i64 0, i32 1
  %odata = load ptr, ptr %odp, align 8
  %olen = load i32, ptr %olp, align 4
  %to_file = icmp ne ptr %out_file, null
  br i1 %to_file, label %write_f, label %write_out
write_f:
  %wr = call i32 @cli_write_file(ptr %out_file, ptr %odata, i32 %olen)
  %wr_ok = icmp ne i32 %wr, 0
  br i1 %wr_ok, label %ok_cleanup, label %err_write
err_write:
  call void @cli_err(ptr @m_err_wr_decl)
  call void @cli_err(ptr %out_file)
  call void @cli_err(ptr @m_nl)
  br label %fail_cleanup
write_out:
  call void @cli_out_n(ptr %odata, i32 %olen)
  br label %ok_cleanup
ok_cleanup:
  br label %cleanup
fail_cleanup:
  br label %cleanup
cleanup:
  %ret_v = phi i32 [ 0, %ok_cleanup ], [ 1, %fail_cleanup ]
  call void @cli_slist_free(ptr %seen)
  call void @lml_buf_free(ptr %types)
  call void @lml_buf_free(ptr %decls)
  call void @lml_buf_free(ptr %fbuf)
  call void @lml_buf_free(ptr %final)
  ret i32 %ret_v
}
