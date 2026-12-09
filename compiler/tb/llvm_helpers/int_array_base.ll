%tb_bootstrap_int_array = type { i32, i32, ptr }
%tb_bootstrap_prio_q_int = type { ptr, ptr }
define private ptr @tb_bootstrap_int_array_new(i32 %len) {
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
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %initialize.empty, label %allocate.data
initialize.empty:
  call void @llvm.memset.p0.i64(ptr %array, i8 0, i64 16, i1 false)
  ret ptr %array
allocate.data:
  %cap.small = icmp slt i32 %len, 4
  %cap = select i1 %cap.small, i32 4, i32 %len
  %cap64 = sext i32 %cap to i64
  %bytes = mul i64 %cap64, 8
  %data = call ptr @malloc(i64 %bytes)
  %data.null = icmp eq ptr %data, null
  br i1 %data.null, label %allocation.failed, label %initialize
allocation.failed:
  call void @abort()
  unreachable
initialize:
  call void @llvm.memset.p0.i64(ptr %data, i8 0, i64 %bytes, i1 false)
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  store i32 %len, ptr %len.ptr
  %cap.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 1
  store i32 %cap, ptr %cap.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  store ptr %data, ptr %data.ptr
  ret ptr %array
}
define private i32 @tb_bootstrap_int_array_length(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %read
null:
  ret i32 0
read:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  ret i32 %len
}
define private ptr @tb_bootstrap_int_array_slice(ptr %array, i64 %start, i64 %end) {
entry:
  %len32 = call i32 @tb_bootstrap_int_array_length(ptr %array)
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
  %result = call ptr @tb_bootstrap_int_array_new(i32 %slice.len32)
  %empty = icmp eq i64 %slice.len64, 0
  br i1 %empty, label %done, label %copy
copy:
  %source.slot = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %source = load ptr, ptr %source.slot
  %first = getelementptr inbounds i64, ptr %source, i64 %start.clamped
  %dest.slot = getelementptr inbounds %tb_bootstrap_int_array, ptr %result, i32 0, i32 2
  %dest = load ptr, ptr %dest.slot
  %bytes = mul i64 %slice.len64, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %dest, ptr %first, i64 %bytes, i1 false)
  br label %done
done:
  ret ptr %result
}
; Validate a direct range loop using the same length limit as range arrays.
define private void @tb_bootstrap_range_guard(i64 %start, i64 %end) {
entry:
  %reversed = icmp sle i64 %end, %start
  br i1 %reversed, label %done, label %check.length
check.length:
  %delta = sub i64 %end, %start
  %too.large = icmp ugt i64 %delta, 2147483647
  br i1 %too.large, label %invalid.length, label %done
invalid.length:
  call void @abort()
  unreachable
done:
  ret void
}

