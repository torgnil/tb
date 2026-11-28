%tb_bootstrap_string_array = type { i32, i32, ptr, ptr }
@tb_rt_an = internal global i64 0
@tb_rt_as = internal global i64 0
@tb_rt_ap = internal global i64 0
@tb_rt_ag = internal global i64 0
@tb_rt_ah = internal global i64 0
@.fmt.rt.sc = private unnamed_addr constant [9 x i8] c"sc=%lld\0A\00"
@.fmt.rt.sb = private unnamed_addr constant [9 x i8] c"sb=%lld\0A\00"
@.fmt.rt.xc = private unnamed_addr constant [9 x i8] c"xc=%lld\0A\00"
@.fmt.rt.xb = private unnamed_addr constant [9 x i8] c"xb=%lld\0A\00"
@.fmt.rt.ic = private unnamed_addr constant [9 x i8] c"ic=%lld\0A\00"
@.fmt.rt.ib = private unnamed_addr constant [9 x i8] c"ib=%lld\0A\00"
@.fmt.rt.an = private unnamed_addr constant [9 x i8] c"an=%lld\0A\00"
@.fmt.rt.as = private unnamed_addr constant [9 x i8] c"as=%lld\0A\00"
@.fmt.rt.ap = private unnamed_addr constant [9 x i8] c"ap=%lld\0A\00"
@.fmt.rt.ag = private unnamed_addr constant [9 x i8] c"ag=%lld\0A\00"
@.fmt.rt.ah = private unnamed_addr constant [9 x i8] c"ah=%lld\0A\00"
define private ptr @tb_bootstrap_string_array_new(i32 %len) {
entry:
  %len.negative = icmp slt i32 %len, 0
  br i1 %len.negative, label %invalid.length, label %allocate.object
invalid.length:
  call void @abort()
  unreachable
allocate.object:
  %array = call ptr @malloc(i64 24)
  %array.null = icmp eq ptr %array, null
  br i1 %array.null, label %object.failed, label %allocate.data
object.failed:
  call void @abort()
  unreachable
allocate.data:
  %len64 = sext i32 %len to i64
  %has.items = icmp sgt i32 %len, 0
  %alloc.len64 = select i1 %has.items, i64 %len64, i64 1
  %an.old = atomicrmw add ptr @tb_rt_an, i64 1 seq_cst, align 8
  %as.old = atomicrmw add ptr @tb_rt_as, i64 %alloc.len64 seq_cst, align 8
  %bytes = mul i64 %alloc.len64, 8
  %data = call ptr @malloc(i64 %bytes)
  %data.null = icmp eq ptr %data, null
  br i1 %data.null, label %data.failed, label %allocate.owned
data.failed:
  call void @free(ptr %array)
  call void @abort()
  unreachable
allocate.owned:
  %owned = call ptr @malloc(i64 %alloc.len64)
  %owned.null = icmp eq ptr %owned, null
  br i1 %owned.null, label %owned.failed, label %initialize
owned.failed:
  call void @free(ptr %data)
  call void @free(ptr %array)
  call void @abort()
  unreachable
initialize:
  call void @llvm.memset.p0.i64(ptr %data, i8 0, i64 %bytes, i1 false)
  call void @llvm.memset.p0.i64(ptr %owned, i8 0, i64 %alloc.len64, i1 false)
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %cap.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  store i32 %len, ptr %len.ptr
  %cap32 = trunc i64 %alloc.len64 to i32
  store i32 %cap32, ptr %cap.ptr
  store ptr %data, ptr %data.ptr
  store ptr %owned, ptr %owned.ptr
  ret ptr %array
}
define private i32 @tb_bootstrap_string_array_sort_compare(ptr %left, ptr %right) {
entry:
  %left.value = load ptr, ptr %left, align 8
  %right.value = load ptr, ptr %right, align 8
  %order = call i32 @strcmp(ptr %left.value, ptr %right.value)
  ret i32 %order
}
declare i32 @memcmp(ptr, ptr, i64)
define private ptr @tb_bootstrap_string_array_sort_lexicographic(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %needs.sort = icmp ugt i32 %len, 1
  br i1 %needs.sort, label %check.flags, label %done
check.flags:
  %len64 = zext i32 %len to i64
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  ; Adjacent equal flags need no permutation when the pointers move.
  %second.flag = getelementptr inbounds i8, ptr %owned, i64 1
  %pairs = sub i64 %len64, 1
  %difference = call i32 @memcmp(ptr %owned, ptr %second.flag, i64 %pairs)
  %uniform = icmp eq i32 %difference, 0
  br i1 %uniform, label %sort.pointers, label %allocate.entries
sort.pointers:
  call void @qsort(ptr %data, i64 %len64, i64 8, ptr @tb_bootstrap_string_array_sort_compare)
  br label %done
allocate.entries:
  %bytes = mul i64 %len64, 16
  %entries = call ptr @malloc(i64 %bytes)
  %entries.null = icmp eq ptr %entries, null
  br i1 %entries.null, label %allocation.failed, label %copy.in.start
allocation.failed:
  call void @abort()
  unreachable
copy.in.start:
  br label %copy.in.cond
copy.in.cond:
  %in.index = phi i32 [ 0, %copy.in.start ], [ %in.next, %copy.in.body ]
  %in.done = icmp sge i32 %in.index, %len
  br i1 %in.done, label %sort.entries, label %copy.in.body
copy.in.body:
  %source.slot = getelementptr inbounds ptr, ptr %data, i32 %in.index
  %source.value = load ptr, ptr %source.slot, align 8
  %source.flag = getelementptr inbounds i8, ptr %owned, i32 %in.index
  %source.owned = load i8, ptr %source.flag, align 1
  %in.index64 = zext i32 %in.index to i64
  %entry.offset = mul i64 %in.index64, 16
  %entry.ptr = getelementptr inbounds i8, ptr %entries, i64 %entry.offset
  store ptr %source.value, ptr %entry.ptr, align 8
  %entry.flag = getelementptr inbounds i8, ptr %entry.ptr, i32 8
  store i8 %source.owned, ptr %entry.flag, align 1
  %in.next = add i32 %in.index, 1
  br label %copy.in.cond
sort.entries:
  call void @qsort(ptr %entries, i64 %len64, i64 16, ptr @tb_bootstrap_string_array_sort_compare)
  br label %copy.out.cond
copy.out.cond:
  %out.index = phi i32 [ 0, %sort.entries ], [ %out.next, %copy.out.body ]
  %out.done = icmp sge i32 %out.index, %len
  br i1 %out.done, label %release.entries, label %copy.out.body
copy.out.body:
  %out.index64 = zext i32 %out.index to i64
  %out.offset = mul i64 %out.index64, 16
  %entry.ptr.out = getelementptr inbounds i8, ptr %entries, i64 %out.offset
  %sorted.value = load ptr, ptr %entry.ptr.out, align 8
  %entry.flag.out = getelementptr inbounds i8, ptr %entry.ptr.out, i32 8
  %sorted.owned = load i8, ptr %entry.flag.out, align 1
  %target.slot = getelementptr inbounds ptr, ptr %data, i32 %out.index
  store ptr %sorted.value, ptr %target.slot, align 8
  %target.flag = getelementptr inbounds i8, ptr %owned, i32 %out.index
  store i8 %sorted.owned, ptr %target.flag, align 1
  %out.next = add i32 %out.index, 1
  br label %copy.out.cond
release.entries:
  call void @free(ptr %entries)
  br label %done
done:
  ret ptr %array
}
define private void @tb_bootstrap_string_array_set_owned(ptr %array, i32 %index, ptr %value, i1 %is_owned) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  store ptr %value, ptr %slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = zext i1 %is_owned to i8
  store i8 %owned.byte, ptr %owned.slot
  ret void
}
define private void @tb_bootstrap_string_array_release_slot(ptr %array, i32 %index) {
entry:
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %free.item, label %done
free.item:
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %item.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %item.value = load ptr, ptr %item.slot
  call void @tb_release(ptr %item.value)
  store ptr null, ptr %item.slot
  store i8 0, ptr %owned.slot
  br label %done
done:
  ret void
}
define private i32 @tb_bootstrap_string_array_length(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %read
null:
  ret i32 0
read:
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  ret i32 %len
}
define private void @tb_bootstrap_string_array_clear(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %start
start:
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %start], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %loop.done
loop.body:
  call void @tb_bootstrap_string_array_release_slot(ptr %array, i32 %index)
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %data.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  store ptr null, ptr %data.slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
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
define private void @tb_bootstrap_string_array_fill(ptr %array, ptr %value) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value.copy = call ptr @tb_retain(ptr %value)
  call void @tb_bootstrap_string_array_release_slot(ptr %array, i32 %index)
  call void @tb_bootstrap_string_array_set_owned(ptr %array, i32 %index, ptr %value.copy, i1 true)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret void
}
define private ptr @tb_bootstrap_string_array_get(ptr %array, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %value = load ptr, ptr %slot
  ret ptr %value
}
define private ptr @tb_bootstrap_string_array_last(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %is.empty = icmp sle i32 %len, 0
  br i1 %is.empty, label %empty, label %read
empty:
  call void @abort()
  unreachable
read:
  %last.index = sub i32 %len, 1
  %value = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %last.index)
  %result = call ptr @tb_bootstrap_string_copy(ptr %value)
  ret ptr %result
}
define private ptr @tb_bootstrap_string_array_slice(ptr %array, i64 %start, i64 %end) {
entry:
  %len32 = call i32 @tb_bootstrap_string_array_length(ptr %array)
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
  %result = call ptr @tb_bootstrap_string_array_new(i32 %slice.len32)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %index64 = sext i32 %index to i64
  %keep.loop = icmp slt i64 %index64, %slice.len64
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %source.index64 = add i64 %start.clamped, %index64
  %source.index32 = trunc i64 %source.index64 to i32
  %value = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %source.index32)
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %source.index32
  %owned.byte = load i8, ptr %owned.slot
  %value.owned = icmp ne i8 %owned.byte, 0
  br i1 %value.owned, label %copy.owned, label %copy.borrowed
