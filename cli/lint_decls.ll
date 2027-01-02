; cli/lint_decls.ll -- Native LLVM 23 IR linter (exact float literal check
; including 0x/f0x/C99 hex/+inf/+qnan/+nan/+snan, entry-only alloca check,
; deprecated pre-LLVM-23 attributes, and removed LLVM intrinsics/types)
; and dependency API extraction (`lml decls`, `lml doc`).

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
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)

; cli/os_* imports
declare i32 @lml_str_list_push_dup(ptr, ptr)
declare void @lml_str_list_init(ptr)
declare void @lml_str_list_free(ptr)
declare i32 @lml_str_list_push_unique(ptr, ptr, i32)
declare ptr @lml_str_list_get(ptr, i32)
declare void @cli_out(ptr)
declare i32 @cli_out_n_checked(ptr, i32)
declare void @cli_err(ptr)
declare i32 @cli_read_file(ptr, ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_scan_files_ext_checked(ptr, ptr, i32, ptr)
declare i32 @cli_file_exists(ptr)
declare i32 @cli_dir_exists(ptr)

; Constants
@s_ext_ll = private unnamed_addr constant [4 x i8] c".ll\00", align 1
@s_declare = private unnamed_addr constant [9 x i8] c"declare \00", align 1

; LLVM 23 lint keyword constants
@kw_readonly = private unnamed_addr constant [9 x i8] c"readonly\00", align 1
@kw_readnone = private unnamed_addr constant [9 x i8] c"readnone\00", align 1
@kw_writeonly = private unnamed_addr constant [10 x i8] c"writeonly\00", align 1
@kw_nocapture = private unnamed_addr constant [10 x i8] c"nocapture\00", align 1
@kw_argmemonly = private unnamed_addr constant [11 x i8] c"argmemonly\00", align 1
@kw_inacc_mem = private unnamed_addr constant [20 x i8] c"inaccessiblememonly\00", align 1
@kw_inacc_arg = private unnamed_addr constant [30 x i8] c"inaccessiblemem_or_argmemonly\00", align 1
@kw_x86_mmx = private unnamed_addr constant [8 x i8] c"x86_mmx\00", align 1
@kw_to_fp16 = private unnamed_addr constant [22 x i8] c"@llvm.convert.to.fp16\00", align 1
@kw_from_fp16 = private unnamed_addr constant [24 x i8] c"@llvm.convert.from.fp16\00", align 1
@kw_inf = private unnamed_addr constant [4 x i8] c"inf\00", align 1
@kw_qnan = private unnamed_addr constant [5 x i8] c"qnan\00", align 1
@kw_nan = private unnamed_addr constant [4 x i8] c"nan\00", align 1
@kw_snan = private unnamed_addr constant [5 x i8] c"snan\00", align 1
@kw_nan_lp = private unnamed_addr constant [5 x i8] c"nan(\00", align 1
@kw_snan_lp = private unnamed_addr constant [6 x i8] c"snan(\00", align 1
@kw_nan_pfx = private unnamed_addr constant [7 x i8] c"nan(0x\00", align 1
@kw_snan_pfx = private unnamed_addr constant [8 x i8] c"snan(0x\00", align 1
@kw_call = private unnamed_addr constant [5 x i8] c"call\00", align 1
@kw_invoke = private unnamed_addr constant [7 x i8] c"invoke\00", align 1
@kw_callbr = private unnamed_addr constant [7 x i8] c"callbr\00", align 1
@kw_asm = private unnamed_addr constant [4 x i8] c"asm\00", align 1
@kw_phi = private unnamed_addr constant [4 x i8] c"phi\00", align 1
@kw_float = private unnamed_addr constant [6 x i8] c"float\00", align 1

; Linkage / preemption / visibility tokens for `lml decls`
@kw_internal = private unnamed_addr constant [9 x i8] c"internal\00", align 1
@kw_private = private unnamed_addr constant [8 x i8] c"private\00", align 1
@kw_dso_local = private unnamed_addr constant [10 x i8] c"dso_local\00", align 1
@kw_dso_pre = private unnamed_addr constant [16 x i8] c"dso_preemptable\00", align 1
@kw_external = private unnamed_addr constant [9 x i8] c"external\00", align 1
@kw_extern_weak = private unnamed_addr constant [12 x i8] c"extern_weak\00", align 1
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
@m_err_float2 = private unnamed_addr constant [12 x i8] c" -> use f0x\00", align 1
@hex_digits = private unnamed_addr constant [16 x i8] c"0123456789ABCDEF", align 1
@m_err_float_oor = private unnamed_addr constant [38 x i8] c": error: out-of-range float literal: \00", align 1
@m_err_dec_bad = private unnamed_addr constant [49 x i8] c": error: invalid LLVM 23 decimal float literal: \00", align 1
@m_err_hex1 = private unnamed_addr constant [45 x i8] c": error: invalid hex float literal for f32: \00", align 1
@m_err_f0x = private unnamed_addr constant [56 x i8] c": error: invalid f0x float literal (need f0x + 8 hex): \00", align 1
@m_err_c99 = private unnamed_addr constant [57 x i8] c": error: invalid/inexact C99 hex float literal for f32: \00", align 1
@m_err_spec = private unnamed_addr constant [49 x i8] c": error: invalid LLVM 23 float special literal: \00", align 1
@m_err_hex_bad = private unnamed_addr constant [64 x i8] c": error: invalid hex float literal for f32 (need 0x + 16 hex): \00", align 1
@m_err_attr_ro = private unnamed_addr constant [67 x i8] c": error: deprecated LLVM attribute 'readonly' -> use memory(read)\0A\00", align 1
@m_err_attr_rn = private unnamed_addr constant [67 x i8] c": error: deprecated LLVM attribute 'readnone' -> use memory(none)\0A\00", align 1
@m_err_attr_wo = private unnamed_addr constant [69 x i8] c": error: deprecated LLVM attribute 'writeonly' -> use memory(write)\0A\00", align 1
@m_err_attr_nc = private unnamed_addr constant [70 x i8] c": error: deprecated LLVM attribute 'nocapture' -> use captures(none)\0A\00", align 1
@m_err_attr_am = private unnamed_addr constant [82 x i8] c": error: deprecated LLVM attribute 'argmemonly' -> use memory(argmem: readwrite)\0A\00", align 1
@m_err_attr_im = private unnamed_addr constant [100 x i8] c": error: deprecated LLVM attribute 'inaccessiblememonly' -> use memory(inaccessiblemem: readwrite)\0A\00", align 1
@m_err_attr_ia = private unnamed_addr constant [129 x i8] c": error: deprecated LLVM attribute 'inaccessiblemem_or_argmemonly' -> use memory(argmem: readwrite, inaccessiblemem: readwrite)\0A\00", align 1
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
@m_decls_hdr = private unnamed_addr constant [63 x i8] c"; Generated by `lml decls` -- do not edit manually if synced\0A\0A\00", align 1
@api_marker = private unnamed_addr constant [8 x i8] c"; API: \00", align 1
@doc_comment = private unnamed_addr constant [7 x i8] c"    ; \00", align 1
@doc_declare = private unnamed_addr constant [13 x i8] c"    declare \00", align 1
@doc_gap = private unnamed_addr constant [3 x i8] c"\0A\0A\00", align 1
@doc_header = private unnamed_addr constant [83 x i8] c"# Dependency API\0A\0APublic functions for the selected target, in dependency order.\0A\0A\00", align 1
@doc_read = private unnamed_addr constant [28 x i8] c"lml doc: cannot read file: \00", align 1
@doc_write = private unnamed_addr constant [32 x i8] c"lml doc: failed to write file: \00", align 1
@doc_extract = private unnamed_addr constant [29 x i8] c"lml doc: unable to document \00", align 1
@m_lint_ok1 = private unnamed_addr constant [11 x i8] c"lml lint: \00", align 1
@m_lint_ok2 = private unnamed_addr constant [24 x i8] c" files checked, 0 errs\0A\00", align 1
@m_lint_fail1 = private unnamed_addr constant [11 x i8] c"lml lint: \00", align 1
@m_lint_fail2 = private unnamed_addr constant [17 x i8] c" files checked, \00", align 1
@m_lint_fail3 = private unnamed_addr constant [11 x i8] c" error(s)\0A\00", align 1

; Scanner and declaration keywords and diagnostics
@kw_define = private unnamed_addr constant [7 x i8] c"define\00", align 1
@kw_declare = private unnamed_addr constant [8 x i8] c"declare\00", align 1
@kw_attributes = private unnamed_addr constant [11 x i8] c"attributes\00", align 1
@kw_prefix = private unnamed_addr constant [7 x i8] c"prefix\00", align 1
@kw_prologue = private unnamed_addr constant [9 x i8] c"prologue\00", align 1
@kw_personality = private unnamed_addr constant [12 x i8] c"personality\00", align 1
@kw_noundef = private unnamed_addr constant [8 x i8] c"noundef\00", align 1
@kw_inreg = private unnamed_addr constant [6 x i8] c"inreg\00", align 1
@kw_returned = private unnamed_addr constant [9 x i8] c"returned\00", align 1
@kw_immarg = private unnamed_addr constant [7 x i8] c"immarg\00", align 1
@kw_noext = private unnamed_addr constant [6 x i8] c"noext\00", align 1
@kw_signext = private unnamed_addr constant [8 x i8] c"signext\00", align 1
@kw_zeroext = private unnamed_addr constant [8 x i8] c"zeroext\00", align 1
@kw_nofpclass = private unnamed_addr constant [10 x i8] c"nofpclass\00", align 1
@kw_range = private unnamed_addr constant [6 x i8] c"range\00", align 1
@kw_align = private unnamed_addr constant [6 x i8] c"align\00", align 1
@kw_alignstack = private unnamed_addr constant [11 x i8] c"alignstack\00", align 1
@kw_alloca = private unnamed_addr constant [7 x i8] c"alloca\00", align 1
@kw_fcmp = private unnamed_addr constant [5 x i8] c"fcmp\00", align 1
@fp_binary_ops = private unnamed_addr constant [26 x i8] c"fadd\00fsub\00fmul\00fdiv\00frem\00\00"
@fp_flags = private unnamed_addr constant [46 x i8] c"fast\00nnan\00ninf\00nsz\00arcp\00contract\00afn\00reassoc\00\00"
@fcmp_predicates = private unnamed_addr constant [68 x i8] c"false\00oeq\00ogt\00oge\00olt\00ole\00one\00ord\00ueq\00ugt\00uge\00ult\00ule\00une\00uno\00true\00\00"
@kw_ret = private unnamed_addr constant [4 x i8] c"ret\00", align 1
@kw_br = private unnamed_addr constant [3 x i8] c"br\00", align 1
@kw_switch = private unnamed_addr constant [7 x i8] c"switch\00", align 1
@kw_indirectbr = private unnamed_addr constant [11 x i8] c"indirectbr\00", align 1
@kw_resume = private unnamed_addr constant [7 x i8] c"resume\00", align 1
@kw_catchswitch = private unnamed_addr constant [12 x i8] c"catchswitch\00", align 1
@kw_catchret = private unnamed_addr constant [9 x i8] c"catchret\00", align 1
@kw_cleanupret = private unnamed_addr constant [11 x i8] c"cleanupret\00", align 1
@kw_unreachable = private unnamed_addr constant [12 x i8] c"unreachable\00", align 1
@m_scan = private unnamed_addr constant [33 x i8] c"lml lint: cannot collect files: \00", align 1
@m_fn_conflict = private unnamed_addr constant [39 x i8] c": conflicting function signatures for \00", align 1
@m_type_conflict = private unnamed_addr constant [36 x i8] c": conflicting type definitions for \00", align 1
@m_previous = private unnamed_addr constant [24 x i8] c"previous definition in \00", align 1
@m_address = private unnamed_addr constant [12 x i8] c" addrspace(\00", align 1
@m_buffer = private unnamed_addr constant [9 x i8] c"<buffer>\00", align 1
@m_parse = private unnamed_addr constant [47 x i8] c": incomplete or malformed LLVM IR declaration\0A\00", align 1
@m_extract = private unnamed_addr constant [48 x i8] c"lml decls: unable to generate declarations for \00", align 1
@m_stdout = private unnamed_addr constant [32 x i8] c"lml decls: stdout write failed\0A\00", align 1
@kw_addrspace = private unnamed_addr constant [10 x i8] c"addrspace\00", align 1
@kw_ptr = private unnamed_addr constant [4 x i8] c"ptr\00", align 1
@kw_target = private unnamed_addr constant [7 x i8] c"target\00", align 1
@kw_type = private unnamed_addr constant [5 x i8] c"type\00", align 1
@kw_opaque = private unnamed_addr constant [7 x i8] c"opaque\00", align 1

; ============================================================================
; Character & Number Parsing Helpers
; ============================================================================

declare i8 @lml_ascii_lower(i8) nounwind memory(none)
declare i32 @lml_slice_eq_cstr(ptr, i32, ptr, i32) nounwind memory(argmem: read)
declare i32 @lml_slice_starts_with_cstr(ptr, i32, ptr, i32) nounwind memory(argmem: read)

define internal i32 @is_ident_ch(i8 %c) nounwind memory(none) {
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
  %hyphen = icmp eq i8 %c, 45
  %ident = or i1 %b2, %hyphen
  %r = zext i1 %ident to i32
  ret i32 %r
}

define internal i32 @hex_nibble(i8 %c) nounwind memory(none) {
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

@kw_v = private unnamed_addr constant [2 x i8] c"v\00", align 1
@kw_nxv = private unnamed_addr constant [4 x i8] c"nxv\00", align 1
@kw_f16 = private unnamed_addr constant [4 x i8] c"f16\00", align 1
@kw_bf16 = private unnamed_addr constant [5 x i8] c"bf16\00", align 1
@kw_f32 = private unnamed_addr constant [4 x i8] c"f32\00", align 1
@kw_f64 = private unnamed_addr constant [4 x i8] c"f64\00", align 1
@kw_f80 = private unnamed_addr constant [4 x i8] c"f80\00", align 1
@kw_f128 = private unnamed_addr constant [5 x i8] c"f128\00", align 1
@kw_ppcf128 = private unnamed_addr constant [8 x i8] c"ppcf128\00", align 1

; Parse and round the original decimal directly to binary32. Return 0 for a
; non-number, 1 for an inexact value (bits in out), 2 for range, 3 for syntax,
; 4 for an exact value. No floating-point approximation enters the decision.
;
; Every finite binary32 or halfway point is an integer of at most 25 bits
; times a power of two >= 2^-150. Its decimal expansion has at most 113
; significant digits (25 bits times 5^150, or <= 39 integer digits).
; Keep 120 significant digits and a sticky bit for the rest. Discarding
; zero padding thus never changes exactness or which side of a tie we are on.
define internal i32 @parse_decimal_f32(ptr captures(none) %s, i32 %len, ptr captures(none) %out) nounwind memory(argmem: readwrite) {
entry:
  %first = load i8, ptr %s, align 1
  %minus = icmp eq i8 %first, 45
  %plus = icmp eq i8 %first, 43
  %signed = or i1 %minus, %plus
  %start = zext i1 %signed to i32
  %empty = icmp eq i32 %start, %len
  br i1 %empty, label %other, label %candidate
candidate:
  %p0 = getelementptr i8, ptr %s, i32 %start
  %c0 = load i8, ptr %p0, align 1
  %d0 = sub i8 %c0, 48
  %digit0 = icmp ult i8 %d0, 10
  br i1 %digit0, label %loop, label %not_digit
not_digit:
  %leading_dot = icmp eq i8 %c0, 46
  %second = add i32 %start, 1
  %available = icmp ult i32 %second, %len
  %fraction = and i1 %leading_dot, %available
  br i1 %fraction, label %fraction_digit, label %other
fraction_digit:
  %second_ptr = getelementptr i8, ptr %s, i32 %second
  %second_ch = load i8, ptr %second_ptr, align 1
  %second_d = sub i8 %second_ch, 48
  %numeric = icmp ult i8 %second_d, 10
  br i1 %numeric, label %bad, label %other
loop:
  %i = phi i32 [ %start, %candidate ], [ %inc, %step ]
  %dot = phi i1 [ false, %candidate ], [ %dot1, %step ]
  %n = phi i32 [ 0, %candidate ], [ %n1, %step ]
  %m = phi i576 [ 0, %candidate ], [ %m1, %step ]
  %scale = phi i64 [ 0, %candidate ], [ %scale1, %step ]
  %sticky = phi i1 [ false, %candidate ], [ %sticky1, %step ]
  %end = icmp eq i32 %i, %len
  br i1 %end, label %finish, label %read
read:
  %p = getelementptr i8, ptr %s, i32 %i
  %c = load i8, ptr %p, align 1
  %inc = add i32 %i, 1
  %d = sub i8 %c, 48
  %digit = icmp ult i8 %d, 10
  br i1 %digit, label %accumulate, label %punct
punct:
  %point = icmp eq i8 %c, 46
  br i1 %point, label %decimal_point, label %exp_marker
decimal_point:
  br i1 %dot, label %bad, label %step
accumulate:
  %frac = zext i1 %dot to i64
  %adj = sub i64 %scale, %frac
  %nz = icmp ne i8 %d, 0
  %started = icmp ne i32 %n, 0
  %sig = or i1 %nz, %started
  %full = icmp eq i32 %n, 120
  br i1 %full, label %discard, label %keep
discard:
  %lost = or i1 %sticky, %nz
  %bump = add i64 %adj, 1
  br label %step
keep:
  %add = zext i1 %sig to i32
  %count = add i32 %n, %add
  %m10 = mul i576 %m, 10
  %wide = zext i8 %d to i576
  %sum = add i576 %m10, %wide
  br label %step
step:
  %dot1 = phi i1 [ true, %decimal_point ], [ %dot, %discard ], [ %dot, %keep ]
  %n1 = phi i32 [ %n, %decimal_point ], [ %n, %discard ], [ %count, %keep ]
  %m1 = phi i576 [ %m, %decimal_point ], [ %m, %discard ], [ %sum, %keep ]
  %scale1 = phi i64 [ %scale, %decimal_point ], [ %bump, %discard ], [ %adj, %keep ]
  %sticky1 = phi i1 [ %sticky, %decimal_point ], [ %lost, %discard ], [ %sticky, %keep ]
  br label %loop

exp_marker:
  %lc = or i8 %c, 32
  %e = icmp eq i8 %lc, 101
  %more = icmp ult i32 %inc, %len
  %exp_ok = and i1 %e, %more
  br i1 %exp_ok, label %exp_sign, label %bad
exp_sign:
  %ep = getelementptr i8, ptr %s, i32 %inc
  %ec = load i8, ptr %ep, align 1
  %neg = icmp eq i8 %ec, 45
  %pos = icmp eq i8 %ec, 43
  %sg = or i1 %neg, %pos
  %skip = zext i1 %sg to i32
  %begin = add i32 %inc, %skip
  %have = icmp ult i32 %begin, %len
  br i1 %have, label %exponent, label %bad
exponent:
  %j = phi i32 [ %begin, %exp_sign ], [ %j1, %exp_step ]
  %v = phi i32 [ 0, %exp_sign ], [ %v1, %exp_step ]
  %jp = getelementptr i8, ptr %s, i32 %j
  %jc = load i8, ptr %jp, align 1
  %jd = sub i8 %jc, 48
  %valid = icmp ult i8 %jd, 10
  br i1 %valid, label %exp_step, label %bad
exp_step:
  %ten = mul i32 %v, 10
  %dv = zext i8 %jd to i32
  %next = add i32 %ten, %dv
  %v1 = call i32 @llvm.umin.i32(i32 %next, i32 301)
  %j1 = add i32 %j, 1
  %done = icmp eq i32 %j1, %len
  br i1 %done, label %exp_done, label %exponent
exp_done:
  %negative = sub i32 0, %v1
  %ev = select i1 %neg, i32 %negative, i32 %v1
  %ex = sext i32 %ev to i64
  %large = icmp ugt i32 %v1, 300
  br label %finish
finish:
  %power = phi i64 [ 0, %loop ], [ %ex, %exp_done ]
  %limit = phi i1 [ false, %loop ], [ %large, %exp_done ]
  br i1 %dot, label %check_zero, label %bad
check_zero:
  %zero = icmp eq i32 %n, 0
  br i1 %zero, label %exact, label %order
order:
  %exp10 = add i64 %scale, %power
  %digits = zext i32 %n to i64
  %mag = add i64 %exp10, %digits
  %low = icmp slt i64 %mag, -45
  %high = icmp sgt i64 %mag, 39
  %outside = or i1 %high, %low
  %oor = or i1 %limit, %outside
  br i1 %oor, label %range, label %ratio

; -165 <= exp10 <= 38. Denominator <= 10^165, leaving room in
; 576 bits for normalization and the doubled remainder.
ratio:
  %k = phi i64 [ %exp10, %order ], [ %k1, %multiply ]
  %num = phi i576 [ %m, %order ], [ %num1, %multiply ]
  %den = phi i576 [ 1, %order ], [ %den1, %multiply ]
  %ready = icmp eq i64 %k, 0
  br i1 %ready, label %normalize, label %multiply
multiply:
  %positive = icmp sgt i64 %k, 0
  %factor = select i1 %positive, i576 %num, i576 %den
  %prod = mul i576 %factor, 10
  %num1 = select i1 %positive, i576 %prod, i576 %num
  %den1 = select i1 %positive, i576 %den, i576 %prod
  %delta = select i1 %positive, i64 -1, i64 1
  %k1 = add i64 %k, %delta
  br label %ratio
normalize:
  %a = phi i576 [ %num, %ratio ], [ %a2, %up ], [ %a, %down ]
  %b = phi i576 [ %den, %ratio ], [ %b, %up ], [ %b2, %down ]
  %bias = phi i32 [ 127, %ratio ], [ %dec, %up ], [ %incb, %down ]
  %small = icmp ult i576 %a, %b
  %normal = icmp ugt i32 %bias, 1
  %raise = and i1 %small, %normal
  br i1 %raise, label %up, label %test_large
up:
  %a2 = shl i576 %a, 1
  %dec = sub i32 %bias, 1
  br label %normalize
test_large:
  %b2 = shl i576 %b, 1
  %big = icmp uge i576 %a, %b2
  br i1 %big, label %down, label %divide
down:
  %incb = add i32 %bias, 1
  br label %normalize
divide:
  %r = phi i576 [ %a, %test_large ], [ %twice, %divide ]
  %q = phi i32 [ 0, %test_large ], [ %q1, %divide ]
  %left = phi i32 [ 24, %test_large ], [ %left1, %divide ]
  %ge = icmp uge i576 %r, %b
  %sub = sub i576 %r, %b
  %rem = select i1 %ge, i576 %sub, i576 %r
  %twice = shl i576 %rem, 1
  %bit = zext i1 %ge to i32
  %shift = shl i32 %q, 1
  %q1 = or i32 %shift, %bit
  %left1 = sub i32 %left, 1
  %last = icmp eq i32 %left1, 0
  br i1 %last, label %round, label %divide
round:
  %above = icmp ugt i576 %twice, %b
  %tie = icmp eq i576 %twice, %b
  %odd = trunc i32 %q1 to i1
  %odd_or_more = or i1 %odd, %sticky
  %tie_up = and i1 %tie, %odd_or_more
  %round_up = or i1 %above, %tie_up
  %extra = zext i1 %round_up to i32
  %rounded = add i32 %q1, %extra
  ; Include the leading bit in the addition for subnormals and carry.
  %base = sub i32 %bias, 1
  %field = shl i32 %base, 23
  %bits = add i32 %field, %rounded
  %inf = icmp uge i32 %bits, 2139095040
  %under = icmp eq i32 %bits, 0
  %error = or i1 %inf, %under
  br i1 %error, label %range, label %result
result:
  %residual = icmp ne i576 %rem, 0
  %inexact = or i1 %residual, %sticky
  br i1 %inexact, label %suggest, label %exact
suggest:
  %signbit = select i1 %minus, i32 -2147483648, i32 0
  %binary = or i32 %bits, %signbit
  store i32 %binary, ptr %out, align 4
  ret i32 1
exact:
  ret i32 4
other:
  ret i32 0
range:
  ret i32 2
bad:
  ret i32 3
}

declare i32 @llvm.umin.i32(i32, i32)

; ============================================================================
; Native LLVM IR Linter
; ============================================================================

define internal i32 @emit_lint_loc(ptr %filename, i32 %line_no) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %a = call i32 @lml_buf_push_cstr(ptr %buf, ptr %filename)
  %a_ok = icmp ne i32 %a, 0
  br i1 %a_ok, label %a_done, label %done
a_done:
  %b = call i32 @lml_buf_push_cstr(ptr %buf, ptr @m_col)
  %b_ok = icmp ne i32 %b, 0
  br i1 %b_ok, label %b_done, label %done
b_done:
  %c = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %line_no)
  %c_ok = icmp ne i32 %c, 0
  br i1 %c_ok, label %c_done, label %done
c_done:
  %dp = getelementptr %struct.LmlByteBuf, ptr %buf, i64 0, i32 0
  %d = load ptr, ptr %dp, align 8
  %ok = icmp ne ptr %d, null
  br i1 %ok, label %pr, label %done
pr:
  call void @cli_err(ptr %d)
  br label %done
done:
  %result = phi i32 [ 0, %entry ], [ 0, %a_done ], [ 0, %b_done ], [ 0, %c_done ], [ 1, %pr ]
  call void @lml_buf_free(ptr %buf)
  ret i32 %result
}

define internal i32 @emit_lint_msg(ptr %filename, i32 %line_no, ptr %msg, i32 %quiet) nounwind {
entry:
  %q = icmp ne i32 %quiet, 0
  br i1 %q, label %done, label %pr
pr:
  %loc = call i32 @emit_lint_loc(ptr %filename, i32 %line_no)
  call void @cli_err(ptr %msg)
  br label %done
done:
  %result = phi i32 [ 1, %entry ], [ %loc, %pr ]
  ret i32 %result
}

define internal i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr %msg, ptr captures(none) %tp, i32 %tlen, i32 %quiet) nounwind {
entry:
  %tok = alloca [128 x i8], align 1
  %q = icmp ne i32 %quiet, 0
  br i1 %q, label %done, label %pr
pr:
  %loc = call i32 @emit_lint_loc(ptr %filename, i32 %line_no)
  call void @cli_err(ptr %msg)
  %gt127 = icmp sgt i32 %tlen, 127
  %clen = select i1 %gt127, i32 127, i32 %tlen
  %has_c = icmp sgt i32 %clen, 0
  br i1 %has_c, label %cp_loop, label %cp_end
cp_loop:
  %i = phi i32 [ 0, %pr ], [ %i1, %cp_loop ]
  %i64 = zext i32 %i to i64
  %sp = getelementptr i8, ptr %tp, i64 %i64
  %dp = getelementptr i8, ptr %tok, i64 %i64
  %v = load i8, ptr %sp, align 1
  store i8 %v, ptr %dp, align 1
  %i1 = add i32 %i, 1
  %m = icmp slt i32 %i1, %clen
  br i1 %m, label %cp_loop, label %cp_end
cp_end:
  %clen_nn = icmp sgt i32 %clen, 0
  %clen0 = select i1 %clen_nn, i32 %clen, i32 0
  %tl64 = zext i32 %clen0 to i64
  %zp = getelementptr i8, ptr %tok, i64 %tl64
  store i8 0, ptr %zp, align 1
  call void @cli_err(ptr %tok)
  call void @cli_err(ptr @m_nl)
  br label %done
done:
  %result = phi i32 [ 1, %entry ], [ %loc, %cp_end ]
  ret i32 %result
}

