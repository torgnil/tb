%tb_bootstrap_bool_array = type { i32, i32, ptr }
define private ptr @tb_bootstrap_bool_array_new(i32 %len) {
entry:
  %len.negative = icmp slt i32 %len, 0
  br i1 %len.negative, label %invalid.length, label %allocate.object
invalid.length:
  call void @abort()
  unreachable
allocate.object:
  %array = call ptr @malloc(i64 16)
  %array.null = icmp eq ptr %array, null
  br i1 %array.null, label %allocation.failed, label %check.empty
check.empty:
  %is.empty = icmp eq i32 %len, 0
  br i1 %is.empty, label %initialize.empty, label %allocate.data
allocate.data:
  %len64 = sext i32 %len to i64
  %bytes = mul i64 %len64, 1
  %data = call ptr @malloc(i64 %bytes)
  %data.null = icmp eq ptr %data, null
  br i1 %data.null, label %allocation.failed, label %initialize.data
allocation.failed:
  call void @abort()
  unreachable
initialize.empty:
  br label %initialize
initialize.data:
  call void @llvm.memset.p0.i64(ptr %data, i8 0, i64 %bytes, i1 false)
  br label %initialize
initialize:
  %initialized.data = phi ptr [ null, %initialize.empty ], [ %data, %initialize.data ]
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 0
  store i32 %len, ptr %len.ptr
  %cap.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 1
  store i32 %len, ptr %cap.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  store ptr %initialized.data, ptr %data.ptr
  ret ptr %array
}