copy.owned:
  %value.copy = call ptr @tb_retain(ptr %value)
  call void @tb_bootstrap_string_array_set_owned(ptr %result, i32 %index, ptr %value.copy, i1 true)
  br label %loop.step
copy.borrowed:
  call void @tb_bootstrap_string_array_set_owned(ptr %result, i32 %index, ptr %value, i1 false)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %result
}
define private i32 @tb_bootstrap_string_array_push(ptr %array, ptr %value, i1 %is_owned) {
entry:
  %ap.old = atomicrmw add ptr @tb_rt_ap, i64 1 seq_cst, align 8
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %at.limit = icmp eq i32 %len, 2147483647
  br i1 %at.limit, label %length.failed, label %check.capacity
length.failed:
  call void @abort()
  unreachable
check.capacity:
  %cap.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 1
  %cap = load i32, ptr %cap.ptr
  %next.len = add i32 %len, 1
  %has.capacity = icmp slt i32 %len, %cap
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data.old = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned.old = load ptr, ptr %owned.ptr
  br i1 %has.capacity, label %store.existing, label %grow
store.existing:
  %slot.existing = getelementptr inbounds ptr, ptr %data.old, i32 %len
  store ptr %value, ptr %slot.existing
  %owned.slot.existing = getelementptr inbounds i8, ptr %owned.old, i32 %len
  %owned.byte.existing = zext i1 %is_owned to i8
  store i8 %owned.byte.existing, ptr %owned.slot.existing
  store i32 %next.len, ptr %len.ptr
  ret i32 %next.len
grow:
  %cap64 = sext i32 %cap to i64
  %cap.twice64 = mul i64 %cap64, 2
  %cap.too.large = icmp sgt i64 %cap.twice64, 2147483647
  %cap.doubled64 = select i1 %cap.too.large, i64 2147483647, i64 %cap.twice64
  %cap.is.zero = icmp eq i32 %cap, 0
  %cap.base64 = select i1 %cap.is.zero, i64 1, i64 %cap.doubled64
  %next.len64 = sext i32 %next.len to i64
  %cap.big.enough = icmp sge i64 %cap.base64, %next.len64
  %new.cap64 = select i1 %cap.big.enough, i64 %cap.base64, i64 %next.len64
  %new.cap = trunc i64 %new.cap64 to i32
  %ag.old = atomicrmw add ptr @tb_rt_ag, i64 1 seq_cst, align 8
  %ah.old = atomicrmw add ptr @tb_rt_ah, i64 %new.cap64 seq_cst, align 8
  %data.bytes = mul i64 %new.cap64, 8
  %owned.bytes = mul i64 %new.cap64, 1
  %data.new = call ptr @malloc(i64 %data.bytes)
  %data.new.null = icmp eq ptr %data.new, null
  br i1 %data.new.null, label %data.growth.failed, label %allocate.owned.growth
data.growth.failed:
  call void @abort()
  unreachable
allocate.owned.growth:
  %owned.new = call ptr @malloc(i64 %owned.bytes)
  %owned.new.null = icmp eq ptr %owned.new, null
  br i1 %owned.new.null, label %owned.growth.failed, label %initialize.growth
owned.growth.failed:
  call void @free(ptr %data.new)
  call void @abort()
  unreachable
initialize.growth:
  call void @llvm.memset.p0.i64(ptr %data.new, i8 0, i64 %data.bytes, i1 false)
  call void @llvm.memset.p0.i64(ptr %owned.new, i8 0, i64 %owned.bytes, i1 false)
  %has.items = icmp sgt i32 %len, 0
  br i1 %has.items, label %copy.old, label %store.new
copy.old:
  %len64 = sext i32 %len to i64
  %old.data.bytes = mul i64 %len64, 8
  %old.owned.bytes = mul i64 %len64, 1
  call void @llvm.memcpy.p0.p0.i64(ptr %data.new, ptr %data.old, i64 %old.data.bytes, i1 false)
  call void @llvm.memcpy.p0.p0.i64(ptr %owned.new, ptr %owned.old, i64 %old.owned.bytes, i1 false)
  br label %store.new
store.new:
  %slot = getelementptr inbounds ptr, ptr %data.new, i32 %len
  store ptr %value, ptr %slot
  %owned.slot = getelementptr inbounds i8, ptr %owned.new, i32 %len
  %owned.byte = zext i1 %is_owned to i8
  store i8 %owned.byte, ptr %owned.slot
  call void @free(ptr %data.old)
  call void @free(ptr %owned.old)
  store i32 %new.cap, ptr %cap.ptr
  store ptr %data.new, ptr %data.ptr
  store ptr %owned.new, ptr %owned.ptr
  store i32 %next.len, ptr %len.ptr
  ret i32 %next.len
}
define private void @tb_bootstrap_string_array_insert(ptr %array, i64 %index, ptr %value, i1 %is_owned) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %len64 = sext i32 %len to i64
  %index.negative = icmp slt i64 %index, 0
  %index.nonnegative = select i1 %index.negative, i64 0, i64 %index
  %index.past.end = icmp sgt i64 %index.nonnegative, %len64
  %index.clamped = select i1 %index.past.end, i64 %len64, i64 %index.nonnegative
  %index32 = trunc i64 %index.clamped to i32
  %pushed = call i32 @tb_bootstrap_string_array_push(ptr %array, ptr %value, i1 %is_owned)
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %last.index = sub i32 %len, 1
  br label %shift.cond