; Validates LLVM 23 C99 hex float literal `[+-]?0x<hex>.<hex>*[pP][+-]?<dec>`
; for exact IEEE-754 binary32 representability (hi <= 127, lo >= -149, hi - lo <= 23).
; Returns 1 if valid and exact for f32, 0 otherwise.
define internal i32 @check_c99_hex_float(ptr captures(none) %tp, i32 %tlen) nounwind memory(read) {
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
  %idigs = phi i64 [ 0, %int_init ], [ %idigs1, %int_step ]
  %didx = phi i64 [ 0, %int_init ], [ %didx1, %int_step ]
  %snz = phi i32 [ 0, %int_init ], [ %snz_n, %int_step ]
  %hir = phi i64 [ 0, %int_init ], [ %hir_n, %int_step ]
  %lor = phi i64 [ 0, %int_init ], [ %lor_n, %int_step ]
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
  %imsb0 = select i1 %im2, i64 1, i64 0
  %imsb1 = select i1 %im4, i64 2, i64 %imsb0
  %imsb = select i1 %im8, i64 3, i64 %imsb1
  %il1 = and i32 %in, 1
  %il2 = and i32 %in, 2
  %il4 = and i32 %in, 4
  %il1b = icmp ne i32 %il1, 0
  %il2b = icmp ne i32 %il2, 0
  %il4b = icmp ne i32 %il4, 0
  %ilsb0 = select i1 %il4b, i64 2, i64 3
  %ilsb1 = select i1 %il2b, i64 1, i64 %ilsb0
  %ilsb = select i1 %il1b, i64 0, i64 %ilsb1
  %dsh = shl i64 %didx, 2
  %base = sub i64 0, %dsh
  %bhi = add i64 %base, %imsb
  %blo = add i64 %base, %ilsb
  %no_nz_yet = icmp eq i32 %snz, 0
  %first_nz = and i1 %inz, %no_nz_yet
  %hir_n = select i1 %first_nz, i64 %bhi, i64 %hir
  %lor_n = select i1 %inz, i64 %blo, i64 %lor
  %snz_n = select i1 %inz, i32 1, i32 %snz
  %idigs1 = add i64 %idigs, 1
  %didx1 = add i64 %didx, 1
  %i1 = add i32 %i, 1
  br label %int_loop
chk_dot:
  %has_id = icmp sgt i64 %idigs, 0
  %is_dot = icmp eq i8 %ic, 46 ; '.' (required by LLVM 23 C99 hex float)
  %dot_ok = and i1 %has_id, %is_dot
  br i1 %dot_ok, label %frac_init, label %ret0
frac_init:
  %fi0 = add i32 %i, 1
  br label %frac_loop
frac_loop:
  %fi = phi i32 [ %fi0, %frac_init ], [ %fi1, %frac_step ]
  %fdidx = phi i64 [ %didx, %frac_init ], [ %fdidx1, %frac_step ]
  %fsnz = phi i32 [ %snz, %frac_init ], [ %fsnz_n, %frac_step ]
  %fhir = phi i64 [ %hir, %frac_init ], [ %fhir_n, %frac_step ]
  %flor = phi i64 [ %lor, %frac_init ], [ %flor_n, %frac_step ]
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
  %fmsb0 = select i1 %fm2, i64 1, i64 0
  %fmsb1 = select i1 %fm4, i64 2, i64 %fmsb0
  %fmsb = select i1 %fm8, i64 3, i64 %fmsb1
  %fl1 = and i32 %fn, 1
  %fl2 = and i32 %fn, 2
  %fl4 = and i32 %fn, 4
  %fl1b = icmp ne i32 %fl1, 0
  %fl2b = icmp ne i32 %fl2, 0
  %fl4b = icmp ne i32 %fl4, 0
  %flsb0 = select i1 %fl4b, i64 2, i64 3
  %flsb1 = select i1 %fl2b, i64 1, i64 %flsb0
  %flsb = select i1 %fl1b, i64 0, i64 %flsb1
  %fdsh = shl i64 %fdidx, 2
  %fbase = sub i64 0, %fdsh
  %fbhi = add i64 %fbase, %fmsb
  %fblo = add i64 %fbase, %flsb
  %fno_nz = icmp eq i32 %fsnz, 0
  %ffirst = and i1 %fnz, %fno_nz
  %fhir_n = select i1 %ffirst, i64 %fbhi, i64 %fhir
  %flor_n = select i1 %fnz, i64 %fblo, i64 %flor
  %fsnz_n = select i1 %fnz, i32 1, i32 %fsnz
  %fdidx1 = add i64 %fdidx, 1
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
  %ev = phi i64 [ 0, %p_rd_sign ], [ %ev_n, %eloop_step ]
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
  %edv64 = zext i8 %edv to i64
  %ev_ok = icmp slt i64 %ev, 100000000000
  %ev10 = mul i64 %ev, 10
  %ev_add = add i64 %ev10, %edv64
  %ev_n = select i1 %ev_ok, i64 %ev_add, i64 100000000000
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
  %ev_neg = sub i64 0, %ev
  %pexp = select i1 %eneg, i64 %ev_neg, i64 %ev
  %idm1 = sub i64 %idigs, 1
  %ish = shl i64 %idm1, 2
  %shift = add i64 %ish, %pexp
  %hi = add i64 %fhir, %shift
  %lo = add i64 %flor, %shift
  %span = sub i64 %hi, %lo
  %ok_hi = icmp sle i64 %hi, 127
  %ok_lo = icmp sge i64 %lo, -149
  %ok_sp = icmp sle i64 %span, 23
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
;   2 = invalid special float literal (e.g. Inf, NaN, +Inf, +nan, +nan(), +snan(0x), +snan(0x0), >22-bit payload)
define internal i32 @check_special_float(ptr captures(address_is_null) %tp, i32 %tlen) nounwind memory(read) {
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
  %lo1 = call i8 @lml_ascii_lower(i8 %c1)
  %a1 = icmp uge i8 %lo1, 97
  %a2 = icmp ule i8 %lo1, 122
  %is_a = and i1 %a1, %a2
  br i1 %is_a, label %signed_match, label %ret0
signed_match:
  %rlen = sub i32 %tlen, 1
  %m_inf = call i32 @lml_slice_eq_cstr(ptr %rest, i32 %rlen, ptr @kw_inf, i32 0)
  %m_qnan = call i32 @lml_slice_eq_cstr(ptr %rest, i32 %rlen, ptr @kw_qnan, i32 0)
  %m_iq = or i32 %m_inf, %m_qnan
  %ok_iq = icmp ne i32 %m_iq, 0
  br i1 %ok_iq, label %ret1, label %chk_nan_pay
chk_nan_pay:
  %p_nan = call i32 @lml_slice_starts_with_cstr(ptr %rest, i32 %rlen, ptr @kw_nan_pfx, i32 0)
  %is_np = icmp ne i32 %p_nan, 0
  br i1 %is_np, label %pay_scan_n, label %chk_snan_pay
pay_scan_n:
  br label %pay_verify
chk_snan_pay:
  %p_snan = call i32 @lml_slice_starts_with_cstr(ptr %rest, i32 %rlen, ptr @kw_snan_pfx, i32 0)
  %is_sp = icmp ne i32 %p_snan, 0
  br i1 %is_sp, label %pay_scan_s, label %ret2
pay_scan_s:
  br label %pay_verify
pay_verify:
  %pstart = phi i32 [ 6, %pay_scan_n ], [ 7, %pay_scan_s ]
  %is_snan = phi i1 [ false, %pay_scan_n ], [ true, %pay_scan_s ]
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
  %pay = phi i32 [ 0, %chk_rp ], [ %pay_n, %pay_step ]
  %pdone = icmp sge i32 %pi, %pend
  br i1 %pdone, label %pay_check, label %pay_rd
pay_rd:
  %pi64 = zext i32 %pi to i64
  %pip = getelementptr i8, ptr %rest, i64 %pi64
  %pic = load i8, ptr %pip, align 1
  %pn = call i32 @hex_nibble(i8 %pic)
  %pbad = icmp slt i32 %pn, 0
  br i1 %pbad, label %ret2, label %pay_step
pay_step:
  ; IEEE-754 binary32 NaN payload is 22 bits (0x0..0x3fffff).
  %will_ov = icmp ugt i32 %pay, 262143
  %pay_sh = shl i32 %pay, 4
  %pay_n = or i32 %pay_sh, %pn
  %pi1 = add i32 %pi, 1
  br i1 %will_ov, label %ret2, label %pay_loop
pay_check:
  ; Signaling NaN requires a non-zero payload (zero payload encodes infinity).
  %zero_pay = icmp eq i32 %pay, 0
  %bad_snan = and i1 %is_snan, %zero_pay
  br i1 %bad_snan, label %ret2, label %ret1

unsigned_chk:
  %u1 = call i32 @lml_slice_eq_cstr(ptr %tp, i32 %tlen, ptr @kw_inf, i32 1)
  %u2 = call i32 @lml_slice_eq_cstr(ptr %tp, i32 %tlen, ptr @kw_nan, i32 1)
  %u3 = call i32 @lml_slice_eq_cstr(ptr %tp, i32 %tlen, ptr @kw_qnan, i32 1)
  %u4 = call i32 @lml_slice_eq_cstr(ptr %tp, i32 %tlen, ptr @kw_snan, i32 1)
  %u5 = call i32 @lml_slice_starts_with_cstr(ptr %tp, i32 %tlen, ptr @kw_nan_lp, i32 1)
  %u6 = call i32 @lml_slice_starts_with_cstr(ptr %tp, i32 %tlen, ptr @kw_snan_lp, i32 1)
  %ua = or i32 %u1, %u2
  %ub = or i32 %u3, %u4
  %uc = or i32 %u5, %u6
  %uab = or i32 %ua, %ub
  %uany = or i32 %uab, %uc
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
define internal i32 @lint_check_float_tok(ptr %filename, i32 %line_no, ptr captures(address_is_null) %tp, i32 %tlen, i32 %quiet) nounwind {
entry:
  %dval = alloca i32, align 8
  %tok = alloca [128 x i8], align 1
  %ok1 = icmp sgt i32 %tlen, 0
  br i1 %ok1, label %inspect, label %ret0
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
  call i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_f0x, ptr %tp, i32 %tlen, i32 %quiet)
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
  call i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_spec, ptr %tp, i32 %tlen, i32 %quiet)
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
  call i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_c99, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1

chk_dbl_hex:
  ; Raw 64-bit double-encoded hex for float: must be lowercase `0x` + exactly 16 hex digits
  %len18 = icmp eq i32 %tlen, 18
  %dh_hdr = and i1 %x_lo, %len18
  br i1 %dh_hdr, label %parse_hex, label %err_hex_bad
err_hex_bad:
  call i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_hex_bad, ptr %tp, i32 %tlen, i32 %quiet)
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
  br i1 %bad_sp, label %bad_special, label %ret0
chk_hex_fin:
  %hd_raw = bitcast i64 %hval to double
  %hf_r = fptrunc double %hd_raw to float
  %hd_fix = fpext float %hf_r to double
  %hfix_i = bitcast double %hd_fix to i64
  %bad_h = icmp ne i64 %hval, %hfix_i
  br i1 %bad_h, label %hex_range, label %ret0
hex_range:
  %hex_bits = bitcast float %hf_r to i32
  %abs = and i32 %hex_bits, 2147483647
  %under = icmp eq i32 %abs, 0
  %over = icmp eq i32 %abs, 2139095040
  %outside = or i1 %under, %over
  br i1 %outside, label %range, label %suggest
bad_special:
  call i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_hex1, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1
try_dec:
  %status = call i32 @parse_decimal_f32(ptr %tp, i32 %tlen, ptr %dval)
  switch i32 %status, label %ret0 [
    i32 1, label %inexact
    i32 2, label %range
    i32 3, label %malformed
  ]
malformed:
  call i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_dec_bad, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1
range:
  call i32 @emit_lint_tok_err(ptr %filename, i32 %line_no, ptr @m_err_float_oor, ptr %tp, i32 %tlen, i32 %quiet)
  ret i32 1
inexact:
  %bits = load i32, ptr %dval, align 4
  br label %suggest
suggest:
  %fix = phi i32 [ %bits, %inexact ], [ %hex_bits, %hex_range ]
  %msg = phi ptr [ @m_err_float1, %inexact ], [ @m_err_hex1, %hex_range ]
  %silent = icmp ne i32 %quiet, 0
  br i1 %silent, label %ret1, label %print
print:
  call i32 @emit_lint_loc(ptr %filename, i32 %line_no)
  call void @cli_err(ptr %msg)
  %clen = call i32 @llvm.umin.i32(i32 %tlen, i32 127)
  %n = zext i32 %clen to i64
  call void @llvm.memcpy.p0.p0.i64(ptr %tok, ptr %tp, i64 %n, i1 false)
  %z = getelementptr i8, ptr %tok, i64 %n
  store i8 0, ptr %z, align 1
  call void @cli_err(ptr %tok)
  ; Reuse the token buffer for exactly eight digits, including leading zeros.
  %end = getelementptr i8, ptr %tok, i64 8
  store i8 0, ptr %end, align 1
  br label %hex
hex:
  %pos = phi i32 [ 8, %print ], [ %prev, %hex ]
  %rest = phi i32 [ %fix, %print ], [ %shifted, %hex ]
  %prev = sub i32 %pos, 1
  %index = and i32 %rest, 15
  %src = getelementptr i8, ptr @hex_digits, i32 %index
  %digit = load i8, ptr %src, align 1
  %dst = getelementptr i8, ptr %tok, i32 %prev
  store i8 %digit, ptr %dst, align 1
  %shifted = lshr i32 %rest, 4
  %last = icmp eq i32 %prev, 0
  br i1 %last, label %emit, label %hex
emit:
  call void @cli_err(ptr @m_err_float2)
  call void @cli_err(ptr %tok)
  call void @cli_err(ptr @m_nl)
  br label %ret1
ret1:
  ret i32 1
ret0:
  ret i32 0
}

declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1 immarg)

; Shared file lexer. A token stores [begin,end), starting line, first byte
; (0 = EOF, 1 = lexical error), and ending line for multiline strings.
; Lookahead copies this cursor without affecting the caller's position.
%Tok = type { ptr, ptr, i32, i8, i32 }

define internal i32 @distance(ptr %p, ptr %end) nounwind memory(none) {
entry:
  %a = ptrtoint ptr %p to i64
  %b = ptrtoint ptr %end to i64
  %diff = sub i64 %b, %a
  %n = trunc i64 %diff to i32
  ret i32 %n
}

define internal i32 @tok_size(%Tok %t) nounwind memory(none) {
entry:
  %a = extractvalue %Tok %t, 0
  %b = extractvalue %Tok %t, 1
  %n = call i32 @distance(ptr %a, ptr %b)
  ret i32 %n
}

define internal i1 @tok_eq(%Tok %t, ptr captures(address_is_null) %kw) nounwind memory(read) {
entry:
  %p = extractvalue %Tok %t, 0
  %n = call i32 @tok_size(%Tok %t)
  %r = call i32 @lml_slice_eq_cstr(ptr %p, i32 %n, ptr %kw, i32 0)
  %yes = icmp ne i32 %r, 0
  ret i1 %yes
}

define internal %Tok @next(%Tok %t, ptr %limit) nounwind memory(read) {
entry:
  %p = extractvalue %Tok %t, 1
  %line = extractvalue %Tok %t, 4
  %r = call %Tok @lex(ptr %p, ptr %limit, i32 %line)
  ret %Tok %r
}

define internal %Tok @lex(ptr %data, ptr %limit, i32 %line) nounwind memory(read) {
entry:
  br label %skip
skip:
  %p = phi ptr [ %data, %entry ], [ %after, %advance ], [ %after2, %pair ]
  %ln = phi i32 [ %line, %entry ], [ %ln1, %advance ], [ %ln1, %pair ]
  %mode = phi i8 [ 0, %entry ], [ %mode1, %advance ], [ %pairmode, %pair ]
  %origin = phi ptr [ %data, %entry ], [ %base, %advance ], [ %base, %pair ]
  %startline = phi i32 [ %line, %entry ], [ %row, %advance ], [ %row, %pair ]
  %normal = icmp eq i8 %mode, 0
  %base = select i1 %normal, ptr %p, ptr %origin
  %row = select i1 %normal, i32 %ln, i32 %startline
  %at_end = icmp uge ptr %p, %limit
  br i1 %at_end, label %eof, label %read
read:
  %c = load i8, ptr %p, align 1
  %after = getelementptr i8, ptr %p, i32 1
  %more = icmp ult ptr %after, %limit
  %safe = select i1 %more, ptr %after, ptr %p
  %peek = load i8, ptr %safe, align 1
  %cr = icmp eq i8 %c, 13
  %lf = icmp eq i8 %c, 10
  %newline = or i1 %cr, %lf
  %delta = zext i1 %newline to i32
  %ln1 = add i32 %ln, %delta
  %lf2 = icmp eq i8 %peek, 10
  %crlf = and i1 %cr, %lf2
  switch i8 %mode, label %normal_char [
    i8 59, label %comment
    i8 47, label %block
    i8 34, label %string
  ]
comment:
  br i1 %newline, label %space, label %stay
block:
  %star = icmp eq i8 %c, 42
  %slash2 = icmp eq i8 %peek, 47
  %close = and i1 %star, %slash2
  br i1 %close, label %pair, label %stay
string:
  %quote = icmp eq i8 %c, 34
  br i1 %quote, label %quoted, label %stay
normal_char:
  switch i8 %c, label %word_test [
    i8 32, label %space
    i8 9, label %space
    i8 10, label %space
    i8 13, label %space
    i8 59, label %enter
    i8 47, label %slash
    i8 34, label %enter
    i8 37, label %sigil
    i8 64, label %sigil
    i8 33, label %sigil
    i8 36, label %sigil
    i8 35, label %sigil
    i8 43, label %word
    i8 0, label %single
    i8 1, label %single
  ]
slash:
  %star2 = icmp eq i8 %peek, 42
  br i1 %star2, label %pair, label %single
sigil:
  %q2 = icmp eq i8 %peek, 34
  br i1 %q2, label %pair, label %word
space:
  br i1 %crlf, label %pair, label %advance
stay:
  br i1 %crlf, label %pair, label %advance
enter:
  br label %advance
advance:
  %mode1 = phi i8 [ 0, %space ], [ %mode, %stay ], [ %c, %enter ]
  br label %skip
pair:
  %pairmode = phi i8 [ 0, %block ], [ 47, %slash ], [ 34, %sigil ], [ 0, %space ], [ %mode, %stay ]
  %after2 = getelementptr i8, ptr %after, i32 1
  br label %skip

word_test:
  %ident = call i32 @is_ident_ch(i8 %c)
  %yes = icmp ne i32 %ident, 0
  br i1 %yes, label %word, label %single
word:
  br label %scan
scan:
  %q = phi ptr [ %after, %word ], [ %q1, %step ]
  %done = icmp eq ptr %q, %limit
  br i1 %done, label %result, label %inspect
inspect:
  %d = load i8, ptr %q, align 1
  %id = call i32 @is_ident_ch(i8 %d)
  %id_ok = icmp ne i32 %id, 0
  %plus = icmp eq i8 %d, 43
  %nul = icmp eq i8 %d, 0
  %extra = or i1 %plus, %nul
  %cont = or i1 %id_ok, %extra
  br i1 %cont, label %step, label %result
step:
  %q1 = getelementptr i8, ptr %q, i32 1
  br label %scan
single:
  %invalid = icmp ult i8 %c, 2
  %kind = select i1 %invalid, i8 1, i8 %c
  br label %result
quoted:
  %first = load i8, ptr %base, align 1
  br label %result
eof:
  %broken = icmp eq i8 %mode, 47
  %open = icmp eq i8 %mode, 34
  %bad = or i1 %broken, %open
  %status = zext i1 %bad to i8
  br label %result
result:
  %stop = phi ptr [ %after, %single ], [ %after, %quoted ], [ %limit, %eof ], [ %q, %scan ], [ %q, %inspect ]
  %tag = phi i8 [ %kind, %single ], [ %first, %quoted ], [ %status, %eof ], [ %c, %scan ], [ %c, %inspect ]
  %begin = phi ptr [ %p, %single ], [ %base, %quoted ], [ %limit, %eof ], [ %p, %scan ], [ %p, %inspect ]
  %a = insertvalue %Tok poison, ptr %begin, 0
  %b = insertvalue %Tok %a, ptr %stop, 1
  %x = insertvalue %Tok %b, i32 %row, 2
  %y = insertvalue %Tok %x, i8 %tag, 3
  %z = insertvalue %Tok %y, i32 %ln, 4
  ret %Tok %z
}

define internal i8 @closer(i8 %ch) nounwind memory(none) {
entry:
  switch i8 %ch, label %no [
    i8 40, label %round
    i8 91, label %square
    i8 123, label %brace
    i8 60, label %angle
  ]
round:
  ret i8 41
square:
  ret i8 93
brace:
  ret i8 125
angle:
  ret i8 62
no:
  ret i8 0
}

; Return the last token of one atom or balanced group. Malformed groups
; produce an error token. Bound recursion on untrusted input.
define internal %Tok @group_end(%Tok %t, ptr %limit) nounwind memory(read) {
entry:
  %r = call %Tok @match_group(%Tok %t, ptr %limit, i32 256)
  ret %Tok %r
}

define internal %Tok @match_group(%Tok %t, ptr %limit, i32 %budget) nounwind memory(read) {
entry:
  %k = extractvalue %Tok %t, 3
  %close = call i8 @closer(i8 %k)
  %atom = icmp eq i8 %close, 0
  br i1 %atom, label %plain, label %check
plain:
  ret %Tok %t
check:
  %too_deep = icmp eq i32 %budget, 0
  %less = sub i32 %budget, 1
  br i1 %too_deep, label %error, label %loop
loop:
  %prev = phi %Tok [ %t, %check ], [ %last, %nested ]
  %cur = call %Tok @next(%Tok %prev, ptr %limit)
  %c = extractvalue %Tok %cur, 3
  %end = icmp eq i8 %c, %close
  br i1 %end, label %found, label %test
test:
  switch i8 %c, label %nested [
    i8 0, label %error
    i8 1, label %error
    i8 41, label %error
    i8 93, label %error
    i8 125, label %error
    i8 62, label %error
  ]
nested:
  %last = call %Tok @match_group(%Tok %cur, ptr %limit, i32 %less)
  %fail_kind = extractvalue %Tok %last, 3
  %fail = icmp eq i8 %fail_kind, 1
  br i1 %fail, label %error, label %loop
found:
  ret %Tok %cur
error:
  %err = insertvalue %Tok %t, i8 1, 3
  ret %Tok %err
}

; Skip sigil and surrounding quotes. Keep numbered slots distinct from
; quoted digit strings. Only names, never arbitrary string data, are decoded.
define internal %Tok @name_content(%Tok %t) nounwind memory(read) {
entry:
  %content = call %Tok @identifier_content(%Tok %t, i32 1)
  %kind = extractvalue %Tok %content, 3
  %slot = icmp eq i8 %kind, 35
  br i1 %slot, label %digits, label %named
digits:
  ; %01 and %1 denote the same slot. Quoted digits are ordinary names.
  %number = call %Tok @abi_decimal(%Tok %content)
  %canonical = insertvalue %Tok %number, i8 35, 3
  ret %Tok %canonical
named:
  ret %Tok %content
}

define internal i1 @numbered_id(%Tok %t) nounwind memory(read) {
entry:
  %content = call %Tok @identifier_content(%Tok %t, i32 1)
  %kind = extractvalue %Tok %content, 3
  %numbered = icmp eq i8 %kind, 35
  ret i1 %numbered
}

define internal %Tok @identifier_content(%Tok %t, i32 %sigil) nounwind memory(read) {
entry:
  %a = extractvalue %Tok %t, 0
  %b = extractvalue %Tok %t, 1
  %p = getelementptr i8, ptr %a, i32 %sigil
  %empty = icmp eq ptr %p, %b
  br i1 %empty, label %bad, label %check
check:
  %c = load i8, ptr %p, align 1
  %quoted = icmp eq i8 %c, 34
  %d = sub i8 %c, 48
  %slot = icmp ult i8 %d, 10
  %tag = select i1 %slot, i8 35, i8 46
  %skip = zext i1 %quoted to i32
  %back = sub i32 0, %skip
  %first = getelementptr i8, ptr %p, i32 %skip
  %last = getelementptr i8, ptr %b, i32 %back
  %x = insertvalue %Tok %t, ptr %first, 0
  %y = insertvalue %Tok %x, ptr %last, 1
  %r = insertvalue %Tok %y, i8 %tag, 3
  ret %Tok %r
bad:
  %e = insertvalue %Tok %t, ptr %b, 0
  ret %Tok %e
}

; Consume one byte, including LLVM hexadecimal and backslash escapes.
define internal { i8, ptr } @decode(ptr %p, ptr %limit) nounwind memory(read) {
entry:
  %c = load i8, ptr %p, align 1
  %q = getelementptr i8, ptr %p, i32 1
  %esc = icmp eq i8 %c, 92
  %more = icmp ult ptr %q, %limit
  %try = and i1 %esc, %more
  br i1 %try, label %escape, label %done
escape:
  %a = load i8, ptr %q, align 1
  %r = getelementptr i8, ptr %q, i32 1
  %slash = icmp eq i8 %a, 92
  br i1 %slash, label %done, label %check
check:
  %two = icmp ult ptr %r, %limit
  br i1 %two, label %hex, label %done
hex:
  %b = load i8, ptr %r, align 1
  %hi = call i32 @hex_nibble(i8 %a)
  %lo = call i32 @hex_nibble(i8 %b)
  %both = or i32 %hi, %lo
  %valid = icmp sge i32 %both, 0
  %h = shl i32 %hi, 4
  %v = or i32 %h, %lo
  %byte = trunc i32 %v to i8
  %after = getelementptr i8, ptr %r, i32 1
  %next = select i1 %valid, ptr %after, ptr %q
  %value = select i1 %valid, i8 %byte, i8 %c
  br label %done
done:
  %ch = phi i8 [ %c, %entry ], [ %c, %escape ], [ %c, %check ], [ %value, %hex ]
  %end = phi ptr [ %q, %entry ], [ %r, %escape ], [ %q, %check ], [ %next, %hex ]
  %x = insertvalue { i8, ptr } poison, i8 %ch, 0
  %y = insertvalue { i8, ptr } %x, ptr %end, 1
  ret { i8, ptr } %y
}