define private i32 @tb_bootstrap_bool_array_length(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %read
null:
  ret i32 0
read:
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  ret i32 %len
}
define private i1 @tb_bootstrap_bool_array_pop(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %is.empty = icmp sle i32 %len, 0
  br i1 %is.empty, label %empty, label %pop
empty:
  ret i1 false
pop:
  %last.index = sub i32 %len, 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i8, ptr %data, i32 %last.index
  %value.byte = load i8, ptr %slot
  %value = icmp ne i8 %value.byte, 0
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 0
  store i32 %last.index, ptr %len.ptr
  ret i1 %value
}
define private ptr @tb_grow_bool_array(ptr %array, i32 %len, i32 %count) {
entry:
  %remaining = sub i32 2147483647, %len
  %full = icmp ugt i32 %count, %remaining
  br i1 %full, label %fail, label %check.capacity
check.capacity:
  %cap.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 1
  %cap = load i32, ptr %cap.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %old.data = load ptr, ptr %data.ptr
  %new.len = add i32 %len, %count
  %fits = icmp ule i32 %new.len, %cap
  br i1 %fits, label %append, label %resize
resize:
  %empty = icmp eq i32 %cap, 0
  %large = icmp ugt i32 %cap, 1073741823
  %twice = shl i32 %cap, 1
  %bounded = select i1 %large, i32 2147483647, i32 %twice
  %target = select i1 %empty, i32 8, i32 %bounded
  %short = icmp ult i32 %target, %new.len
  %new.cap = select i1 %short, i32 %new.len, i32 %target
  %bytes = zext i32 %new.cap to i64
  %data = call ptr @realloc(ptr %old.data, i64 %bytes)
  %failed = icmp eq ptr %data, null
  br i1 %failed, label %fail, label %commit
fail:
  call void @abort()
  unreachable
commit:
  store ptr %data, ptr %data.ptr
  store i32 %new.cap, ptr %cap.ptr
  br label %append
append:
  %slots = phi ptr [%old.data, %check.capacity], [%data, %commit]
  store i32 %new.len, ptr %array
  ret ptr %slots
}
define private void @tb_bool_array_extend(ptr %result, ptr %source) {
entry:
  %count = call i32 @tb_bootstrap_bool_array_length(ptr %source)
  %empty = icmp eq i32 %count, 0
  br i1 %empty, label %done, label %copy
copy:
  %len = load i32, ptr %result
  %data = call ptr @tb_grow_bool_array(ptr %result, i32 %len, i32 %count)
  %dest = getelementptr inbounds i8, ptr %data, i32 %len
  ; A self-extension reads the original prefix from the resized array.
  %src.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %source, i32 0, i32 2
  %src = load ptr, ptr %src.ptr
  %bytes = zext i32 %count to i64
  call void @llvm.memcpy.p0.p0.i64(ptr %dest, ptr %src, i64 %bytes, i1 false)
  br label %done
done:
  ret void
}
define private i32 @tb_bootstrap_bool_array_push(ptr %array, i1 %value) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %data = call ptr @tb_grow_bool_array(ptr %array, i32 %len, i32 1)
  %slot = getelementptr inbounds i8, ptr %data, i32 %len
  %byte = zext i1 %value to i8
  store i8 %byte, ptr %slot
  %new.len = add i32 %len, 1
  ret i32 %new.len
}
; bool[] and byte[] share one-byte slots. Move the raw bytes without
; interpreting them as booleans.
define private void @tb_bootstrap_bool_array_insert(ptr %array, i64 %index, i1 %value) {
entry:
  %byte = zext i1 %value to i8
  call void @tb_packed_array_insert(ptr %array, i64 %index, i8 %byte)
  ret void
}
define private void @tb_packed_array_insert(ptr %array, i64 %index, i8 %byte) {
entry:
  %len32 = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %len = zext i32 %len32 to i64
  %index.negative = icmp slt i64 %index, 0
  %index.nonnegative = select i1 %index.negative, i64 0, i64 %index
  %index.past.end = icmp sgt i64 %index.nonnegative, %len
  %index.clamped = select i1 %index.past.end, i64 %len, i64 %index.nonnegative
  %data = call ptr @tb_grow_bool_array(ptr %array, i32 %len32, i32 1)
  %slot = getelementptr inbounds i8, ptr %data, i64 %index.clamped
  %next = getelementptr inbounds i8, ptr %slot, i64 1
  %tail = sub i64 %len, %index.clamped
  call void @llvm.memmove.p0.p0.i64(ptr %next, ptr %slot, i64 %tail, i1 false)
  store i8 %byte, ptr %slot
  ret void
}
define private i1 @tb_bootstrap_bool_array_remove_at(ptr %array, i64 %index) {
entry:
  %byte = call i8 @tb_packed_array_remove_at(ptr %array, i64 %index)
  %value = icmp ne i8 %byte, 0
  ret i1 %value
}
define private i8 @tb_packed_array_remove_at(ptr %array, i64 %index) {
entry:
  %len32 = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %len = sext i32 %len32 to i64
  %index.negative = icmp slt i64 %index, 0
  %index.past.end = icmp sge i64 %index, %len
  %bad.index = or i1 %index.negative, %index.past.end
  br i1 %bad.index, label %invalid, label %remove
invalid:
  ret i8 0
remove:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i8, ptr %data, i64 %index
  %value = load i8, ptr %slot
  %next = getelementptr inbounds i8, ptr %slot, i64 1
  %remaining = sub i64 %len, %index
  %tail = sub i64 %remaining, 1
  call void @llvm.memmove.p0.p0.i64(ptr %slot, ptr %next, i64 %tail, i1 false)
  %new.len = sub i32 %len32, 1
  store i32 %new.len, ptr %array
  ret i8 %value
}
define private i1 @tb_bootstrap_bool_array_get(ptr %array, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i8, ptr %data, i32 %index
  %value.byte = load i8, ptr %slot
  %value = icmp ne i8 %value.byte, 0
  ret i1 %value
}
define private i1 @tb_bootstrap_bool_array_last(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %empty.abort, label %nonempty
empty.abort:
  call void @abort()
  unreachable
nonempty:
  %last.index = sub i32 %len, 1
  %value = call i1 @tb_bootstrap_bool_array_get(ptr %array, i32 %last.index)
  ret i1 %value
}
define private ptr @tb_bootstrap_bool_array_slice(ptr %array, i64 %start, i64 %end) {
entry:
  %len32 = call i32 @tb_bootstrap_bool_array_length(ptr %array)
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
  %result = call ptr @tb_bootstrap_bool_array_new(i32 %slice.len32)
  %empty = icmp eq i64 %slice.len64, 0
  br i1 %empty, label %done, label %copy
copy:
  %source.slot = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %source = load ptr, ptr %source.slot
  %first = getelementptr inbounds i8, ptr %source, i64 %start.clamped
  %dest.slot = getelementptr inbounds %tb_bootstrap_bool_array, ptr %result, i32 0, i32 2
  %dest = load ptr, ptr %dest.slot
  call void @llvm.memcpy.p0.p0.i64(ptr %dest, ptr %first, i64 %slice.len64, i1 false)
  br label %done
done:
  ret ptr %result
}
define private void @tb_bootstrap_bool_array_set(ptr %array, i32 %index, i1 %value) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i8, ptr %data, i32 %index
  %value.byte = zext i1 %value to i8
  store i8 %value.byte, ptr %slot
  ret void
}
define private void @tb_bootstrap_bool_array_fill(ptr %array, i1 %value) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [ 0, %entry ], [ %next.index, %loop.body ]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  call void @tb_bootstrap_bool_array_set(ptr %array, i32 %index, i1 %value)
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret void
}
define private void @tb_bootstrap_bool_array_clear(ptr %array) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  call void @free(ptr %data)
  store ptr null, ptr %data.ptr
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 0
  store i32 0, ptr %len.ptr
  %cap.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 1
  store i32 0, ptr %cap.ptr
  ret void
}
define private i1 @tb_bootstrap_bool_array_contains(ptr %array, i1 %needle) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call i1 @tb_bootstrap_bool_array_get(ptr %array, i32 %index)
  %matches = icmp eq i1 %item, %needle
  br i1 %matches, label %found, label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
