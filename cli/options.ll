; cli/options.ll -- Strict option grammars for build, test and decls.
; No positional arguments. Values are borrowed from the argument list
; (or a constant for --native) and the last occurrence wins.

%struct.LmlStrList = type { ptr, i32, i32 }
%struct.LmlCliOption = type { ptr, i32, i32 } ; spelling, ID, value mode
; Borrowed opt, cpu, lto, profile, jobs, target, output; debug, rebuild, no-check, dev.
%struct.CliOptions = type { [7 x ptr], i32, i32, i32, i32 }

declare i32 @lml_cli_next_option(i32, ptr, ptr, ptr, i32, ptr)
declare i32 @lml_str_len(ptr)
declare ptr @lml_str_list_get(ptr, i32)

@f_opt = private unnamed_addr constant [6 x i8] c"--opt\00", align 1
@f_cpu = private unnamed_addr constant [6 x i8] c"--cpu\00", align 1
@f_lto = private unnamed_addr constant [6 x i8] c"--lto\00", align 1
@f_profile = private unnamed_addr constant [10 x i8] c"--profile\00", align 1
@f_jobs = private unnamed_addr constant [7 x i8] c"--jobs\00", align 1
@f_j = private unnamed_addr constant [3 x i8] c"-j\00", align 1
@f_debug = private unnamed_addr constant [8 x i8] c"--debug\00", align 1
@f_rebuild = private unnamed_addr constant [10 x i8] c"--rebuild\00", align 1
@f_native = private unnamed_addr constant [9 x i8] c"--native\00", align 1
@f_nocheck = private unnamed_addr constant [11 x i8] c"--no-check\00", align 1
@f_target = private unnamed_addr constant [9 x i8] c"--target\00", align 1
@f_t = private unnamed_addr constant [3 x i8] c"-t\00", align 1
@f_out = private unnamed_addr constant [6 x i8] c"--out\00", align 1
@f_o = private unnamed_addr constant [3 x i8] c"-o\00", align 1
@f_dev = private unnamed_addr constant [6 x i8] c"--dev\00", align 1
@s_cpu_native = private unnamed_addr constant [7 x i8] c"native\00", align 1

; 0: switch; 1: next word; 2: next word or attached suffix. The test
; command sees only the first nine rows, never --no-check, -t or -o.
@build_options = private constant [14 x %struct.LmlCliOption] [
  %struct.LmlCliOption { ptr @f_opt, i32 1, i32 1 },
  %struct.LmlCliOption { ptr @f_cpu, i32 2, i32 1 },
  %struct.LmlCliOption { ptr @f_lto, i32 3, i32 1 },
  %struct.LmlCliOption { ptr @f_profile, i32 4, i32 1 },
  %struct.LmlCliOption { ptr @f_jobs, i32 5, i32 1 },
  %struct.LmlCliOption { ptr @f_j, i32 5, i32 2 },
  %struct.LmlCliOption { ptr @f_debug, i32 8, i32 0 },
  %struct.LmlCliOption { ptr @f_rebuild, i32 9, i32 0 },
  %struct.LmlCliOption { ptr @f_native, i32 12, i32 0 },
  %struct.LmlCliOption { ptr @f_nocheck, i32 10, i32 0 },
  %struct.LmlCliOption { ptr @f_target, i32 6, i32 1 },
  %struct.LmlCliOption { ptr @f_t, i32 6, i32 1 },
  %struct.LmlCliOption { ptr @f_out, i32 7, i32 1 },
  %struct.LmlCliOption { ptr @f_o, i32 7, i32 1 }
]

@decls_options = private constant [5 x %struct.LmlCliOption] [
  %struct.LmlCliOption { ptr @f_target, i32 6, i32 1 },
  %struct.LmlCliOption { ptr @f_t, i32 6, i32 1 },
  %struct.LmlCliOption { ptr @f_out, i32 7, i32 1 },
  %struct.LmlCliOption { ptr @f_o, i32 7, i32 1 },
  %struct.LmlCliOption { ptr @f_dev, i32 11, i32 0 }
]

; command: 0 build, 1 test, 2 decls. Return 0 or an lml_cli_next_option
; error and its offending word. -4 denotes a bad build output length.
; Only consume the result on success. Arguments include program and command.
define hidden i32 @cli_parse_options(ptr %args, i32 %command, ptr %opts, ptr %problem) nounwind {
entry:
  %index = alloca i32, align 4
  %value = alloca ptr, align 8
  store i32 2, ptr %index
  store %struct.CliOptions zeroinitializer, ptr %opts, align 8
  %items = load ptr, ptr %args, align 8
  %lp = getelementptr %struct.LmlStrList, ptr %args, i32 0, i32 1
  %argc = load i32, ptr %lp, align 4
  %build = icmp eq i32 %command, 0
  %decls = icmp eq i32 %command, 2
  %table = select i1 %decls, ptr @decls_options, ptr @build_options
  %compile_count = select i1 %build, i32 14, i32 9
  %count = select i1 %decls, i32 5, i32 %compile_count
  br label %next
next:
  %id = call i32 @lml_cli_next_option(i32 %argc, ptr %items, ptr %index, ptr %table, i32 %count, ptr %value)
  switch i32 %id, label %error [
    i32 0, label %done
    i32 1, label %store_value
    i32 2, label %store_value
    i32 3, label %store_value
    i32 4, label %store_value
    i32 5, label %store_value
    i32 6, label %store_value
    i32 7, label %output
    i32 8, label %debug
    i32 9, label %rebuild
    i32 10, label %no_check
    i32 11, label %dev
    i32 12, label %native
  ]
output:
  ; Check each occurrence before a later -o can supersede it. decls
  ; passes the original string to its writer instead of a 1024-byte buffer.
  br i1 %build, label %check_path, label %store_value
check_path:
  %path = load ptr, ptr %value, align 8
  %len = call i32 @lml_str_len(ptr %path)
  %bound = sub i32 %len, 1
  %fits = icmp ult i32 %bound, 1023
  br i1 %fits, label %store_value, label %bad_path
bad_path:
  store ptr %path, ptr %problem, align 8
  ret i32 -4
store_value:
  ; Value IDs 1..7 correspond to the seven borrowed strings, in order.
  %slot = sub i32 %id, 1
  %field = getelementptr %struct.CliOptions, ptr %opts, i32 0, i32 0, i32 %slot
  %v = load ptr, ptr %value, align 8
  store ptr %v, ptr %field, align 8
  br label %next
native:
  %cpu = getelementptr %struct.CliOptions, ptr %opts, i32 0, i32 0, i32 1
  store ptr @s_cpu_native, ptr %cpu, align 8
  br label %next
debug:
  %dbg = getelementptr %struct.CliOptions, ptr %opts, i32 0, i32 1
  store i32 1, ptr %dbg, align 4
  br label %next
rebuild:
  %reb = getelementptr %struct.CliOptions, ptr %opts, i32 0, i32 2
  store i32 1, ptr %reb, align 4
  br label %next
no_check:
  %skip = getelementptr %struct.CliOptions, ptr %opts, i32 0, i32 3
  store i32 1, ptr %skip, align 4
  br label %next
dev:
  %include = getelementptr %struct.CliOptions, ptr %opts, i32 0, i32 4
  store i32 1, ptr %include, align 4
  br label %next
error:
  ; The standard parser leaves the cursor at the rejected option.
  %at = load i32, ptr %index, align 4
  %word = call ptr @lml_str_list_get(ptr %args, i32 %at)
  store ptr %word, ptr %problem, align 8
  ret i32 %id
done:
  ret i32 0
}