shift.cond:
  %src.index = phi i32 [%last.index, %entry], [%next.src.index, %shift.step]
  %shift.continues = icmp sge i32 %src.index, %index32
  br i1 %shift.continues, label %shift.body, label %insert.value
shift.body:
  %src.slot = getelementptr inbounds ptr, ptr %data, i32 %src.index
  %src.value = load ptr, ptr %src.slot
  %dest.index = add i32 %src.index, 1
  %dest.slot = getelementptr inbounds ptr, ptr %data, i32 %dest.index
  store ptr %src.value, ptr %dest.slot
  %src.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %src.index
  %src.owned.byte = load i8, ptr %src.owned.slot
  %dest.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %dest.index
  store i8 %src.owned.byte, ptr %dest.owned.slot
  br label %shift.step
shift.step:
  %next.src.index = sub i32 %src.index, 1
  br label %shift.cond
insert.value:
  %insert.slot = getelementptr inbounds ptr, ptr %data, i32 %index32
  store ptr %value, ptr %insert.slot
  %insert.owned.byte = zext i1 %is_owned to i8
  %insert.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index32
  store i8 %insert.owned.byte, ptr %insert.owned.slot
  ret void
}
define private i1 @tb_bootstrap_string_array_contains(ptr %array, ptr %needle) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %index)
  %cmp = call i32 @strcmp(ptr %item, ptr %needle)
  %matches = icmp eq i32 %cmp, 0
  br i1 %matches, label %found, label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