define private ptr @tb_bootstrap_range(i64 %start, i64 %end) {
entry:
  %reversed = icmp sle i64 %end, %start
  br i1 %reversed, label %empty, label %check.length
empty:
  %empty.array = call ptr @tb_bootstrap_int_array_new(i32 0)
  ret ptr %empty.array
check.length:
  %delta = sub i64 %end, %start
  %too.large = icmp ugt i64 %delta, 2147483647
  br i1 %too.large, label %invalid.length, label %allocate
invalid.length:
  call void @abort()
  unreachable
allocate:
  %len64 = phi i64 [ %delta, %check.length ]
  %len = trunc i64 %len64 to i32
  %array = call ptr @tb_bootstrap_int_array_new(i32 %len)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %allocate], [%next.index, %loop.body]
  %index64 = sext i32 %index to i64
  %keep.loop = icmp slt i64 %index64, %len64
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = add i64 %start, %index64
  call void @tb_bootstrap_int_array_set(ptr %array, i32 %index, i64 %value)
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %array
}
define private i64 @tb_bootstrap_range_step_count(i64 %start, i64 %end, i64 %step) {
entry:
  %step.zero = icmp eq i64 %step, 0
  br i1 %step.zero, label %invalid.step, label %direction
invalid.step:
  call void @abort()
  unreachable
direction:
  %step.positive = icmp sgt i64 %step, 0
  %ascending = icmp slt i64 %start, %end
  %descending = icmp sgt i64 %start, %end
  %active.direction = select i1 %step.positive, i1 %ascending, i1 %descending
  br i1 %active.direction, label %count, label %empty
count:
  %distance.up = sub i64 %end, %start
  %distance.down = sub i64 %start, %end
  %distance = select i1 %step.positive, i64 %distance.up, i64 %distance.down
  %step.negative.magnitude = sub i64 0, %step
  %step.magnitude = select i1 %step.positive, i64 %step, i64 %step.negative.magnitude
  %quotient = udiv i64 %distance, %step.magnitude
  %remainder = urem i64 %distance, %step.magnitude
  %has.remainder = icmp ne i64 %remainder, 0
  %quotient.too.large = icmp ugt i64 %quotient, 2147483647
  %quotient.at.limit = icmp eq i64 %quotient, 2147483647
  %rounded.too.large = and i1 %has.remainder, %quotient.at.limit
  %too.large = or i1 %quotient.too.large, %rounded.too.large
  br i1 %too.large, label %invalid.length, label %count.result
invalid.length:
  call void @abort()
  unreachable
count.result:
  %remainder.count = zext i1 %has.remainder to i64
  %count64 = add i64 %quotient, %remainder.count
  ret i64 %count64
empty:
  ret i64 0
}
define private ptr @tb_bootstrap_range_step(i64 %start, i64 %end, i64 %step) {
entry:
  %count64 = call i64 @tb_bootstrap_range_step_count(i64 %start, i64 %end, i64 %step)
  %count32 = trunc i64 %count64 to i32
  %array = call ptr @tb_bootstrap_int_array_new(i32 %count32)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.body]
  %keep.loop = icmp slt i32 %index, %count32
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %index64 = sext i32 %index to i64
  %offset = mul i64 %index64, %step
  %value = add i64 %start, %offset
  call void @tb_bootstrap_int_array_set(ptr %array, i32 %index, i64 %value)
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %array
}
define private i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i32 %index
  %value = load i64, ptr %slot
  ret i64 %value
}
define private i64 @tb_bootstrap_int_array_last(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %empty.abort, label %nonempty
empty.abort:
  call void @abort()
  unreachable
nonempty:
  %last.index = sub i32 %len, 1
  %value = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %last.index)
  ret i64 %value
}
define private i1 @tb_bootstrap_int_array_contains(ptr %array, i64 %needle) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index)
  %matches = icmp eq i64 %item, %needle
  br i1 %matches, label %found, label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
found:
  ret i1 true
notfound:
  ret i1 false
}
define private i64 @tb_bootstrap_int_array_index_of(ptr %array, i64 %needle) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index)
  %matches = icmp eq i64 %item, %needle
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
define private void @tb_bootstrap_int_array_set(ptr %array, i32 %index, i64 %value) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i32 %index
  store i64 %value, ptr %slot
  ret void
}
define private void @tb_bootstrap_int_array_fill(ptr %array, i64 %value) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [ 0, %entry ], [ %next.index, %loop.body ]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  call void @tb_bootstrap_int_array_set(ptr %array, i32 %index, i64 %value)
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret void
}
define private i32 @tb_bootstrap_cmp_int_desc(ptr %left.ptr, ptr %right.ptr) {
entry:
  %left = load i64, ptr %left.ptr
  %right = load i64, ptr %right.ptr
  %left.gt = icmp sgt i64 %left, %right
  br i1 %left.gt, label %gt, label %check.lt
gt:
  ret i32 -1
check.lt:
  %left.lt = icmp slt i64 %left, %right
  br i1 %left.lt, label %lt, label %eq
lt:
  ret i32 1
eq:
  ret i32 0
}
define private i32 @tb_bootstrap_cmp_int_asc(ptr %left.ptr, ptr %right.ptr) {
entry:
  %left = load i64, ptr %left.ptr
  %right = load i64, ptr %right.ptr
  %left.lt = icmp slt i64 %left, %right
  br i1 %left.lt, label %lt, label %check.gt
lt:
  ret i32 -1
check.gt:
  %left.gt = icmp sgt i64 %left, %right
  br i1 %left.gt, label %gt, label %eq
gt:
  ret i32 1
eq:
  ret i32 0
}
define private ptr @tb_bootstrap_int_array_sort_asc(ptr %array) {
entry:
  %sorted = call ptr @tb_bootstrap_int_array_sort_by(ptr %array, ptr @tb_bootstrap_cmp_int_asc)
  ret ptr %sorted
}
define private ptr @tb_bootstrap_int_array_sort_by(ptr %array, ptr %cmp) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %has.pair = icmp sgt i32 %len, 1
  br i1 %has.pair, label %sort, label %done
