%tb_bootstrap_int_set = type { i32, i32, ptr, i32, ptr, ptr }

define private i64 @tb_bootstrap_int_set_hash(i64 %value) {
entry:
  %mix1.shift = lshr i64 %value, 33
  %mix1 = xor i64 %value, %mix1.shift
  %mix2 = mul i64 %mix1, -49064778989728563
  %mix2.shift = lshr i64 %mix2, 33
  %mix3 = xor i64 %mix2, %mix2.shift
  %mix4 = mul i64 %mix3, -4265267296055464877
  %mix4.shift = lshr i64 %mix4, 33
  %hash.raw = xor i64 %mix4, %mix4.shift
  %is.zero = icmp eq i64 %hash.raw, 0
  %hash = select i1 %is.zero, i64 1, i64 %hash.raw
  ret i64 %hash
}

define private ptr @tb_bootstrap_int_set_new() {
entry:
  %set = call ptr @tb_int_set_with_capacity(i32 0)
  ret ptr %set
}

define private ptr @tb_int_set_with_capacity(i32 %count) {
entry:
  %negative = icmp slt i32 %count, 0
  br i1 %negative, label %fail, label %allocate
fail:
  call void @abort()
  unreachable
allocate:
  ; The index needs strictly more than twice the live count. Its capacity
  ; is unsigned, so even INT32_MAX entries fit with one spare slot.
  %small = icmp ult i32 %count, 4
  %cap = select i1 %small, i32 4, i32 %count
  %count64 = zext i32 %count to i64
  %twice = mul i64 %count64, 2
  %required = add i64 %twice, 1
  %index.cap64 = select i1 %small, i64 8, i64 %required
  %index.cap = trunc i64 %index.cap64 to i32
  %cap64 = zext i32 %cap to i64
  %data.bytes = mul i64 %cap64, 8
  %index.bytes = mul i64 %index.cap64, 8
  %set = call ptr @tb_checked_alloc(i64 40)
  %data = call ptr @tb_checked_alloc(i64 %data.bytes)
  %hashes = call ptr @tb_checked_alloc(i64 %index.bytes)
  %index.values = call ptr @tb_checked_alloc(i64 %index.bytes)
  call void @llvm.memset.p0.i64(ptr %hashes, i8 0, i64 %index.bytes, i1 false)
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 0
  %cap.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 2
  %index.cap.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 3
  %hashes.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 4
  %index.values.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 5
  store i32 0, ptr %len.ptr
  store i32 %cap, ptr %cap.ptr
  store ptr %data, ptr %data.ptr
  store i32 %index.cap, ptr %index.cap.ptr
  store ptr %hashes, ptr %hashes.ptr
  store ptr %index.values, ptr %index.values.ptr
  ret ptr %set
}

define private i32 @tb_bootstrap_int_set_length(ptr %set) {
entry:
  %is.null = icmp eq ptr %set, null
  br i1 %is.null, label %null, label %read
null:
  ret i32 0
read:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  ret i32 %len
}

define private ptr @tb_bootstrap_int_set_to_array(ptr %set) {
entry:
  %len = call i32 @tb_bootstrap_int_set_length(ptr %set)
  %array = call ptr @tb_bootstrap_int_array_new(i32 %len)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %done, label %copy
copy:
  %src.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 2
  %src = load ptr, ptr %src.ptr
  %dst.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %dst = load ptr, ptr %dst.ptr
  %count = zext i32 %len to i64
  %bytes = mul i64 %count, 8
  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %src, i64 %bytes, i1 false)
  br label %done
done:
  ret ptr %array
}

define private i64 @tb_bootstrap_int_set_get(ptr %set, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i32 %index
  %value = load i64, ptr %slot
  ret i64 %value
}