found:
  ret i1 true
notfound:
  ret i1 false
}
define private i64 @tb_bootstrap_string_array_index_of(ptr %array, ptr %needle) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %index)
  %cmp = call i32 @strcmp(ptr %item, ptr %needle)
  %matches = icmp eq i32 %cmp, 0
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
define private i32 @tb_bootstrap_print_string_array(ptr %array) {
entry:
  %open = call i32 (ptr, ...) @printf(ptr @.fmt.str_array.open)
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %is.first = icmp eq i32 %index, 0
  br i1 %is.first, label %emit.value, label %emit.sep
emit.sep:
  %sep = call i32 (ptr, ...) @printf(ptr @.fmt.str_array.sep)
  br label %emit.value
emit.value:
  %value = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %index)
  %printed = call i32 (ptr, ...) @printf(ptr @.fmt.str_array.value, ptr %value)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  %close = call i32 (ptr, ...) @printf(ptr @.fmt.str_array.close)
  ret i32 0
}
declare ptr @strchr(ptr, i32)
define private ptr @tb_bootstrap_split_lines(ptr %src) {
entry:
  %length = call i64 @strlen(ptr %src)
  %empty = icmp eq i64 %length, 0
  br i1 %empty, label %empty.result, label %setup
empty.result:
  %empty.array = call ptr @tb_bootstrap_string_array_new(i32 0)
  ret ptr %empty.array
setup:
  %end = getelementptr inbounds i8, ptr %src, i64 %length
  %last = getelementptr inbounds i8, ptr %end, i64 -1
  %last.byte = load i8, ptr %last
  %has.tail = icmp ne i8 %last.byte, 10
  %tail.count = zext i1 %has.tail to i64
  br label %measure
measure:
  %offset = phi i64 [0, %setup], [%next.offset, %measure]
  %count = phi i64 [%tail.count, %setup], [%next.count, %measure]
  %current = getelementptr inbounds i8, ptr %src, i64 %offset
  %byte = load i8, ptr %current
  %is.lf = icmp eq i8 %byte, 10
  %increment = zext i1 %is.lf to i64
  %next.count = add i64 %count, %increment
  %next.offset = add i64 %offset, 1
  %measured = icmp eq i64 %next.offset, %length
  br i1 %measured, label %allocate, label %measure
allocate:
  %line.count = call i32 @tb_checked_split_count(i64 %next.count)
  %array = call ptr @tb_bootstrap_string_array_new(i32 %line.count)
  br label %fill
fill:
  %start = phi ptr [%src, %allocate], [%next.start, %advance]
  %index = phi i32 [0, %allocate], [%next.index, %advance]
  %lf = call ptr @strchr(ptr %start, i32 10)
  %is.tail = icmp eq ptr %lf, null
  %stop = select i1 %is.tail, ptr %end, ptr %lf
  %start.addr = ptrtoint ptr %start to i64
  %stop.addr = ptrtoint ptr %stop to i64
  %line.length = sub i64 %stop.addr, %start.addr
  %line = call ptr @tb_string_clone_len(ptr %start, i64 %line.length)
  call void @tb_bootstrap_string_array_set_owned(ptr %array, i32 %index, ptr %line, i1 true)
  %next.index = add i32 %index, 1
  %finished = icmp eq i32 %next.index, %line.count
  br i1 %finished, label %done, label %advance
advance:
  %next.start = getelementptr inbounds i8, ptr %lf, i64 1
  br label %fill
done:
  ret ptr %array
}
define private void @tb_bootstrap_dump_runtime_activity() {
entry:
  %sc = load atomic i64, ptr @tb_rt_sc seq_cst, align 8
  %sb = load atomic i64, ptr @tb_rt_sb seq_cst, align 8
  %xc = load atomic i64, ptr @tb_rt_xc seq_cst, align 8
  %xb = load atomic i64, ptr @tb_rt_xb seq_cst, align 8
  %ic = load atomic i64, ptr @tb_rt_ic seq_cst, align 8
  %ib = load atomic i64, ptr @tb_rt_ib seq_cst, align 8
  %an = load atomic i64, ptr @tb_rt_an seq_cst, align 8
  %as = load atomic i64, ptr @tb_rt_as seq_cst, align 8
  %ap = load atomic i64, ptr @tb_rt_ap seq_cst, align 8
  %ag = load atomic i64, ptr @tb_rt_ag seq_cst, align 8
  %ah = load atomic i64, ptr @tb_rt_ah seq_cst, align 8
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.sc, i64 %sc)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.sb, i64 %sb)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.xc, i64 %xc)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.xb, i64 %xb)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.ic, i64 %ic)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.ib, i64 %ib)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.an, i64 %an)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.as, i64 %as)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.ap, i64 %ap)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.ag, i64 %ag)
  call i32 (ptr, ...) @printf(ptr @.fmt.rt.ah, i64 %ah)
  ret void
}
define private ptr @tb_bootstrap_string_array_clone(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %copy
null:
  ret ptr null
copy:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %clone = call ptr @tb_bootstrap_string_array_new(i32 %len)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %copy], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %index)
  %is.item.null = icmp eq ptr %item, null
  br i1 %is.item.null, label %store.null, label %copy.item
