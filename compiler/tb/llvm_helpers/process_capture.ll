@.fmt.process.capture.error = private unnamed_addr constant [6 x i8] c"%s%s\0A\00"
@.prefix.process.capture.error = private unnamed_addr constant [28 x i8] c"run_process: unable to run \00"
@.message.process.capture.empty = private unnamed_addr constant [27 x i8] c"run_process: empty command\00"
define private ptr @tb_bootstrap_process_capture(ptr %args) {
  %result = call ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr null, ptr null, i64 -1, ptr null, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_process_capture_with_input(ptr %args, ptr %input) {
  %result = call ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr %input, ptr null, i64 -1, ptr null, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_process_capture_in_directory(ptr %args, ptr %working_directory) {
  %result = call ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr null, ptr %working_directory, i64 -1, ptr null, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_process_capture_timeout(ptr %args, i64 %timeout.ms) {
  %result = call ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr null, ptr null, i64 %timeout.ms, ptr null, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_process_capture_input_timeout(ptr %args, ptr %input, i64 %timeout.ms) {
  %result = call ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr %input, ptr null, i64 %timeout.ms, ptr null, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_process_capture_directory_timeout(ptr %args, ptr %working_directory, i64 %timeout.ms) {
  %result = call ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr null, ptr %working_directory, i64 %timeout.ms, ptr null, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_process_capture_with_environment(ptr %args, ptr %environment) {
  %result = call ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr null, ptr null, i64 -1, ptr %environment, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_process_capture_impl(ptr %args, ptr %input, ptr %working_directory, i64 %timeout.ms, ptr %environment, i1 %nul) {
entry:
  %argc = call i32 @tb_bootstrap_string_array_length(ptr %args)
  %empty = icmp sle i32 %argc, 0
  br i1 %empty, label %empty.command, label %start
empty.command:
  %handler.empty = load ptr, ptr @__tb_exception_handler
  %has.handler.empty = icmp ne ptr %handler.empty, null
  br i1 %has.handler.empty, label %empty.unwind, label %empty.fatal
empty.unwind:
  %empty.message.ptr = getelementptr inbounds [27 x i8], ptr @.message.process.capture.empty, i32 0, i32 0
  %empty.message = call ptr @tb_bootstrap_string_copy(ptr %empty.message.ptr)
  store ptr %empty.message, ptr @__tb_exception_message
  call void @longjmp(ptr %handler.empty, i32 1)
  unreachable
empty.fatal:
  %empty.fatal.message = getelementptr inbounds [27 x i8], ptr @.message.process.capture.empty, i32 0, i32 0
  call void @puts(ptr %empty.fatal.message)
  call void @exit(i32 1)
  unreachable
start:
  %status.slot = alloca i64
  %timed.out.slot = alloca i32
  %stdout.length.slot = alloca i64
  %stdout.slot = alloca ptr
  %stderr.slot = alloca ptr
  %array.data.ptr.ptr = getelementptr inbounds { i32, i32, ptr, ptr }, ptr %args, i32 0, i32 2
  %array.data = load ptr, ptr %array.data.ptr.ptr
  %environment.inherited = icmp eq ptr %environment, null
  br i1 %environment.inherited, label %inherit.environment, label %supplied.environment
inherit.environment:
  br label %environment.ready
supplied.environment:
  %environment.count.supplied = call i32 @tb_bootstrap_string_array_length(ptr %environment)
  %environment.data.ptr.ptr = getelementptr inbounds { i32, i32, ptr, ptr }, ptr %environment, i32 0, i32 2
  %environment.data.supplied = load ptr, ptr %environment.data.ptr.ptr
  br label %environment.ready
environment.ready:
  %environment.count = phi i32 [ -1, %inherit.environment ], [ %environment.count.supplied, %supplied.environment ]
  %environment.data = phi ptr [ null, %inherit.environment ], [ %environment.data.supplied, %supplied.environment ]
  %status = call i32 @tb_process_run_sized(ptr %array.data, i32 %argc, ptr %input, ptr %working_directory, i64 %timeout.ms, ptr %environment.data, i32 %environment.count, ptr %status.slot, ptr %timed.out.slot, ptr %stdout.slot, ptr %stderr.slot, ptr %stdout.length.slot)
  %failed = icmp ne i32 %status, 0
  br i1 %failed, label %run.error, label %run.success
run.error:
  %command = call ptr @tb_bootstrap_string_array_get(ptr %args, i32 0)
  %error.prefix = getelementptr inbounds [28 x i8], ptr @.prefix.process.capture.error, i32 0, i32 0
  %error.message = call ptr @tb_bootstrap_string_concat(ptr %error.prefix, ptr %command)
  %handler.error = load ptr, ptr @__tb_exception_handler
  %has.handler.error = icmp ne ptr %handler.error, null
  br i1 %has.handler.error, label %run.unwind, label %run.fatal
run.unwind:
  store ptr %error.message, ptr @__tb_exception_message
  call void @longjmp(ptr %handler.error, i32 1)
  unreachable
run.fatal:
  %fatal.format = getelementptr inbounds [6 x i8], ptr @.fmt.process.capture.error, i32 0, i32 0
  %fatal.prefix = getelementptr inbounds [28 x i8], ptr @.prefix.process.capture.error, i32 0, i32 0
  call i32 (ptr, ...) @printf(ptr %fatal.format, ptr %fatal.prefix, ptr %command)
  call void @exit(i32 1)
  unreachable
run.success:
  %exit.code = load i64, ptr %status.slot
  %timed.out.code = load i32, ptr %timed.out.slot
  %timed.out.int = sext i32 %timed.out.code to i64
  %stdout.raw = load ptr, ptr %stdout.slot
  %stderr.raw = load ptr, ptr %stderr.slot
  %exit.text = call ptr @tb_bootstrap_int_to_string(i64 %exit.code)
  %timed.out.text = call ptr @tb_bootstrap_int_to_string(i64 %timed.out.int)
  %stderr.text = call ptr @tb_bootstrap_string_copy(ptr %stderr.raw)
  call void @free(ptr %stderr.raw)
  br i1 %nul, label %records, label %text
records:
  ; Prefix the returned records with exit status, stderr and timeout.
  %fields = call ptr @tb_bootstrap_string_array_new(i32 3)
  call void @tb_bootstrap_string_array_set_owned(ptr %fields, i32 0, ptr %exit.text, i1 true)
  call void @tb_bootstrap_string_array_set_owned(ptr %fields, i32 1, ptr %stderr.text, i1 true)
  call void @tb_bootstrap_string_array_set_owned(ptr %fields, i32 2, ptr %timed.out.text, i1 true)
  %length = load i64, ptr %stdout.length.slot
  br label %check
check:
  %offset = phi i64 [0, %records], [%next, %copy]
  %more = icmp ult i64 %offset, %length
  br i1 %more, label %copy, label %done
copy:
  ; The runtime appends a sentinel NUL outside the captured byte count.
  %field.start = getelementptr inbounds i8, ptr %stdout.raw, i64 %offset
  %field = call ptr @tb_bootstrap_string_copy(ptr %field.start)
  %count = call i32 @tb_bootstrap_string_array_push(ptr %fields, ptr %field, i1 true)
  %bytes = call i64 @strlen(ptr %field.start)
  %end = add i64 %offset, %bytes
  %next = add i64 %end, 1
  br label %check
done:
  call void @free(ptr %stdout.raw)
  ret ptr %fields
text:
  %stdout.text = call ptr @tb_bootstrap_string_copy(ptr %stdout.raw)
  call void @free(ptr %stdout.raw)
  %result = call ptr @tb_bootstrap_string_array_new(i32 4)
  call void @tb_bootstrap_string_array_set_owned(ptr %result, i32 0, ptr %exit.text, i1 true)
  call void @tb_bootstrap_string_array_set_owned(ptr %result, i32 1, ptr %stdout.text, i1 true)
  call void @tb_bootstrap_string_array_set_owned(ptr %result, i32 2, ptr %stderr.text, i1 true)
  call void @tb_bootstrap_string_array_set_owned(ptr %result, i32 3, ptr %timed.out.text, i1 true)
  ret ptr %result
}