define private i64 @tb_bootstrap_int_set_find_slot(ptr %set, i64 %hash, i64 %value) {
entry:
  %index.cap.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 3
  %hashes.ptr.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 4
  %index.values.ptr.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 5
  %index.cap32 = load i32, ptr %index.cap.ptr
  %index.cap = zext i32 %index.cap32 to i64
  %hashes = load ptr, ptr %hashes.ptr.ptr
  %index.values = load ptr, ptr %index.values.ptr.ptr
  %start = urem i64 %hash, %index.cap
  br label %loop
loop:
  %index = phi i64 [%start, %entry], [%next.index, %next]
  %hash.slot = getelementptr inbounds i64, ptr %hashes, i64 %index
  %current.hash = load i64, ptr %hash.slot
  %is.empty = icmp eq i64 %current.hash, 0
  br i1 %is.empty, label %found, label %check.hash
check.hash:
  %same.hash = icmp eq i64 %current.hash, %hash
  br i1 %same.hash, label %check.value, label %next
check.value:
  %value.slot = getelementptr inbounds i64, ptr %index.values, i64 %index
  %current.value = load i64, ptr %value.slot
  %is.match = icmp eq i64 %current.value, %value
  br i1 %is.match, label %found, label %next
next:
  %index.plus = add i64 %index, 1
  %next.index = urem i64 %index.plus, %index.cap
  br label %loop
found:
  ret i64 %index
}

define private void @tb_bootstrap_int_set_insert_index(ptr %set, i64 %hash, i64 %value) {
entry:
  %hashes.ptr.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 4
  %index.values.ptr.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 5
  %slot.index = call i64 @tb_bootstrap_int_set_find_slot(ptr %set, i64 %hash, i64 %value)
  %hashes = load ptr, ptr %hashes.ptr.ptr
  %index.values = load ptr, ptr %index.values.ptr.ptr
  %hash.slot = getelementptr inbounds i64, ptr %hashes, i64 %slot.index
  %value.slot = getelementptr inbounds i64, ptr %index.values, i64 %slot.index
  store i64 %hash, ptr %hash.slot
  store i64 %value, ptr %value.slot
  ret void
}

declare i32 @llvm.sadd.sat.i32(i32, i32)
declare i32 @llvm.uadd.sat.i32(i32, i32)

define private void @tb_bootstrap_int_set_reserve_for_add(ptr %set) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 0
  %cap.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 2
  %index.cap.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 3
  %hashes.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 4
  %index.values.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 5
  %len = load i32, ptr %len.ptr
  %cap = load i32, ptr %cap.ptr
  %data = load ptr, ptr %data.ptr
  %index.cap = load i32, ptr %index.cap.ptr
  %at.limit = icmp eq i32 %len, 2147483647
  br i1 %at.limit, label %length.failed, label %check.capacity
length.failed:
  call void @abort()
  unreachable
check.capacity:
  ; Twice a valid length fits in an unsigned i32, as does the hash capacity.
  %next.len = add i32 %len, 1
  %next.used.twice = mul i32 %next.len, 2
  %has.index.capacity = icmp ult i32 %next.used.twice, %index.cap
  %has.data.capacity = icmp slt i32 %len, %cap
  br i1 %has.data.capacity, label %check.index, label %grow.data
grow.data:
  %new.cap = call i32 @llvm.sadd.sat.i32(i32 %cap, i32 %cap)
  %new.cap64 = zext i32 %new.cap to i64
  %new.data.bytes = mul i64 %new.cap64, 8
  %new.data = call ptr @realloc(ptr %data, i64 %new.data.bytes)
  %data.failed = icmp eq ptr %new.data, null
  br i1 %data.failed, label %allocation.failed, label %store.data
allocation.failed:
  call void @abort()
  unreachable
store.data:
  store ptr %new.data, ptr %data.ptr
  store i32 %new.cap, ptr %cap.ptr
  br label %check.index
check.index:
  br i1 %has.index.capacity, label %done, label %grow.index
grow.index:
  %new.index.cap = call i32 @llvm.uadd.sat.i32(i32 %index.cap, i32 %index.cap)
  %new.index.cap64 = zext i32 %new.index.cap to i64
  %new.index.bytes = mul i64 %new.index.cap64, 8
  %old.hashes = load ptr, ptr %hashes.ptr
  %old.index.values = load ptr, ptr %index.values.ptr
  %new.hashes = call ptr @tb_checked_alloc(i64 %new.index.bytes)
  %new.index.values = call ptr @tb_checked_alloc(i64 %new.index.bytes)
  call void @llvm.memset.p0.i64(ptr %new.hashes, i8 0, i64 %new.index.bytes, i1 false)
  store i32 %new.index.cap, ptr %index.cap.ptr
  store ptr %new.hashes, ptr %hashes.ptr
  store ptr %new.index.values, ptr %index.values.ptr
  %elements = load ptr, ptr %data.ptr
  br label %rehash.loop