copy.item:
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %copy.owned, label %copy.borrowed
copy.owned:
  %item.copy = call ptr @tb_retain(ptr %item)
  call void @tb_bootstrap_string_array_set_owned(ptr %clone, i32 %index, ptr %item.copy, i1 true)
  br label %loop.step
copy.borrowed:
  call void @tb_bootstrap_string_array_set_owned(ptr %clone, i32 %index, ptr %item, i1 false)
  br label %loop.step
store.null:
  call void @tb_bootstrap_string_array_set_owned(ptr %clone, i32 %index, ptr null, i1 false)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %clone
}
define private void @tb_bootstrap_string_array_free(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %free
free:
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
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
  call void @tb_release(ptr %item.value)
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
define private ptr @tb_bootstrap_string_array_pop(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %is.empty = icmp sle i32 %len, 0
  br i1 %is.empty, label %empty, label %pop
empty:
  %empty.value = call ptr @tb_string_new(i64 0)
  ret ptr %empty.value
pop:
  %last.index = sub i32 %len, 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %last.index
  %value = load ptr, ptr %slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %last.index
  %owned.byte = load i8, ptr %owned.slot
  %is.owned = icmp ne i8 %owned.byte, 0
  br i1 %is.owned, label %transfer, label %copy
transfer:
  br label %finish
copy:
  %copy.value = call ptr @tb_bootstrap_string_copy(ptr %value)
  br label %finish
finish:
  %result = phi ptr [ %value, %transfer ], [ %copy.value, %copy ]
  store ptr null, ptr %slot
  store i8 0, ptr %owned.slot
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  store i32 %last.index, ptr %len.ptr
  ret ptr %result
}
define private ptr @tb_bootstrap_string_array_remove_at(ptr %array, i64 %index) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %len64 = sext i32 %len to i64
  %index.nonnegative = icmp sge i64 %index, 0
  %index.in.range = icmp slt i64 %index, %len64
  %index.valid = and i1 %index.nonnegative, %index.in.range
  br i1 %index.valid, label %remove, label %invalid
invalid:
  %empty.value = call ptr @tb_string_new(i64 0)
  ret ptr %empty.value
remove:
  %index32 = trunc i64 %index to i32
  %data.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %removed.slot = getelementptr inbounds ptr, ptr %data, i32 %index32
  %removed.value = load ptr, ptr %removed.slot
  %removed.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index32
  %removed.owned.byte = load i8, ptr %removed.owned.slot
  %removed.is.owned = icmp ne i8 %removed.owned.byte, 0
  br i1 %removed.is.owned, label %transfer, label %copy
transfer:
  br label %selected
copy:
  %copy.value = call ptr @tb_bootstrap_string_copy(ptr %removed.value)
  br label %selected
selected:
  %result = phi ptr [ %removed.value, %transfer ], [ %copy.value, %copy ]
  %last.index = sub i32 %len, 1
  br label %shift.cond
shift.cond:
  %dest.index = phi i32 [ %index32, %selected ], [ %next.dest.index, %shift.step ]
  %shift.continues = icmp slt i32 %dest.index, %last.index
  br i1 %shift.continues, label %shift.body, label %shift.done
shift.body:
  %src.index = add i32 %dest.index, 1
  %src.slot = getelementptr inbounds ptr, ptr %data, i32 %src.index
  %src.value = load ptr, ptr %src.slot
  %dst.slot = getelementptr inbounds ptr, ptr %data, i32 %dest.index
  store ptr %src.value, ptr %dst.slot
  %src.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %src.index
  %src.owned.byte = load i8, ptr %src.owned.slot
  %dst.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %dest.index
  store i8 %src.owned.byte, ptr %dst.owned.slot
  br label %shift.step
shift.step:
  %next.dest.index = add i32 %dest.index, 1
  br label %shift.cond
shift.done:
  %last.slot = getelementptr inbounds ptr, ptr %data, i32 %last.index
  store ptr null, ptr %last.slot
  %last.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %last.index
  store i8 0, ptr %last.owned.slot
  store i32 %last.index, ptr %len.ptr
  ret ptr %result
}
define private i32 @tb_checked_split_count(i64 %count) {
entry:
  %too.large = icmp ugt i64 %count, 2147483647
  br i1 %too.large, label %invalid, label %valid
invalid:
  call void @abort()
  unreachable
valid:
  %count32 = trunc i64 %count to i32
  ret i32 %count32
}
define private ptr @tb_bootstrap_split_chars(ptr %src) {
entry:
  %len64 = call i64 @strlen(ptr %src)
  %len32 = call i32 @tb_checked_split_count(i64 %len64)
  %array = call ptr @tb_bootstrap_string_array_new(i32 %len32)
  br label %loop.cond
loop.cond:
  %index = phi i64 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i64 %index, %len64
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  ; Read from the cached-length loop directly; calling string_char_at here
  ; would recompute strlen for every character of a borrowed string.
  %char.ptr = getelementptr inbounds i8, ptr %src, i64 %index
  %char = load i8, ptr %char.ptr
  %item = call ptr @tb_bootstrap_cached_char(i8 %char)
  %index32 = trunc i64 %index to i32
  call void @tb_bootstrap_string_array_set_owned(ptr %array, i32 %index32, ptr %item, i1 true)
  br label %loop.step
loop.step:
  %next.index = add i64 %index, 1
  br label %loop.cond
done:
  ret ptr %array
}
define private ptr @tb_bootstrap_join_strings(ptr %array, ptr %delimiter) {
  ; Measure the final size and copy each input once, avoiding growing-prefix copies.
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %array)
  %needs.delimiter = icmp sgt i32 %len, 1
  br i1 %needs.delimiter, label %measure.delimiter.len, label %measure.start
