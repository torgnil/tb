%tb_bootstrap_int_array_array = type { i32, ptr, ptr }
define private ptr @tb_bootstrap_int_array_array_new(i32 %len) {
entry:
  %len.negative = icmp slt i32 %len, 0
  br i1 %len.negative, label %invalid.length, label %allocate.array
invalid.length:
  call void @abort()
  unreachable
allocate.array:
  %array = call ptr @malloc(i64 24)
  %array.failed = icmp eq ptr %array, null
  br i1 %array.failed, label %array.abort, label %check.empty
array.abort:
  call void @abort()
  unreachable
check.empty:
  %is.empty = icmp eq i32 %len, 0
  br i1 %is.empty, label %empty, label %allocate.data
empty:
  call void @llvm.memset.p0.i64(ptr %array, i8 0, i64 24, i1 false)
  ret ptr %array
allocate.data:
  %len64 = zext i32 %len to i64
  %bytes = mul i64 %len64, 8
  %data = call ptr @malloc(i64 %bytes)
  %data.failed = icmp eq ptr %data, null
  br i1 %data.failed, label %data.abort, label %allocate.owned
data.abort:
  call void @free(ptr %array)
  call void @abort()
  unreachable
allocate.owned:
  %owned = call ptr @malloc(i64 %len64)
  %owned.failed = icmp eq ptr %owned, null
  br i1 %owned.failed, label %owned.abort, label %initialize
owned.abort:
  call void @free(ptr %data)
  call void @free(ptr %array)
  call void @abort()
  unreachable
initialize:
  call void @llvm.memset.p0.i64(ptr %data, i8 0, i64 %bytes, i1 false)
  call void @llvm.memset.p0.i64(ptr %owned, i8 0, i64 %len64, i1 false)
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 0
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %owned.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  store i32 %len, ptr %len.ptr
  store ptr %data, ptr %data.ptr
  store ptr %owned, ptr %owned.ptr
  ret ptr %array
}
define private i32 @tb_bootstrap_int_array_array_length(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %read
null:
  ret i32 0
read:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  ret i32 %len
}
define private ptr @tb_bootstrap_int_array_array_get(ptr %array, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %value = load ptr, ptr %slot
  ret ptr %value
}
define private void @tb_bootstrap_int_array_array_release_slot(ptr %array, i32 %index) {
entry:
  %len = call i32 @tb_bootstrap_int_array_array_length(ptr %array)
  %in.bounds = icmp slt i32 %index, %len
  br i1 %in.bounds, label %check, label %done
check:
  %owned.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %free.item, label %done
free.item:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %item.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %item.value = load ptr, ptr %item.slot
  call void @tb_bootstrap_int_array_free(ptr %item.value)
  store ptr null, ptr %item.slot
  store i8 0, ptr %owned.slot
  br label %done
done:
  ret void
}
define private void @tb_bootstrap_int_array_array_clear(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %start
start:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %start], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %loop.done
loop.body:
  call void @tb_bootstrap_int_array_array_release_slot(ptr %array, i32 %index)
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %item.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  store ptr null, ptr %item.slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  store i8 0, ptr %owned.slot
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
loop.done:
  store i32 0, ptr %len.ptr
  br label %done
done:
  ret void
}
define private void @tb_bootstrap_int_array_array_set_owned(ptr %array, i32 %index, ptr %value, i1 %is_owned) {
entry:
  %index.nonnegative = icmp sge i32 %index, 0
  %index.fits.length = icmp slt i32 %index, 2147483647
  %index.valid = and i1 %index.nonnegative, %index.fits.length
  br i1 %index.valid, label %check.grow, label %invalid.index
invalid.index:
  call void @abort()
  unreachable
check.grow:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %needs.grow = icmp sge i32 %index, %len
  br i1 %needs.grow, label %grow, label %store.ready
grow:
  %next.len = add i32 %index, 1
  %next.len64 = sext i32 %next.len to i64
  %data.bytes = mul i64 %next.len64, 8
  %data.ptr.grow = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %data.old = load ptr, ptr %data.ptr.grow
  %data.new = call ptr @realloc(ptr %data.old, i64 %data.bytes)
  %data.failed = icmp eq ptr %data.new, null
  br i1 %data.failed, label %allocation.abort, label %grow.owned
grow.owned:
  store ptr %data.new, ptr %data.ptr.grow
  %owned.ptr.grow = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  %owned.old = load ptr, ptr %owned.ptr.grow
  %owned.new = call ptr @realloc(ptr %owned.old, i64 %next.len64)
  %owned.failed = icmp eq ptr %owned.new, null
  br i1 %owned.failed, label %allocation.abort, label %initialize.gap
allocation.abort:
  call void @abort()
  unreachable
initialize.gap:
  store ptr %owned.new, ptr %owned.ptr.grow
  ; The target slot is written below. Only skipped rows need initialization.
  %gap = sub i32 %index, %len
  %gap64 = zext i32 %gap to i64
  %gap.bytes = mul i64 %gap64, 8
  %gap.data = getelementptr inbounds ptr, ptr %data.new, i32 %len
  %gap.owned = getelementptr inbounds i8, ptr %owned.new, i32 %len
  call void @llvm.memset.p0.i64(ptr %gap.data, i8 0, i64 %gap.bytes, i1 false)
  call void @llvm.memset.p0.i64(ptr %gap.owned, i8 0, i64 %gap64, i1 false)
  store i32 %next.len, ptr %len.ptr
  br label %store.ready
store.ready:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  store ptr %value, ptr %slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = zext i1 %is_owned to i8
  store i8 %owned.byte, ptr %owned.slot
  ret void
}
define private i32 @tb_bootstrap_int_array_array_push(ptr %array, ptr %value, i1 %is_owned) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  call void @tb_bootstrap_int_array_array_set_owned(ptr %array, i32 %len, ptr %value, i1 %is_owned)
  %next.len = add i32 %len, 1
  ret i32 %next.len
}
define private ptr @tb_bootstrap_int_array_array_clone(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %copy
null:
  ret ptr null
copy:
  %len = call i32 @tb_bootstrap_int_array_array_length(ptr %array)
  %clone = call ptr @tb_bootstrap_int_array_array_new(i32 %len)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %copy], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %item = call ptr @tb_bootstrap_int_array_array_get(ptr %array, i32 %index)
  %is.item.null = icmp eq ptr %item, null
  br i1 %is.item.null, label %store.null, label %copy.item