sort:
  %len64 = sext i32 %len to i64
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  call void @qsort(ptr %data, i64 %len64, i64 8, ptr %cmp)
  br label %done
done:
  ret ptr %array
}
define private ptr @tb_bootstrap_int_array_reverse(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %has.pair = icmp sgt i32 %len, 1
  br i1 %has.pair, label %setup, label %done
setup:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %right.initial = sub i32 %len, 1
  br label %loop
loop:
  %left = phi i32 [ 0, %setup ], [ %left.next, %swap ]
  %right = phi i32 [ %right.initial, %setup ], [ %right.next, %swap ]
  %has.more = icmp slt i32 %left, %right
  br i1 %has.more, label %swap, label %done
swap:
  %left.ptr = getelementptr inbounds i64, ptr %data, i32 %left
  %right.ptr = getelementptr inbounds i64, ptr %data, i32 %right
  %left.value = load i64, ptr %left.ptr
  %right.value = load i64, ptr %right.ptr
  store i64 %right.value, ptr %left.ptr
  store i64 %left.value, ptr %right.ptr
  %left.next = add i32 %left, 1
  %right.next = sub i32 %right, 1
  br label %loop
done:
  ret ptr %array
}
define private ptr @tb_bootstrap_int_array_sort_desc(ptr %array) {
entry:
  %sorted = call ptr @tb_bootstrap_int_array_sort_by(ptr %array, ptr @tb_bootstrap_cmp_int_desc)
  ret ptr %sorted
}
define private ptr @tb_bootstrap_create_prio_q_int_by(ptr %array, ptr %cmp) {
entry:
  %pq = call ptr @malloc(i64 16)
  %failed = icmp eq ptr %pq, null
  br i1 %failed, label %allocation.failed, label %prepare
allocation.failed:
  call void @abort()
  unreachable
prepare:
  %clone = call ptr @tb_bootstrap_int_array_clone(ptr %array)
  %ascending = call ptr @tb_bootstrap_int_array_sort_by(ptr %clone, ptr %cmp)
  %sorted = call ptr @tb_bootstrap_int_array_reverse(ptr %ascending)
  %array.ptr = getelementptr inbounds %tb_bootstrap_prio_q_int, ptr %pq, i32 0, i32 0
  %cmp.ptr = getelementptr inbounds %tb_bootstrap_prio_q_int, ptr %pq, i32 0, i32 1
  store ptr %sorted, ptr %array.ptr
  store ptr %cmp, ptr %cmp.ptr
  ret ptr %pq
}
define private ptr @tb_bootstrap_create_prio_q_int_desc(ptr %array) {
entry:
  %pq = call ptr @tb_bootstrap_create_prio_q_int_by(ptr %array, ptr @tb_bootstrap_cmp_int_desc)
  ret ptr %pq
}
define private i32 @tb_bootstrap_prio_q_int_length(ptr %pq) {
entry:
  %array.ptr = getelementptr inbounds %tb_bootstrap_prio_q_int, ptr %pq, i32 0, i32 0
  %array = load ptr, ptr %array.ptr
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  ret i32 %len
}
define private i1 @tb_bootstrap_prio_q_int_is_empty(ptr %pq) {
entry:
  %len = call i32 @tb_bootstrap_prio_q_int_length(ptr %pq)
  %empty = icmp eq i32 %len, 0
  ret i1 %empty
}
; Keep the queue reverse-sorted and insert new equal values before old ones.
define private i32 @tb_bootstrap_prio_q_int_push(ptr %pq, i64 %value) {
entry:
  %value.slot = alloca i64
  store i64 %value, ptr %value.slot
  %array.ptr = getelementptr inbounds %tb_bootstrap_prio_q_int, ptr %pq, i32 0, i32 0
  %array = load ptr, ptr %array.ptr
  %cmp.ptr = getelementptr inbounds %tb_bootstrap_prio_q_int, ptr %pq, i32 0, i32 1
  %cmp = load ptr, ptr %cmp.ptr
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  br label %search
search:
  %low = phi i32 [ 0, %entry ], [ %low.next, %probe ]
  %high = phi i32 [ %len, %entry ], [ %high.next, %probe ]
  %remaining = icmp slt i32 %low, %high
  br i1 %remaining, label %probe, label %insert
probe:
  %distance = sub i32 %high, %low
  %half = lshr i32 %distance, 1
  %middle = add i32 %low, %half
  %item.ptr = getelementptr inbounds i64, ptr %data, i32 %middle
  %order = call i32 %cmp(ptr %item.ptr, ptr %value.slot)
  %after = icmp sgt i32 %order, 0
  %past.middle = add i32 %middle, 1
  %low.next = select i1 %after, i32 %past.middle, i32 %low
  %high.next = select i1 %after, i32 %high, i32 %middle
  br label %search
insert:
  %index64 = zext i32 %low to i64
  %new.len = call i32 @tb_bootstrap_int_array_insert(ptr %array, i64 %index64, i64 %value)
  ret i32 %new.len
}
define private i64 @tb_bootstrap_prio_q_int_pop(ptr %pq) {
entry:
  %array.ptr = getelementptr inbounds %tb_bootstrap_prio_q_int, ptr %pq, i32 0, i32 0
  %array = load ptr, ptr %array.ptr
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %len64 = sext i32 %len to i64
  %last = sub i64 %len64, 1
  %value = call i64 @tb_bootstrap_int_array_remove_at(ptr %array, i64 %last)
  ret i64 %value
}
define private i64 @tb_bootstrap_prio_q_int_peek(ptr %pq) {
entry:
  %array.ptr = getelementptr inbounds %tb_bootstrap_prio_q_int, ptr %pq, i32 0, i32 0
  %array = load ptr, ptr %array.ptr
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %empty.result, label %last.item
empty.result:
  ret i64 0
last.item:
  %last.index = sub i32 %len, 1
  %value = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %last.index)
  ret i64 %value
}
define private ptr @tb_bootstrap_int_array_clone(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %copy
null:
  ret ptr null
copy:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %clone = call ptr @tb_bootstrap_int_array_new(i32 %len)
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %clone.data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %clone, i32 0, i32 2
  %clone.data = load ptr, ptr %clone.data.ptr
  %len64 = sext i32 %len to i64
  %bytes = mul i64 %len64, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %clone.data, ptr %data, i64 %bytes, i1 false)
  ret ptr %clone
}
define private i32 @tb_bootstrap_int_array_push(ptr %array, i64 %value) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %cap.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 1
  %cap = load i32, ptr %cap.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data.old = load ptr, ptr %data.ptr
  %at.limit = icmp eq i32 %len, 2147483647
  br i1 %at.limit, label %length.failed, label %check.growth