measure.delimiter.len:
  %delimiter.len.found = call i64 @strlen(ptr %delimiter)
  br label %measure.start
measure.start:
  %delimiter.len = phi i64 [0, %entry], [%delimiter.len.found, %measure.delimiter.len]
  br label %measure.cond
measure.cond:
  %measure.index = phi i32 [0, %measure.start], [%measure.next.index, %measure.step]
  %measure.total = phi i64 [0, %measure.start], [%measure.next.total, %measure.step]
  %measure.keep.loop = icmp slt i32 %measure.index, %len
  br i1 %measure.keep.loop, label %measure.body, label %measure.done
measure.body:
  %measure.item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %measure.index)
  %measure.item.len = call i64 @strlen(ptr %measure.item)
  %measure.has.delimiter = icmp sgt i32 %measure.index, 0
  %measure.delimiter.add = select i1 %measure.has.delimiter, i64 %delimiter.len, i64 0
  %measure.with.delimiter = add i64 %measure.total, %measure.delimiter.add
  %measure.delimiter.overflow = icmp ult i64 %measure.with.delimiter, %measure.total
  %measure.delimiter.too.large = icmp ugt i64 %measure.with.delimiter, 9223372036854775782
  %measure.delimiter.invalid = or i1 %measure.delimiter.overflow, %measure.delimiter.too.large
  br i1 %measure.delimiter.invalid, label %invalid, label %measure.item.length
