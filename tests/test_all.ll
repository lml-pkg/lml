; tests/test_all.ll -- Cross-platform CLI unit tests covering
; path/slist helpers, native IR linter, decls extractor, plus OS backend tests
; via @test_platform_extra (tests/test_win.ll, tests/test_linux.ll, or tests/test_macos.ll).
; Standard library package tests live in https://github.com/lml-pkg/lml-std.

%struct.LmlByteBuf = type { ptr, i32, i32 }
%struct.LmlStrList = type { ptr, i32, i32 }
%struct.LmlManifest = type {
  [128 x i8], [64 x i8], [64 x i8], [32 x i8], [260 x i8], [260 x i8],
  i32, i32,
  %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList, %struct.LmlStrList,
  ptr, i32, i32,
  ptr, i32, i32,
  %struct.LmlStrList,
  [16 x i8], [64 x i8]
}

; lml/test
declare void @lml_test_reset()
declare void @lml_test_record(ptr, i32)
declare i32 @lml_test_finish()

; lml/core
declare void @lml_buf_init(ptr)
declare void @lml_buf_free(ptr)
declare i32 @lml_str_len(ptr)
declare i32 @lml_str_eq(ptr, ptr)
declare i32 @lml_str_find(ptr, ptr)

; cli modules
declare void @cli_slist_init(ptr)
declare void @cli_slist_free(ptr)
declare i32 @cli_slist_push_unique(ptr, ptr, i32)
declare void @cli_path_basename(ptr, ptr, i32)
declare void @cli_path_stem(ptr, ptr, i32)
declare void @cli_path_sanitize_id(ptr, ptr, i32)
declare i32 @cli_lint_buffer(ptr, ptr, i32, i32)
declare void @cli_decls_extract_buffer(ptr, i32, ptr, ptr, ptr)
declare i32 @cli_write_file(ptr, ptr, i32)
declare i32 @cli_delete_file(ptr)
declare i32 @cli_manifest_load(ptr, ptr, ptr, ptr)
declare i32 @cli_manifest_save(ptr, ptr)
declare void @cli_manifest_free(ptr)

; Platform-specific CLI OS backend tests (tests/test_win.ll or tests/test_linux.ll)
declare void @test_platform_extra()

@t_cli_pth = private unnamed_addr constant [19 x i8] c"cli/path_and_slist\00", align 1
@t_cli_lnt = private unnamed_addr constant [22 x i8] c"cli/lint_float_alloca\00", align 1
@t_cli_dcl = private unnamed_addr constant [20 x i8] c"cli/decls_extractor\00", align 1
@t_cli_man = private unnamed_addr constant [21 x i8] c"cli/manifest_opt_cpu\00", align 1
@d_man_f = private unnamed_addr constant [23 x i8] c"build/lml_man_test.tmp\00", align 1
@d_man_json = private unnamed_addr constant [44 x i8] c"{\22name\22:\22p\22,\22optLevel\22:\22O3\22,\22cpu\22:\22native\22}\00", align 1
@d_o3 = private unnamed_addr constant [3 x i8] c"O3\00", align 1
@d_nat = private unnamed_addr constant [7 x i8] c"native\00", align 1

@d_path_in = private unnamed_addr constant [21 x i8] c"C:\\foo\\bar\\hello.ll\00\00", align 1
@d_base_ex = private unnamed_addr constant [9 x i8] c"hello.ll\00", align 1
@d_stem_ex = private unnamed_addr constant [6 x i8] c"hello\00", align 1
@d_san_in = private unnamed_addr constant [14 x i8] c"https://a.b/c\00", align 1
@d_san_ex = private unnamed_addr constant [14 x i8] c"https___a_b_c\00", align 1
@d_fname = private unnamed_addr constant [8 x i8] c"mem.ll\00\00", align 1