; Assembler file reads bypass the object and link caches. Match even
; LLVM-escaped directives. False positives (e.g. in comments) cost a rebuild
; but never require opening or interpreting assembler paths in the CLI.
@incbin_suffix = private constant [6 x i8] c"incbin"
@include_suffix = private constant [7 x i8] c"include"

define internal i1 @asm_suffix(ptr %start, ptr %limit, ptr %suffix, i32 %n) nounwind memory(read) {
entry:
  br label %loop
loop:
  %p = phi ptr [ %start, %entry ], [ %next, %advance ]
  %i = phi i32 [ 0, %entry ], [ %j, %advance ]
  %end = icmp uge ptr %p, %limit
  br i1 %end, label %no, label %compare
compare:
  %pair = call { i8, ptr } @decode(ptr %p, ptr %limit)
  %c = extractvalue { i8, ptr } %pair, 0
  %next = extractvalue { i8, ptr } %pair, 1
  %lower = or i8 %c, 32
  %q = getelementptr i8, ptr %suffix, i32 %i
  %expected = load i8, ptr %q
  %match = icmp eq i8 %lower, %expected
  br i1 %match, label %advance, label %no
advance:
  %j = add i32 %i, 1
  %done = icmp eq i32 %j, %n
  br i1 %done, label %yes, label %loop
yes:
  ret i1 true
no:
  ret i1 false
}

define hidden i1 @cli_asm_reads_files(ptr %data, i32 %len) nounwind memory(read) {
entry:
  %limit = getelementptr i8, ptr %data, i32 %len
  br label %loop
loop:
  %p = phi ptr [ %data, %entry ], [ %next, %advance ]
  %end = icmp uge ptr %p, %limit
  br i1 %end, label %no, label %read
read:
  %pair = call { i8, ptr } @decode(ptr %p, ptr %limit)
  %c = extractvalue { i8, ptr } %pair, 0
  %next = extractvalue { i8, ptr } %pair, 1
  %dot = icmp eq i8 %c, 46
  br i1 %dot, label %check, label %advance
check:
  %bin = call i1 @asm_suffix(ptr %next, ptr %limit, ptr @incbin_suffix, i32 6)
  %inc = call i1 @asm_suffix(ptr %next, ptr %limit, ptr @include_suffix, i32 7)
  %found = or i1 %bin, %inc
  br i1 %found, label %yes, label %advance
advance:
  br label %loop
yes:
  ret i1 true
no:
  ret i1 false
}

; Recognize the floating-point overload suffix, optionally preceded by a
; fixed or scalable vector width. Bound only this suffix, never a symbol.
define internal i1 @float_overload(ptr %p, ptr %end) nounwind memory(read) {
entry:
  %suffix = alloca [24 x i8], align 1
  br label %read
read:
  %cur = phi ptr [ %p, %entry ], [ %next, %copy ]
  %i = phi i32 [ 0, %entry ], [ %i1, %copy ]
  %done = icmp eq ptr %cur, %end
  br i1 %done, label %classify, label %check
check:
  %full = icmp eq i32 %i, 24
  br i1 %full, label %no, label %copy
copy:
  %pair = call { i8, ptr } @decode(ptr %cur, ptr %end)
  %c = extractvalue { i8, ptr } %pair, 0
  %next = extractvalue { i8, ptr } %pair, 1
  %dst = getelementptr i8, ptr %suffix, i32 %i
  store i8 %c, ptr %dst, align 1
  %i1 = add i32 %i, 1
  br label %read
classify:
  %fixed = call i32 @lml_slice_starts_with_cstr(ptr %suffix, i32 %i, ptr @kw_v, i32 0)
  %scalable = call i32 @lml_slice_starts_with_cstr(ptr %suffix, i32 %i, ptr @kw_nxv, i32 0)
  %nx = icmp ne i32 %scalable, 0
  %off = select i1 %nx, i32 3, i32 %fixed
  %scalar = icmp eq i32 %off, 0
  br i1 %scalar, label %element, label %width
width:
  %j = phi i32 [ %off, %classify ], [ %j1, %digit ]
  %at_end = icmp eq i32 %j, %i
  br i1 %at_end, label %no, label %digit
digit:
  %jp = getelementptr i8, ptr %suffix, i32 %j
  %ch = load i8, ptr %jp, align 1
  %d = sub i8 %ch, 48
  %num = icmp ult i8 %d, 10
  %j1 = add i32 %j, 1
  br i1 %num, label %width, label %check_width
check_width:
  %missing = icmp eq i32 %off, %j
  br i1 %missing, label %no, label %element
element:
  %start = phi i32 [ 0, %classify ], [ %j, %check_width ]
  %a = getelementptr i8, ptr %suffix, i32 %start
  %b = getelementptr i8, ptr %suffix, i32 %i
  %x = insertvalue %Tok zeroinitializer, ptr %a, 0
  %t = insertvalue %Tok %x, ptr %b, 1
  %valid_0 = call i1 @tok_eq(%Tok %t, ptr @kw_f16)
  %valid_1 = call i1 @tok_eq(%Tok %t, ptr @kw_bf16)
  %valid_any1 = or i1 %valid_0, %valid_1
  %valid_2 = call i1 @tok_eq(%Tok %t, ptr @kw_f32)
  %valid_any2 = or i1 %valid_any1, %valid_2
  %valid_3 = call i1 @tok_eq(%Tok %t, ptr @kw_f64)
  %valid_any3 = or i1 %valid_any2, %valid_3
  %valid_4 = call i1 @tok_eq(%Tok %t, ptr @kw_f80)
  %valid_any4 = or i1 %valid_any3, %valid_4
  %valid_5 = call i1 @tok_eq(%Tok %t, ptr @kw_f128)
  %valid_any5 = or i1 %valid_any4, %valid_5
  %valid_6 = call i1 @tok_eq(%Tok %t, ptr @kw_ppcf128)
  %valid = or i1 %valid_any5, %valid_6
  ret i1 %valid
no:
  ret i1 false
}

define internal i1 @intrinsic_name(%Tok %name, ptr %kw) nounwind memory(read) {
entry:
  %a = extractvalue %Tok %name, 0
  %b = extractvalue %Tok %name, 1
  %first = getelementptr i8, ptr %kw, i32 1
  br label %loop
loop:
  %p = phi ptr [ %a, %entry ], [ %q, %step ]
  %s = phi ptr [ %first, %entry ], [ %s1, %step ]
  %c = load i8, ptr %s, align 1
  %end = icmp eq i8 %c, 0
  %done = icmp uge ptr %p, %b
  br i1 %done, label %finish, label %read
read:
  %pair = call { i8, ptr } @decode(ptr %p, ptr %b)
  %byte = extractvalue { i8, ptr } %pair, 0
  %q = extractvalue { i8, ptr } %pair, 1
  br i1 %end, label %suffix, label %step
step:
  %same = icmp eq i8 %byte, %c
  %s1 = getelementptr i8, ptr %s, i32 1
  br i1 %same, label %loop, label %no
suffix:
  %dot = icmp eq i8 %byte, 46
  %more = icmp ult ptr %q, %b
  %dotted = and i1 %dot, %more
  br i1 %dotted, label %check_suffix, label %no
check_suffix:
  %overload = call i1 @float_overload(ptr %q, ptr %b)
  ret i1 %overload
finish:
  ret i1 %end
no:
  ret i1 false
}

; Find the argument list of a definition, declaration or call. Skip type
; and attribute groups. A local followed by '(' can also be a return type
; in an explicit function type, in which case the callee still follows.
define internal %Tok @find_callee(%Tok %first, ptr %limit, i1 %call) nounwind memory(read) {
entry:
  br label %loop
loop:
  %t = phi %Tok [ %first, %entry ], [ %after, %advance ]
  %k = extractvalue %Tok %t, 3
  switch i8 %k, label %check [
    i8 0, label %invalid
    i8 1, label %invalid
    i8 125, label %invalid
    i8 64, label %found
    i8 37, label %indirect
    i8 34, label %indirect
  ]
check:
  %boundary_0 = call i1 @tok_eq(%Tok %t, ptr @kw_define)
  %boundary_1 = call i1 @tok_eq(%Tok %t, ptr @kw_declare)
  %boundary_any1 = or i1 %boundary_0, %boundary_1
  %boundary_2 = call i1 @tok_eq(%Tok %t, ptr @kw_attributes)
  %boundary = or i1 %boundary_any1, %boundary_2
  br i1 %boundary, label %invalid, label %skip
indirect:
  br i1 %call, label %local, label %skip
local:
  %lp = call %Tok @next(%Tok %t, ptr %limit)
  %paren_kind = extractvalue %Tok %lp, 3
  %paren = icmp eq i8 %paren_kind, 40
  br i1 %paren, label %look, label %skip
look:
  %rp = call %Tok @group_end(%Tok %lp, ptr %limit)
  %following = call %Tok @next(%Tok %rp, ptr %limit)
  %global_kind = extractvalue %Tok %following, 3
  %global = icmp eq i8 %global_kind, 64
  %fp_kind = extractvalue %Tok %following, 3
  %fp = icmp eq i8 %fp_kind, 37
  %asm = call i1 @tok_eq(%Tok %following, ptr @kw_asm)
  %symbol = or i1 %global, %fp
  %after_symbol = call %Tok @next(%Tok %following, ptr %limit)
  %actual_args_kind = extractvalue %Tok %after_symbol, 3
  %actual_args = icmp eq i8 %actual_args_kind, 40
  %named = and i1 %symbol, %actual_args
  %explicit = or i1 %named, %asm
  br i1 %explicit, label %skip, label %found
skip:
  %last = call %Tok @group_end(%Tok %t, ptr %limit)
  %error_kind = extractvalue %Tok %last, 3
  %error = icmp eq i8 %error_kind, 1
  br i1 %error, label %invalid, label %advance
advance:
  %after = call %Tok @next(%Tok %last, ptr %limit)
  %again_kind = extractvalue %Tok %after, 3
  %again = icmp eq i8 %again_kind, 40
  %closed_kind = extractvalue %Tok %last, 3
  %closed = icmp eq i8 %closed_kind, 41
  %expr = and i1 %again, %closed
  %target = and i1 %call, %expr
  br i1 %target, label %expression, label %loop
expression:
  ret %Tok %last
found:
  ret %Tok %t
invalid:
  %err = insertvalue %Tok %t, i8 1, 3
  ret %Tok %err
}

; Prefix/prologue operands consist of a type and a constant. Either can
; contain an entire aggregate, including braces before the function body.
define internal %Tok @body_start(%Tok %rp, ptr %limit) nounwind memory(read) {
entry:
  br label %loop
loop:
  %prev = phi %Tok [ %rp, %entry ], [ %last, %step ]
  %cur = call %Tok @next(%Tok %prev, ptr %limit)
  %k = extractvalue %Tok %cur, 3
  switch i8 %k, label %check [
    i8 123, label %found
    i8 0, label %fail
    i8 1, label %fail
    i8 125, label %fail
  ]
check:
  %boundary_0 = call i1 @tok_eq(%Tok %cur, ptr @kw_define)
  %boundary_1 = call i1 @tok_eq(%Tok %cur, ptr @kw_declare)
  %boundary_any1 = or i1 %boundary_0, %boundary_1
  %boundary_2 = call i1 @tok_eq(%Tok %cur, ptr @kw_attributes)
  %boundary = or i1 %boundary_any1, %boundary_2
  br i1 %boundary, label %fail, label %classify
classify:
  %typed_0 = call i1 @tok_eq(%Tok %cur, ptr @kw_prefix)
  %typed_1 = call i1 @tok_eq(%Tok %cur, ptr @kw_prologue)
  %typed_any1 = or i1 %typed_0, %typed_1
  %typed_2 = call i1 @tok_eq(%Tok %cur, ptr @kw_personality)
  %typed = or i1 %typed_any1, %typed_2
  br i1 %typed, label %operand, label %step
operand:
  %ty = call %Tok @next(%Tok %cur, ptr %limit)
  %type_end = call %Tok @group_end(%Tok %ty, ptr %limit)
  %bad = extractvalue %Tok %type_end, 3
  %invalid = icmp ult i8 %bad, 2
  br i1 %invalid, label %fail, label %value
value:
  %val = call %Tok @next(%Tok %type_end, ptr %limit)
  br label %step
step:
  %item = phi %Tok [ %val, %value ], [ %cur, %classify ]
  %last = call %Tok @group_end(%Tok %item, ptr %limit)
  %tag = extractvalue %Tok %last, 3
  %missing = icmp ult i8 %tag, 2
  br i1 %missing, label %fail, label %loop
found:
  ret %Tok %cur
fail:
  %err = insertvalue %Tok %cur, i8 1, 3
  ret %Tok %err
}

; Only nan and snan payloads extend a literal past an opening parenthesis.
define internal %Tok @literal_end(%Tok %t, ptr %limit) nounwind memory(read) {
entry:
  %p = extractvalue %Tok %t, 0
  %n = call i32 @tok_size(%Tok %t)
  %small = icmp ult i32 %n, 3
  br i1 %small, label %plain, label %check
check:
  %c = extractvalue %Tok %t, 3
  %minus = icmp eq i8 %c, 45
  %plus = icmp eq i8 %c, 43
  %sign = or i1 %minus, %plus
  %skip = zext i1 %sign to i32
  %s = getelementptr i8, ptr %p, i32 %skip
  %len = sub i32 %n, %skip
  %nan = call i32 @lml_slice_eq_cstr(ptr %s, i32 %len, ptr @kw_nan, i32 1)
  %snan = call i32 @lml_slice_eq_cstr(ptr %s, i32 %len, ptr @kw_snan, i32 1)
  %any = or i32 %nan, %snan
  %payload = icmp ne i32 %any, 0
  br i1 %payload, label %look, label %plain
look:
  %lp = call %Tok @next(%Tok %t, ptr %limit)
  %paren_kind = extractvalue %Tok %lp, 3
  %paren = icmp eq i8 %paren_kind, 40
  %a = extractvalue %Tok %t, 1
  %b = extractvalue %Tok %lp, 0
  %adjacent = icmp eq ptr %a, %b
  %open = and i1 %adjacent, %paren
  br i1 %open, label %balance, label %plain
balance:
  %last = call %Tok @group_end(%Tok %lp, ptr %limit)
  ret %Tok %last
plain:
  ret %Tok %t
}

define internal i32 @lint_operand(ptr %file, i32 %quiet, %Tok %t, %Tok %last) nounwind {
entry:
  %p = extractvalue %Tok %t, 0
  %q = extractvalue %Tok %last, 1
  %n = call i32 @distance(ptr %p, ptr %q)
  %line = extractvalue %Tok %t, 2
  %r = call i32 @lint_check_float_tok(ptr %file, i32 %line, ptr %p, i32 %n, i32 %quiet)
  ret i32 %r
}

; Each keyword list ends with an empty string.
define internal i32 @token_position(%Tok %t, ptr captures(address_is_null) %list) nounwind memory(read) {
entry:
  br label %loop
loop:
  %pos = phi i32 [ 1, %entry ], [ %inc, %advance ]
  %word = phi ptr [ %list, %entry ], [ %next_word, %advance ]
  %first = load i8, ptr %word, align 1
  %end = icmp eq i8 %first, 0
  br i1 %end, label %missing, label %compare
compare:
  %match = call i1 @tok_eq(%Tok %t, ptr %word)
  br i1 %match, label %found, label %advance
advance:
  %len = call i32 @lml_str_len(ptr %word)
  %inc = add i32 %pos, 1
  %stride = add i32 %len, 1
  %next_word = getelementptr i8, ptr %word, i32 %stride
  br label %loop
found:
  ret i32 %pos
missing:
  ret i32 0
}

define internal i1 @tok_in(%Tok %t, ptr captures(address_is_null) %list) nounwind memory(read) {
entry:
  %pos = call i32 @token_position(%Tok %t, ptr %list)
  %found = icmp ne i32 %pos, 0
  ret i1 %found
}

; Mode before a scalar float type: 0 single, 1 phi, 2 binary, 3 awaiting
; an fcmp predicate. A vector or aggregate opener clears the mode.
define internal i8 @next_float_mode(i8 %mode, %Tok %t) nounwind memory(read) {
entry:
  %active = icmp ne i8 %mode, 0
  br i1 %active, label %flags, label %opcode
flags:
  %flag = call i1 @tok_in(%Tok %t, ptr @fp_flags)
  br i1 %flag, label %keep, label %check_predicate
keep:
  ret i8 %mode
check_predicate:
  %waiting = icmp eq i8 %mode, 3
  br i1 %waiting, label %predicate, label %opcode
predicate:
  %valid = call i1 @tok_in(%Tok %t, ptr @fcmp_predicates)
  %cmp_mode = select i1 %valid, i8 2, i8 0
  ret i8 %cmp_mode
opcode:
  %k = extractvalue %Tok %t, 3
  switch i8 %k, label %single [
    i8 112, label %check_phi  ; p
    i8 102, label %check_fp   ; f
  ]
check_phi:
  %phi = call i1 @tok_eq(%Tok %t, ptr @kw_phi)
  %phi_mode = zext i1 %phi to i8
  ret i8 %phi_mode
check_fp:
  %cmp = call i1 @tok_eq(%Tok %t, ptr @kw_fcmp)
  %binary = call i1 @tok_in(%Tok %t, ptr @fp_binary_ops)
  %op_mode = select i1 %binary, i8 2, i8 0
  %fp_mode = select i1 %cmp, i8 3, i8 %op_mode
  ret i8 %fp_mode
single:
  ret i8 0
}

; Look ahead from the type without consuming any tokens in the outer
; pass. This also visits typed arguments nested in a float-returning call.
define internal i32 @lint_float_operands(ptr %file, i32 %quiet, %Tok %type, ptr %limit, i8 %mode) nounwind {
entry:
  br label %attrs
attrs:
  %prev = phi %Tok [ %type, %entry ], [ %arg, %attrs ], [ %last, %attr_value ], [ %end_attr, %string_attr ]
  %arg = call %Tok @next(%Tok %prev, ptr %limit)
  %simple_0 = call i1 @tok_eq(%Tok %arg, ptr @kw_noundef)
  %simple_1 = call i1 @tok_eq(%Tok %arg, ptr @kw_inreg)
  %simple_any1 = or i1 %simple_0, %simple_1
  %simple_2 = call i1 @tok_eq(%Tok %arg, ptr @kw_returned)
  %simple_any2 = or i1 %simple_any1, %simple_2
  %simple_3 = call i1 @tok_eq(%Tok %arg, ptr @kw_immarg)
  %simple_any3 = or i1 %simple_any2, %simple_3
  %simple_4 = call i1 @tok_eq(%Tok %arg, ptr @kw_noext)
  %simple_any4 = or i1 %simple_any3, %simple_4
  %simple_5 = call i1 @tok_eq(%Tok %arg, ptr @kw_signext)
  %simple_any5 = or i1 %simple_any4, %simple_5
  %simple_6 = call i1 @tok_eq(%Tok %arg, ptr @kw_zeroext)
  %simple = or i1 %simple_any5, %simple_6
  br i1 %simple, label %attrs, label %complex
complex:
  %compound_0 = call i1 @tok_eq(%Tok %arg, ptr @kw_nofpclass)
  %compound_1 = call i1 @tok_eq(%Tok %arg, ptr @kw_range)
  %compound_any1 = or i1 %compound_0, %compound_1
  %compound_2 = call i1 @tok_eq(%Tok %arg, ptr @kw_align)
  %compound_any2 = or i1 %compound_any1, %compound_2
  %compound_3 = call i1 @tok_eq(%Tok %arg, ptr @kw_alignstack)
  %compound = or i1 %compound_any2, %compound_3
  br i1 %compound, label %attr_value, label %string_test
string_test:
  %quoted_kind = extractvalue %Tok %arg, 3
  %quoted = icmp eq i8 %quoted_kind, 34
  br i1 %quoted, label %string_attr, label %dispatch
string_attr:
  %separator_attr = call %Tok @next(%Tok %arg, ptr %limit)
  %eq_kind = extractvalue %Tok %separator_attr, 3
  %eq = icmp eq i8 %eq_kind, 61
  %str = call %Tok @next(%Tok %separator_attr, ptr %limit)
  %end_attr = select i1 %eq, %Tok %str, %Tok %arg
  br label %attrs
attr_value:
  %value = call %Tok @next(%Tok %arg, ptr %limit)
  %last = call %Tok @group_end(%Tok %value, ptr %limit)
  br label %attrs
dispatch:
  %phi = icmp eq i8 %mode, 1
  br i1 %phi, label %incoming, label %ordinary
incoming:
  %open = phi %Tok [ %arg, %dispatch ], [ %next_open, %more ]
  %count = phi i32 [ 0, %dispatch ], [ %sum, %more ]
  %bracket_kind = extractvalue %Tok %open, 3
  %bracket = icmp eq i8 %bracket_kind, 91
  br i1 %bracket, label %pair, label %done
pair:
  %operand = call %Tok @next(%Tok %open, ptr %limit)
  %stop = call %Tok @literal_end(%Tok %operand, ptr %limit)
  %err = call i32 @lint_operand(ptr %file, i32 %quiet, %Tok %operand, %Tok %stop)
  %sum = add i32 %count, %err
  %close = call %Tok @group_end(%Tok %open, ptr %limit)
  %separator = call %Tok @next(%Tok %close, ptr %limit)
  %comma_kind = extractvalue %Tok %separator, 3
  %comma = icmp eq i8 %comma_kind, 44
  br i1 %comma, label %more, label %finish
more:
  %next_open = call %Tok @next(%Tok %separator, ptr %limit)
  br label %incoming
done:
  ret i32 %count
finish:
  ret i32 %sum
ordinary:
  %end1 = call %Tok @literal_end(%Tok %arg, ptr %limit)
  %one = call i32 @lint_operand(ptr %file, i32 %quiet, %Tok %arg, %Tok %end1)
  ; Only binary instructions share the type across a comma.
  %binary = icmp eq i8 %mode, 2
  br i1 %binary, label %separator_check, label %single
separator_check:
  %sep = call %Tok @next(%Tok %end1, ptr %limit)
  %another_kind = extractvalue %Tok %sep, 3
  %another = icmp eq i8 %another_kind, 44
  br i1 %another, label %second, label %single
second:
  %rhs = call %Tok @next(%Tok %sep, ptr %limit)
  %end2 = call %Tok @literal_end(%Tok %rhs, ptr %limit)
  %two = call i32 @lint_operand(ptr %file, i32 %quiet, %Tok %rhs, %Tok %end2)
  %total = add i32 %one, %two
  ret i32 %total
single:
  ret i32 %one
}

; Function-only attributes start after the actual argument list. Metadata,
; symbol names and labels are atomic tokens, never bare keywords.
define internal ptr @lint_keyword(%Tok %t, i1 %tail) nounwind memory(read) {
entry:
  %global_kind = extractvalue %Tok %t, 3
  %global = icmp eq i8 %global_kind, 64
  br i1 %global, label %intrinsic, label %bare
intrinsic:
  %name = call %Tok @name_content(%Tok %t)
  %to = call i1 @intrinsic_name(%Tok %name, ptr @kw_to_fp16)
  %from = call i1 @intrinsic_name(%Tok %name, ptr @kw_from_fp16)
  %a = select i1 %to, ptr @m_err_rm_to16, ptr null
  %b = select i1 %from, ptr @m_err_rm_fr16, ptr %a
  ret ptr %b
bare:
  %mmx = call i1 @tok_eq(%Tok %t, ptr @kw_x86_mmx)
  %nc = call i1 @tok_eq(%Tok %t, ptr @kw_nocapture)
  %m = select i1 %mmx, ptr @m_err_rm_mmx, ptr null
  %n = select i1 %nc, ptr @m_err_attr_nc, ptr %m
  br i1 %tail, label %function, label %done
function:
  %ro = call i1 @tok_eq(%Tok %t, ptr @kw_readonly)
  %rn = call i1 @tok_eq(%Tok %t, ptr @kw_readnone)
  %wo = call i1 @tok_eq(%Tok %t, ptr @kw_writeonly)
  %am = call i1 @tok_eq(%Tok %t, ptr @kw_argmemonly)
  %im = call i1 @tok_eq(%Tok %t, ptr @kw_inacc_mem)
  %ia = call i1 @tok_eq(%Tok %t, ptr @kw_inacc_arg)
  %p1 = select i1 %ro, ptr @m_err_attr_ro, ptr %n
  %p2 = select i1 %rn, ptr @m_err_attr_rn, ptr %p1
  %p3 = select i1 %wo, ptr @m_err_attr_wo, ptr %p2
  %p4 = select i1 %am, ptr @m_err_attr_am, ptr %p3
  %p5 = select i1 %im, ptr @m_err_attr_im, ptr %p4
  %p6 = select i1 %ia, ptr @m_err_attr_ia, ptr %p5
  ret ptr %p6
done:
  ret ptr %n
}

define internal i32 @nest_delta(i8 %k) nounwind memory(none) {
entry:
  switch i8 %k, label %other [
    i8 41, label %close
    i8 93, label %close
    i8 125, label %close
    i8 62, label %close
  ]
close:
  ret i32 -1
other:
  %match = call i8 @closer(i8 %k)
  %open = icmp ne i8 %match, 0
  %r = zext i1 %open to i32
  ret i32 %r
}