length.failed:
  call void @abort()
  unreachable
check.growth:
  %need.grow = icmp eq i32 %len, %cap
  br i1 %need.grow, label %grow, label %store
grow:
  %cap64 = sext i32 %cap to i64
  %doubled.cap64 = mul i64 %cap64, 2
  %cap.too.large = icmp sgt i64 %doubled.cap64, 2147483647
  %bounded.cap64 = select i1 %cap.too.large, i64 2147483647, i64 %doubled.cap64
  ; Empty arrays have no backing storage.
  %cap.empty = icmp eq i32 %cap, 0
  %new.cap64 = select i1 %cap.empty, i64 4, i64 %bounded.cap64
  %new.cap = trunc i64 %new.cap64 to i32
  %new.bytes = mul i64 %new.cap64, 8
  %new.data = call ptr @realloc(ptr %data.old, i64 %new.bytes)
  %new.data.null = icmp eq ptr %new.data, null
  br i1 %new.data.null, label %allocation.failed, label %update.storage
allocation.failed:
  call void @abort()
  unreachable
update.storage:
  store i32 %new.cap, ptr %cap.ptr
  store ptr %new.data, ptr %data.ptr
  br label %store
store:
  %data.current = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data.current, i32 %len
  store i64 %value, ptr %slot
  %next.len = add i32 %len, 1
  store i32 %next.len, ptr %len.ptr
  ret i32 %next.len
}
define private i32 @tb_bootstrap_int_array_insert(ptr %array, i64 %index, i64 %value) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %len64 = sext i32 %len to i64
  %index.low = icmp slt i64 %index, 0
  %index.nonneg = select i1 %index.low, i64 0, i64 %index
  %index.high = icmp sgt i64 %index.nonneg, %len64
  %index.clamped64 = select i1 %index.high, i64 %len64, i64 %index.nonneg
  %new.len = call i32 @tb_bootstrap_int_array_push(ptr %array, i64 0)
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i64 %index.clamped64
  %next = getelementptr inbounds i64, ptr %slot, i64 1
  %tail = sub i64 %len64, %index.clamped64
  %bytes = mul i64 %tail, 8
  call void @llvm.memmove.p0.p0.i64(ptr %next, ptr %slot, i64 %bytes, i1 false)
  store i64 %value, ptr %slot
  ret i32 %new.len
}
define private i64 @tb_bootstrap_int_array_pop(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %is.empty = icmp eq i32 %len, 0
  br i1 %is.empty, label %empty, label %pop
empty:
  ret i64 0
pop:
  %last.index = sub i32 %len, 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i32 %last.index
  %value = load i64, ptr %slot
  store i32 %last.index, ptr %len.ptr
  ret i64 %value
}
define private i64 @tb_bootstrap_int_array_remove_at(ptr %array, i64 %index) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %len64 = sext i32 %len to i64
  %index.low = icmp slt i64 %index, 0
  %index.high = icmp sge i64 %index, %len64
  %bad.index = or i1 %index.low, %index.high
  br i1 %bad.index, label %empty, label %remove
