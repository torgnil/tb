define private ptr @tb_bootstrap_string_array_flat_map_int_expr(ptr %array, ptr %callback, i1 %release.array.on.exception, ptr %new.result, ptr %consume.chunk, ptr %free.result) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %result = call ptr %new.result(i32 0)
  %env = alloca [192 x i8]
  %env.ptr = getelementptr [192 x i8], ptr %env, i32 0, i32 0
  %prior.handler = load ptr, ptr @__tb_exception_handler
  %has.prior.handler = icmp ne ptr %prior.handler, null
  br i1 %has.prior.handler, label %guard.install, label %outer.cond
guard.install:
  store ptr %env.ptr, ptr @__tb_exception_handler
  %state = call i32 @setjmp(ptr %env.ptr)
  %escaped = icmp ne i32 %state, 0
  br i1 %escaped, label %callback.exception, label %outer.cond
outer.cond:
  %outer.index = phi i32 [0, %entry], [0, %guard.install], [%outer.next, %outer.step]
  %keep.outer = icmp slt i32 %outer.index, %len
  br i1 %keep.outer, label %outer.body, label %done
outer.body:
  %item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %outer.index)
  %chunk = call ptr %callback(ptr %item)
  call void %consume.chunk(ptr %result, ptr %chunk)
  br label %outer.step
outer.step:
  %outer.next = add i32 %outer.index, 1
  br label %outer.cond
callback.exception:
  store ptr %prior.handler, ptr @__tb_exception_handler
  call void %free.result(ptr %result)
  br i1 %release.array.on.exception, label %callback.exception.free.array, label %callback.exception.rethrow
callback.exception.free.array:
  call void @tb_bootstrap_string_array_free(ptr %array)
  br label %callback.exception.rethrow
callback.exception.rethrow:
  call void @longjmp(ptr %prior.handler, i32 1)
  unreachable
done:
  store ptr %prior.handler, ptr @__tb_exception_handler
  ret ptr %result
}

define private ptr @tb_bootstrap_string_array_flat_map_int_expr_captured(ptr %array, ptr %callback, ptr %context, ptr %cleanup, i1 %release.array.on.exception, ptr %new.result, ptr %consume.chunk, ptr %free.result) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %result = call ptr %new.result(i32 0)
  %env = alloca [192 x i8]
  %env.ptr = getelementptr [192 x i8], ptr %env, i32 0, i32 0
  %prior.handler = load ptr, ptr @__tb_exception_handler
  %has.prior.handler = icmp ne ptr %prior.handler, null
  br i1 %has.prior.handler, label %guard.install, label %outer.cond
guard.install:
  store ptr %env.ptr, ptr @__tb_exception_handler
  %state = call i32 @setjmp(ptr %env.ptr)
  %escaped = icmp ne i32 %state, 0
  br i1 %escaped, label %callback.exception, label %outer.cond
outer.cond:
  %outer.index = phi i32 [0, %entry], [0, %guard.install], [%outer.next, %outer.step]
  %keep.outer = icmp slt i32 %outer.index, %len
  br i1 %keep.outer, label %outer.body, label %done
outer.body:
  %item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %outer.index)
  %chunk = call ptr %callback(ptr %item, ptr %context)
  call void %consume.chunk(ptr %result, ptr %chunk)
  br label %outer.step
outer.step:
  %outer.next = add i32 %outer.index, 1
  br label %outer.cond
callback.exception:
  store ptr %prior.handler, ptr @__tb_exception_handler
  call void %free.result(ptr %result)
  br i1 %release.array.on.exception, label %callback.exception.free.array, label %callback.exception.cleanup
callback.exception.free.array:
  call void @tb_bootstrap_string_array_free(ptr %array)
  br label %callback.exception.cleanup
callback.exception.cleanup:
  call void %cleanup(ptr %context)
  call void @longjmp(ptr %prior.handler, i32 1)
  unreachable
done:
  store ptr %prior.handler, ptr @__tb_exception_handler
  call void %cleanup(ptr %context)
  ret ptr %result
}