define dso_local i32 @cli_lint_buffer(ptr %filename, ptr %data, i32 %len, i32 %quiet) nounwind {
entry:
  %limit = getelementptr i8, ptr %data, i32 %len
  %first = call %Tok @lex(ptr %data, ptr %limit, i32 1)
  br label %loop
loop:
  %t = phi %Tok [ %first, %entry ], [ %next, %step ]
  %errs = phi i32 [ 0, %entry ], [ %sum, %step ]
  %mode = phi i8 [ 0, %entry ], [ %mode1, %step ]
  %depth = phi i32 [ 0, %entry ], [ %depth1, %step ]
  %block = phi i32 [ 0, %entry ], [ %block1, %step ]
  %body = phi ptr [ %limit, %entry ], [ %body1, %step ]
  %tail = phi ptr [ %limit, %entry ], [ %tail1, %step ]
  %k = extractvalue %Tok %t, 3
  %end = icmp eq i8 %k, 0
  br i1 %end, label %done, label %inspect
inspect:
  %next = call %Tok @next(%Tok %t, ptr %limit)
  %pos = extractvalue %Tok %t, 0
  %line = extractvalue %Tok %t, 2
  %colon_kind = extractvalue %Tok %next, 3
  %colon = icmp eq i8 %colon_kind, 58
  %top = icmp eq i32 %depth, 1
  %label = and i1 %top, %colon
  %opening = icmp eq ptr %pos, %body
  %inside = icmp sgt i32 %depth, 0
  br i1 %label, label %new_label, label %check
new_label:
  %seen = icmp ne i32 %block, 0
  %labeled = select i1 %seen, i32 2, i32 1
  br label %step
check:
  %float = call i1 @tok_eq(%Tok %t, ptr @kw_float)
  br i1 %float, label %operands, label %keywords
operands:
  %fe = call i32 @lint_float_operands(ptr %filename, i32 %quiet, %Tok %t, ptr %limit, i8 %mode)
  %added = add i32 %errs, %fe
  br label %keywords
keywords:
  %base = phi i32 [ %errs, %check ], [ %added, %operands ]
  %suffix = icmp uge ptr %pos, %tail
  %msg = call ptr @lint_keyword(%Tok %t, i1 %suffix)
  %outside = icmp eq i32 %block, 2
  %alloca_op = call i1 @tok_eq(%Tok %t, ptr @kw_alloca)
  %bad = and i1 %outside, %alloca_op
  %bad_op = and i1 %bad, %top
  %diagnostic = select i1 %bad_op, ptr @m_err_alloca, ptr %msg
  %report = icmp ne ptr %diagnostic, null
  br i1 %report, label %emit, label %state
emit:
  call i32 @emit_lint_msg(ptr %filename, i32 %line, ptr %diagnostic, i32 %quiet)
  %plus = add i32 %base, 1
  br label %state
state:
  %count = phi i32 [ %base, %keywords ], [ %plus, %emit ]
  %next_mode = call i8 @next_float_mode(i8 %mode, %Tok %t)
  %def = call i1 @tok_eq(%Tok %t, ptr @kw_define)
  %decl = call i1 @tok_eq(%Tok %t, ptr @kw_declare)
  %header = or i1 %def, %decl
  %call_0 = call i1 @tok_eq(%Tok %t, ptr @kw_call)
  %call_1 = call i1 @tok_eq(%Tok %t, ptr @kw_invoke)
  %call_any1 = or i1 %call_0, %call_1
  %call_2 = call i1 @tok_eq(%Tok %t, ptr @kw_callbr)
  %call = or i1 %call_any1, %call_2
  %signature = or i1 %header, %call
  br i1 %signature, label %signature_start, label %regular
signature_start:
  %callee = call %Tok @find_callee(%Tok %next, ptr %limit, i1 %call)
  %lp = call %Tok @next(%Tok %callee, ptr %limit)
  %rp = call %Tok @group_end(%Tok %lp, ptr %limit)
  %after = extractvalue %Tok %rp, 1
  br i1 %def, label %definition, label %regular
definition:
  %brace = call %Tok @body_start(%Tok %rp, ptr %limit)
  %valid_kind = extractvalue %Tok %brace, 3
  %valid = icmp eq i8 %valid_kind, 123
  %at = extractvalue %Tok %brace, 0
  %where = select i1 %valid, ptr %at, ptr %limit
  br label %regular
regular:
  %bodypos = phi ptr [ %body, %state ], [ %body, %signature_start ], [ %where, %definition ]
  %attrpos = phi ptr [ %tail, %state ], [ %after, %signature_start ], [ %after, %definition ]
  %group = call i1 @tok_eq(%Tok %t, ptr @kw_attributes)
  %tailpos = select i1 %group, ptr %pos, ptr %attrpos
  %closing = icmp eq i8 %k, 125
  %end_tail = and i1 %closing, %suffix
  %reset = or i1 %end_tail, %opening
  %attrnext = select i1 %reset, ptr %limit, ptr %tailpos
  %delta = call i32 @nest_delta(i8 %k)
  %changed = add i32 %depth, %delta
  %in_function = or i1 %inside, %opening
  %level = select i1 %in_function, i32 %changed, i32 0
  ; State 0 before the first label/instruction, 1 in entry, 2 after
  ; the first terminator or a later label, including implicit blocks.
  %term_0 = call i1 @tok_eq(%Tok %t, ptr @kw_ret)
  %term_1 = call i1 @tok_eq(%Tok %t, ptr @kw_br)
  %term_any1 = or i1 %term_0, %term_1
  %term_2 = call i1 @tok_eq(%Tok %t, ptr @kw_switch)
  %term_any2 = or i1 %term_any1, %term_2
  %term_3 = call i1 @tok_eq(%Tok %t, ptr @kw_indirectbr)
  %term_any3 = or i1 %term_any2, %term_3
  %term_4 = call i1 @tok_eq(%Tok %t, ptr @kw_invoke)
  %term_any4 = or i1 %term_any3, %term_4
  %term_5 = call i1 @tok_eq(%Tok %t, ptr @kw_callbr)
  %term_any5 = or i1 %term_any4, %term_5
  %term_6 = call i1 @tok_eq(%Tok %t, ptr @kw_resume)
  %term_any6 = or i1 %term_any5, %term_6
  %term_7 = call i1 @tok_eq(%Tok %t, ptr @kw_catchswitch)
  %term_any7 = or i1 %term_any6, %term_7
  %term_8 = call i1 @tok_eq(%Tok %t, ptr @kw_catchret)
  %term_any8 = or i1 %term_any7, %term_8
  %term_9 = call i1 @tok_eq(%Tok %t, ptr @kw_cleanupret)
  %term_any9 = or i1 %term_any8, %term_9
  %term_10 = call i1 @tok_eq(%Tok %t, ptr @kw_unreachable)
  %term = or i1 %term_any9, %term_10
  %terminated = and i1 %top, %term
  %past = or i1 %outside, %terminated
  %active = select i1 %past, i32 2, i32 1
  %bs = select i1 %inside, i32 %active, i32 0
  br label %step
step:
  %sum = phi i32 [ %errs, %new_label ], [ %count, %regular ]
  %mode1 = phi i8 [ 0, %new_label ], [ %next_mode, %regular ]
  %depth1 = phi i32 [ %depth, %new_label ], [ %level, %regular ]
  %block1 = phi i32 [ %labeled, %new_label ], [ %bs, %regular ]
  %body1 = phi ptr [ %body, %new_label ], [ %bodypos, %regular ]
  %tail1 = phi ptr [ %limit, %new_label ], [ %attrnext, %regular ]
  br label %loop
done:
  ret i32 %errs
}

define internal i32 @push_count(ptr %buf, i64 %v) nounwind {
entry:
  %digits = alloca [20 x i8], align 1
  br label %loop
loop:
  %value = phi i64 [ %v, %entry ], [ %q, %loop ]
  %pos = phi i32 [ 20, %entry ], [ %i, %loop ]
  %i = sub i32 %pos, 1
  %p = getelementptr i8, ptr %digits, i32 %i
  %d = urem i64 %value, 10
  %n = trunc i64 %d to i8
  %c = add i8 %n, 48
  store i8 %c, ptr %p, align 1
  %q = udiv i64 %value, 10
  %done = icmp eq i64 %q, 0
  br i1 %done, label %write, label %loop
write:
  %len = sub i32 20, %i
  %ok = call i32 @lml_buf_push_bytes(ptr %buf, ptr %p, i32 %len)
  ret i32 %ok
}

define dso_local i32 @cli_lint_file(ptr %path_u8, i32 %quiet) nounwind {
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
define dso_local i32 @cli_cmd_lint(ptr %target_u8) nounwind {
entry:
  %files = alloca %struct.LmlStrList, align 8
  %msg = alloca %struct.LmlByteBuf, align 8
  call void @lml_str_list_init(ptr %files)
  %is_f = call i32 @cli_file_exists(ptr %target_u8)
  %bf = icmp ne i32 %is_f, 0
  br i1 %bf, label %one_file, label %chk_dir
chk_dir:
  %is_d = call i32 @cli_dir_exists(ptr %target_u8)
  %bd = icmp ne i32 %is_d, 0
  br i1 %bd, label %scan_dir, label %not_found
not_found:
  call void @lml_str_list_free(ptr %files)
  call void @cli_err(ptr @m_err_notf_lint)
  call void @cli_err(ptr %target_u8)
  call void @cli_err(ptr @m_nl)
  ret i32 1
one_file:
  %p1 = call i32 @lml_str_list_push_unique(ptr %files, ptr %target_u8, i32 1)
  br label %collected
scan_dir:
  %scan = call i32 @cli_scan_files_ext_checked(ptr %target_u8, ptr @s_ext_ll, i32 1, ptr %files)
  br label %collected
collected:
  %status = phi i32 [ %p1, %one_file ], [ %scan, %scan_dir ]
  %success = icmp ne i32 %status, 0
  br i1 %success, label %run_all, label %scan_failed
scan_failed:
  call void @lml_str_list_free(ptr %files)
  call void @cli_err(ptr @m_scan)
  call void @cli_err(ptr %target_u8)
  call void @cli_err(ptr @m_nl)
  ret i32 1
run_all:
  %lp = getelementptr %struct.LmlStrList, ptr %files, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %summary
loop:
  %i = phi i32 [ 0, %run_all ], [ %i1, %loop ]
  %tot = phi i64 [ 0, %run_all ], [ %tot1, %loop ]
  %had_err = phi i1 [ false, %run_all ], [ %had_err1, %loop ]
  %fpath = call ptr @lml_str_list_get(ptr %files, i32 %i)
  %fe = call i32 @cli_lint_file(ptr %fpath, i32 0)
  %bad = icmp ne i32 %fe, 0
  %had_err1 = or i1 %had_err, %bad
  %wide = zext i32 %fe to i64
  %tot1 = add i64 %tot, %wide
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %cnt
  br i1 %more, label %loop, label %summary
summary:
  %total_errs = phi i64 [ 0, %run_all ], [ %tot1, %loop ]
  %failed = phi i1 [ false, %run_all ], [ %had_err1, %loop ]
  call void @lml_str_list_free(ptr %files)
  call void @lml_buf_init(ptr %msg)
  br i1 %failed, label %fail_msg, label %ok_msg
ok_msg:
  %o1 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_ok1)
  %o1_ok = icmp ne i32 %o1, 0
  br i1 %o1_ok, label %o1_done, label %msg_fail
o1_done:
  %o2 = call i32 @lml_buf_push_u32_dec(ptr %msg, i32 %cnt)
  %o2_ok = icmp ne i32 %o2, 0
  br i1 %o2_ok, label %o2_done, label %msg_fail
o2_done:
  %o3 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_ok2)
  %o3_ok = icmp ne i32 %o3, 0
  br i1 %o3_ok, label %o3_done, label %msg_fail
o3_done:
  %op = getelementptr %struct.LmlByteBuf, ptr %msg, i64 0, i32 0
  %os = load ptr, ptr %op, align 8
  call void @cli_out(ptr %os)
  call void @lml_buf_free(ptr %msg)
  ret i32 0
fail_msg:
  %f1 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_fail1)
  %f1_ok = icmp ne i32 %f1, 0
  br i1 %f1_ok, label %f1_done, label %msg_fail
f1_done:
  %f2 = call i32 @lml_buf_push_u32_dec(ptr %msg, i32 %cnt)
  %f2_ok = icmp ne i32 %f2, 0
  br i1 %f2_ok, label %f2_done, label %msg_fail
f2_done:
  %f3 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_fail2)
  %f3_ok = icmp ne i32 %f3, 0
  br i1 %f3_ok, label %f3_done, label %msg_fail
f3_done:
  %f4 = call i32 @push_count(ptr %msg, i64 %total_errs)
  %f4_ok = icmp ne i32 %f4, 0
  br i1 %f4_ok, label %f4_done, label %msg_fail
f4_done:
  %f5 = call i32 @lml_buf_push_cstr(ptr %msg, ptr @m_lint_fail3)
  %f5_ok = icmp ne i32 %f5, 0
  br i1 %f5_ok, label %f5_done, label %msg_fail
f5_done:
  %fp = getelementptr %struct.LmlByteBuf, ptr %msg, i64 0, i32 0
  %fs = load ptr, ptr %fp, align 8
  call void @cli_err(ptr %fs)
  br label %msg_fail
msg_fail:
  call void @lml_buf_free(ptr %msg)
  ret i32 1
}

; ============================================================================
; Automatic `declare` Header Generator (`lml decls`)
; ============================================================================

; Token equality for declarations. Decode names on demand, including named
; types inside a signature. Ordinary tokens (including quoted attributes)
; are compared byte-for-byte. The lexer removes insignificant trivia.
define internal i1 @same_token(%Tok %a, %Tok %b) nounwind memory(read) {
entry:
  %ak = extractvalue %Tok %a, 3
  %bk = extractvalue %Tok %b, 3
  %same = icmp eq i8 %ak, %bk
  br i1 %same, label %check, label %no
check:
  %local = icmp eq i8 %ak, 37
  %global = icmp eq i8 %ak, 64
  %name = or i1 %local, %global
  br i1 %name, label %names, label %init
names:
  %an = call %Tok @name_content(%Tok %a)
  %bn = call %Tok @name_content(%Tok %b)
  %at = extractvalue %Tok %an, 3
  %bt = extractvalue %Tok %bn, 3
  %match = icmp eq i8 %at, %bt
  br i1 %match, label %init, label %no
init:
  %x = phi %Tok [ %a, %check ], [ %an, %names ]
  %y = phi %Tok [ %b, %check ], [ %bn, %names ]
  %p0 = extractvalue %Tok %x, 0
  %q0 = extractvalue %Tok %y, 0
  %pe = extractvalue %Tok %x, 1
  %qe = extractvalue %Tok %y, 1
  br label %loop
loop:
  %p = phi ptr [ %p0, %init ], [ %p1, %compare ]
  %q = phi ptr [ %q0, %init ], [ %q1, %compare ]
  %ep = icmp uge ptr %p, %pe
  %eq = icmp uge ptr %q, %qe
  %done = or i1 %ep, %eq
  br i1 %done, label %finish, label %read
read:
  br i1 %name, label %decode, label %raw
decode:
  %u = call { i8, ptr } @decode(ptr %p, ptr %pe)
  %v = call { i8, ptr } @decode(ptr %q, ptr %qe)
  %uc = extractvalue { i8, ptr } %u, 0
  %vc = extractvalue { i8, ptr } %v, 0
  %up = extractvalue { i8, ptr } %u, 1
  %vp = extractvalue { i8, ptr } %v, 1
  br label %compare
raw:
  %pc = load i8, ptr %p, align 1
  %qc = load i8, ptr %q, align 1
  %pp = getelementptr i8, ptr %p, i32 1
  %qq = getelementptr i8, ptr %q, i32 1
  br label %compare
compare:
  %left = phi i8 [ %uc, %decode ], [ %pc, %raw ]
  %right = phi i8 [ %vc, %decode ], [ %qc, %raw ]
  %p1 = phi ptr [ %up, %decode ], [ %pp, %raw ]
  %q1 = phi ptr [ %vp, %decode ], [ %qq, %raw ]
  %equal = icmp eq i8 %left, %right
  br i1 %equal, label %loop, label %no
finish:
  %both = and i1 %ep, %eq
  ret i1 %both
no:
  ret i1 false
}

define internal i32 @buf_len(ptr captures(none) %buf) nounwind memory(argmem: read) {
entry:
  %p = getelementptr %struct.LmlByteBuf, ptr %buf, i32 0, i32 1
  %n = load i32, ptr %p, align 4
  ret i32 %n
}

; The seen list owns records "name Dpath" (O for opaque types, H for
; functions with only hidden definitions so far). The two
; output buffers own the corresponding definitions, so no input pointer
; survives a file read. Newer concrete records supersede opaque ones.
%NameIndex = type { ptr, i32, i32, i32 } ; slots, capacity, indexed type and declaration bytes
; Owned record, raw token length, decoded hash, concrete layout offset/size,
; one-based record offset and cached layout ID for file-local resolution.
%NameSlot = type { ptr, i32, i32, i32, i32, i32, i32 }
; Full structural keys live for one command. The stack tracks open braces
; in the current normalized record. Limit recursive type references separately
; since chains of aliases can have no braces at all.
%AbiLayouts = type { %NameIndex, %struct.LmlStrList, %struct.LmlByteBuf, i32, [256 x i32], i32 }

declare ptr @lml_alloc_zero(i64)
declare void @lml_free(ptr)

; Match same_token: alternate quoted spellings must probe the same bucket.
; Slots refer to the string list's owned copies, never the input file buffer.
define internal i32 @name_hash(%Tok %name) nounwind memory(read) {
entry:
  %content = call %Tok @name_content(%Tok %name)
  %start = extractvalue %Tok %content, 0
  %end = extractvalue %Tok %content, 1
  %kind = extractvalue %Tok %name, 3
  %seed = zext i8 %kind to i32
  br label %loop
loop:
  %p = phi ptr [ %start, %entry ], [ %next, %step ]
  %h = phi i32 [ %seed, %entry ], [ %v, %step ]
  %done = icmp uge ptr %p, %end
  br i1 %done, label %finish, label %step
step:
  %byte = call { i8, ptr } @decode(ptr %p, ptr %end)
  %c = extractvalue { i8, ptr } %byte, 0
  %next = extractvalue { i8, ptr } %byte, 1
  %u = zext i8 %c to i32
  %mix = xor i32 %h, %u
  %v = mul i32 %mix, 16777619
  br label %loop
finish:
  ret i32 %h
}

; Open addressing: return the matching slot or an empty slot for insertion.
; A hash match alone is never sufficient to merge declarations.
define internal ptr @name_slot(ptr %slots, i32 %capacity, %Tok %name, i32 %hash) nounwind memory(read) {
entry:
  %mask = sub i32 %capacity, 1
  br label %probe
probe:
  %n = phi i32 [ %hash, %entry ], [ %next, %advance ]
  %i = and i32 %n, %mask
  %slot = getelementptr %NameSlot, ptr %slots, i32 %i
  %key = load ptr, ptr %slot
  %free = icmp eq ptr %key, null
  br i1 %free, label %found, label %filter
filter:
  %hp = getelementptr %NameSlot, ptr %slot, i32 0, i32 2
  %prior = load i32, ptr %hp
  %match = icmp eq i32 %hash, %prior
  br i1 %match, label %compare, label %advance
compare:
  %lp = getelementptr %NameSlot, ptr %slot, i32 0, i32 1
  %len = load i32, ptr %lp
  %end = getelementptr i8, ptr %key, i32 %len
  %kind = load i8, ptr %key
  %x = insertvalue %Tok poison, ptr %key, 0
  %y = insertvalue %Tok %x, ptr %end, 1
  %t = insertvalue %Tok %y, i8 %kind, 3
  %same = call i1 @same_token(%Tok %t, %Tok %name)
  br i1 %same, label %found, label %advance
advance:
  %next = add i32 %n, 1
  br label %probe
found:
  ret ptr %slot
}

define internal void @set_name_slot(ptr %slot, ptr %record, i32 %n, i32 %hash) nounwind memory(argmem: write) {
entry:
  %a = insertvalue %NameSlot zeroinitializer, ptr %record, 0
  %b = insertvalue %NameSlot %a, i32 %n, 1
  %c = insertvalue %NameSlot %b, i32 %hash, 2
  store %NameSlot %c, ptr %slot
  ret void
}

; Rebuild on geometric growth or when the buffer API gets a prefilled list.
; Replay in insertion order so a concrete record supersedes its opaque one.
define internal ptr @lookup_name(ptr %index, ptr %seen, %Tok %name, i32 %hash) nounwind {
entry:
  %np = getelementptr %struct.LmlStrList, ptr %seen, i32 0, i32 1
  %count = load i32, ptr %np
  %cp = getelementptr %NameIndex, ptr %index, i32 0, i32 1
  %capacity = load i32, ptr %cp
  %half = lshr i32 %capacity, 1
  %full = icmp uge i32 %count, %half
  br i1 %full, label %size, label %lookup
size:
  %cap = phi i32 [ 32, %entry ], [ %twice, %grow ]
  %threshold = lshr i32 %cap, 1
  %fits = icmp ult i32 %count, %threshold
  br i1 %fits, label %allocate, label %grow
grow:
  %twice = shl i32 %cap, 1
  %too_big = icmp eq i32 %cap, 1073741824
  br i1 %too_big, label %fail, label %size
allocate:
  %wide = zext i32 %cap to i64
  %table_end = getelementptr %NameSlot, ptr null, i64 %wide
  %bytes = ptrtoaddr ptr %table_end to i64
  %table = call ptr @lml_alloc_zero(i64 %bytes)
  %oom = icmp eq ptr %table, null
  br i1 %oom, label %fail, label %loop
loop:
  %i = phi i32 [ 0, %allocate ], [ %next, %advance ]
  %end = icmp eq i32 %i, %count
  br i1 %end, label %commit, label %read
read:
  %s = call ptr @lml_str_list_get(ptr %seen, i32 %i)
  %len = call i32 @lml_str_len(ptr %s)
  %stop = getelementptr i8, ptr %s, i32 %len
  %key = call %Tok @lex(ptr %s, ptr %stop, i32 1)
  %after = extractvalue %Tok %key, 1
  %remaining = call i32 @distance(ptr %after, ptr %stop)
  %complete = icmp sge i32 %remaining, 2
  br i1 %complete, label %place, label %advance
place:
  %h = call i32 @name_hash(%Tok %key)
  %n = call i32 @tok_size(%Tok %key)
  %dest = call ptr @name_slot(ptr %table, i32 %cap, %Tok %key, i32 %h)
  call void @set_name_slot(ptr %dest, ptr %s, i32 %n, i32 %h)
  br label %advance
advance:
  %next = add i32 %i, 1
  br label %loop
commit:
  %old = load ptr, ptr %index
  call void @lml_free(ptr %old)
  store ptr %table, ptr %index
  store i32 %cap, ptr %cp
  %indexed = getelementptr %NameIndex, ptr %index, i32 0, i32 2
  store i32 0, ptr %indexed
  %functions = getelementptr %NameIndex, ptr %index, i32 0, i32 3
  store i32 0, ptr %functions
  br label %lookup
lookup:
  %slots = load ptr, ptr %index
  %size_now = load i32, ptr %cp
  %result = call ptr @name_slot(ptr %slots, i32 %size_now, %Tok %name, i32 %hash)
  ret ptr %result
fail:
  ret ptr null
}

; Locate the earlier record by byte offset. Compare all its tokens, or
; remove an obsolete opaque line. The output buffer can move on append.
define internal i1 @compare_prior(ptr %index, ptr %slot, ptr %out, %Tok %name, ptr %candidate, i1 %promote) nounwind {
entry:
  %data = load ptr, ptr %out, align 8
  %len = call i32 @buf_len(ptr %out)
  %limit = getelementptr i8, ptr %data, i32 %len
  %fn_kind = extractvalue %Tok %name, 3
  %fn = icmp eq i8 %fn_kind, 64
  call void @index_records(ptr %index, ptr %out, i1 %fn)
  %pos = getelementptr %NameSlot, ptr %slot, i32 0, i32 5
  %encoded = load i32, ptr %pos
  %offset = sub i32 %encoded, 1
  %valid = icmp ult i32 %offset, %len
  br i1 %valid, label %prior, label %no
prior:
  %start = getelementptr i8, ptr %data, i32 %offset
  %old = call %Tok @lex(ptr %start, ptr %limit, i32 1)
  br i1 %promote, label %remove, label %compare
remove:
  %next = call %Tok @next(%Tok %old, ptr %limit)
  %type = call %Tok @next(%Tok %next, ptr %limit)
  %opaque = call %Tok @next(%Tok %type, ptr %limit)
  %following = call %Tok @next(%Tok %opaque, ptr %limit)
  %dst = extractvalue %Tok %old, 0
  %src = extractvalue %Tok %following, 0
  %gap = call i32 @distance(ptr %dst, ptr %src)
  %tail = call i32 @distance(ptr %src, ptr %limit)
  %wide = zext i32 %tail to i64
  %bytes = add i64 %wide, 1
  call void @llvm.memmove.p0.p0.i64(ptr %dst, ptr %src, i64 %bytes, i1 false)
  %newlen = sub i32 %len, %gap
  %lp = getelementptr %struct.LmlByteBuf, ptr %out, i32 0, i32 1
  store i32 %newlen, ptr %lp, align 4
  ret i1 true
compare:
  %p = load ptr, ptr %candidate, align 8
  %size = call i32 @buf_len(ptr %candidate)
  %stop = getelementptr i8, ptr %p, i32 %size
  %begin = call %Tok @lex(ptr %p, ptr %stop, i32 1)
  br label %loop
loop:
  %a = phi %Tok [ %old, %compare ], [ %a1, %more ]
  %b = phi %Tok [ %begin, %compare ], [ %b1, %more ]
  %end_kind = extractvalue %Tok %b, 3
  %end = icmp eq i8 %end_kind, 0
  br i1 %end, label %boundary, label %more
more:
  %same = call i1 @same_token(%Tok %a, %Tok %b)
  %a1 = call %Tok @next(%Tok %a, ptr %limit)
  %b1 = call %Tok @next(%Tok %b, ptr %stop)
  br i1 %same, label %loop, label %no
boundary:
  %eof_kind = extractvalue %Tok %a, 3
  %eof = icmp eq i8 %eof_kind, 0
  %type_start_kind = extractvalue %Tok %a, 3
  %type_start = icmp eq i8 %type_start_kind, 37
  %function = call i1 @tok_eq(%Tok %a, ptr @kw_declare)
  %another = select i1 %fn, i1 %function, i1 %type_start
  %ok = or i1 %eof, %another
  ret i1 %ok
no:
  ret i1 false
}

declare void @llvm.memmove.p0.p0.i64(ptr, ptr, i64, i1 immarg)