copy.item:
  %owned.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %copy.owned, label %copy.borrowed
copy.owned:
  %item.copy = call ptr @tb_bootstrap_int_array_clone(ptr %item)
  call void @tb_bootstrap_int_array_array_set_owned(ptr %clone, i32 %index, ptr %item.copy, i1 true)
  br label %loop.step
copy.borrowed:
  call void @tb_bootstrap_int_array_array_set_owned(ptr %clone, i32 %index, ptr %item, i1 false)
  br label %loop.step
store.null:
  call void @tb_bootstrap_int_array_array_set_owned(ptr %clone, i32 %index, ptr null, i1 false)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %clone
}
define private ptr @tb_bootstrap_int_array_array_last(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_int_array_array_length(ptr %array)
  %has.items = icmp sgt i32 %len, 0
  br i1 %has.items, label %last, label %empty
empty:
  call void @abort()
  unreachable
last:
  %index = sub i32 %len, 1
  %row = call ptr @tb_bootstrap_int_array_array_get(ptr %array, i32 %index)
  %clone = call ptr @tb_bootstrap_int_array_clone(ptr %row)
  ret ptr %clone
}
define private ptr @tb_bootstrap_int_array_array_pop(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %has.items = icmp sgt i32 %len, 0
  br i1 %has.items, label %pop, label %empty
empty:
  %empty.row = call ptr @tb_bootstrap_int_array_new(i32 0)
  ret ptr %empty.row
pop:
  %index = sub i32 %len, 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %row.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %row = load ptr, ptr %row.slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %row.owned = icmp ne i8 %owned.byte, 0
  br i1 %row.owned, label %transfer, label %clone
transfer:
  br label %remove
clone:
  %row.clone = call ptr @tb_bootstrap_int_array_clone(ptr %row)
  br label %remove
remove:
  %result = phi ptr [%row, %transfer], [%row.clone, %clone]
  store ptr null, ptr %row.slot
  store i8 0, ptr %owned.slot
  %next.len = sub i32 %len, 1
  store i32 %next.len, ptr %len.ptr
  ret ptr %result
}
define private ptr @tb_bootstrap_int_array_array_slice(ptr %array, i64 %start, i64 %end) {
entry:
  %len32 = call i32 @tb_bootstrap_int_array_array_length(ptr %array)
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
  %result = call ptr @tb_bootstrap_int_array_array_new(i32 %slice.len32)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %index64 = sext i32 %index to i64
  %keep.loop = icmp slt i64 %index64, %slice.len64
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %source.index64 = add i64 %start.clamped, %index64
  %source.index32 = trunc i64 %source.index64 to i32
  %row = call ptr @tb_bootstrap_int_array_array_get(ptr %array, i32 %source.index32)
  %row.null = icmp eq ptr %row, null
  br i1 %row.null, label %store.null, label %clone.row
clone.row:
  %row.copy = call ptr @tb_bootstrap_int_array_clone(ptr %row)
  call void @tb_bootstrap_int_array_array_set_owned(ptr %result, i32 %index, ptr %row.copy, i1 true)
  br label %loop.step
store.null:
  call void @tb_bootstrap_int_array_array_set_owned(ptr %result, i32 %index, ptr null, i1 false)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %result
}
define private ptr @tb_bootstrap_int_array_array_filter_bounds(ptr %array, i64 %r, i64 %c, i64 %width, i64 %height) {
entry:
  %len = call i32 @tb_bootstrap_int_array_array_length(ptr %array)
  %result = call ptr @tb_bootstrap_int_array_array_new(i32 0)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %item = call ptr @tb_bootstrap_int_array_array_get(ptr %array, i32 %index)
  %d0 = call i64 @tb_bootstrap_int_array_get(ptr %item, i32 0)
  %d1 = call i64 @tb_bootstrap_int_array_get(ptr %item, i32 1)
  %row = add i64 %r, %d0
  %col = add i64 %c, %d1
  %row.min = icmp sge i64 %row, 0
  %row.max = icmp slt i64 %row, %width
  %col.min = icmp sge i64 %col, 0
  %col.max = icmp slt i64 %col, %height
  %keep.row = and i1 %row.min, %row.max
  %keep.col = and i1 %col.min, %col.max
  %keep.item = and i1 %keep.row, %keep.col
  br i1 %keep.item, label %keep, label %loop.step
keep:
  %item.copy = call ptr @tb_bootstrap_int_array_clone(ptr %item)
  %pushed = call i32 @tb_bootstrap_int_array_array_push(ptr %result, ptr %item.copy, i1 true)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %result
}
define private i64 @tb_bootstrap_int_array_array_sum_grid_eq(ptr %array, ptr %grid, i64 %r, i64 %c, ptr %needle) {
entry:
  %len = call i32 @tb_bootstrap_int_array_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %sum = phi i64 [0, %entry], [%next.sum, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %item = call ptr @tb_bootstrap_int_array_array_get(ptr %array, i32 %index)
  %d0 = call i64 @tb_bootstrap_int_array_get(ptr %item, i32 0)
  %d1 = call i64 @tb_bootstrap_int_array_get(ptr %item, i32 1)
  %row = add i64 %r, %d0
  %col = add i64 %c, %d1
  %row.i32 = trunc i64 %row to i32
  %row.line = call ptr @tb_bootstrap_string_array_get(ptr %grid, i32 %row.i32)
  %char = call ptr @tb_bootstrap_string_char_at(ptr %row.line, i64 %col)
  %cmp = call i32 @strcmp(ptr %char, ptr %needle)
  call void @tb_release(ptr %char)
  %match = icmp eq i32 %cmp, 0
  %match.i64 = zext i1 %match to i64
  %next.sum = add i64 %sum, %match.i64
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret i64 %sum
}
define private void @tb_bootstrap_int_array_array_free(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %free
free:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 1
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_int_array_array, ptr %array, i32 0, i32 2
  %owned = load ptr, ptr %owned.ptr
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %free], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %loop.done
loop.body:
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %loop.free.item, label %loop.step
loop.free.item:
  %item.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %item.value = load ptr, ptr %item.slot
  call void @tb_bootstrap_int_array_free(ptr %item.value)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
loop.done:
  call void @free(ptr %owned)
  call void @free(ptr %data)
  call void @free(ptr %array)
  br label %done
done:
  ret void
}
define private void @tb_bootstrap_int_array_array_fill(ptr %array, ptr %value) {
entry:
  %len = call i32 @tb_bootstrap_int_array_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %done, label %prepare
prepare:
  ; Snapshot before replacing any slot, since value may be a row of array.
  %first = call ptr @tb_bootstrap_int_array_clone(ptr %value)
  br label %store
store:
  %index = phi i32 [0, %prepare], [%next, %clone]
  %row = phi ptr [%first, %prepare], [%copy, %clone]
  call void @tb_bootstrap_int_array_array_release_slot(ptr %array, i32 %index)
  call void @tb_bootstrap_int_array_array_set_owned(ptr %array, i32 %index, ptr %row, i1 true)
  %next = add i32 %index, 1
  %finished = icmp eq i32 %next, %len
  br i1 %finished, label %done, label %clone
clone:
  %copy = call ptr @tb_bootstrap_int_array_clone(ptr %first)
  br label %store
done:
  ret void
}