rehash.loop:
  %rehash.index = phi i32 [0, %grow.index], [%rehash.next.index, %rehash.body]
  %rehash.more = icmp slt i32 %rehash.index, %len
  br i1 %rehash.more, label %rehash.body, label %grow.done
rehash.body:
  %value.slot = getelementptr inbounds i64, ptr %elements, i32 %rehash.index
  %value = load i64, ptr %value.slot
  %hash = call i64 @tb_bootstrap_int_set_hash(i64 %value)
  call void @tb_bootstrap_int_set_insert_index(ptr %set, i64 %hash, i64 %value)
  %rehash.next.index = add i32 %rehash.index, 1
  br label %rehash.loop
grow.done:
  call void @free(ptr %old.hashes)
  call void @free(ptr %old.index.values)
  ret void
done:
  ret void
}

define private i1 @tb_bootstrap_int_set_contains(ptr %set, i64 %value) {
entry:
  %hashes.ptr.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 4
  %hash = call i64 @tb_bootstrap_int_set_hash(i64 %value)
  %slot.index = call i64 @tb_bootstrap_int_set_find_slot(ptr %set, i64 %hash, i64 %value)
  %hashes = load ptr, ptr %hashes.ptr.ptr
  %hash.slot = getelementptr inbounds i64, ptr %hashes, i64 %slot.index
  %current.hash = load i64, ptr %hash.slot
  %present = icmp ne i64 %current.hash, 0
  ret i1 %present
}

define private i32 @tb_bootstrap_int_set_add(ptr %set, i64 %value) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 0
  %present = call i1 @tb_bootstrap_int_set_contains(ptr %set, i64 %value)
  br i1 %present, label %done, label %insert
insert:
  call void @tb_int_set_insert_unique(ptr %set, i64 %value)
  br label %done
done:
  %result.len = load i32, ptr %len.ptr
  ret i32 %result.len
}

define private void @tb_int_set_insert_unique(ptr %set, i64 %value) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 0
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 2
  call void @tb_bootstrap_int_set_reserve_for_add(ptr %set)
  %hash = call i64 @tb_bootstrap_int_set_hash(i64 %value)
  call void @tb_bootstrap_int_set_insert_index(ptr %set, i64 %hash, i64 %value)
  %len = load i32, ptr %len.ptr
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i32 %len
  store i64 %value, ptr %slot
  %next.len = add i32 %len, 1
  store i32 %next.len, ptr %len.ptr
  ret void
}

define private i1 @tb_bootstrap_int_set_remove(ptr %set, i64 %value) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 0
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 2
  %index.cap.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 3
  %hashes.ptr.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 4
  %hashes = load ptr, ptr %hashes.ptr.ptr
  %hash = call i64 @tb_bootstrap_int_set_hash(i64 %value)
  %slot = call i64 @tb_bootstrap_int_set_find_slot(ptr %set, i64 %hash, i64 %value)
  %hash.slot = getelementptr inbounds i64, ptr %hashes, i64 %slot
  %stored.hash = load i64, ptr %hash.slot
  %present = icmp ne i64 %stored.hash, 0
  br i1 %present, label %find.data, label %absent
find.data:
  %len = load i32, ptr %len.ptr
  %data = load ptr, ptr %data.ptr
  br label %find.loop
find.loop:
  %find.index = phi i32 [0, %find.data], [%find.next, %find.next.block]
  %find.slot = getelementptr inbounds i64, ptr %data, i32 %find.index
  %find.value = load i64, ptr %find.slot
  %found = icmp eq i64 %find.value, %value
  br i1 %found, label %shift.start, label %find.next.block
find.next.block:
  %find.next = add i32 %find.index, 1
  br label %find.loop