; Return 0 on failure, 1 for a duplicate or hidden entry, 2 for a new
; visible entry. A compatible public definition can expose a previously
; hidden function without appending a second declaration.
define internal i32 @merge_decl(ptr %index, ptr %seen, ptr %out, ptr %candidate, %Tok %name, i1 %opaque, i1 %hidden, ptr %file) nounwind {
entry:
  %key = alloca %struct.LmlByteBuf, align 8
  %hash = call i32 @name_hash(%Tok %name)
  %slot = call ptr @lookup_name(ptr %index, ptr %seen, %Tok %name, i32 %hash)
  %oom = icmp eq ptr %slot, null
  br i1 %oom, label %no_index, label %inspect
no_index:
  ret i32 0
inspect:
  %prior = load ptr, ptr %slot
  %new = icmp eq ptr %prior, null
  br i1 %new, label %insert, label %duplicate
duplicate:
  %lp = getelementptr %NameSlot, ptr %slot, i32 0, i32 1
  %prior_n = load i32, ptr %lp
  %end_name = getelementptr i8, ptr %prior, i32 %prior_n
  %prev = getelementptr i8, ptr %end_name, i32 1
  br i1 %opaque, label %skip, label %concrete
concrete:
  %tag = load i8, ptr %prev, align 1
  %promote = icmp eq i8 %tag, 79
  %ok = call i1 @compare_prior(ptr %index, ptr %slot, ptr %out, %Tok %name, ptr %candidate, i1 %promote)
  br i1 %ok, label %resolved, label %conflict
resolved:
  br i1 %promote, label %invalidate, label %visibility
invalidate:
  ; Removing an opaque record shifted all subsequent type definitions.
  %indexed = getelementptr %NameIndex, ptr %index, i32 0, i32 2
  store i32 0, ptr %indexed
  br label %insert
visibility:
  %was_hidden = icmp eq i8 %tag, 72
  %visible = xor i1 %hidden, true
  %expose = and i1 %was_hidden, %visible
  br i1 %expose, label %publish, label %skip
publish:
  store i8 68, ptr %prev, align 1
  ret i32 2
skip:
  ret i32 1
conflict:
  %fn_kind = extractvalue %Tok %name, 3
  %fn = icmp eq i8 %fn_kind, 64
  %msg = select i1 %fn, ptr @m_fn_conflict, ptr @m_type_conflict
  %line = extractvalue %Tok %name, 2
  %ptr = extractvalue %Tok %name, 0
  %len = call i32 @tok_size(%Tok %name)
  call i32 @emit_lint_tok_err(ptr %file, i32 %line, ptr %msg, ptr %ptr, i32 %len, i32 0)
  %source = getelementptr i8, ptr %prev, i32 1
  call void @cli_err(ptr @m_previous)
  call void @cli_err(ptr %source)
  call void @cli_err(ptr @m_nl)
  ret i32 0
insert:
  call void @lml_buf_init(ptr %key)
  %p = extractvalue %Tok %name, 0
  %n = call i32 @tok_size(%Tok %name)
  %visibility_tag = select i1 %hidden, i8 72, i8 68
  %flag = select i1 %opaque, i8 79, i8 %visibility_tag
  %a = call i32 @lml_buf_push_bytes(ptr %key, ptr %p, i32 %n)
  %a_ok = icmp ne i32 %a, 0
  br i1 %a_ok, label %a_done, label %fail
a_done:
  %b = call i32 @lml_buf_push_u8(ptr %key, i8 32)
  %b_ok = icmp ne i32 %b, 0
  br i1 %b_ok, label %b_done, label %fail
b_done:
  %c = call i32 @lml_buf_push_u8(ptr %key, i8 %flag)
  %c_ok = icmp ne i32 %c, 0
  br i1 %c_ok, label %c_done, label %fail
c_done:
  %d = call i32 @lml_buf_push_cstr(ptr %key, ptr %file)
  %d_ok = icmp ne i32 %d, 0
  br i1 %d_ok, label %d_done, label %fail
d_done:
  %s = load ptr, ptr %key, align 8
  ; A record containing an embedded NUL cannot be stored in a string list.
  %bytes_written = call i32 @buf_len(ptr %key)
  %cstring_len = call i32 @lml_str_len(ptr %s)
  %intact = icmp eq i32 %bytes_written, %cstring_len
  br i1 %intact, label %add_key, label %fail
add_key:
  %push = call i32 @lml_str_list_push_dup(ptr %seen, ptr %s)
  %success = icmp ne i32 %push, 0
  br i1 %success, label %append, label %fail
append:
  %length = getelementptr %struct.LmlStrList, ptr %seen, i32 0, i32 1
  %num = load i32, ptr %length
  %last_i = sub i32 %num, 1
  %owned = call ptr @lml_str_list_get(ptr %seen, i32 %last_i)
  call void @set_name_slot(ptr %slot, ptr %owned, i32 %n, i32 %hash)
  %data = load ptr, ptr %candidate, align 8
  %bytes = call i32 @buf_len(ptr %candidate)
  %copy = call i32 @lml_buf_push_bytes(ptr %out, ptr %data, i32 %bytes)
  %copy_ok = icmp ne i32 %copy, 0
  br i1 %copy_ok, label %copy_done, label %fail
copy_done:
  %nl = call i32 @lml_buf_push_u8(ptr %out, i8 10)
  %nl_ok = icmp ne i32 %nl, 0
  br i1 %nl_ok, label %nl_done, label %fail
nl_done:
  call void @lml_buf_free(ptr %key)
  %status = select i1 %hidden, i32 1, i32 2
  ret i32 %status
fail:
  call void @lml_buf_free(ptr %key)
  ret i32 0
}

; Classifies a leading keyword after `define `:
;   2 = internal/private (do NOT export)
;   1 = skippable linkage/preemption/visibility/DLL/unnamed_addr modifier
;   0 = not a skippable modifier (start of return type / calling convention / attr)
define internal i32 @classify_def_kw(%Tok %word) nounwind memory(read) {
entry:
  %tok = extractvalue %Tok %word, 0
  %len = call i32 @tok_size(%Tok %word)
  %p1 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_internal, i32 0)
  %p2 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_private, i32 0)
  %priv = or i32 %p1, %p2
  %is_priv = icmp ne i32 %priv, 0
  br i1 %is_priv, label %ret2, label %chk_skip
chk_skip:
  %s1 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_dso_local, i32 0)
  %s2 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_dso_pre, i32 0)
  %s3 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_external, i32 0)
  %s4 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_weak, i32 0)
  %s5 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_weak_odr, i32 0)
  %s6 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_linkonce, i32 0)
  %s7 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_linkonce_odr, i32 0)
  %s8 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_avail_ext, i32 0)
  %s9 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_default, i32 0)
  %s10 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_hidden, i32 0)
  %s11 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_protected, i32 0)
  %s12 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_dllexport, i32 0)
  %s13 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_dllimport, i32 0)
  %s14 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_unnamed, i32 0)
  %s15 = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_loc_unnamed, i32 0)
  %a1 = or i32 %s1, %s2
  %ew = call i32 @lml_slice_eq_cstr(ptr %tok, i32 %len, ptr @kw_extern_weak, i32 0)
  %weak = or i32 %s4, %ew
  %a2 = or i32 %s3, %weak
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

; Map module-local type numbers to a common output namespace. The local
; declaration table is complete before any references are rendered.
%SlotMap = type { ptr, ptr, ptr } ; local index, definitions, shared layout pool

; Skip the collection pass for ordinary, entirely named IR. An SSA value
; or a comment containing %0 only triggers an unnecessary collection.
declare i1 @llvm.vector.reduce.or.v16i1(<16 x i1>)

define internal i1 @may_have_slots(ptr captures(none) %data, i32 %len) nounwind memory(argmem: read) {
entry:
  ; Each block checks 16 adjacent pairs. Overlap the final block to
  ; keep both loads in bounds. Tiny inputs go straight to the lexer.
  %last = sub i32 %len, 17
  %short = icmp slt i32 %len, 17
  br i1 %short, label %yes, label %scan
scan:
  %i = phi i32 [ 0, %entry ], [ %next, %advance ]
  %p = getelementptr i8, ptr %data, i32 %i
  %q = getelementptr i8, ptr %p, i32 1
  %a = load <16 x i8>, ptr %p, align 1
  %b = load <16 x i8>, ptr %q, align 1
  %percent = icmp eq <16 x i8> %a, splat (i8 37)
  %v = sub <16 x i8> %b, splat (i8 48)
  %digit = icmp ult <16 x i8> %v, splat (i8 10)
  %both = and <16 x i1> %percent, %digit
  %match = call i1 @llvm.vector.reduce.or.v16i1(<16 x i1> %both)
  br i1 %match, label %yes, label %advance
advance:
  %inc = add i32 %i, 16
  %full = icmp ult i32 %inc, %last
  %next = select i1 %full, i32 %inc, i32 %last
  %more = icmp ult i32 %i, %last
  br i1 %more, label %scan, label %no
yes:
  ret i1 true
no:
  ret i1 false
}

define internal i32 @write_number(ptr %out, i32 %id) nounwind {
entry:
  %a = call i32 @lml_buf_push_u8(ptr %out, i8 37)
  %b = call i32 @lml_buf_push_u32_dec(ptr %out, i32 %id)
  %ok = and i32 %a, %b
  ret i32 %ok
}

define internal i1 @write_slot(ptr %out, %Tok %name, ptr %map) nounwind {
entry:
  %fields = load %SlotMap, ptr %map
  %index = extractvalue %SlotMap %fields, 0
  %types = extractvalue %SlotMap %fields, 1
  %pool = extractvalue %SlotMap %fields, 2
  %ok = call i1 @expand_slot(ptr %out, ptr %index, ptr %types, %Tok %name, ptr %pool, ptr %map)
  ret i1 %ok
}

; Length-prefix arbitrary bytes in structural keys, including escaped
; identifiers with embedded punctuation and whitespace.
define internal i32 @key_token(ptr %key, ptr %src, i32 %n) nounwind {
entry:
  %count = call i32 @lml_buf_push_u32_dec(ptr %key, i32 %n)
  %colon = call i32 @lml_buf_push_u8(ptr %key, i8 58)
  %data = call i32 @lml_buf_push_bytes(ptr %key, ptr %src, i32 %n)
  %c = and i32 %count, %colon
  %d = and i32 %c, %data
  ret i32 %d
}

; Mode 0 normalizes signature whitespace, 1 preserves type definitions
; verbatim except for slots, 2 separates every token in a layout key.
; Quoted names and attributes keep their original spelling in output.
define internal i32 @emit_slice(ptr %out, %Tok %first, ptr %limit, ptr %map, i32 %mode) nounwind {
entry:
  %begin = extractvalue %Tok %first, 0
  %raw = icmp eq i32 %mode, 1
  %key = icmp eq i32 %mode, 2
  %remap = icmp ne ptr %map, null
  br label %loop
loop:
  %t = phi %Tok [ %first, %entry ], [ %next, %write_done ]
  %prev = phi ptr [ %begin, %entry ], [ %end, %write_done ]
  %p = extractvalue %Tok %t, 0
  %done = icmp uge ptr %p, %limit
  br i1 %done, label %success, label %gap
gap:
  %space = icmp ne ptr %p, %prev
  %separator = or i1 %key, %space
  br i1 %separator, label %separate, label %append
separate:
  br i1 %raw, label %copy_gap, label %single
copy_gap:
  %distance = call i32 @distance(ptr %prev, ptr %p)
  %gap_written = call i32 @lml_buf_push_bytes(ptr %out, ptr %prev, i32 %distance)
  br label %check_gap
single:
  %sp = call i32 @lml_buf_push_u8(ptr %out, i8 32)
  br label %check_gap
check_gap:
  %result = phi i32 [ %gap_written, %copy_gap ], [ %sp, %single ]
  %sp_ok = icmp ne i32 %result, 0
  br i1 %sp_ok, label %append, label %fail
append:
  %k = extractvalue %Tok %t, 3
  %type = icmp eq i8 %k, 37
  %check = and i1 %remap, %type
  br i1 %check, label %id, label %copy
id:
  %numbered = call i1 @numbered_id(%Tok %t)
  br i1 %numbered, label %rewrite, label %named
named:
  br i1 %key, label %normalize, label %copy
normalize:
  %poolp = getelementptr %SlotMap, ptr %map, i32 0, i32 2
  %pool = load ptr, ptr %poolp
  %tmp = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 2
  %decoded = call i1 @dup_name(ptr %tmp, %Tok %t, i1 false)
  br i1 %decoded, label %key_name, label %fail
key_name:
  %data = load ptr, ptr %tmp
  %len = call i32 @buf_len(ptr %tmp)
  %name = call i32 @key_token(ptr %out, ptr %data, i32 %len)
  %valid = icmp ne i32 %name, 0
  br i1 %valid, label %write_done, label %fail
rewrite:
  %mapped = call i1 @write_slot(ptr %out, %Tok %t, ptr %map)
  br i1 %mapped, label %write_done, label %fail
copy:
  %n = call i32 @tok_size(%Tok %t)
  %write = call i32 @lml_buf_push_bytes(ptr %out, ptr %p, i32 %n)
  %write_ok = icmp ne i32 %write, 0
  br i1 %write_ok, label %write_done, label %fail
write_done:
  %end = extractvalue %Tok %t, 1
  %next = call %Tok @next(%Tok %t, ptr %limit)
  br label %loop
success:
  ret i32 1
fail:
  ret i32 0
}

; A lone %T denotes a type. Only a subsequent, final, top-level local
; token can be a parameter name. Groups have already been balanced.
define internal i32 @emit_param_type(ptr %out, %Tok %first, %Tok %last, ptr %map, i1 %doc) nounwind {
entry:
  %a = extractvalue %Tok %first, 0
  %b = extractvalue %Tok %last, 0
  %end = extractvalue %Tok %last, 1
  %local_kind = extractvalue %Tok %last, 3
  %local = icmp eq i8 %local_kind, 37
  %multiple = icmp ne ptr %a, %b
  %strip = and i1 %multiple, %local
  %stop = select i1 %strip, ptr %b, ptr %end
  %ok = call i32 @emit_slice(ptr %out, %Tok %first, ptr %stop, ptr %map, i32 0)
  ; Parameter numbers use a separate namespace from type numbers.
  %keep = and i1 %doc, %strip
  br i1 %keep, label %identifier, label %done
identifier:
  %space = call i32 @lml_buf_push_u8(ptr %out, i8 32)
  %n = call i32 @tok_size(%Tok %last)
  %copied = call i32 @lml_buf_push_bytes(ptr %out, ptr %b, i32 %n)
  %a_ok = and i32 %ok, %space
  %all_ok = and i32 %a_ok, %copied
  ret i32 %all_ok
done:
  ret i32 %ok
}

define internal i32 @emit_signature(ptr %out, %Tok %first, %Tok %name, %Tok %lp, %Tok %rp, ptr %limit, ptr %map, i1 %doc) nounwind {
entry:
  %prefix_text = select i1 %doc, ptr @doc_declare, ptr @s_declare
  %kw = call i32 @lml_buf_push_cstr(ptr %out, ptr %prefix_text)
  %kw_ok = icmp ne i32 %kw, 0
  br i1 %kw_ok, label %kw_done, label %fail
kw_done:
  ; Preserve the spelling of named parameters when no slots need mapping.
  ; All paths must include any function address space after the arguments.
  %plain = icmp eq ptr %map, null
  %verbatim = and i1 %plain, %doc
  br i1 %verbatim, label %original, label %format
original:
  %end_args = extractvalue %Tok %rp, 1
  %body = call i32 @emit_slice(ptr %out, %Tok %first, ptr %end_args, ptr null, i32 0)
  %body_ok = icmp ne i32 %body, 0
  br i1 %body_ok, label %suffix, label %fail
format:
  %stop = extractvalue %Tok %name, 1
  %prefix = call i32 @emit_slice(ptr %out, %Tok %first, ptr %stop, ptr %map, i32 0)
  %ok = icmp ne i32 %prefix, 0
  br i1 %ok, label %open, label %fail
open:
  %left = call i32 @lml_buf_push_u8(ptr %out, i8 40)
  %left_ok = icmp ne i32 %left, 0
  br i1 %left_ok, label %left_done, label %fail
left_done:
  %arg = call %Tok @next(%Tok %lp, ptr %limit)
  %empty_kind = extractvalue %Tok %arg, 3
  %empty = icmp eq i8 %empty_kind, 41
  br i1 %empty, label %close, label %scan
scan:
  %begin = phi %Tok [ %arg, %left_done ], [ %begin, %scan ], [ %more, %sep_done ]
  %cur = phi %Tok [ %arg, %left_done ], [ %after, %scan ], [ %more, %sep_done ]
  %last = call %Tok @group_end(%Tok %cur, ptr %limit)
  %after = call %Tok @next(%Tok %last, ptr %limit)
  %c = extractvalue %Tok %after, 3
  switch i8 %c, label %scan [
    i8 0, label %fail
    i8 1, label %fail
    i8 44, label %param
    i8 41, label %param
  ]
param:
  %emit = call i32 @emit_param_type(ptr %out, %Tok %begin, %Tok %last, ptr %map, i1 %doc)
  %good = icmp ne i32 %emit, 0
  br i1 %good, label %delimiter, label %fail
delimiter:
  %done = icmp eq i8 %c, 41
  br i1 %done, label %close, label %comma
comma:
  %sep = call i32 @lml_buf_push_cstr(ptr %out, ptr @m_comma_sp)
  %sep_ok = icmp ne i32 %sep, 0
  br i1 %sep_ok, label %sep_done, label %fail
sep_done:
  %more = call %Tok @next(%Tok %after, ptr %limit)
  br label %scan
close:
  %right = call i32 @lml_buf_push_u8(ptr %out, i8 41)
  %right_ok = icmp ne i32 %right, 0
  br i1 %right_ok, label %suffix, label %fail
suffix:
  %tail = call %Tok @next(%Tok %rp, ptr %limit)
  %unnamed_0 = call i1 @tok_eq(%Tok %tail, ptr @kw_unnamed)
  %unnamed_1 = call i1 @tok_eq(%Tok %tail, ptr @kw_loc_unnamed)
  %unnamed = or i1 %unnamed_0, %unnamed_1
  %following = call %Tok @next(%Tok %tail, ptr %limit)
  %attr = select i1 %unnamed, %Tok %following, %Tok %tail
  %addrspace = call i1 @tok_eq(%Tok %attr, ptr @kw_addrspace)
  br i1 %addrspace, label %space, label %success
space:
  %open_as = call %Tok @next(%Tok %attr, ptr %limit)
  %lp_ok_kind = extractvalue %Tok %open_as, 3
  %lp_ok = icmp eq i8 %lp_ok_kind, 40
  %number = call %Tok @next(%Tok %open_as, ptr %limit)
  %close_as = call %Tok @next(%Tok %number, ptr %limit)
  %rp_ok_kind = extractvalue %Tok %close_as, 3
  %rp_ok = icmp eq i8 %rp_ok_kind, 41
  %valid = and i1 %lp_ok, %rp_ok
  br i1 %valid, label %address, label %fail
address:
  %as = call i32 @lml_buf_push_cstr(ptr %out, ptr @m_address)
  %as_ok = icmp ne i32 %as, 0
  br i1 %as_ok, label %as_done, label %fail
as_done:
  %p = extractvalue %Tok %number, 0
  %n = call i32 @tok_size(%Tok %number)
  %id = call i32 @lml_buf_push_bytes(ptr %out, ptr %p, i32 %n)
  %id_ok = icmp ne i32 %id, 0
  br i1 %id_ok, label %id_done, label %fail
id_done:
  %end = call i32 @lml_buf_push_u8(ptr %out, i8 41)
  %end_ok = icmp ne i32 %end, 0
  br i1 %end_ok, label %end_done, label %fail
end_done:
  br label %success
success:
  ret i32 1
fail:
  ret i32 0
}

; Return the last token of an aggregate, scalar, pointer or function type.
define internal %Tok @type_end(%Tok %first, ptr %limit) nounwind memory(read) {
entry:
  %ptr = call i1 @tok_eq(%Tok %first, ptr @kw_ptr)
  %target = call i1 @tok_eq(%Tok %first, ptr @kw_target)
  %base = call %Tok @group_end(%Tok %first, ptr %limit)
  %base_kind = extractvalue %Tok %base, 3
  %broken = icmp ult i8 %base_kind, 2
  br i1 %broken, label %invalid, label %check_suffix
check_suffix:
  %after = call %Tok @next(%Tok %base, ptr %limit)
  %attr = call i1 @tok_eq(%Tok %after, ptr @kw_addrspace)
  %space = and i1 %ptr, %attr
  br i1 %space, label %address, label %suffix
address:
  %open = call %Tok @next(%Tok %after, ptr %limit)
  %paren_kind = extractvalue %Tok %open, 3
  %paren = icmp eq i8 %paren_kind, 40
  br i1 %paren, label %consume, label %invalid
suffix:
  %lp_kind = extractvalue %Tok %after, 3
  %lp = icmp eq i8 %lp_kind, 40
  br i1 %lp, label %consume, label %plain
consume:
  %group = phi %Tok [ %open, %address ], [ %after, %suffix ]
  %end = call %Tok @group_end(%Tok %group, ptr %limit)
  %next = call %Tok @next(%Tok %end, ptr %limit)
  %fn_kind = extractvalue %Tok %next, 3
  %fn = icmp eq i8 %fn_kind, 40
  %extra = or i1 %space, %target
  %more = and i1 %extra, %fn
  br i1 %more, label %function, label %done
function:
  %last = call %Tok @group_end(%Tok %next, ptr %limit)
  ret %Tok %last
done:
  ret %Tok %end
plain:
  ret %Tok %base
invalid:
  %err = insertvalue %Tok %first, i8 1, 3
  ret %Tok %err
}

; Public buffer API retains the five arguments. The command also supplies
; the source path for diagnostics and cross-file provenance.
define internal void @layout_init(ptr %pool) nounwind {
entry:
  %keys = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 1
  %tmp = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 2
  %nesting = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 3
  store %NameIndex zeroinitializer, ptr %pool
  call void @lml_str_list_init(ptr %keys)
  call void @lml_buf_init(ptr %tmp)
  store i32 0, ptr %nesting
  %depth = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 5
  store i32 0, ptr %depth
  ret void
}

define internal void @layout_free(ptr %pool) nounwind {
entry:
  %keys = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 1
  %tmp = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 2
  %slots = load ptr, ptr %pool
  call void @lml_free(ptr %slots)
  call void @lml_str_list_free(ptr %keys)
  call void @lml_buf_free(ptr %tmp)
  ret void
}

; A buffer caller can accumulate definitions across independent calls.
; Replay the earlier dense output slots in ID order to restore their keys.
define internal i1 @restore_slots(ptr %index, ptr %seen, ptr %types, ptr %pool) nounwind {
entry:
  %map = alloca %SlotMap, align 8
  %tmp = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %tmp)
  %x = insertvalue %SlotMap poison, ptr %index, 0
  %y = insertvalue %SlotMap %x, ptr %types, 1
  %z = insertvalue %SlotMap %y, ptr %pool, 2
  store %SlotMap %z, ptr %map
  %n = call i32 @buf_len(ptr %types)
  %empty = icmp eq i32 %n, 0
  br i1 %empty, label %done, label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %inc, %restore ]
  call void @lml_buf_clear(ptr %tmp)
  %made = call i32 @write_number(ptr %tmp, i32 %i)
  %ok = icmp ne i32 %made, 0
  br i1 %ok, label %find, label %fail
find:
  %data = load ptr, ptr %tmp
  %len = call i32 @buf_len(ptr %tmp)
  %end = getelementptr i8, ptr %data, i32 %len
  %name = call %Tok @lex(ptr %data, ptr %end, i32 1)
  %hash = call i32 @name_hash(%Tok %name)
  %slot = call ptr @lookup_name(ptr %index, ptr %seen, %Tok %name, i32 %hash)
  %oom = icmp eq ptr %slot, null
  br i1 %oom, label %fail, label %check
check:
  %prior = load ptr, ptr %slot
  %missing = icmp eq ptr %prior, null
  br i1 %missing, label %done, label %restore
restore:
  %added = call i1 @write_slot(ptr %tmp, %Tok %name, ptr %map)
  %inc = add i32 %i, 1
  br i1 %added, label %loop, label %fail
done:
  call void @lml_buf_free(ptr %tmp)
  ret i1 true
fail:
  call void @lml_buf_free(ptr %tmp)
  ret i1 false
}

define internal i32 @extract_buffer(ptr %data, i32 %len, ptr %seen, ptr %types, ptr %decls, ptr %docs) nounwind {
entry:
  %index = alloca %NameIndex, align 8
  %pool = alloca %AbiLayouts, align 8
  store %NameIndex zeroinitializer, ptr %index
  call void @layout_init(ptr %pool)
  %ready = call i1 @restore_slots(ptr %index, ptr %seen, ptr %types, ptr %pool)
  br i1 %ready, label %extract, label %cleanup
extract:
  %ok = call i32 @extract_file(ptr %index, ptr %data, i32 %len, ptr %seen, ptr %types, ptr %decls, ptr @m_buffer, ptr %docs, i32 0, ptr %pool)
  br label %cleanup
cleanup:
  %rc = phi i32 [ 0, %entry ], [ %ok, %extract ]
  call void @layout_free(ptr %pool)
  %slots = load ptr, ptr %index
  call void @lml_free(ptr %slots)
  ret i32 %rc
}

define dso_local i32 @cli_decls_extract_buffer(ptr %data, i32 %len, ptr %seen_types, ptr %out_types, ptr %out_decls) nounwind {
entry:
  %ok = call i32 @extract_buffer(ptr %data, i32 %len, ptr %seen_types, ptr %out_types, ptr %out_decls, ptr null)
  ret i32 %ok
}

; Return the start of a line without reading before the file. Only the line
; immediately above a definition may carry the single-line API contract.
define internal ptr @line_start(ptr %base, ptr %pos) nounwind memory(read) {
entry:
  br label %loop
loop:
  %p = phi ptr [ %pos, %entry ], [ %prev, %read ]
  %first = icmp eq ptr %p, %base
  br i1 %first, label %done, label %read
read:
  %prev = getelementptr i8, ptr %p, i32 -1
  %c = load i8, ptr %prev, align 1
  %newline = icmp eq i8 %c, 10
  br i1 %newline, label %done, label %loop
done:
  ret ptr %p
}

; Keep dependency text in indented Markdown code, not raw HTML or links.
; Preserve argument names here even though `decls` strips them for merging.
define internal i1 @append_api_doc(ptr %out, ptr %base, %Tok %def, %Tok %word, %Tok %name, %Tok %lp, %Tok %rp, ptr %limit, ptr %map) nounwind {
entry:
  %begin = extractvalue %Tok %def, 0
  %line = call ptr @line_start(ptr %base, ptr %begin)
  %first = icmp eq ptr %line, %base
  br i1 %first, label %signature, label %previous
previous:
  %nl = getelementptr i8, ptr %line, i32 -1
  %p = call ptr @line_start(ptr %base, ptr %nl)
  %n = call i32 @distance(ptr %p, ptr %nl)
  %enough = icmp sgt i32 %n, 7
  br i1 %enough, label %marker, label %signature
marker:
  %match = call i32 @lml_slice_eq_cstr(ptr %p, i32 7, ptr @api_marker, i32 0)
  %found = icmp ne i32 %match, 0
  br i1 %found, label %comment, label %signature
comment:
  %last = getelementptr i8, ptr %nl, i32 -1
  %c = load i8, ptr %last, align 1
  %cr = icmp eq i8 %c, 13
  %end = select i1 %cr, ptr %last, ptr %nl
  %text = getelementptr i8, ptr %p, i32 7
  %size = call i32 @distance(ptr %text, ptr %end)
  %prefix = call i32 @lml_buf_push_cstr(ptr %out, ptr @doc_comment)
  %write = call i32 @lml_buf_push_bytes(ptr %out, ptr %text, i32 %size)
  %break = call i32 @lml_buf_push_u8(ptr %out, i8 10)
  %a = and i32 %prefix, %write
  %b = and i32 %a, %break
  %ok = icmp ne i32 %b, 0
  br i1 %ok, label %signature, label %fail
signature:
  %x = call i32 @emit_signature(ptr %out, %Tok %word, %Tok %name, %Tok %lp, %Tok %rp, ptr %limit, ptr %map, i1 true)
  %blank = call i32 @lml_buf_push_cstr(ptr %out, ptr @doc_gap)
  %y = and i32 %x, %blank
  %success = icmp ne i32 %y, 0
  ret i1 %success
fail:
  ret i1 false
}