@ir_clean = private unnamed_addr constant [136 x i8] c"define dso_local float @ok() {\0Aentry:\0A  %a = alloca i32\0A  %x = fadd float 5.000000e-01, 0x40019999A0000000\0A  ret float %x\0A}\0A\00\00\00\00\00\00\00\00\00\00\00\00", align 1
@ir_bad_dec = private unnamed_addr constant [100 x i8] c"define dso_local float @bad(float %x) {\0Aentry:\0A  %r = fadd float %x, 2.200000e+00\0A  ret float %r\0A}\0A\00", align 1
@ir_bad_hex = private unnamed_addr constant [84 x i8] c"define dso_local float @badh() {\0Aentry:\0A  ret float 0x400199999999999A\0A}\0A\00\00\00\00\00\00\00\00\00\00\00", align 1
@ir_bad_alloca = private unnamed_addr constant [96 x i8] c"define dso_local void @bada() {\0Aentry:\0A  br label %loop\0Aloop:\0A  %x = alloca i32\0A  ret void\0A}\0A\00\00\00", align 1

@ir_decls_in = private unnamed_addr constant [117 x i8] c"%struct.LmlDemo = type { ptr, i32 }\0Adefine dso_local i32 @demo_fn(ptr %a, i32 %b) minsize {\0Aentry:\0A  ret i32 0\0A}\0A\00\00\00\00", align 1
@d_decl_ex_t = private unnamed_addr constant [36 x i8] c"%struct.LmlDemo = type { ptr, i32 }\00", align 1
@d_decl_ex_f = private unnamed_addr constant [32 x i8] c"declare i32 @demo_fn(ptr, i32)\0A\00", align 1