shift.start:
  %next.len = sub i32 %len, 1
  %tail = sub i32 %next.len, %find.index
  %tail64 = zext i32 %tail to i64
  %bytes = mul i64 %tail64, 8
  %source = getelementptr inbounds i64, ptr %find.slot, i64 1
  call void @llvm.memmove.p0.p0.i64(ptr %find.slot, ptr %source, i64 %bytes, i1 false)
  %last.slot = getelementptr inbounds i64, ptr %data, i32 %next.len
  store i64 0, ptr %last.slot
  store i32 %next.len, ptr %len.ptr
  %index.cap = load i32, ptr %index.cap.ptr
  %capacity = zext i32 %index.cap to i64
  %values.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 5
  %values = load ptr, ptr %values.ptr
  br label %scan
scan:
  %hole = phi i64 [%slot, %shift.start], [%next.hole, %advance]
  %previous = phi i64 [%slot, %shift.start], [%current, %advance]
  %next = add i64 %previous, 1
  %at.end = icmp eq i64 %next, %capacity
  %current = select i1 %at.end, i64 0, i64 %next
  %current.hash.slot = getelementptr inbounds i64, ptr %hashes, i64 %current
  %current.hash = load i64, ptr %current.hash.slot
  %empty = icmp eq i64 %current.hash, 0
  br i1 %empty, label %removed, label %check.path
check.path:
  ; In circular order from home, move the entry if the hole precedes it.
  %home = urem i64 %current.hash, %capacity
  %hole.offset = sub i64 %hole, %home
  %current.offset = sub i64 %current, %home
  %crosses.hole = icmp ult i64 %hole.offset, %current.offset
  br i1 %crosses.hole, label %move, label %advance
move:
  %dest.hash = getelementptr inbounds i64, ptr %hashes, i64 %hole
  store i64 %current.hash, ptr %dest.hash
  %source.value = getelementptr inbounds i64, ptr %values, i64 %current
  %item = load i64, ptr %source.value
  %dest.value = getelementptr inbounds i64, ptr %values, i64 %hole
  store i64 %item, ptr %dest.value
  br label %advance
advance:
  %next.hole = phi i64 [%hole, %check.path], [%current, %move]
  br label %scan
removed:
  %final.hole = getelementptr inbounds i64, ptr %hashes, i64 %hole
  store i64 0, ptr %final.hole
  ret i1 true
absent:
  ret i1 false
}

define private ptr @tb_bootstrap_int_set_union(ptr %left, ptr %right) {
entry:
  ; Even with complete overlap the union needs room for the larger input.
  %len = call i32 @tb_bootstrap_int_set_length(ptr %right)
  %result = call ptr @tb_int_set_copy_with_min_capacity(ptr %left, i32 %len)
  %same = icmp eq ptr %left, %right
  br i1 %same, label %done, label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %item = call i64 @tb_bootstrap_int_set_get(ptr %right, i32 %index)
  %ignored = call i32 @tb_bootstrap_int_set_add(ptr %result, i64 %item)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %result
}

define private ptr @tb_bootstrap_int_set_intersection(ptr %left, ptr %right) {
entry:
  %result = call ptr @tb_int_set_filter(ptr %left, ptr %right, i1 true)
  ret ptr %result
}

define private ptr @tb_bootstrap_int_set_difference(ptr %left, ptr %right) {
entry:
  %result = call ptr @tb_int_set_filter(ptr %left, ptr %right, i1 false)
  ret ptr %result
}

define private ptr @tb_int_set_filter(ptr %left, ptr %right, i1 %keep.present) {
entry:
  %left.len = call i32 @tb_bootstrap_int_set_length(ptr %left)
  %right.len = call i32 @tb_bootstrap_int_set_length(ptr %right)
  %same = icmp eq ptr %left, %right
  %empty = icmp eq i32 %right.len, 0
  %known = or i1 %same, %empty
  br i1 %known, label %shortcut, label %prepare
shortcut:
  %keep.all = icmp eq i1 %same, %keep.present
  br i1 %keep.all, label %copy, label %none
copy:
  %all = call ptr @tb_int_set_copy_with_min_capacity(ptr %left, i32 0)
  ret ptr %all
none:
  %nothing = call ptr @tb_bootstrap_int_set_new()
  ret ptr %nothing
prepare:
  ; Difference loses at most right.len elements. Intersection may be empty.
  %delta = sub i32 %left.len, %right.len
  %positive = icmp sgt i32 %delta, 0
  %minimum = select i1 %positive, i32 %delta, i32 0
  %capacity = select i1 %keep.present, i32 0, i32 %minimum
  %result = call ptr @tb_int_set_with_capacity(i32 %capacity)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %prepare], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %left.len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %item = call i64 @tb_bootstrap_int_set_get(ptr %left, i32 %index)
  %present = call i1 @tb_bootstrap_int_set_contains(ptr %right, i64 %item)
  %keep = icmp eq i1 %present, %keep.present
  br i1 %keep, label %add.item, label %loop.step