measure.item.length:
  %measure.next.total = add i64 %measure.with.delimiter, %measure.item.len
  %measure.item.overflow = icmp ult i64 %measure.next.total, %measure.with.delimiter
  %measure.item.too.large = icmp ugt i64 %measure.next.total, 9223372036854775782
  %measure.item.invalid = or i1 %measure.item.overflow, %measure.item.too.large
  br i1 %measure.item.invalid, label %invalid, label %measure.step
measure.step:
  %measure.next.index = add i32 %measure.index, 1
  br label %measure.cond
measure.done:
  %result = call ptr @tb_string_new(i64 %measure.total)
  br label %copy.cond
copy.cond:
  %copy.index = phi i32 [0, %measure.done], [%copy.next.index, %copy.step]
  %copy.offset = phi i64 [0, %measure.done], [%copy.after.item, %copy.step]
  %copy.keep.loop = icmp slt i32 %copy.index, %len
  br i1 %copy.keep.loop, label %copy.body, label %done
copy.body:
  %copy.item = call ptr @tb_bootstrap_string_array_get(ptr %array, i32 %copy.index)
  %copy.item.len = call i64 @strlen(ptr %copy.item)
  %copy.has.delimiter = icmp sgt i32 %copy.index, 0
  br i1 %copy.has.delimiter, label %copy.delimiter, label %copy.no.delimiter
copy.delimiter:
  %copy.delimiter.dest = getelementptr inbounds i8, ptr %result, i64 %copy.offset
  call void @llvm.memcpy.p0.p0.i64(ptr %copy.delimiter.dest, ptr %delimiter, i64 %delimiter.len, i1 false)
  %copy.after.delimiter = add i64 %copy.offset, %delimiter.len
  br label %copy.item.body
copy.no.delimiter:
  br label %copy.item.body
copy.item.body:
  %copy.item.offset = phi i64 [%copy.after.delimiter, %copy.delimiter], [%copy.offset, %copy.no.delimiter]
  %copy.item.dest = getelementptr inbounds i8, ptr %result, i64 %copy.item.offset
  call void @llvm.memcpy.p0.p0.i64(ptr %copy.item.dest, ptr %copy.item, i64 %copy.item.len, i1 false)
  %copy.after.item = add i64 %copy.item.offset, %copy.item.len
  br label %copy.step
copy.step:
  %copy.next.index = add i32 %copy.index, 1
  br label %copy.cond
invalid:
  call void @abort()
  unreachable
done:
  ret ptr %result
}