define dso_local i32 @cli_doc_extract_buffer(ptr %data, i32 %len, ptr %docs) nounwind {
entry:
  %seen = alloca %struct.LmlStrList, align 8
  %types = alloca %struct.LmlByteBuf, align 8
  %decls = alloca %struct.LmlByteBuf, align 8
  call void @lml_str_list_init(ptr %seen)
  call void @lml_buf_init(ptr %types)
  call void @lml_buf_init(ptr %decls)
  %ok = call i32 @extract_buffer(ptr %data, i32 %len, ptr %seen, ptr %types, ptr %decls, ptr %docs)
  call void @lml_str_list_free(ptr %seen)
  call void @lml_buf_free(ptr %types)
  call void @lml_buf_free(ptr %decls)
  ret i32 %ok
}

define internal i32 @extract_file(ptr %index, ptr %data, i32 %len, ptr %seen, ptr %types, ptr %decls, ptr %file, ptr %docs, i32 %mode, ptr %pool) nounwind {
entry:
  %type_index = alloca %NameIndex, align 8
  %mapping = alloca %SlotMap, align 8
  %type_names = alloca %struct.LmlStrList, align 8
  %slot_types = alloca %struct.LmlByteBuf, align 8
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %slot_types)
  store %NameIndex zeroinitializer, ptr %type_index
  call void @lml_str_list_init(ptr %type_names)
  call void @lml_buf_init(ptr %buf)
  %limit = getelementptr i8, ptr %data, i32 %len
  %first = call %Tok @lex(ptr %data, ptr %limit, i32 1)
  %doc = icmp ne ptr %docs, null
  %abi = icmp eq i32 %mode, 1
  %duplicates = icmp eq i32 %mode, 2
  %output = icmp eq i32 %mode, 0
  %mx = insertvalue %SlotMap poison, ptr %type_index, 0
  %my = insertvalue %SlotMap %mx, ptr %slot_types, 1
  %mz = insertvalue %SlotMap %my, ptr %pool, 2
  store %SlotMap %mz, ptr %mapping
  br i1 %output, label %check_slots, label %phase
check_slots:
  %scan = call i1 @may_have_slots(ptr %data, i32 %len)
  br label %phase
phase:
  ; Collect before resolving forward references. Duplicate lint needs
  ; names, ABI lint all definitions, and output only numbered definitions.
  %collect = phi i1 [ true, %entry ], [ %scan, %check_slots ], [ false, %eof ]
  %local_size = call i32 @buf_len(ptr %slot_types)
  %has_slots = icmp ne i32 %local_size, 0
  %remap = and i1 %has_slots, %output
  %map = select i1 %remap, ptr %mapping, ptr null
  br label %loop
loop:
  %t = phi %Tok [ %first, %phase ], [ %next, %advance ]
  %k = extractvalue %Tok %t, 3
  %line = extractvalue %Tok %t, 2
  switch i8 %k, label %keyword [
    i8 0, label %eof
    i8 1, label %parse_error
    i8 37, label %type_test
  ]
eof:
  br i1 %collect, label %phase, label %success
type_test:
  %eq = call %Tok @next(%Tok %t, ptr %limit)
  %assign_kind = extractvalue %Tok %eq, 3
  %assign = icmp eq i8 %assign_kind, 61
  %type = call %Tok @next(%Tok %eq, ptr %limit)
  %kw = call i1 @tok_eq(%Tok %type, ptr @kw_type)
  %definition = and i1 %assign, %kw
  br i1 %definition, label %type_rhs, label %skip
type_rhs:
  %rhs = call %Tok @next(%Tok %type, ptr %limit)
  %last = call %Tok @type_end(%Tok %rhs, ptr %limit)
  %tag = extractvalue %Tok %last, 3
  %bad = icmp ult i8 %tag, 2
  br i1 %bad, label %parse_error, label %type_mode
type_mode:
  br i1 %duplicates, label %scan_type, label %type_scope
type_scope:
  %numbered = call i1 @numbered_id(%Tok %t)
  %file_slot = and i1 %abi, %numbered
  %shared = xor i1 %file_slot, true
  %needed = or i1 %abi, %numbered
  %wanted = select i1 %collect, i1 %needed, i1 %shared
  br i1 %wanted, label %emit_type, label %advance
scan_type:
  br i1 %collect, label %remember_type, label %advance
remember_type:
  ; Do not alpha-rename known aggregate type names as if they were locals.
  %copied_type = call i1 @dup_name(ptr %buf, %Tok %t, i1 false)
  br i1 %copied_type, label %save_type, label %fail
save_type:
  %type_name = load ptr, ptr %buf
  %saved_name = call i32 @dup_intern(ptr %type_index, ptr %type_names, ptr %type_name, i32 1)
  %saved_type = icmp sge i32 %saved_name, 0
  br i1 %saved_type, label %advance, label %fail
emit_type:
  call void @lml_buf_clear(ptr %buf)
  %q = extractvalue %Tok %last, 1
  br i1 %abi, label %layout, label %verbatim
layout:
  ; Index canonical layouts so named and literal byval types agree.
  %field = phi %Tok [ %t, %emit_type ], [ %following, %layout_next ]
  ; Never expand the name on the left or a reference during collection.
  %pos = extractvalue %Tok %field, 0
  %lhs = extractvalue %Tok %t, 0
  %is_lhs = icmp eq ptr %pos, %lhs
  %raw = or i1 %is_lhs, %collect
  %field_written = call %Tok @abi_type_piece(ptr %buf, %Tok %field, %Tok %field, ptr %q, ptr %type_index, ptr %slot_types, ptr %pool, i1 %raw)
  %written_kind = extractvalue %Tok %field_written, 3
  %copied = icmp ugt i8 %written_kind, 1
  br i1 %copied, label %layout_next, label %fail
layout_next:
  %following = call %Tok @next(%Tok %field_written, ptr %q)
  %following_kind = extractvalue %Tok %following, 3
  %complete = icmp eq i8 %following_kind, 0
  br i1 %complete, label %copy_done, label %layout
verbatim:
  br i1 %remap, label %rewrite, label %original
rewrite:
  %printed = call i32 @emit_slice(ptr %buf, %Tok %t, ptr %q, ptr %map, i32 1)
  %printed_ok = icmp ne i32 %printed, 0
  br i1 %printed_ok, label %renamed, label %fail
renamed:
  %rendered = load ptr, ptr %buf
  %size = call i32 @buf_len(ptr %buf)
  %stop = getelementptr i8, ptr %rendered, i32 %size
  %key = call %Tok @lex(ptr %rendered, ptr %stop, i32 %line)
  br label %copy_done
original:
  %p = extractvalue %Tok %t, 0
  %n = call i32 @distance(ptr %p, ptr %q)
  %copy = call i32 @lml_buf_push_bytes(ptr %buf, ptr %p, i32 %n)
  %copy_ok = icmp ne i32 %copy, 0
  br i1 %copy_ok, label %copy_done, label %fail
copy_done:
  %type_key = phi %Tok [ %key, %renamed ], [ %t, %original ], [ %t, %layout_next ]
  %opaque = call i1 @tok_eq(%Tok %rhs, ptr @kw_opaque)
  %table = select i1 %collect, ptr %type_index, ptr %index
  %names = select i1 %collect, ptr %type_names, ptr %seen
  %layouts = select i1 %collect, ptr %slot_types, ptr %types
  %merged = call i32 @merge_decl(ptr %table, ptr %names, ptr %layouts, ptr %buf, %Tok %type_key, i1 %opaque, i1 false, ptr %file)
  %ok = icmp ne i32 %merged, 0
  br i1 %ok, label %advance, label %fail
keyword:
  br i1 %collect, label %skip, label %function_test
function_test:
  %def = call i1 @tok_eq(%Tok %t, ptr @kw_define)
  %decl = call i1 @tok_eq(%Tok %t, ptr @kw_declare)
  %header = or i1 %def, %decl
  br i1 %header, label %linkage, label %skip
linkage:
  %prev = phi %Tok [ %t, %function_test ], [ %word, %linkage ]
  %local_seen = phi i1 [ false, %function_test ], [ %private, %linkage ]
  %hidden_seen = phi i1 [ false, %function_test ], [ %hidden, %linkage ]
  %word = call %Tok @next(%Tok %prev, ptr %limit)
  %kind = call i32 @classify_def_kw(%Tok %word)
  %local = icmp eq i32 %kind, 2
  %not_public = call i1 @tok_eq(%Tok %word, ptr @kw_hidden)
  %hidden = or i1 %hidden_seen, %not_public
  %private = or i1 %local_seen, %local
  %modifier = icmp ne i32 %kind, 0
  br i1 %modifier, label %linkage, label %signature
signature:
  %name = call %Tok @find_callee(%Tok %word, ptr %limit, i1 false)
  %global_kind = extractvalue %Tok %name, 3
  %global = icmp eq i8 %global_kind, 64
  %lp = call %Tok @next(%Tok %name, ptr %limit)
  %paren_kind = extractvalue %Tok %lp, 3
  %paren = icmp eq i8 %paren_kind, 40
  %valid = and i1 %global, %paren
  br i1 %valid, label %arguments, label %parse_error
arguments:
  %rp = call %Tok @group_end(%Tok %lp, ptr %limit)
  %closed_kind = extractvalue %Tok %rp, 3
  %closed = icmp eq i8 %closed_kind, 41
  br i1 %closed, label %after_params, label %parse_error
after_params:
  br i1 %def, label %body, label %external_decl
external_decl:
  br i1 %abi, label %emit_fn, label %advance
body:
  %open = call %Tok @body_start(%Tok %rp, ptr %limit)
  %brace_kind = extractvalue %Tok %open, 3
  %brace = icmp eq i8 %brace_kind, 123
  br i1 %brace, label %balance, label %parse_error
balance:
  %close = call %Tok @group_end(%Tok %open, ptr %limit)
  %balanced_kind = extractvalue %Tok %close, 3
  %balanced = icmp eq i8 %balanced_kind, 125
  br i1 %balanced, label %body_mode, label %parse_error
body_mode:
  br i1 %duplicates, label %fingerprint, label %visibility
fingerprint:
  %tracked = call i1 @track_body(ptr %index, ptr %seen, ptr %type_index, ptr %type_names, ptr %file, %Tok %name, %Tok %word, %Tok %open, %Tok %close)
  br i1 %tracked, label %advance, label %fail
visibility:
  br i1 %private, label %advance, label %emit_fn
emit_fn:
  %tail = phi %Tok [ %rp, %external_decl ], [ %close, %visibility ]
  ; An unnamed global has no cross-module name, even with external linkage.
  %unnamed = call i1 @numbered_id(%Tok %name)
  br i1 %unnamed, label %advance, label %render_fn
render_fn:
  call void @lml_buf_clear(ptr %buf)
  %emit = call i32 @emit_signature(ptr %buf, %Tok %word, %Tok %name, %Tok %lp, %Tok %rp, ptr %limit, ptr %map, i1 false)
  %emitted = icmp ne i32 %emit, 0
  br i1 %emitted, label %check_mode, label %fail
check_mode:
  br i1 %abi, label %compare_abi, label %register
compare_abi:
  %compatible = call i1 @check_signature(ptr %index, ptr %seen, ptr %type_index, ptr %slot_types, ptr %pool, ptr %decls, ptr %buf, %Tok %name, ptr %file)
  br i1 %compatible, label %advance, label %fail
register:
  ; Hidden definitions still participate in cross-file signature checks.
  %insert = call i32 @merge_decl(ptr %index, ptr %seen, ptr %decls, ptr %buf, %Tok %name, i1 false, i1 %hidden, ptr %file)
  %inserted = icmp ne i32 %insert, 0
  br i1 %inserted, label %check_doc, label %fail
check_doc:
  %added = icmp eq i32 %insert, 2
  %publish = and i1 %doc, %added
  br i1 %publish, label %document, label %advance
document:
  %written = call i1 @append_api_doc(ptr %docs, ptr %data, %Tok %t, %Tok %word, %Tok %name, %Tok %lp, %Tok %rp, ptr %limit, ptr %map)
  br i1 %written, label %advance, label %fail
skip:
  %end = call %Tok @group_end(%Tok %t, ptr %limit)
  %invalid_kind = extractvalue %Tok %end, 3
  %invalid = icmp eq i8 %invalid_kind, 1
  br i1 %invalid, label %parse_error, label %advance
advance:
  %final = phi %Tok [ %end, %skip ], [ %last, %copy_done ], [ %last, %type_scope ], [ %last, %scan_type ], [ %last, %save_type ], [ %rp, %external_decl ], [ %close, %fingerprint ], [ %tail, %compare_abi ], [ %tail, %emit_fn ], [ %close, %visibility ], [ %tail, %check_doc ], [ %tail, %document ]
  %next = call %Tok @next(%Tok %final, ptr %limit)
  br label %loop
parse_error:
  call i32 @emit_lint_msg(ptr %file, i32 %line, ptr @m_parse, i32 0)
  br label %fail
fail:
  br label %release
success:
  br label %release
release:
  %rc = phi i32 [ 0, %fail ], [ 1, %success ]
  %type_slots = load ptr, ptr %type_index, align 8
  call void @lml_free(ptr %type_slots)
  call void @lml_str_list_free(ptr %type_names)
  call void @lml_buf_free(ptr %slot_types)
  call void @lml_buf_free(ptr %buf)
  ret i32 %rc
}

define dso_local i32 @cli_cmd_decls(ptr %src_list, ptr %out_file, i1 %doc) nounwind {
entry:
  %rc = call i32 @process_modules(ptr %src_list, ptr %out_file, i1 %doc, i32 0)
  ret i32 %rc
}

define hidden i32 @cli_analyze(ptr %src_list, i32 %mode) nounwind {
entry:
  %rc = call i32 @process_modules(ptr %src_list, ptr null, i1 false, i32 %mode)
  ret i32 %rc
}

; 0: emit APIs, 1: check external definitions + declarations, 2: duplicate bodies.
define internal i32 @process_modules(ptr %src_list, ptr %out_file, i1 %doc, i32 %mode) nounwind {
entry:
  %index = alloca %NameIndex, align 8
  store %NameIndex zeroinitializer, ptr %index
  %seen = alloca %struct.LmlStrList, align 8
  %types = alloca %struct.LmlByteBuf, align 8
  %decls = alloca %struct.LmlByteBuf, align 8
  %fbuf = alloca %struct.LmlByteBuf, align 8
  %pool = alloca %AbiLayouts, align 8
  %final = alloca %struct.LmlByteBuf, align 8
  call void @layout_init(ptr %pool)
  call void @lml_str_list_init(ptr %seen)
  call void @lml_buf_init(ptr %types)
  call void @lml_buf_init(ptr %decls)
  call void @lml_buf_init(ptr %fbuf)
  call void @lml_buf_init(ptr %final)

  %docs = select i1 %doc, ptr %final, ptr null
  %hdr = select i1 %doc, ptr @doc_header, ptr @m_decls_hdr
  %header = call i32 @lml_buf_push_cstr(ptr %final, ptr %hdr)
  %ready = icmp ne i32 %header, 0
  br i1 %ready, label %start, label %fail_cleanup
start:
  %lp = getelementptr %struct.LmlStrList, ptr %src_list, i64 0, i32 1
  %cnt = load i32, ptr %lp, align 4
  %any = icmp sgt i32 %cnt, 0
  br i1 %any, label %loop, label %assemble
loop:
  %i = phi i32 [ 0, %start ], [ %i1, %next ]
  %fp = call ptr @lml_str_list_get(ptr %src_list, i32 %i)
  call void @lml_buf_clear(ptr %fbuf)
  %rd = call i32 @cli_read_file(ptr %fp, ptr %fbuf)
  %ok = icmp ne i32 %rd, 0
  br i1 %ok, label %extract, label %err_read
err_read:
  %doc_read = select i1 %doc, ptr @doc_read, ptr @m_err_read_decl
  call void @cli_err(ptr %doc_read)
  call void @cli_err(ptr %fp)
  call void @cli_err(ptr @m_nl)
  br label %fail_cleanup
extract:
  %fdp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 0
  %flp = getelementptr %struct.LmlByteBuf, ptr %fbuf, i64 0, i32 1
  %fdata = load ptr, ptr %fdp, align 8
  %flen = load i32, ptr %flp, align 4
  %extracted = call i32 @extract_file(ptr %index, ptr %fdata, i32 %flen, ptr %seen, ptr %types, ptr %decls, ptr %fp, ptr %docs, i32 %mode, ptr %pool)
  %valid = icmp ne i32 %extracted, 0
  br i1 %valid, label %next, label %err_extract
err_extract:
  %printing = icmp eq i32 %mode, 0
  br i1 %printing, label %emit_error, label %fail_cleanup
emit_error:
  %doc_extract = select i1 %doc, ptr @doc_extract, ptr @m_extract
  call void @cli_err(ptr %doc_extract)
  call void @cli_err(ptr %fp)
  call void @cli_err(ptr @m_nl)
  br label %fail_cleanup
next:
  %i1 = add i32 %i, 1
  %more = icmp slt i32 %i1, %cnt
  br i1 %more, label %loop, label %assemble

assemble:
  %analysis = icmp ne i32 %mode, 0
  br i1 %analysis, label %analyzed, label %publish_api
analyzed:
  %abi = icmp eq i32 %mode, 1
  %notice = select i1 %abi, ptr @abi_ok, ptr @dups_ok
  call void @cli_out(ptr %notice)
  br label %ok_cleanup
publish_api:
  br i1 %doc, label %output, label %h_done
h_done:
  %tlp = getelementptr %struct.LmlByteBuf, ptr %types, i64 0, i32 1
  %tlen = load i32, ptr %tlp, align 4
  %has_t = icmp sgt i32 %tlen, 0
  br i1 %has_t, label %add_t, label %chk_d
add_t:
  %tdp = getelementptr %struct.LmlByteBuf, ptr %types, i64 0, i32 0
  %tdata = load ptr, ptr %tdp, align 8
  %pt = call i32 @lml_buf_push_bytes(ptr %final, ptr %tdata, i32 %tlen)
  %pt_ok = icmp ne i32 %pt, 0
  br i1 %pt_ok, label %pt_done, label %fail_cleanup
pt_done:
  %pn = call i32 @lml_buf_push_u8(ptr %final, i8 10)
  %pn_ok = icmp ne i32 %pn, 0
  br i1 %pn_ok, label %pn_done, label %fail_cleanup
pn_done:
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
  %pd_ok = icmp ne i32 %pd, 0
  br i1 %pd_ok, label %pd_done, label %fail_cleanup
pd_done:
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
  %doc_write = select i1 %doc, ptr @doc_write, ptr @m_err_wr_decl
  call void @cli_err(ptr %doc_write)
  call void @cli_err(ptr %out_file)
  call void @cli_err(ptr @m_nl)
  br label %fail_cleanup
write_out:
  %sent = call i32 @cli_out_n_checked(ptr %odata, i32 %olen)
  %full = icmp ne i32 %sent, 0
  br i1 %full, label %ok_cleanup, label %err_stdout
err_stdout:
  call void @cli_err(ptr @m_stdout)
  br label %fail_cleanup
ok_cleanup:
  br label %cleanup
fail_cleanup:
  br label %cleanup
cleanup:
  %ret_v = phi i32 [ 0, %ok_cleanup ], [ 1, %fail_cleanup ]
  call void @lml_str_list_free(ptr %seen)
  call void @lml_buf_free(ptr %types)
  call void @lml_buf_free(ptr %decls)
  call void @lml_buf_free(ptr %fbuf)
  call void @lml_buf_free(ptr %final)
  call void @layout_free(ptr %pool)
  %slots = load ptr, ptr %index
  call void @lml_free(ptr %slots)
  ret i32 %ret_v
}

; Optional project-wide passes. Use the same lexer and declaration merger as decls.
@abi_ok = private unnamed_addr constant [29 x i8] c"lml lint: ABI checks passed\0A\00", align 1
@dups_ok = private unnamed_addr constant [35 x i8] c"lml lint: duplicate scan complete\0A\00", align 1
@abi_ignore = private unnamed_addr constant [149 x i8] c"ccc\00nocapture\00noalias\00noundef\00nonnull\00readonly\00readnone\00writeonly\00returned\00nofree\00immarg\00writable\00dead_on_unwind\00dead_on_return\00allocalign\00allocptr\00\00", align 1
@abi_dead_on_return = private unnamed_addr constant [15 x i8] c"dead_on_return\00", align 1
@abi_param = private unnamed_addr constant [78 x i8] c"captures\00dereferenceable\00dereferenceable_or_null\00range\00initializes\00nofpclass\00\00", align 1
@abi_zero = private unnamed_addr constant [2 x i8] c"0\00", align 1
@abi_padded_int = private unnamed_addr constant [3 x i8] c"i0\00", align 1
@abi_cc = private unnamed_addr constant [3 x i8] c"cc\00", align 1
@abi_byval = private unnamed_addr constant [6 x i8] c"byval\00", align 1
@abi_flags = private unnamed_addr constant [66 x i8] c"signext\00zeroext\00inreg\00nest\00swiftself\00swifterror\00swiftasync\00noext\00\00", align 1
; LLVM 23 canonical spelling by numeric calling convention. Empty entries
; stay numeric; only ccN / cc N requires walking the table.
@abi_conventions = private unnamed_addr constant [1091 x i8] c"ccc\00\00\00\00\00\00\00\00fastcc\00coldcc\00ghccc\00\00\00anyregcc\00preserve_mostcc\00preserve_allcc\00swiftcc\00cxx_fast_tlscc\00tailcc\00cfguard_checkcc\00swifttailcc\00preserve_nonecc\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00x86_stdcallcc\00x86_fastcallcc\00arm_apcscc\00arm_aapcscc\00arm_aapcs_vfpcc\00msp430_intrcc\00x86_thiscallcc\00ptx_kernel\00ptx_device\00\00\00spir_func\00spir_kernel\00intel_ocl_bicc\00x86_64_sysvcc\00win64cc\00x86_vectorcallcc\00hhvmcc\00hhvm_ccc\00x86_intrcc\00avr_intrcc\00avr_signalcc\00\00amdgpu_vs\00amdgpu_gs\00amdgpu_ps\00amdgpu_cs\00amdgpu_kernel\00x86_regcallcc\00amdgpu_hs\00\00amdgpu_ls\00amdgpu_es\00aarch64_vector_pcs\00aarch64_sve_vector_pcs\00\00amdgpu_gfx\00\00aarch64_sme_preservemost_from_x0\00aarch64_sme_preservemost_from_x2\00amdgpu_cs_chain\00amdgpu_cs_chain_preserve\00m68k_rtdcc\00graalcc\00\00\00riscv_vector_cc\00aarch64_sme_preservemost_from_x1\00riscv_vls_cc(32)\00riscv_vls_cc(64)\00riscv_vls_cc(128)\00riscv_vls_cc(256)\00riscv_vls_cc(512)\00riscv_vls_cc(1024)\00riscv_vls_cc(2048)\00riscv_vls_cc(4096)\00riscv_vls_cc(8192)\00riscv_vls_cc(16384)\00riscv_vls_cc(32768)\00riscv_vls_cc(65536)\00amdgpu_gfx_whole_wave\00cheriot_compartmentcallcc\00cheriot_compartmentcalleecc\00cheriot_librarycallcc\00", align 1
@dup_msg = private unnamed_addr constant [19 x i8] c": duplicate body: \00", align 1
@shared_name = private unnamed_addr constant [14 x i8] c"lml.shared.ll\00", align 1
@shared_begin = private unnamed_addr constant [19 x i8] c"; lml:begin shared\00", align 1
@shared_end = private unnamed_addr constant [17 x i8] c"; lml:end shared\00", align 1
@shared_fail = private unnamed_addr constant [58 x i8] c"lml decls: invalid or stale shared block, or I/O failed: \00", align 1
@shared_ok = private unnamed_addr constant [32 x i8] c"lml decls: shared blocks ready\0A\00", align 1

; Each buffer has its own cursor. Index newly appended records once on
; demand, including data supplied by a previous buffer extraction. A rehash
; resets both cursors. Opaque promotion shifts only the type buffer.
define internal void @index_records(ptr %index, ptr %out, i1 %fn) nounwind {
entry:
  %n = call i32 @buf_len(ptr %out)
  %tc = getelementptr %NameIndex, ptr %index, i32 0, i32 2
  %fc = getelementptr %NameIndex, ptr %index, i32 0, i32 3
  %cursor = select i1 %fn, ptr %fc, ptr %tc
  %pos = load i32, ptr %cursor
  %current = icmp uge i32 %pos, %n
  br i1 %current, label %done, label %start
start:
  %p = load ptr, ptr %out
  %slots = load ptr, ptr %index
  %cp = getelementptr %NameIndex, ptr %index, i32 0, i32 1
  %cap = load i32, ptr %cp
  %begin = getelementptr i8, ptr %p, i32 %pos
  %limit = getelementptr i8, ptr %p, i32 %n
  %first = call %Tok @lex(ptr %begin, ptr %limit, i32 1)
  br i1 %fn, label %decls, label %loop
decls:
  ; The declaration emitter writes one global name per declaration.
  %token = phi %Tok [ %first, %start ], [ %next, %advance ]
  %header = phi i32 [ 0, %start ], [ %record, %advance ]
  %kind = extractvalue %Tok %token, 3
  %end_of_buffer = icmp ult i8 %kind, 2
  br i1 %end_of_buffer, label %finish, label %check
check:
  %decl = call i1 @tok_eq(%Tok %token, ptr @kw_declare)
  %ptr = extractvalue %Tok %token, 0
  %at = call i32 @distance(ptr %p, ptr %ptr)
  %mark = add i32 %at, 1
  %record = select i1 %decl, i32 %mark, i32 %header
  %global = icmp eq i8 %kind, 64
  br i1 %global, label %save, label %advance
save:
  %hash = call i32 @name_hash(%Tok %token)
  %fslot = call ptr @name_slot(ptr %slots, i32 %cap, %Tok %token, i32 %hash)
  %fp = getelementptr %NameSlot, ptr %fslot, i32 0, i32 5
  store i32 %record, ptr %fp
  br label %advance
advance:
  %next = call %Tok @next(%Tok %token, ptr %limit)
  br label %decls
loop:
  %t = phi %Tok [ %first, %start ], [ %following, %read ]
  %k = extractvalue %Tok %t, 3
  %valid = icmp eq i8 %k, 37
  br i1 %valid, label %read, label %finish
read:
  %eq = call %Tok @next(%Tok %t, ptr %limit)
  %type = call %Tok @next(%Tok %eq, ptr %limit)
  %rhs = call %Tok @next(%Tok %type, ptr %limit)
  %end = call %Tok @type_end(%Tok %rhs, ptr %limit)
  %h = call i32 @name_hash(%Tok %t)
  %slot = call ptr @name_slot(ptr %slots, i32 %cap, %Tok %t, i32 %h)
  %off = getelementptr %NameSlot, ptr %slot, i32 0, i32 3
  %len = getelementptr %NameSlot, ptr %slot, i32 0, i32 4
  %tp = getelementptr %NameSlot, ptr %slot, i32 0, i32 5
  %name = extractvalue %Tok %t, 0
  %start_pos = call i32 @distance(ptr %p, ptr %name)
  %encoded = add i32 %start_pos, 1
  store i32 %encoded, ptr %tp
  %a = extractvalue %Tok %rhs, 0
  %b = extractvalue %Tok %end, 1
  %offset = call i32 @distance(ptr %p, ptr %a)
  %size = call i32 @distance(ptr %a, ptr %b)
  store i32 %offset, ptr %off
  store i32 %size, ptr %len
  %following = call %Tok @next(%Tok %end, ptr %limit)
  br label %loop
finish:
  store i32 %n, ptr %cursor
  br label %done
done:
  ret void
}