found:
  ret i1 true
notfound:
  ret i1 false
}
define private i64 @tb_bootstrap_bool_array_index_of(ptr %array, i1 %needle) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call i1 @tb_bootstrap_bool_array_get(ptr %array, i32 %index)
  %matches = icmp eq i1 %item, %needle
  br i1 %matches, label %found, label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
found:
  %found.index = sext i32 %index to i64
  ret i64 %found.index
notfound:
  ret i64 -1
}
define private i64 @tb_bootstrap_bool_array_sum(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %sum = phi i64 [0, %entry], [%next.sum, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = call i1 @tb_bootstrap_bool_array_get(ptr %array, i32 %index)
  %value.i64 = zext i1 %value to i64
  %next.sum = add i64 %sum, %value.i64
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret i64 %sum
}
define private ptr @tb_bootstrap_bool_array_clone(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %copy
null:
  ret ptr null
copy:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %clone = call ptr @tb_bootstrap_bool_array_new(i32 %len)
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %clone.data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %clone, i32 0, i32 2
  %clone.data = load ptr, ptr %clone.data.ptr
  %len64 = sext i32 %len to i64
  %has.items = icmp sgt i32 %len, 0
  br i1 %has.items, label %copy.items, label %done
copy.items:
  call void @llvm.memcpy.p0.p0.i64(ptr %clone.data, ptr %data, i64 %len64, i1 false)
  br label %done
done:
  ret ptr %clone
}
define private void @tb_bootstrap_bool_array_free(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %free
free:
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  call void @free(ptr %data)
  call void @free(ptr %array)
  br label %done
done:
  ret void
}

define private ptr @tb_bootstrap_bool_array_sort_by(ptr %array, ptr %cmp) {
entry:
  %len = load i32, ptr %array
  %sortable = icmp ugt i32 %len, 1
  br i1 %sortable, label %sort, label %done
sort:
  %len64 = zext i32 %len to i64
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  call void @qsort(ptr %data, i64 %len64, i64 1, ptr %cmp)
  br label %done
done:
  ret ptr %array
}

define private ptr @tb_bootstrap_bool_array_sort_asc(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  br label %count.cond
count.cond:
  %count.index = phi i32 [ 0, %entry ], [ %count.next, %count.body ]
  %false.count = phi i32 [ 0, %entry ], [ %false.count.next, %count.body ]
  %count.done = icmp sge i32 %count.index, %len
  br i1 %count.done, label %write.cond, label %count.body
count.body:
  %count.slot = getelementptr inbounds i8, ptr %data, i32 %count.index
  %count.value = load i8, ptr %count.slot
  %is.false = icmp eq i8 %count.value, 0
  %false.increment = zext i1 %is.false to i32
  %false.count.next = add i32 %false.count, %false.increment
  %count.next = add i32 %count.index, 1
  br label %count.cond
write.cond:
  %write.index = phi i32 [ 0, %count.cond ], [ %write.next, %write.body ]
  %write.done = icmp sge i32 %write.index, %len
  br i1 %write.done, label %done, label %write.body
write.body:
  %write.slot = getelementptr inbounds i8, ptr %data, i32 %write.index
  %write.true = icmp sge i32 %write.index, %false.count
  %write.value = zext i1 %write.true to i8
  store i8 %write.value, ptr %write.slot
  %write.next = add i32 %write.index, 1
  br label %write.cond
done:
  ret ptr %array
}

define private void @tb_bool_array_consume_chunk(ptr %result, ptr %chunk) {
entry:
  call void @tb_bool_array_extend(ptr %result, ptr %chunk)
  call void @tb_bootstrap_bool_array_free(ptr %chunk)
  ret void
}