add.item:
  call void @tb_int_set_insert_unique(ptr %result, i64 %item)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %result
}

define private ptr @tb_bootstrap_to_set_int_array(ptr %array) {
entry:
  %result = call ptr @tb_bootstrap_int_set_new()
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %item = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index)
  %ignored = call i32 @tb_bootstrap_int_set_add(ptr %result, i64 %item)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret ptr %result
}

define private ptr @tb_bootstrap_int_set_clone(ptr %set) {
entry:
  %is.null = icmp eq ptr %set, null
  br i1 %is.null, label %null, label %copy
null:
  ret ptr null
copy:
  %clone = call ptr @tb_int_set_copy_with_min_capacity(ptr %set, i32 0)
  ret ptr %clone
}

define private ptr @tb_int_set_copy_with_min_capacity(ptr %set, i32 %minimum) {
copy:
  %len = call i32 @tb_bootstrap_int_set_length(ptr %set)
  %larger = icmp sgt i32 %minimum, %len
  %capacity = select i1 %larger, i32 %minimum, i32 %len
  %clone = call ptr @tb_int_set_with_capacity(i32 %capacity)
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %clone, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %copy], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = call i64 @tb_bootstrap_int_set_get(ptr %set, i32 %index)
  ; Source entries are already unique and in insertion order.
  %slot = getelementptr inbounds i64, ptr %data, i32 %index
  store i64 %value, ptr %slot
  %hash = call i64 @tb_bootstrap_int_set_hash(i64 %value)
  call void @tb_bootstrap_int_set_insert_index(ptr %clone, i64 %hash, i64 %value)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  store i32 %len, ptr %clone
  ret ptr %clone
}

define private void @tb_bootstrap_int_set_free(ptr %set) {
entry:
  %is.null = icmp eq ptr %set, null
  br i1 %is.null, label %done, label %free
free:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 2
  %hashes.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 4
  %index.values.ptr = getelementptr inbounds %tb_bootstrap_int_set, ptr %set, i32 0, i32 5
  %data = load ptr, ptr %data.ptr
  %hashes = load ptr, ptr %hashes.ptr
  %index.values = load ptr, ptr %index.values.ptr
  call void @free(ptr %data)
  call void @free(ptr %hashes)
  call void @free(ptr %index.values)
  call void @free(ptr %set)
  br label %done
done:
  ret void
}

@.fmt.set.int = private unnamed_addr constant [5 x i8] c"%lld\00"
define private i32 @tb_bootstrap_print_int_set(ptr %set) {
entry:
  %open = call i32 @putchar(i32 123)
  %len = call i32 @tb_bootstrap_int_set_length(ptr %set)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %is.first = icmp eq i32 %index, 0
  br i1 %is.first, label %emit.value, label %emit.sep
emit.sep:
  %comma = call i32 @putchar(i32 44)
  %space = call i32 @putchar(i32 32)
  br label %emit.value
emit.value:
  %value = call i64 @tb_bootstrap_int_set_get(ptr %set, i32 %index)
  %print = call i32 (ptr, ...) @printf(ptr @.fmt.set.int, i64 %value)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  %close = call i32 @putchar(i32 125)
  %nl = call i32 @putchar(i32 10)
  ret i32 0
}

define private ptr @tb_int_set_copy_or_empty(ptr %set) {
entry:
  %missing = icmp eq ptr %set, null
  br i1 %missing, label %empty, label %copy
empty:
  %fresh = call ptr @tb_bootstrap_int_set_new()
  ret ptr %fresh
copy:
  %snapshot = call ptr @tb_bootstrap_int_set_clone(ptr %set)
  ret ptr %snapshot
}