; A real RHS can start with another % identifier. Return the record itself
; so an alias can never be confused with an unknown type.
define internal ptr @layout_slot(ptr %index, ptr %types, %Tok %name) nounwind {
entry:
  %n = call i32 @buf_len(ptr %types)
  %empty = icmp eq i32 %n, 0
  br i1 %empty, label %unknown, label %lookup
lookup:
  call void @index_records(ptr %index, ptr %types, i1 false)
  %slots = load ptr, ptr %index
  %cp = getelementptr %NameIndex, ptr %index, i32 0, i32 1
  %cap = load i32, ptr %cp
  %hash = call i32 @name_hash(%Tok %name)
  %found = call ptr @name_slot(ptr %slots, i32 %cap, %Tok %name, i32 %hash)
  %lp = getelementptr %NameSlot, ptr %found, i32 0, i32 4
  %length = load i32, ptr %lp
  %missing = icmp eq i32 %length, 0
  %result = select i1 %missing, ptr null, ptr %found
  ret ptr %result
unknown:
  ret ptr null
}

; Drop leading zeroes without parsing a potentially wide decimal into a host
; integer. Keep one digit for zero and the original end for the lexer cursor.
define internal %Tok @abi_decimal(%Tok %digits) nounwind memory(read) {
entry:
  %begin = extractvalue %Tok %digits, 0
  %end = extractvalue %Tok %digits, 1
  %empty = icmp eq ptr %begin, %end
  br i1 %empty, label %unchanged, label %scan
scan:
  %p = phi ptr [ %begin, %entry ], [ %next, %scan ]
  %c = load i8, ptr %p
  %zero = icmp eq i8 %c, 48
  %next = getelementptr i8, ptr %p, i32 1
  %more = icmp ne ptr %next, %end
  %skip = and i1 %zero, %more
  br i1 %skip, label %scan, label %done
done:
  %x = insertvalue %Tok %digits, ptr %p, 0
  %result = insertvalue %Tok %x, i8 %c, 3
  ret %Tok %result
unchanged:
  ret %Tok %digits
}

; Shared by signature and aggregate layout comparisons. The rendered token
; can come from a resolved type or convention, while the cursor always
; refers to the input. Return the last consumed token, or zero on failure.
define internal %Tok @abi_append(ptr %buf, %Tok %piece, %Tok %cursor, ptr %limit) nounwind {
entry:
  %k = extractvalue %Tok %piece, 3
  switch i8 %k, label %copy [
    i8 48, label %decimal
    i8 97, label %address
    i8 105, label %int_type
  ]
address:
  %space = call i1 @tok_eq(%Tok %piece, ptr @kw_addrspace)
  br i1 %space, label %read_space, label %copy
read_space:
  %open = call %Tok @next(%Tok %cursor, ptr %limit)
  %number = call %Tok @next(%Tok %open, ptr %limit)
  %value = call %Tok @abi_decimal(%Tok %number)
  %zero = call i1 @tok_eq(%Tok %value, ptr @abi_zero)
  br i1 %zero, label %check_space, label %copy
check_space:
  %close = call %Tok @next(%Tok %number, ptr %limit)
  %left = extractvalue %Tok %open, 3
  %right = extractvalue %Tok %close, 3
  %lp = icmp eq i8 %left, 40
  %rp = icmp eq i8 %right, 41
  %default = and i1 %lp, %rp
  br i1 %default, label %skip, label %copy
skip:
  ret %Tok %close
int_type:
  %tp = extractvalue %Tok %piece, 0
  %tn = call i32 @tok_size(%Tok %piece)
  %padded = call i32 @lml_slice_starts_with_cstr(ptr %tp, i32 %tn, ptr @abi_padded_int, i32 0)
  %trim = icmp ne i32 %padded, 0
  br i1 %trim, label %width, label %copy
width:
  %ip = call i32 @lml_buf_push_u8(ptr %buf, i8 105)
  %ip_ok = icmp ne i32 %ip, 0
  %w = getelementptr i8, ptr %tp, i32 1
  %width_digits = insertvalue %Tok %piece, ptr %w, 0
  br i1 %ip_ok, label %decimal, label %fail
decimal:
  %digits = phi %Tok [ %piece, %entry ], [ %width_digits, %width ]
  %canonical = call %Tok @abi_decimal(%Tok %digits)
  br label %copy
copy:
  %word = phi %Tok [ %piece, %entry ], [ %piece, %address ], [ %piece, %read_space ], [ %piece, %check_space ], [ %piece, %int_type ], [ %canonical, %decimal ]
  %ptr = extractvalue %Tok %word, 0
  %size = call i32 @tok_size(%Tok %word)
  %a = call i32 @lml_buf_push_bytes(ptr %buf, ptr %ptr, i32 %size)
  %b = call i32 @lml_buf_push_u8(ptr %buf, i8 32)
  %ok = and i32 %a, %b
  %wrote = icmp ne i32 %ok, 0
  br i1 %wrote, label %done, label %fail
done:
  ret %Tok %cursor
fail:
  ret %Tok zeroinitializer
}

; Intern complete tokens, never hash values alone. S and N are private
; comparison tags for structures and names, never emitted by decls or doc.
define internal i1 @abi_emit_id(ptr %buf, i8 %tag, i32 %id) nounwind {
entry:
  %valid = icmp sge i32 %id, 0
  br i1 %valid, label %emit, label %fail
emit:
  %a = call i32 @lml_buf_push_u8(ptr %buf, i8 %tag)
  %b = call i32 @lml_buf_push_u32_dec(ptr %buf, i32 %id)
  %c = call i32 @lml_buf_push_u8(ptr %buf, i8 32)
  %ab = and i32 %a, %b
  %abc = and i32 %ab, %c
  %ok = icmp ne i32 %abc, 0
  ret i1 %ok
fail:
  ret i1 false
}

; Memoize each local slot by the canonical tokens it emits. A reference
; to a shared subtree then costs one lookup, even for a deep type graph.
; The file-local table is complete and cannot grow during resolution.
define internal i1 @expand_slot(ptr %out, ptr %index, ptr %types, %Tok %name, ptr %pool, ptr %map) nounwind {
entry:
  %keys = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 1
  %slot = call ptr @layout_slot(ptr %index, ptr %types, %Tok %name)
  %printing = icmp ne ptr %map, null
  %missing = icmp eq ptr %slot, null
  br i1 %missing, label %undefined, label %inspect
undefined:
  br i1 %printing, label %fail, label %opaque
inspect:
  %data = load ptr, ptr %types
  %op = getelementptr %NameSlot, ptr %slot, i32 0, i32 3
  %lp = getelementptr %NameSlot, ptr %slot, i32 0, i32 4
  %at = load i32, ptr %op
  %length = load i32, ptr %lp
  %begin = getelementptr i8, ptr %data, i32 %at
  %limit = getelementptr i8, ptr %begin, i32 %length
  br i1 %printing, label %lookup, label %named
named:
  %match = call i32 @lml_slice_eq_cstr(ptr %begin, i32 %length, ptr @kw_opaque, i32 0)
  %is_opaque = icmp ne i32 %match, 0
  br i1 %is_opaque, label %opaque, label %lookup
opaque:
  ; Leave an opaque reference as a name, including inside an aggregate.
  %tmp = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 2
  %made = call i1 @dup_name(ptr %tmp, %Tok %name, i1 false)
  br i1 %made, label %intern, label %fail
intern:
  %text = load ptr, ptr %tmp
  %symbol = call i32 @dup_intern(ptr %pool, ptr %keys, ptr %text, i32 1)
  %copied = call i1 @abi_emit_id(ptr %out, i8 78, i32 %symbol)
  ret i1 %copied
lookup:
  %cache = getelementptr %NameSlot, ptr %slot, i32 0, i32 6
  %cached = load i32, ptr %cache
  switch i32 %cached, label %reuse [ i32 0, label %start
                                     i32 -1, label %fail ]
reuse:
  %id = sub i32 %cached, 1
  br i1 %printing, label %number, label %text_key
text_key:
  %s = call ptr @lml_str_list_get(ptr %keys, i32 %id)
  %ok = call i32 @lml_buf_push_cstr(ptr %out, ptr %s)
  %success = icmp ne i32 %ok, 0
  ret i1 %success
start:
  ; Limit reference depth and detect cycles even for non-struct aliases.
  %dp = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 5
  %depth = load i32, ptr %dp
  %room = icmp ult i32 %depth, 256
  br i1 %room, label %expand, label %fail
expand:
  %inc = add i32 %depth, 1
  store i32 %inc, ptr %dp
  store i32 -1, ptr %cache
  %offset = call i32 @buf_len(ptr %out)
  %first = call %Tok @lex(ptr %begin, ptr %limit, i32 1)
  br i1 %printing, label %output_key, label %loop
output_key:
  ; Output keys preserve named fields and refer to numbered children by
  ; their output IDs. Equal definitions share one ID across modules.
  %made_key = call i32 @emit_slice(ptr %out, %Tok %first, ptr %limit, ptr %map, i32 2)
  %valid_key = icmp ne i32 %made_key, 0
  br i1 %valid_key, label %save, label %fail
loop:
  %t = phi %Tok [ %first, %expand ], [ %next, %advance ]
  %k = extractvalue %Tok %t, 3
  switch i8 %k, label %emit [ i8 0, label %save
                              i8 1, label %fail ]
emit:
  %end = call %Tok @abi_type_piece(ptr %out, %Tok %t, %Tok %t, ptr %limit, ptr %index, ptr %types, ptr %pool, i1 false)
  %tag = extractvalue %Tok %end, 3
  %written = icmp ugt i8 %tag, 1
  br i1 %written, label %advance, label %fail
advance:
  %next = call %Tok @next(%Tok %end, ptr %limit)
  br label %loop
save:
  store i32 %depth, ptr %dp
  %base = load ptr, ptr %out
  %key = getelementptr i8, ptr %base, i32 %offset
  %added = call i32 @dup_intern(ptr %pool, ptr %keys, ptr %key, i32 1)
  %encoded = add i32 %added, 1
  store i32 %encoded, ptr %cache
  %saved = icmp sge i32 %added, 0
  %replace = and i1 %printing, %saved
  br i1 %replace, label %truncate, label %done
truncate:
  %out_len = getelementptr %struct.LmlByteBuf, ptr %out, i32 0, i32 1
  store i32 %offset, ptr %out_len
  store i8 0, ptr %key
  br label %number
number:
  %slot_id = phi i32 [ %id, %reuse ], [ %added, %truncate ]
  %result = call i32 @write_number(ptr %out, i32 %slot_id)
  %written_id = icmp ne i32 %result, 0
  ret i1 %written_id
done:
  ret i1 %saved
fail:
  ret i1 false
}

; Collapse each completed structure to its interned key. This makes
; literal, named and numbered outer layouts agree regardless of sharing.
define internal %Tok @abi_type_piece(ptr %buf, %Tok %piece, %Tok %cursor, ptr %limit, ptr %index, ptr %types, ptr %pool, i1 %raw) nounwind {
entry:
  br i1 %raw, label %plain, label %dispatch
dispatch:
  %keys = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 1
  %dp = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 3
  %depth = load i32, ptr %dp
  %k = extractvalue %Tok %piece, 3
  switch i8 %k, label %plain [ i8 37, label %type
                               i8 123, label %open
                               i8 125, label %close ]
open:
  %room = icmp ult i32 %depth, 256
  br i1 %room, label %mark, label %fail
mark:
  %sp = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 4, i32 %depth
  %offset = call i32 @buf_len(ptr %buf)
  store i32 %offset, ptr %sp
  %inc = add i32 %depth, 1
  store i32 %inc, ptr %dp
  br label %plain
close:
  %has = icmp ne i32 %depth, 0
  br i1 %has, label %collapse, label %fail
collapse:
  %dec = sub i32 %depth, 1
  store i32 %dec, ptr %dp
  %top = getelementptr %AbiLayouts, ptr %pool, i32 0, i32 4, i32 %dec
  %start = load i32, ptr %top
  %data = load ptr, ptr %buf
  %key = getelementptr i8, ptr %data, i32 %start
  %layout = call i32 @dup_intern(ptr %pool, ptr %keys, ptr %key, i32 1)
  %length = getelementptr %struct.LmlByteBuf, ptr %buf, i32 0, i32 1
  store i32 %start, ptr %length
  store i8 0, ptr %key
  %structure = call i1 @abi_emit_id(ptr %buf, i8 83, i32 %layout)
  br i1 %structure, label %done, label %fail
type:
  %ok = call i1 @expand_slot(ptr %buf, ptr %index, ptr %types, %Tok %piece, ptr %pool, ptr null)
  br i1 %ok, label %done, label %fail
plain:
  %consumed = call %Tok @abi_append(ptr %buf, %Tok %piece, %Tok %cursor, ptr %limit)
  ret %Tok %consumed
done:
  ret %Tok %cursor
fail:
  ret %Tok zeroinitializer
}

; Numeric conventions are the uncommon case. Keep unassigned IDs distinct.
define internal %Tok @abi_convention(%Tok %digits) nounwind memory(read) {
entry:
  %begin = extractvalue %Tok %digits, 0
  %end = extractvalue %Tok %digits, 1
  br label %parse
parse:
  %p = phi ptr [ %begin, %entry ], [ %next, %step ]
  %n = phi i32 [ 0, %entry ], [ %id, %step ]
  %done = icmp eq ptr %p, %end
  br i1 %done, label %walk, label %digit
digit:
  %ch = load i8, ptr %p
  %d = sub i8 %ch, 48
  %valid = icmp ult i8 %d, 10
  br i1 %valid, label %step, label %unknown
step:
  %v = zext i8 %d to i32
  %base = mul i32 %n, 10
  %id = add i32 %base, %v
  %next = getelementptr i8, ptr %p, i32 1
  %known = icmp ult i32 %id, 128
  br i1 %known, label %parse, label %unknown
walk:
  %word = phi ptr [ @abi_conventions, %parse ], [ %following, %advance ]
  %i = phi i32 [ 0, %parse ], [ %inc, %advance ]
  %len = call i32 @lml_str_len(ptr %word)
  %stop = getelementptr i8, ptr %word, i32 %len
  %match = icmp eq i32 %i, %n
  br i1 %match, label %found, label %advance
advance:
  %inc = add i32 %i, 1
  %following = getelementptr i8, ptr %stop, i32 1
  br label %walk
found:
  %blank = icmp eq i32 %len, 0
  %x = insertvalue %Tok %digits, ptr %word, 0
  %y = insertvalue %Tok %x, ptr %stop, 1
  %result = select i1 %blank, %Tok %digits, %Tok %y
  ret %Tok %result
unknown:
  ret %Tok %digits
}

; Bare ABI flags form a set. Emit it at the return/parameter boundary,
; together with alignment only for a by-value copy. A nested group may
; itself contain commas and parentheses, so it cannot end the parameter.
define internal i1 @flush_abi_attrs(ptr %out, i32 %flags, i1 %byval, %Tok %align) nounwind {
entry:
  %any = icmp ne i32 %flags, 0
  br i1 %any, label %emit, label %alignment
emit:
  %a = call i32 @lml_buf_push_u32_dec(ptr %out, i32 %flags)
  %b = call i32 @lml_buf_push_u8(ptr %out, i8 32)
  %both = and i32 %a, %b
  %wrote = icmp ne i32 %both, 0
  br i1 %wrote, label %alignment, label %fail
alignment:
  %p = extractvalue %Tok %align, 0
  %explicit = icmp ne ptr %p, null
  %keep = and i1 %byval, %explicit
  br i1 %keep, label %write, label %ok
write:
  %n = call i32 @tok_size(%Tok %align)
  %c = call i32 @lml_buf_push_cstr(ptr %out, ptr @kw_align)
  %d = call i32 @lml_buf_push_bytes(ptr %out, ptr %p, i32 %n)
  %e = call i32 @lml_buf_push_u8(ptr %out, i8 32)
  %cd = and i32 %c, %d
  %all = and i32 %cd, %e
  %good = icmp ne i32 %all, 0
  ret i1 %good
ok:
  ret i1 true
fail:
  ret i1 false
}

; Strip optimizer-only promises, not calling conventions or ABI attributes.
; Keep typed attributes, varargs and non-default address spaces.
define internal i1 @check_signature(ptr %index, ptr %seen, ptr %type_index, ptr %slot_types, ptr %pool, ptr %decls, ptr %sig, %Tok %name, ptr %file) nounwind {
entry:
  %buf = alloca %struct.LmlByteBuf, align 8
  call void @lml_buf_init(ptr %buf)
  %p = load ptr, ptr %sig
  %n = call i32 @buf_len(ptr %sig)
  %limit = getelementptr i8, ptr %p, i32 %n
  %first = call %Tok @lex(ptr %p, ptr %limit, i32 1)
  br label %loop
loop:
  %t = phi %Tok [ %first, %entry ], [ %next, %advance ]
  %depth = phi i32 [ 0, %entry ], [ %depth1, %advance ]
  %flags = phi i32 [ 0, %entry ], [ %flags1, %advance ]
  %byval = phi i1 [ false, %entry ], [ %byval1, %advance ]
  %alignment = phi %Tok [ zeroinitializer, %entry ], [ %alignment1, %advance ]
  %k = extractvalue %Tok %t, 3
  switch i8 %k, label %classify [
    i8 0, label %merge
    i8 1, label %fail
    i8 37, label %plain
    i8 64, label %flush
    i8 44, label %separator
    i8 41, label %separator
    i8 99, label %cc_test
  ]
separator:
  %outer = icmp eq i32 %depth, 1
  br i1 %outer, label %flush, label %plain
flush:
  %pushed = call i1 @flush_abi_attrs(ptr %buf, i32 %flags, i1 %byval, %Tok %alignment)
  br i1 %pushed, label %plain, label %fail
cc_test:
  %start = extractvalue %Tok %t, 0
  %len = call i32 @tok_size(%Tok %t)
  %cc = call i32 @lml_slice_starts_with_cstr(ptr %start, i32 %len, ptr @abi_cc, i32 0)
  %prefix = icmp ne i32 %cc, 0
  br i1 %prefix, label %cc_kind, label %attr
cc_kind:
  %split = icmp eq i32 %len, 2
  br i1 %split, label %spaced, label %joined
joined:
  %suffix = getelementptr i8, ptr %start, i32 2
  %ch = load i8, ptr %suffix
  %d = sub i8 %ch, 48
  %numeric = icmp ult i8 %d, 10
  %id = insertvalue %Tok %t, ptr %suffix, 0
  br i1 %numeric, label %map_cc, label %attr
spaced:
  %number = call %Tok @next(%Tok %t, ptr %limit)
  br label %map_cc
map_cc:
  %digits = phi %Tok [ %id, %joined ], [ %number, %spaced ]
  %cc_id = call %Tok @abi_decimal(%Tok %digits)
  %convention = call %Tok @abi_convention(%Tok %cc_id)
  %default = call i1 @tok_eq(%Tok %convention, ptr @abi_ignore)
  br i1 %default, label %advance, label %copy
classify:
  %alpha = sub i8 %k, 97
  %word = icmp ult i8 %alpha, 26
  br i1 %word, label %attr, label %plain
attr:
  %ignored = call i1 @tok_in(%Tok %t, ptr @abi_ignore)
  br i1 %ignored, label %attr_ignored, label %check_arg
attr_ignored:
  %is_dor = call i1 @tok_eq(%Tok %t, ptr @abi_dead_on_return)
  br i1 %is_dor, label %dor_peek, label %attr_done
dor_peek:
  %dor_next = call %Tok @next(%Tok %t, ptr %limit)
  %dor_k = extractvalue %Tok %dor_next, 3
  %dor_paren = icmp eq i8 %dor_k, 40
  br i1 %dor_paren, label %dor_group, label %attr_done
dor_group:
  %dor_end = call %Tok @group_end(%Tok %dor_next, ptr %limit)
  br label %attr_done
attr_done:
  %attr_prev = phi %Tok [ %t, %attr_ignored ], [ %t, %dor_peek ], [ %dor_end, %dor_group ]
  br label %advance
check_arg:
  %group = call i1 @tok_in(%Tok %t, ptr @abi_param)
  %align = call i1 @tok_eq(%Tok %t, ptr @kw_align)
  %has_arg = or i1 %group, %align
  br i1 %has_arg, label %read_arg, label %flag
read_arg:
  %arg = call %Tok @next(%Tok %t, ptr %limit)
  br i1 %group, label %argument, label %read_number
read_number:
  ; LLVM accepts both align N and align(N). Keep the group end separate
  ; from its numeric value so an alignment never compares as just '('.
  %kind = extractvalue %Tok %arg, 3
  %paren = icmp eq i8 %kind, 40
  br i1 %paren, label %unwrap, label %normalize
unwrap:
  %inner = call %Tok @next(%Tok %arg, ptr %limit)
  br label %normalize
normalize:
  %raw = phi %Tok [ %arg, %read_number ], [ %inner, %unwrap ]
  %value = call %Tok @abi_decimal(%Tok %raw)
  br label %argument
argument:
  %pending = phi %Tok [ %alignment, %read_arg ], [ %value, %normalize ]
  %last = call %Tok @group_end(%Tok %arg, ptr %limit)
  br label %advance
flag:
  %pos = call i32 @token_position(%Tok %t, ptr @abi_flags)
  %bare = icmp ne i32 %pos, 0
  %bit = shl i32 1, %pos
  %set = or i32 %flags, %bit
  br i1 %bare, label %advance, label %plain
plain:
  br label %copy
copy:
  %piece = phi %Tok [ %t, %plain ], [ %convention, %map_cc ]
  %cursor = phi %Tok [ %t, %plain ], [ %digits, %map_cc ]
  %consumed = call %Tok @abi_type_piece(ptr %buf, %Tok %piece, %Tok %cursor, ptr %limit, ptr %type_index, ptr %slot_types, ptr %pool, i1 false)
  %tag = extractvalue %Tok %consumed, 3
  %wrote = icmp ugt i8 %tag, 1
  br i1 %wrote, label %advance, label %fail
advance:
  %prev = phi %Tok [ %attr_prev, %attr_done ], [ %consumed, %copy ], [ %last, %argument ], [ %t, %flag ], [ %digits, %map_cc ]
  %mask = phi i32 [ %flags, %attr_done ], [ %flags, %copy ], [ %flags, %argument ], [ %set, %flag ], [ %flags, %map_cc ]
  %al = phi %Tok [ %alignment, %attr_done ], [ %alignment, %copy ], [ %pending, %argument ], [ %alignment, %flag ], [ %alignment, %map_cc ]
  %close = call i8 @closer(i8 %k)
  %opens = icmp ne i8 %close, 0
  %r1 = icmp eq i8 %k, 41
  %r2 = icmp eq i8 %k, 93
  %r3 = icmp eq i8 %k, 125
  %r4 = icmp eq i8 %k, 62
  %rd = or i1 %r1, %r2
  %rb = or i1 %r3, %r4
  %closes = or i1 %rd, %rb
  %inc = zext i1 %opens to i32
  %dec = zext i1 %closes to i32
  %deeper = add i32 %depth, %inc
  %depth1 = sub i32 %deeper, %dec
  %comma = icmp eq i8 %k, 44
  %sep = or i1 %r1, %comma
  %param = icmp eq i32 %depth, 1
  %endarg = and i1 %sep, %param
  %global = icmp eq i8 %k, 64
  %reset = or i1 %endarg, %global
  %is_byval = call i1 @tok_eq(%Tok %t, ptr @abi_byval)
  %has = or i1 %byval, %is_byval
  %flags1 = select i1 %reset, i32 0, i32 %mask
  %alignment1 = select i1 %reset, %Tok zeroinitializer, %Tok %al
  %byval1 = select i1 %reset, i1 false, i1 %has
  %next = call %Tok @next(%Tok %prev, ptr %limit)
  br label %loop
merge:
  %ret = call i32 @merge_decl(ptr %index, ptr %seen, ptr %decls, ptr %buf, %Tok %name, i1 false, i1 false, ptr %file)
  %pass = icmp ne i32 %ret, 0
  br label %done
fail:
  br label %done
done:
  %result = phi i1 [ %pass, %merge ], [ false, %fail ]
  call void @lml_buf_free(ptr %buf)
  ret i1 %result
}

; Duplicate scans have three lifetimes: body keys span the project, types
; belong to a file, and local IDs restart for each function. The lists own
; the strings. The slots store one-based list positions, never input pointers.
declare i64 @cli_hash_cstr(ptr captures(address_is_null)) nounwind memory(read)

define internal ptr @dup_slot(ptr %slots, i32 %cap, ptr %list, ptr %s) nounwind memory(read) {
entry:
  %hash = call i64 @cli_hash_cstr(ptr %s)
  %first = trunc i64 %hash to i32
  %mask = sub i32 %cap, 1
  br label %probe
probe:
  %n = phi i32 [ %first, %entry ], [ %next, %compare ]
  %bucket = and i32 %n, %mask
  %slot = getelementptr i32, ptr %slots, i32 %bucket
  %prior = load i32, ptr %slot, align 4
  %empty = icmp eq i32 %prior, 0
  br i1 %empty, label %done, label %compare
compare:
  %id = sub i32 %prior, 1
  %other = call ptr @lml_str_list_get(ptr %list, i32 %id)
  %eq = call i32 @lml_str_eq(ptr %other, ptr %s)
  %match = icmp ne i32 %eq, 0
  %next = add i32 %bucket, 1
  br i1 %match, label %done, label %probe
done:
  ret ptr %slot
}

