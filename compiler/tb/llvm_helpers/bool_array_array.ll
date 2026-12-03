%tb_bootstrap_bool_array_array = type { i32, ptr, ptr }

define private ptr @tb_bootstrap_bool_array_array_new(i32 %len) {
entry:
  %invalid = icmp slt i32 %len, 0
  br i1 %invalid, label %fail, label %allocate.header
allocate.header:
  %array = call ptr @calloc(i64 1, i64 24)
  %array.null = icmp eq ptr %array, null
  br i1 %array.null, label %fail, label %allocate
allocate:
  %is.empty = icmp eq i32 %len, 0
  br i1 %is.empty, label %done, label %allocate.rows
allocate.rows:
  %len64 = zext i32 %len to i64
  %data = call ptr @calloc(i64 %len64, i64 8)
  %data.null = icmp eq ptr %data, null
  br i1 %data.null, label %fail.array, label %allocate.owned
allocate.owned:
  %owned = call ptr @calloc(i64 1, i64 %len64)
  %owned.null = icmp eq ptr %owned, null
  br i1 %owned.null, label %fail.data, label %initialize
initialize:
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 0
  store i32 %len, ptr %len.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 1
  store ptr %data, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 2
  store ptr %owned, ptr %owned.ptr
  br label %done
done:
  ret ptr %array
fail.data:
  call void @free(ptr %data)
  br label %fail.array
fail.array:
  call void @free(ptr %array)
  br label %fail
fail:
  call void @abort()
  unreachable
}

define private ptr @tb_bootstrap_bool_array_array_clone(ptr %source) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_array_length(ptr %source)
  %copy = call ptr @tb_bootstrap_bool_array_array_new(i32 %len)
  br label %loop.cond
loop.cond:
  %index = phi i32 [ 0, %entry ], [ %next, %loop.step ]
  %more = icmp slt i32 %index, %len
  br i1 %more, label %loop.body, label %done
loop.body:
  %row = call ptr @tb_bootstrap_bool_array_array_get(ptr %source, i32 %index)
  %row.copy = call ptr @tb_bootstrap_bool_array_clone(ptr %row)
  call void @tb_bootstrap_bool_array_array_set_owned(ptr %copy, i32 %index, ptr %row.copy, i1 true)
  br label %loop.step
loop.step:
  %next = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %copy
}

define private ptr @tb_bootstrap_bool_array_array_slice(ptr %array, i64 %start, i64 %end) {
entry:
  %len32 = call i32 @tb_bootstrap_bool_array_array_length(ptr %array)
  %len = sext i32 %len32 to i64
  %start.negative = icmp slt i64 %start, 0
  %start.from.end = add i64 %len, %start
  %start.adjusted = select i1 %start.negative, i64 %start.from.end, i64 %start
  %start.before.zero = icmp slt i64 %start.adjusted, 0
  %start.clamped.low = select i1 %start.before.zero, i64 0, i64 %start.adjusted
  %start.past.end = icmp sgt i64 %start.clamped.low, %len
  %start.clamped = select i1 %start.past.end, i64 %len, i64 %start.clamped.low
  %end.negative = icmp slt i64 %end, 0
  %end.from.end = add i64 %len, %end
  %end.adjusted = select i1 %end.negative, i64 %end.from.end, i64 %end
  %end.before.zero = icmp slt i64 %end.adjusted, 0
  %end.clamped.low = select i1 %end.before.zero, i64 0, i64 %end.adjusted
  %end.past.end = icmp sgt i64 %end.clamped.low, %len
  %end.clamped.high = select i1 %end.past.end, i64 %len, i64 %end.clamped.low
  %end.before.start = icmp slt i64 %end.clamped.high, %start.clamped
  %end.clamped = select i1 %end.before.start, i64 %start.clamped, i64 %end.clamped.high
  %slice.len64 = sub i64 %end.clamped, %start.clamped
  %slice.len32 = trunc i64 %slice.len64 to i32
  %result = call ptr @tb_bootstrap_bool_array_array_new(i32 %slice.len32)
  br label %loop.cond
loop.cond:
  %index = phi i32 [ 0, %entry ], [ %next.index, %loop.step ]
  %index64 = sext i32 %index to i64
  %keep.loop = icmp slt i64 %index64, %slice.len64
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %source.index64 = add i64 %start.clamped, %index64
  %source.index32 = trunc i64 %source.index64 to i32
  %row = call ptr @tb_bootstrap_bool_array_array_get(ptr %array, i32 %source.index32)
  %row.null = icmp eq ptr %row, null
  br i1 %row.null, label %store.null, label %clone.row
clone.row:
  %row.copy = call ptr @tb_bootstrap_bool_array_clone(ptr %row)
  call void @tb_bootstrap_bool_array_array_set_owned(ptr %result, i32 %index, ptr %row.copy, i1 true)
  br label %loop.step
store.null:
  call void @tb_bootstrap_bool_array_array_set_owned(ptr %result, i32 %index, ptr null, i1 false)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %result
}

define private void @tb_bootstrap_bool_array_array_fill(ptr %array, ptr %value) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %done, label %prepare
prepare:
  ; Snapshot before replacing any slot, since value may be a row of array.
  %first = call ptr @tb_bootstrap_bool_array_clone(ptr %value)
  br label %store