empty:
  ret i64 0
remove:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i64 %index
  %value = load i64, ptr %slot
  %next.index = add i64 %index, 1
  %next = getelementptr inbounds i64, ptr %data, i64 %next.index
  %tail = sub i64 %len64, %next.index
  %bytes = mul i64 %tail, 8
  call void @llvm.memmove.p0.p0.i64(ptr %slot, ptr %next, i64 %bytes, i1 false)
  %last.index = sub i32 %len, 1
  store i32 %last.index, ptr %len.ptr
  ret i64 %value
}
define private void @tb_bootstrap_int_array_clear(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  store i32 0, ptr %len.ptr
  ret void
}
define private i64 @tb_bootstrap_int_array_sum(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %sum = phi i64 [0, %entry], [%next.sum, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index)
  %next.sum = add i64 %sum, %value
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret i64 %sum
}
define private i64 @tb_bootstrap_int_array_product(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %product = phi i64 [1, %entry], [%next.product, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index)
  %next.product = mul i64 %product, %value
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret i64 %product
}
define private i32 @tb_bootstrap_print_int_array(ptr %array) {
entry:
  %open = call i32 (ptr, ...) @printf(ptr @.fmt.array.open)
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %is.first = icmp eq i32 %index, 0
  br i1 %is.first, label %print.value, label %print.sep
print.sep:
  %sep = call i32 (ptr, ...) @printf(ptr @.fmt.array.sep)
  br label %print.value
print.value:
  %value = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index)
  %printed = call i32 (ptr, ...) @printf(ptr @.fmt.array.value, i64 %value)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  %close = call i32 (ptr, ...) @printf(ptr @.fmt.array.close)
  ret i32 %close
}

define private void @tb_bootstrap_int_array_free(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %free
free:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  call void @free(ptr %data)
  call void @free(ptr %array)
  br label %done
done:
  ret void
}

define private i1 @tb_bootstrap_int_array_equals(ptr %left, ptr %right) {
entry:
  %left.len = call i32 @tb_bootstrap_int_array_length(ptr %left)
  %right.len = call i32 @tb_bootstrap_int_array_length(ptr %right)
  %len.match = icmp eq i32 %left.len, %right.len
  br i1 %len.match, label %loop.cond, label %false
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %left.len
  br i1 %keep.loop, label %loop.body, label %true
loop.body:
  %left.item = call i64 @tb_bootstrap_int_array_get(ptr %left, i32 %index)
  %right.item = call i64 @tb_bootstrap_int_array_get(ptr %right, i32 %index)
  %item.match = icmp eq i64 %left.item, %right.item
  br i1 %item.match, label %loop.step, label %false
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
true:
  ret i1 true
false:
  ret i1 false
}