define internal void @test_cli_modules() minsize optsize {
entry:
  %base = alloca [64 x i8], align 1
  %stem = alloca [64 x i8], align 1
  %san = alloca [64 x i8], align 1
  %sl = alloca %struct.LmlStrList, align 8
  %seen = alloca %struct.LmlStrList, align 8
  %types = alloca %struct.LmlByteBuf, align 8
  %decls = alloca %struct.LmlByteBuf, align 8
  %man1 = alloca %struct.LmlManifest, align 8
  %man2 = alloca %struct.LmlManifest, align 8

  call void @cli_path_basename(ptr @d_path_in, ptr %base, i32 64)
  call void @cli_path_stem(ptr @d_path_in, ptr %stem, i32 64)
  call void @cli_path_sanitize_id(ptr @d_san_in, ptr %san, i32 64)
  call void @cli_slist_init(ptr %sl)
  %p1 = call i32 @cli_slist_push_unique(ptr %sl, ptr @d_stem_ex, i32 1)
  %p2 = call i32 @cli_slist_push_unique(ptr %sl, ptr @d_stem_ex, i32 1)
  %sllp = getelementptr %struct.LmlStrList, ptr %sl, i64 0, i32 1
  %slcnt = load i32, ptr %sllp, align 4
  call void @cli_slist_free(ptr %sl)
  %e1 = call i32 @lml_str_eq(ptr %base, ptr @d_base_ex)
  %e2 = call i32 @lml_str_eq(ptr %stem, ptr @d_stem_ex)
  %e3 = call i32 @lml_str_eq(ptr %san, ptr @d_san_ex)
  %e4 = icmp eq i32 %slcnt, 1
  %c1 = icmp ne i32 %e1, 0
  %c2 = icmp ne i32 %e2, 0
  %c3 = icmp ne i32 %e3, 0
  %ca = and i1 %c1, %c2
  %cb = and i1 %c3, %e4
  %cok = and i1 %ca, %cb
  %coki = zext i1 %cok to i32
  call void @lml_test_record(ptr @t_cli_pth, i32 %coki)

  %l0_n = call i32 @lml_str_len(ptr @ir_clean)
  %l1_n = call i32 @lml_str_len(ptr @ir_bad_dec)
  %l2_n = call i32 @lml_str_len(ptr @ir_bad_hex)
  %l3_n = call i32 @lml_str_len(ptr @ir_bad_alloca)
  %r0 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_clean, i32 %l0_n, i32 1)
  %r1 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_dec, i32 %l1_n, i32 1)
  %r2 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_hex, i32 %l2_n, i32 1)
  %r3 = call i32 @cli_lint_buffer(ptr @d_fname, ptr @ir_bad_alloca, i32 %l3_n, i32 1)
  %k0 = icmp eq i32 %r0, 0
  %k1 = icmp eq i32 %r1, 1
  %k2 = icmp eq i32 %r2, 1
  %k3 = icmp eq i32 %r3, 1
  %ka = and i1 %k0, %k1
  %kb = and i1 %k2, %k3
  %kok = and i1 %ka, %kb
  %koki = zext i1 %kok to i32
  call void @lml_test_record(ptr @t_cli_lnt, i32 %koki)

  call void @cli_slist_init(ptr %seen)
  call void @lml_buf_init(ptr %types)
  call void @lml_buf_init(ptr %decls)
  %din_n = call i32 @lml_str_len(ptr @ir_decls_in)
  call void @cli_decls_extract_buffer(ptr @ir_decls_in, i32 %din_n, ptr %seen, ptr %types, ptr %decls)
  %tdp = getelementptr %struct.LmlByteBuf, ptr %types, i64 0, i32 0
  %ddp = getelementptr %struct.LmlByteBuf, ptr %decls, i64 0, i32 0
  %ts = load ptr, ptr %tdp, align 8
  %ds = load ptr, ptr %ddp, align 8
  %ft = call i32 @lml_str_find(ptr %ts, ptr @d_decl_ex_t)
  %fd = call i32 @lml_str_find(ptr %ds, ptr @d_decl_ex_f)
  %d1 = icmp sge i32 %ft, 0
  %d2 = icmp sge i32 %fd, 0
  %dok = and i1 %d1, %d2
  %doki = zext i1 %dok to i32
  call void @lml_test_record(ptr @t_cli_dcl, i32 %doki)
  call void @cli_slist_free(ptr %seen)
  call void @lml_buf_free(ptr %types)
  call void @lml_buf_free(ptr %decls)

  %mw = call i32 @cli_write_file(ptr @d_man_f, ptr @d_man_json, i32 43)
  %ml1 = call i32 @cli_manifest_load(ptr @d_man_f, ptr null, ptr null, ptr %man1)
  %ms = call i32 @cli_manifest_save(ptr @d_man_f, ptr %man1)
  %ml2 = call i32 @cli_manifest_load(ptr @d_man_f, ptr null, ptr null, ptr %man2)
  %md = call i32 @cli_delete_file(ptr @d_man_f)
  %m2_opt = getelementptr %struct.LmlManifest, ptr %man2, i64 0, i32 19
  %m2_cpu = getelementptr %struct.LmlManifest, ptr %man2, i64 0, i32 20
  %me_o = call i32 @lml_str_eq(ptr %m2_opt, ptr @d_o3)
  %me_c = call i32 @lml_str_eq(ptr %m2_cpu, ptr @d_nat)
  call void @cli_manifest_free(ptr %man1)
  call void @cli_manifest_free(ptr %man2)
  %m1 = icmp ne i32 %mw, 0
  %m2 = icmp ne i32 %ml1, 0
  %m3 = icmp ne i32 %ms, 0
  %m4 = icmp ne i32 %ml2, 0
  %m5 = icmp ne i32 %me_o, 0
  %m6 = icmp ne i32 %me_c, 0
  %ma = and i1 %m1, %m2
  %mb = and i1 %m3, %m4
  %mc = and i1 %m5, %m6
  %mab = and i1 %ma, %mb
  %mok = and i1 %mab, %mc
  %moki = zext i1 %mok to i32
  call void @lml_test_record(ptr @t_cli_man, i32 %moki)
  ret void
}

define dso_local i32 @lml_entry() minsize optsize {
entry:
  call void @lml_test_reset()
  call void @test_cli_modules()
  call void @test_platform_extra()
  %rc = call i32 @lml_test_finish()
  ret i32 %rc
}