store:
  %index = phi i32 [0, %prepare], [%next, %clone]
  %row = phi ptr [%first, %prepare], [%copy, %clone]
  call void @tb_bootstrap_bool_array_array_set_owned(ptr %array, i32 %index, ptr %row, i1 true)
  %next = add i32 %index, 1
  %finished = icmp eq i32 %next, %len
  br i1 %finished, label %done, label %clone
clone:
  %copy = call ptr @tb_bootstrap_bool_array_clone(ptr %first)
  br label %store
done:
  ret void
}

define private i32 @tb_bootstrap_bool_array_array_length(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  ret i32 %len
}

define private ptr @tb_bootstrap_bool_array_array_get(ptr %array, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %value = load ptr, ptr %slot
  ret ptr %value
}

define private void @tb_bootstrap_bool_array_array_release_slot(ptr %array, i32 %index) {
entry:
  %owned.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %flag.ptr = getelementptr inbounds i8, ptr %owned, i32 %index
  %flag = load i8, ptr %flag.ptr
  %is.owned = icmp ne i8 %flag, 0
  br i1 %is.owned, label %release, label %done
release:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %row = load ptr, ptr %slot
  call void @tb_bootstrap_bool_array_free(ptr %row)
  store i8 0, ptr %flag.ptr
  br label %done
done:
  ret void
}

define private void @tb_bootstrap_bool_array_array_set_owned(ptr %array, i32 %index, ptr %value, i1 %is_owned) {
entry:
  call void @tb_bootstrap_bool_array_array_release_slot(ptr %array, i32 %index)
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  store ptr %value, ptr %slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %flag.ptr = getelementptr inbounds i8, ptr %owned, i32 %index
  %flag = zext i1 %is_owned to i8
  store i8 %flag, ptr %flag.ptr
  ret void
}

define private void @tb_bootstrap_bool_array_array_clear(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %free.rows
free.rows:
  %len = call i32 @tb_bootstrap_bool_array_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [ 0, %free.rows ], [ %next, %loop.step ]
  %more = icmp slt i32 %index, %len
  br i1 %more, label %loop.body, label %free.storage
loop.body:
  call void @tb_bootstrap_bool_array_array_release_slot(ptr %array, i32 %index)
  br label %loop.step
loop.step:
  %next = add i32 %index, 1
  br label %loop.cond
free.storage:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  call void @free(ptr %data)
  %owned.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  call void @free(ptr %owned)
  store ptr null, ptr %data.ptr
  store ptr null, ptr %owned.ptr
  store i32 0, ptr %array
  br label %done
done:
  ret void
}

define private void @tb_bootstrap_bool_array_array_free(ptr %array) {
entry:
  call void @tb_bootstrap_bool_array_array_clear(ptr %array)
  call void @free(ptr %array)
  ret void
}

define private ptr @tb_bootstrap_bool_array_array_last(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_array_length(ptr %array)
  %has.items = icmp sgt i32 %len, 0
  br i1 %has.items, label %last, label %empty
empty:
  call void @abort()
  unreachable
last:
  %index = sub i32 %len, 1
  %row = call ptr @tb_bootstrap_bool_array_array_get(ptr %array, i32 %index)
  %clone = call ptr @tb_bootstrap_bool_array_clone(ptr %row)
  ret ptr %clone
}

define private ptr @tb_bootstrap_bool_array_array_pop(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %has.items = icmp sgt i32 %len, 0
  br i1 %has.items, label %pop, label %empty
empty:
  %empty.row = call ptr @tb_bootstrap_bool_array_new(i32 0)
  ret ptr %empty.row
pop:
  %index = sub i32 %len, 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %row.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %row = load ptr, ptr %row.slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %row.owned = icmp ne i8 %owned.byte, 0
  br i1 %row.owned, label %transfer, label %clone
transfer:
  br label %remove
clone:
  %row.clone = call ptr @tb_bootstrap_bool_array_clone(ptr %row)
  br label %remove
remove:
  %result = phi ptr [%row, %transfer], [%row.clone, %clone]
  store ptr null, ptr %row.slot
  store i8 0, ptr %owned.slot
  store i32 %index, ptr %len.ptr
  ret ptr %result
}

define private i32 @tb_bootstrap_bool_array_array_push(ptr %array, ptr %row) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_array_length(ptr %array)
  %full = icmp eq i32 %len, 2147483647
  br i1 %full, label %fail, label %grow
grow:
  %next = add i32 %len, 1
  %count = zext i32 %next to i64
  %bytes = mul i64 %count, 8
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 1
  %old.data = load ptr, ptr %data.ptr
  %data = call ptr @realloc(ptr %old.data, i64 %bytes)
  %data.failed = icmp eq ptr %data, null
  br i1 %data.failed, label %fail, label %grow.flags
grow.flags:
  store ptr %data, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_bool_array_array, ptr %array, i32 0, i32 2
  %old.owned = load ptr, ptr %owned.ptr
  %owned = call ptr @realloc(ptr %old.owned, i64 %count)
  %owned.failed = icmp eq ptr %owned, null
  br i1 %owned.failed, label %fail, label %append
append:
  store ptr %owned, ptr %owned.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %len
  %flag = getelementptr inbounds i8, ptr %owned, i32 %len
  store ptr %row, ptr %slot
  store i8 1, ptr %flag
  store i32 %next, ptr %array
  ret i32 %next
fail:
  call void @abort()
  unreachable
}