; Return the first index of s or append it. Body keys have stride two
; because the caller follows each new key with its printable location.
define internal i32 @dup_intern(ptr %index, ptr %list, ptr %s, i32 %stride) nounwind {
entry:
  %np = getelementptr %struct.LmlStrList, ptr %list, i32 0, i32 1
  %count = load i32, ptr %np, align 4
  %cp = getelementptr %NameIndex, ptr %index, i32 0, i32 1
  %cap = load i32, ptr %cp, align 4
  %slots = load ptr, ptr %index, align 8
  %half = lshr i32 %cap, 1
  %threshold = mul i32 %half, %stride
  %full = icmp uge i32 %count, %threshold
  br i1 %full, label %grow, label %lookup
grow:
  %max = icmp uge i32 %cap, 1073741824
  br i1 %max, label %fail, label %allocate
allocate:
  %twice = shl i32 %cap, 1
  %first = icmp eq i32 %cap, 0
  %new_cap = select i1 %first, i32 32, i32 %twice
  %wide = zext i32 %new_cap to i64
  %bytes = shl i64 %wide, 2
  %table = call ptr @lml_alloc_zero(i64 %bytes)
  %null = icmp eq ptr %table, null
  br i1 %null, label %fail, label %loop
loop:
  %i = phi i32 [ 0, %allocate ], [ %next, %rehash ]
  %end = icmp eq i32 %i, %count
  br i1 %end, label %commit, label %rehash
rehash:
  %key = call ptr @lml_str_list_get(ptr %list, i32 %i)
  %dest = call ptr @dup_slot(ptr %table, i32 %new_cap, ptr %list, ptr %key)
  %pos = add i32 %i, 1
  store i32 %pos, ptr %dest, align 4
  %next = add i32 %i, %stride
  br label %loop
commit:
  call void @lml_free(ptr %slots)
  store ptr %table, ptr %index, align 8
  store i32 %new_cap, ptr %cp, align 4
  br label %lookup
lookup:
  %base = phi ptr [ %slots, %entry ], [ %table, %commit ]
  %size = phi i32 [ %cap, %entry ], [ %new_cap, %commit ]
  %slot = call ptr @dup_slot(ptr %base, i32 %size, ptr %list, ptr %s)
  %prior = load i32, ptr %slot, align 4
  %empty = icmp eq i32 %prior, 0
  br i1 %empty, label %append, label %hit
hit:
  %id = sub i32 %prior, 1
  ret i32 %id
append:
  %pushed = call i32 @lml_str_list_push_dup(ptr %list, ptr %s)
  %ok = icmp ne i32 %pushed, 0
  br i1 %ok, label %save, label %fail
save:
  %encoded = add i32 %count, 1
  store i32 %encoded, ptr %slot, align 4
  ret i32 %count
fail:
  ret i32 -1
}

define internal i1 @dup_known(ptr %index, ptr %list, ptr %s) nounwind memory(read) {
entry:
  %table = load ptr, ptr %index, align 8
  %empty = icmp eq ptr %table, null
  br i1 %empty, label %no, label %check
check:
  %cp = getelementptr %NameIndex, ptr %index, i32 0, i32 1
  %cap = load i32, ptr %cp, align 4
  %slot = call ptr @dup_slot(ptr %table, i32 %cap, ptr %list, ptr %s)
  %value = load i32, ptr %slot, align 4
  %found = icmp ne i32 %value, 0
  ret i1 %found
no:
  ret i1 false
}

@dup_after_operand = private unnamed_addr constant [129 x i8] c"ret\00br\00switch\00indirectbr\00invoke\00callbr\00resume\00catchswitch\00catchret\00cleanupret\00unreachable\00store\00fence\00call\00tail\00notail\00musttail\00\00"
@dup_value_prefix = private unnamed_addr constant [93 x i8] c"void\00ptr\00half\00bfloat\00float\00double\00fp128\00x86_fp80\00ppc_fp128\00label\00token\00metadata\00from\00within\00\00"

; Build one spelling for definitions and references. A label definition
; lacks the % sigil. Keep numbered slots distinct from quoted digit names.
define internal i1 @dup_name(ptr %buf, %Tok %t, i1 %label) nounwind {
entry:
  call void @lml_buf_clear(ptr %buf)
  %skip = select i1 %label, i32 0, i32 1
  %content = call %Tok @identifier_content(%Tok %t, i32 %skip)
  %tag = extractvalue %Tok %content, 3
  %marked = call i32 @lml_buf_push_u8(ptr %buf, i8 %tag)
  %ok = icmp ne i32 %marked, 0
  br i1 %ok, label %classify, label %fail
classify:
  %end = extractvalue %Tok %content, 1
  %raw_end = extractvalue %Tok %t, 1
  %quoted = icmp ne ptr %raw_end, %end
  br i1 %quoted, label %unescape, label %plain
plain:
  %numeric = icmp eq i8 %tag, 35
  br i1 %numeric, label %slot, label %copy
slot:
  %digits = call %Tok @abi_decimal(%Tok %content)
  br label %copy
copy:
  %name = phi %Tok [ %content, %plain ], [ %digits, %slot ]
  %data = extractvalue %Tok %name, 0
  %size = call i32 @tok_size(%Tok %name)
  %copied = call i32 @lml_buf_push_bytes(ptr %buf, ptr %data, i32 %size)
  %ready = icmp ne i32 %copied, 0
  ret i1 %ready
unescape:
  %first = extractvalue %Tok %content, 0
  br label %loop
loop:
  %p = phi ptr [ %first, %unescape ], [ %next, %append ]
  %done = icmp uge ptr %p, %end
  br i1 %done, label %success, label %read
read:
  %pair = call { i8, ptr } @decode(ptr %p, ptr %end)
  %byte = extractvalue { i8, ptr } %pair, 0
  %next = extractvalue { i8, ptr } %pair, 1
  %nul = icmp eq i8 %byte, 0
  br i1 %nul, label %fail, label %append
append:
  %written = call i32 @lml_buf_push_u8(ptr %buf, i8 %byte)
  %more = icmp ne i32 %written, 0
  br i1 %more, label %loop, label %fail
success:
  ret i1 true
fail:
  ret i1 false
}

; Local values and named types may share a spelling. Only test the
; surrounding tokens when the file actually declared such a type.
define internal i1 @dup_value_position(%Tok %prev, %Tok %after, ptr %limit, i32 %depth) nounwind memory(read) {
entry:
  %next = extractvalue %Tok %after, 3
  ; A result type can precede a direct or indirect callee. A value can
  ; precede another % token when that token begins a new instruction.
  switch i8 %next, label %context [
    i8 61, label %yes
    i8 64, label %no
    i8 37, label %following
  ]
context:
  %k = extractvalue %Tok %prev, 3
  switch i8 %k, label %keyword [
    i8 0, label %no
    i8 37, label %yes
    i8 40, label %no
    i8 41, label %after_group
    i8 62, label %yes
    i8 91, label %first_incoming
    i8 93, label %yes
    i8 123, label %no
    i8 125, label %yes
    i8 105, label %integer
    i8 44, label %incoming
  ]
after_group:
  ; Parenthesized attributes can precede either a parameter or a result
  ; type. In ") %T (...) %fn" the callee follows the entire signature.
  %paren = icmp eq i8 %next, 40
  br i1 %paren, label %signature, label %yes
signature:
  %end_group = call %Tok @group_end(%Tok %after, ptr %limit)
  %callee = call %Tok @next(%Tok %end_group, ptr %limit)
  %ck = extractvalue %Tok %callee, 3
  switch i8 %ck, label %yes [
    i8 64, label %no
    i8 37, label %indirect
  ]
indirect:
  %tail = call %Tok @next(%Tok %callee, ptr %limit)
  %tk = extractvalue %Tok %tail, 3
  %new_instruction = icmp eq i8 %tk, 61
  ret i1 %new_instruction
first_incoming:
  ; Values and basic blocks in phi pairs are untyped. An array constant
  ; instead has a typed element after its opening bracket.
  %comma = icmp eq i8 %next, 44
  ret i1 %comma
incoming:
  ; An untyped right operand ends at metadata or the next instruction.
  ; A type after a comma can also begin a typed argument or struct member.
  switch i8 %next, label %instruction [
    i8 93, label %yes
    i8 44, label %following
  ]
following:
  %more = call %Tok @next(%Tok %after, ptr %limit)
  %tag = extractvalue %Tok %more, 3
  %assignment = icmp eq i8 %tag, 61
  %metadata = icmp eq i8 %tag, 33
  %end = or i1 %assignment, %metadata
  ret i1 %end
instruction:
  %boundary = call i1 @tok_in(%Tok %after, ptr @dup_after_operand)
  ret i1 %boundary
integer:
  %size = call i32 @tok_size(%Tok %prev)
  %wide = icmp ugt i32 %size, 1
  br i1 %wide, label %width, label %no
width:
  %p = extractvalue %Tok %prev, 0
  %p1 = getelementptr i8, ptr %p, i32 1
  %second = load i8, ptr %p1, align 1
  %d = sub i8 %second, 48
  %digit = icmp ult i8 %d, 10
  br i1 %digit, label %yes, label %keyword
keyword:
  ; An operand may follow any parameter attribute, including "align N".
  ; A bare type in a parameter list follows '(' or ',' (handled above).
  ; Outside the list, a comma can instead terminate a type, as in load.
  %inside = icmp sgt i32 %depth, 0
  %sep = icmp eq i8 %next, 44
  %last = icmp eq i8 %next, 41
  %boundary_arg = or i1 %sep, %last
  %arg = and i1 %inside, %boundary_arg
  br i1 %arg, label %yes, label %prefix
prefix:
  %scalar = call i1 @tok_in(%Tok %prev, ptr @dup_value_prefix)
  ret i1 %scalar
yes:
  ret i1 true
no:
  ret i1 false
}

; Ignore trivial single-terminator constant/void/unreachable platform stubs
; (e.g. `entry: ret i1 false`, `ret void`, `ret i32 0`, `unreachable`) while
; still tracking parameter/global references and multi-instruction bodies.
define internal i1 @is_trivial_stub(%Tok %open, %Tok %close) nounwind memory(read) {
entry:
  %end = extractvalue %Tok %close, 0
  %t0 = call %Tok @next(%Tok %open, ptr %end)
  %k0 = extractvalue %Tok %t0, 3
  switch i8 %k0, label %chk_label [
    i8 0, label %yes
    i8 1, label %no
  ]
chk_label:
  %t1 = call %Tok @next(%Tok %t0, ptr %end)
  %k1 = extractvalue %Tok %t1, 3
  %has_lbl = icmp eq i8 %k1, 58
  br i1 %has_lbl, label %after_label, label %chk_inst
after_label:
  %t2 = call %Tok @next(%Tok %t1, ptr %end)
  br label %chk_inst
chk_inst:
  %inst = phi %Tok [ %t0, %chk_label ], [ %t2, %after_label ]
  %is_unreach = call i1 @tok_eq(%Tok %inst, ptr @kw_unreachable)
  br i1 %is_unreach, label %chk_unreach_end, label %chk_ret
chk_unreach_end:
  %au = call %Tok @next(%Tok %inst, ptr %end)
  %auk = extractvalue %Tok %au, 3
  %u_only = icmp eq i8 %auk, 0
  ret i1 %u_only
chk_ret:
  %is_ret = call i1 @tok_eq(%Tok %inst, ptr @kw_ret)
  br i1 %is_ret, label %ret_init, label %no
ret_init:
  %r0 = call %Tok @next(%Tok %inst, ptr %end)
  br label %ret_loop
ret_loop:
  %cur = phi %Tok [ %r0, %ret_init ], [ %rn, %ret_step ]
  %cnt = phi i32 [ 0, %ret_init ], [ %cnt1, %ret_step ]
  %rk = extractvalue %Tok %cur, 3
  switch i8 %rk, label %ret_chk [
    i8 0, label %yes
    i8 1, label %no
    i8 37, label %no
    i8 58, label %no
    i8 61, label %no
    i8 64, label %no
  ]
ret_chk:
  %too_many = icmp sge i32 %cnt, 6
  br i1 %too_many, label %no, label %ret_kw
ret_kw:
  %more_inst = call i1 @tok_in(%Tok %cur, ptr @dup_after_operand)
  br i1 %more_inst, label %no, label %ret_step
ret_step:
  %cnt1 = add i32 %cnt, 1
  %rn = call %Tok @next(%Tok %cur, ptr %end)
  br label %ret_loop
yes:
  ret i1 true
no:
  ret i1 false
}

; Entries in seen are pairs: complete token key and printable origin.
; Keys use length-prefixed raw tokens and a separate tag for local indices.
define internal i1 @track_body(ptr %index, ptr %seen, ptr %type_index, ptr %type_names, ptr %file, %Tok %name, %Tok %word, %Tok %open, %Tok %close) nounwind {
entry:
  %key = alloca %struct.LmlByteBuf, align 8
  %tmp = alloca %struct.LmlByteBuf, align 8
  %local_index = alloca %NameIndex, align 8
  %names = alloca %struct.LmlStrList, align 8
  %stub = call i1 @is_trivial_stub(%Tok %open, %Tok %close)
  br i1 %stub, label %skip_stub, label %init
skip_stub:
  ret i1 true
init:
  call void @lml_buf_init(ptr %key)
  call void @lml_buf_init(ptr %tmp)
  store %NameIndex zeroinitializer, ptr %local_index
  call void @lml_str_list_init(ptr %names)
  %skip = extractvalue %Tok %name, 0
  %limit = extractvalue %Tok %close, 1
  br label %loop
loop:
  %prior_token = phi %Tok [ zeroinitializer, %init ], [ %t, %step ]
  %depth = phi i32 [ 0, %init ], [ %new_depth, %step ]
  %t = phi %Tok [ %word, %init ], [ %next, %step ]
  %k = extractvalue %Tok %t, 3
  %p = extractvalue %Tok %t, 0
  switch i8 %k, label %process [ i8 0, label %origin
                                  i8 1, label %fail ]
process:
  %next = call %Tok @next(%Tok %t, ptr %limit)
  %self = icmp eq ptr %p, %skip
  br i1 %self, label %step, label %classify
classify:
  %nk = extractvalue %Tok %next, 3
  ; Attribute list entries such as memory(argmem: read) are not labels.
  %pk = extractvalue %Tok %prior_token, 3
  %first_item = icmp eq i8 %pk, 40
  %next_item = icmp eq i8 %pk, 44
  %item = or i1 %first_item, %next_item
  %colon_follows = icmp eq i8 %nk, 58
  %label = select i1 %item, i1 false, i1 %colon_follows
  %local = icmp eq i8 %k, 37
  %global = icmp eq i8 %k, 64
  %named_token = or i1 %local, %global
  %normalize = or i1 %label, %named_token
  %size = call i32 @tok_size(%Tok %t)
  br i1 %normalize, label %intern, label %raw
intern:
  %ready = call i1 @dup_name(ptr %tmp, %Tok %t, i1 %label)
  br i1 %ready, label %class, label %fail
class:
  %spelling = load ptr, ptr %tmp
  br i1 %label, label %identifier, label %reference
reference:
  br i1 %global, label %literal, label %type_check
type_check:
  %is_type = call i1 @dup_known(ptr %type_index, ptr %type_names, ptr %spelling)
  br i1 %is_type, label %context, label %identifier
context:
  %value = call i1 @dup_value_position(%Tok %prior_token, %Tok %next, ptr %limit, i32 %depth)
  br i1 %value, label %identifier, label %literal
literal:
  ; Preserve type and callee identity, including their namespaces.
  %marker = call i32 @lml_buf_push_u8(ptr %key, i8 %k)
  %length = call i32 @buf_len(ptr %tmp)
  %marked = icmp ne i32 %marker, 0
  br i1 %marked, label %raw, label %fail
identifier:
  %id = call i32 @dup_intern(ptr %local_index, ptr %names, ptr %spelling, i32 1)
  %valid = icmp sge i32 %id, 0
  br i1 %valid, label %indexed, label %fail
indexed:
  %tag = call i32 @lml_buf_push_u8(ptr %key, i8 37)
  %number = call i32 @lml_buf_push_u32_dec(ptr %key, i32 %id)
  %sep = call i32 @lml_buf_push_u8(ptr %key, i8 59)
  %a = and i32 %tag, %number
  %b = and i32 %a, %sep
  br label %written
raw:
  %src = phi ptr [ %p, %classify ], [ %spelling, %literal ]
  %n = phi i32 [ %size, %classify ], [ %length, %literal ]
  %d = call i32 @key_token(ptr %key, ptr %src, i32 %n)
  br label %written
written:
  %result = phi i32 [ %b, %indexed ], [ %d, %raw ]
  %good = icmp ne i32 %result, 0
  br i1 %good, label %step, label %fail
step:
  %start_group = icmp eq i8 %k, 40
  %finish_group = icmp eq i8 %k, 41
  %down = zext i1 %start_group to i32
  %up = zext i1 %finish_group to i32
  %change = sub i32 %down, %up
  %new_depth = add i32 %depth, %change
  br label %loop
origin:
  call void @lml_buf_clear(ptr %tmp)
  %line = extractvalue %Tok %name, 2
  %len_name = call i32 @tok_size(%Tok %name)
  %w1 = call i32 @lml_buf_push_cstr(ptr %tmp, ptr %file)
  %w2 = call i32 @lml_buf_push_u8(ptr %tmp, i8 58)
  %w3 = call i32 @lml_buf_push_u32_dec(ptr %tmp, i32 %line)
  %w4 = call i32 @lml_buf_push_u8(ptr %tmp, i8 32)
  %w5 = call i32 @lml_buf_push_bytes(ptr %tmp, ptr %skip, i32 %len_name)
  %u = and i32 %w1, %w2
  %v = and i32 %w3, %w4
  %z = and i32 %u, %v
  %r = and i32 %z, %w5
  %made = icmp ne i32 %r, 0
  %text = load ptr, ptr %tmp
  %body = load ptr, ptr %key
  %lp = getelementptr %struct.LmlStrList, ptr %seen, i32 0, i32 1
  %total = load i32, ptr %lp
  br i1 %made, label %search, label %fail
search:
  %i = call i32 @dup_intern(ptr %index, ptr %seen, ptr %body, i32 2)
  %failed = icmp slt i32 %i, 0
  br i1 %failed, label %fail, label %check
check:
  %new = icmp eq i32 %i, %total
  br i1 %new, label %save, label %report
report:
  %idx = add i32 %i, 1
  %prev = call ptr @lml_str_list_get(ptr %seen, i32 %idx)
  call void @cli_out(ptr %text)
  call void @cli_out(ptr @dup_msg)
  call void @cli_out(ptr %prev)
  call void @cli_out(ptr @m_nl)
  br label %cleanup
save:
  %named = call i32 @lml_str_list_push_dup(ptr %seen, ptr %text)
  %ok = icmp ne i32 %named, 0
  br label %cleanup
fail:
  br label %cleanup
cleanup:
  %pass = phi i1 [ false, %fail ], [ true, %report ], [ %ok, %save ]
  %local_slots = load ptr, ptr %local_index, align 8
  call void @lml_free(ptr %local_slots)
  call void @lml_str_list_free(ptr %names)
  call void @lml_buf_free(ptr %key)
  call void @lml_buf_free(ptr %tmp)
  ret i1 %pass
}

; Exact, whole-line delimiters. Return 0 (unmanaged), 1 (one valid block),
; or -1 for missing, reversed or repeated boundaries and binary input.
define internal i32 @shared_bounds(ptr %data, i32 %size, ptr %left, ptr %right) nounwind {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %after, %advance ]
  %start = phi i32 [ 0, %entry ], [ %next_start, %advance ]
  %state = phi i32 [ 0, %entry ], [ %new_state, %advance ]
  %eof = icmp eq i32 %i, %size
  br i1 %eof, label %line, label %read
read:
  %p = getelementptr i8, ptr %data, i32 %i
  %c = load i8, ptr %p
  switch i8 %c, label %advance [ i8 0, label %bad
                                  i8 10, label %line ]
line:
  %nonempty = icmp ne i32 %start, %i
  br i1 %nonempty, label %trim, label %finish
trim:
  %last = sub i32 %i, 1
  %endp = getelementptr i8, ptr %data, i32 %last
  %ch = load i8, ptr %endp
  %cr = icmp eq i8 %ch, 13
  %end = select i1 %cr, i32 %last, i32 %i
  %len = sub i32 %end, %start
  %first = getelementptr i8, ptr %data, i32 %start
  %a = call i32 @lml_slice_eq_cstr(ptr %first, i32 %len, ptr @shared_begin, i32 0)
  %b = call i32 @lml_slice_eq_cstr(ptr %first, i32 %len, ptr @shared_end, i32 0)
  %open = icmp ne i32 %a, 0
  %close = icmp ne i32 %b, 0
  br i1 %open, label %begin, label %test
begin:
  %outside = icmp eq i32 %state, 0
  br i1 %outside, label %set_begin, label %bad
set_begin:
  %pos = add i32 %i, 1
  store i32 %pos, ptr %left
  br label %finish
test:
  br i1 %close, label %stop, label %finish
stop:
  %inside = icmp eq i32 %state, 1
  br i1 %inside, label %set_end, label %bad
set_end:
  store i32 %start, ptr %right
  br label %finish
finish:
  %updated = phi i32 [ %state, %line ], [ 1, %set_begin ], [ 2, %set_end ], [ %state, %test ]
  %following = add i32 %i, 1
  br i1 %eof, label %done, label %advance
advance:
  %next_start = phi i32 [ %following, %finish ], [ %start, %read ]
  %new_state = phi i32 [ %updated, %finish ], [ %state, %read ]
  %after = add i32 %i, 1
  br label %loop
done:
  %complete = icmp eq i32 %updated, 2
  %r = select i1 %complete, i32 1, i32 0
  %broken = icmp eq i32 %updated, 1
  br i1 %broken, label %bad, label %return
return:
  ret i32 %r
bad:
  ret i32 -1
}

; Phase 0 validates all marker pairs before any writes; 1 checks, 2 updates.
define internal i1 @shared_file(ptr %file, ptr %canonical, i32 %phase) nounwind {
entry:
  %raw = alloca %struct.LmlByteBuf, align 8
  %out = alloca %struct.LmlByteBuf, align 8
  %left = alloca i32, align 4
  %right = alloca i32, align 4
  call void @lml_buf_init(ptr %raw)
  call void @lml_buf_init(ptr %out)
  %rd = call i32 @cli_read_file(ptr %file, ptr %raw)
  %ok = icmp ne i32 %rd, 0
  br i1 %ok, label %check, label %fail
check:
  %p = load ptr, ptr %raw
  %n = call i32 @buf_len(ptr %raw)
  %state = call i32 @shared_bounds(ptr %p, i32 %n, ptr %left, ptr %right)
  switch i32 %state, label %fail [ i32 0, label %pass
                                    i32 1, label %marked ]
marked:
  %preflight = icmp eq i32 %phase, 0
  br i1 %preflight, label %pass, label %compare
compare:
  %start = load i32, ptr %left
  %stop = load i32, ptr %right
  %old = getelementptr i8, ptr %p, i32 %start
  %len = sub i32 %stop, %start
  %text = load ptr, ptr %canonical
  %same = call i32 @lml_slice_eq_cstr(ptr %old, i32 %len, ptr %text, i32 0)
  %matches = icmp ne i32 %same, 0
  br i1 %matches, label %pass, label %stale
stale:
  %sync = icmp eq i32 %phase, 2
  br i1 %sync, label %render, label %fail
render:
  %rest = getelementptr i8, ptr %p, i32 %stop
  %tail = sub i32 %n, %stop
  %a = call i32 @lml_buf_push_bytes(ptr %out, ptr %p, i32 %start)
  %b = call i32 @lml_buf_push_cstr(ptr %out, ptr %text)
  %c = call i32 @lml_buf_push_bytes(ptr %out, ptr %rest, i32 %tail)
  %ab = and i32 %a, %b
  %abc = and i32 %ab, %c
  %built = icmp ne i32 %abc, 0
  br i1 %built, label %write, label %fail
write:
  %data = load ptr, ptr %out
  %bytes = call i32 @buf_len(ptr %out)
  %wr = call i32 @cli_write_file(ptr %file, ptr %data, i32 %bytes)
  %saved = icmp ne i32 %wr, 0
  br i1 %saved, label %pass, label %fail
fail:
  call void @cli_err(ptr @shared_fail)
  call void @cli_err(ptr %file)
  call void @cli_err(ptr @m_nl)
  br label %cleanup
pass:
  br label %cleanup
cleanup:
  %r = phi i1 [ true, %pass ], [ false, %fail ]
  call void @lml_buf_free(ptr %out)
  call void @lml_buf_free(ptr %raw)
  ret i1 %r
}

define hidden i32 @cli_shared(ptr %path, i1 %write) nounwind {
entry:
  %files = alloca %struct.LmlStrList, align 8
  %canonical = alloca %struct.LmlByteBuf, align 8
  %left = alloca i32, align 4
  %right = alloca i32, align 4
  call void @lml_str_list_init(ptr %files)
  call void @lml_buf_init(ptr %canonical)
  %rd = call i32 @cli_read_file(ptr @shared_name, ptr %canonical)
  %loaded = icmp ne i32 %rd, 0
  %n = call i32 @buf_len(ptr %canonical)
  %nonempty = icmp sgt i32 %n, 0
  %ready = and i1 %loaded, %nonempty
  br i1 %ready, label %validate, label %invalid
validate:
  %p = load ptr, ptr %canonical
  %state = call i32 @shared_bounds(ptr %p, i32 %n, ptr %left, ptr %right)
  %plain = icmp eq i32 %state, 0
  br i1 %plain, label %newline, label %invalid
newline:
  %last = sub i32 %n, 1
  %ptr = getelementptr i8, ptr %p, i32 %last
  %c = load i8, ptr %ptr
  %lf = icmp eq i8 %c, 10
  br i1 %lf, label %collect, label %terminate
terminate:
  %w = call i32 @lml_buf_push_u8(ptr %canonical, i8 10)
  %terminated = icmp ne i32 %w, 0
  br i1 %terminated, label %collect, label %invalid
collect:
  %is_file = call i32 @cli_file_exists(ptr %path)
  %one = icmp ne i32 %is_file, 0
  br i1 %one, label %single, label %scan
single:
  %a = call i32 @lml_str_list_push_dup(ptr %files, ptr %path)
  br label %run
scan:
  %b = call i32 @cli_scan_files_ext_checked(ptr %path, ptr @s_ext_ll, i32 1, ptr %files)
  br label %run
run:
  %status = phi i32 [ %a, %single ], [ %b, %scan ]
  %ok = icmp ne i32 %status, 0
  %lp = getelementptr %struct.LmlStrList, ptr %files, i32 0, i32 1
  %count = load i32, ptr %lp
  %any = icmp sgt i32 %count, 0
  %found = and i1 %ok, %any
  %initial = select i1 %write, i32 0, i32 1
  br i1 %found, label %start, label %invalid
start:
  %phase = phi i32 [ %initial, %run ], [ 2, %end ]
  br label %loop
loop:
  %i = phi i32 [ 0, %start ], [ %next, %step ]
  %file = call ptr @lml_str_list_get(ptr %files, i32 %i)
  %done = call i1 @shared_file(ptr %file, ptr %canonical, i32 %phase)
  br i1 %done, label %step, label %fail
step:
  %next = add i32 %i, 1
  %more = icmp slt i32 %next, %count
  br i1 %more, label %loop, label %end
end:
  %preflight = icmp eq i32 %phase, 0
  br i1 %preflight, label %start, label %success
invalid:
  call void @cli_err(ptr @shared_fail)
  call void @cli_err(ptr @shared_name)
  call void @cli_err(ptr @m_nl)
  br label %fail
fail:
  br label %cleanup
success:
  call void @cli_out(ptr @shared_ok)
  br label %cleanup
cleanup:
  %rc = phi i32 [ 1, %fail ], [ 0, %success ]
  call void @lml_str_list_free(ptr %files)
  call void @lml_buf_free(ptr %canonical)
  ret i32 %rc
}