define private i1 @tb_bootstrap_int_array_array_equals(ptr %left, ptr %right, i1 %distinguish.missing.rows) {
entry:
  %left.len = call i32 @tb_bootstrap_int_array_array_length(ptr %left)
  %right.len = call i32 @tb_bootstrap_int_array_array_length(ptr %right)
  %outer.match = icmp eq i32 %left.len, %right.len
  br i1 %outer.match, label %outer.cond, label %false
outer.cond:
  %outer.index = phi i32 [0, %entry], [%next.outer.index, %outer.step]
  %outer.done = icmp sge i32 %outer.index, %left.len
  br i1 %outer.done, label %true, label %outer.body
outer.body:
  %left.row = call ptr @tb_bootstrap_int_array_array_get(ptr %left, i32 %outer.index)
  %right.row = call ptr @tb_bootstrap_int_array_array_get(ptr %right, i32 %outer.index)
  %left.null = icmp eq ptr %left.row, null
  %right.null = icmp eq ptr %right.row, null
  %one.null = xor i1 %left.null, %right.null
  %different = and i1 %distinguish.missing.rows, %one.null
  br i1 %different, label %false, label %compare.row
compare.row:
  %row.match = call i1 @tb_bootstrap_int_array_equals(ptr %left.row, ptr %right.row)
  br i1 %row.match, label %outer.step, label %false
outer.step:
  %next.outer.index = add i32 %outer.index, 1
  br label %outer.cond
true:
  ret i1 true
false:
  ret i1 false
}