define private ptr @tb_bootstrap_string_array_flat_map_expr(ptr %array, ptr %callback, i1 %release.array.on.exception) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %result = call ptr @tb_bootstrap_string_array_new(i32 0)
  %env = alloca [192 x i8]
  %env.ptr = getelementptr [192 x i8], ptr %env, i32 0, i32 0
  %prior.handler = load ptr, ptr @__tb_exception_handler
  %has.prior.handler = icmp ne ptr %prior.handler, null
  br i1 %has.prior.handler, label %guard.install, label %outer.cond
guard.install:
  store ptr %env.ptr, ptr @__tb_exception_handler
  %state = call i32 @setjmp(ptr %env.ptr)
  %escaped = icmp ne i32 %state, 0
  br i1 %escaped, label %callback.exception, label %outer.cond
outer.cond:
  %outer.index = phi i32 [0, %entry], [0, %guard.install], [%outer.next, %outer.step]
  %keep.outer = icmp slt i32 %outer.index, %len
  br i1 %keep.outer, label %outer.body, label %done
outer.body:
  %item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %outer.index)
  %chunk = call ptr %callback(ptr %item)
  call void @tb_string_array_consume_chunk(ptr %result, ptr %chunk)
  br label %outer.step
outer.step:
  %outer.next = add i32 %outer.index, 1
  br label %outer.cond
callback.exception:
  store ptr %prior.handler, ptr @__tb_exception_handler
  call void @tb_bootstrap_string_array_free(ptr %result)
  br i1 %release.array.on.exception, label %callback.exception.free.array, label %callback.exception.rethrow
callback.exception.free.array:
  call void @tb_bootstrap_string_array_free(ptr %array)
  br label %callback.exception.rethrow
callback.exception.rethrow:
  call void @longjmp(ptr %prior.handler, i32 1)
  unreachable
done:
  store ptr %prior.handler, ptr @__tb_exception_handler
  ret ptr %result
}

define private ptr @tb_bootstrap_string_array_flat_map_expr_captured(ptr %array, ptr %callback, ptr %context, ptr %cleanup, i1 %release.array.on.exception) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %result = call ptr @tb_bootstrap_string_array_new(i32 0)
  %env = alloca [192 x i8]
  %env.ptr = getelementptr [192 x i8], ptr %env, i32 0, i32 0
  %prior.handler = load ptr, ptr @__tb_exception_handler
  %has.prior.handler = icmp ne ptr %prior.handler, null
  br i1 %has.prior.handler, label %guard.install, label %outer.cond
guard.install:
  store ptr %env.ptr, ptr @__tb_exception_handler
  %state = call i32 @setjmp(ptr %env.ptr)
  %escaped = icmp ne i32 %state, 0
  br i1 %escaped, label %callback.exception, label %outer.cond
outer.cond:
  %outer.index = phi i32 [0, %entry], [0, %guard.install], [%outer.next, %outer.step]
  %keep.outer = icmp slt i32 %outer.index, %len
  br i1 %keep.outer, label %outer.body, label %done
outer.body:
  %item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %outer.index)
  %chunk = call ptr %callback(ptr %item, ptr %context)
  call void @tb_string_array_consume_chunk(ptr %result, ptr %chunk)
  br label %outer.step
outer.step:
  %outer.next = add i32 %outer.index, 1
  br label %outer.cond
callback.exception:
  store ptr %prior.handler, ptr @__tb_exception_handler
  call void @tb_bootstrap_string_array_free(ptr %result)
  br i1 %release.array.on.exception, label %callback.exception.free.array, label %callback.exception.cleanup
callback.exception.free.array:
  call void @tb_bootstrap_string_array_free(ptr %array)
  br label %callback.exception.cleanup
callback.exception.cleanup:
  call void %cleanup(ptr %context)
  call void @longjmp(ptr %prior.handler, i32 1)
  unreachable
done:
  store ptr %prior.handler, ptr @__tb_exception_handler
  call void %cleanup(ptr %context)
  ret ptr %result
}
