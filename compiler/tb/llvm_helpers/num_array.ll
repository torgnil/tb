; Packed decimal arrays use the int array header and 16 bytes per value.
define private ptr @tb_bootstrap_num_array_new(i32 %len) {
  %array = call ptr @tb_packed_array_new(i32 %len, i64 16)
  ret ptr %array
}

define private i32 @tb_bootstrap_num_array_length(ptr %array) {
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  ret i32 %len
}

define private ptr @tb_bootstrap_num_array_clone(ptr %array) {
  %copy = call ptr @tb_packed_array_slice(ptr %array, i64 0, i64 2147483647, i64 16)
  ret ptr %copy
}

define private ptr @tb_bootstrap_num_array_slice(ptr %array, i64 %start, i64 %end) {
  %copy = call ptr @tb_packed_array_slice(ptr %array, i64 %start, i64 %end, i64 16)
  ret ptr %copy
}

define private i64 @tb_heap_read_num(ptr %source, i32 %i) {
  %value = call %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %source, i32 %i)
  %box = call ptr @malloc(i64 16)
  %missing = icmp eq ptr %box, null
  br i1 %missing, label %fail, label %store
fail:
  call void @abort()
  unreachable
store:
  store %tb_bootstrap_num %value, ptr %box
  %bits = ptrtoint ptr %box to i64
  ret i64 %bits
}

define private i32 @tb_bootstrap_cmp_num_asc(ptr %left, ptr %right) {
  %a = load %tb_bootstrap_num, ptr %left
  %b = load %tb_bootstrap_num, ptr %right
  %order = call i64 @tb_bootstrap_num_cmp(%tb_bootstrap_num %a, %tb_bootstrap_num %b)
  %result = trunc i64 %order to i32
  ret i32 %result
}

define private %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %array, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds %tb_bootstrap_num, ptr %data, i32 %index
  %value = load %tb_bootstrap_num, ptr %slot
  ret %tb_bootstrap_num %value
}

define private void @tb_bootstrap_num_array_set(ptr %array, i32 %index, %tb_bootstrap_num %value) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds %tb_bootstrap_num, ptr %data, i32 %index
  store %tb_bootstrap_num %value, ptr %slot
  ret void
}

define private %tb_bootstrap_num @tb_bootstrap_num_array_last(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %empty.abort, label %nonempty
empty.abort:
  call void @abort()
  unreachable
nonempty:
  %last.index = sub i32 %len, 1
  %value = call %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %array, i32 %last.index)
  ret %tb_bootstrap_num %value
}

define private i64 @tb_bootstrap_num_array_index_of(ptr %array, %tb_bootstrap_num %needle) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %array, i32 %index)
  %order = call i64 @tb_bootstrap_num_cmp(%tb_bootstrap_num %item, %tb_bootstrap_num %needle)
  %matches = icmp eq i64 %order, 0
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

define private void @tb_bootstrap_num_array_fill(ptr %array, %tb_bootstrap_num %value) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [ 0, %entry ], [ %next.index, %loop.body ]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  call void @tb_bootstrap_num_array_set(ptr %array, i32 %index, %tb_bootstrap_num %value)
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret void
}

define private ptr @tb_bootstrap_num_array_sort_by(ptr %array, ptr %cmp) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %array)
  %has.pair = icmp sgt i32 %len, 1
  br i1 %has.pair, label %sort, label %done
sort:
  %len64 = sext i32 %len to i64
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  call void @qsort(ptr %data, i64 %len64, i64 16, ptr %cmp)
  br label %done
done:
  ret ptr %array
}

define private ptr @tb_bootstrap_num_array_reverse(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %array)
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
  %left.ptr = getelementptr inbounds %tb_bootstrap_num, ptr %data, i32 %left
  %right.ptr = getelementptr inbounds %tb_bootstrap_num, ptr %data, i32 %right
  %left.value = load %tb_bootstrap_num, ptr %left.ptr
  %right.value = load %tb_bootstrap_num, ptr %right.ptr
  store %tb_bootstrap_num %right.value, ptr %left.ptr
  store %tb_bootstrap_num %left.value, ptr %right.ptr
  %left.next = add i32 %left, 1
  %right.next = sub i32 %right, 1
  br label %loop
done:
  ret ptr %array
}

define private i32 @tb_bootstrap_num_array_push(ptr %array, %tb_bootstrap_num %value) {
entry:
  %slot = call ptr @tb_packed_array_append_slots(ptr %array, i32 1, i64 16)
  store %tb_bootstrap_num %value, ptr %slot
  %next.len = load i32, ptr %array
  ret i32 %next.len
}

define private i32 @tb_bootstrap_num_array_insert(ptr %array, i64 %index, %tb_bootstrap_num %value) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %len64 = sext i32 %len to i64
  %index.low = icmp slt i64 %index, 0
  %index.nonneg = select i1 %index.low, i64 0, i64 %index
  %index.high = icmp sgt i64 %index.nonneg, %len64
  %index.clamped64 = select i1 %index.high, i64 %len64, i64 %index.nonneg
  %new.len = call i32 @tb_bootstrap_num_array_push(ptr %array, %tb_bootstrap_num zeroinitializer)
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds %tb_bootstrap_num, ptr %data, i64 %index.clamped64
  %next = getelementptr inbounds %tb_bootstrap_num, ptr %slot, i64 1
  %tail = sub i64 %len64, %index.clamped64
  %bytes = mul i64 %tail, 16
  call void @llvm.memmove.p0.p0.i64(ptr %next, ptr %slot, i64 %bytes, i1 false)
  store %tb_bootstrap_num %value, ptr %slot
  ret i32 %new.len
}

define private %tb_bootstrap_num @tb_bootstrap_num_array_pop(ptr %array) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %is.empty = icmp eq i32 %len, 0
  br i1 %is.empty, label %empty, label %pop
empty:
  ret %tb_bootstrap_num zeroinitializer
pop:
  %last.index = sub i32 %len, 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds %tb_bootstrap_num, ptr %data, i32 %last.index
  %value = load %tb_bootstrap_num, ptr %slot
  store i32 %last.index, ptr %len.ptr
  ret %tb_bootstrap_num %value
}

define private %tb_bootstrap_num @tb_bootstrap_num_array_remove_at(ptr %array, i64 %index) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %len64 = sext i32 %len to i64
  %index.low = icmp slt i64 %index, 0
  %index.high = icmp sge i64 %index, %len64
  %bad.index = or i1 %index.low, %index.high
  br i1 %bad.index, label %empty, label %remove
empty:
  ret %tb_bootstrap_num zeroinitializer
remove:
  %data.ptr = getelementptr inbounds %tb_bootstrap_int_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds %tb_bootstrap_num, ptr %data, i64 %index
  %value = load %tb_bootstrap_num, ptr %slot
  %next.index = add i64 %index, 1
  %next = getelementptr inbounds %tb_bootstrap_num, ptr %data, i64 %next.index
  %tail = sub i64 %len64, %next.index
  %bytes = mul i64 %tail, 16
  call void @llvm.memmove.p0.p0.i64(ptr %slot, ptr %next, i64 %bytes, i1 false)
  %last.index = sub i32 %len, 1
  store i32 %last.index, ptr %len.ptr
  ret %tb_bootstrap_num %value
}

define private %tb_bootstrap_num @tb_bootstrap_num_array_sum(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %sum = phi %tb_bootstrap_num [zeroinitializer, %entry], [%next.sum, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = call %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %array, i32 %index)
  %next.sum = call %tb_bootstrap_num @tb_bootstrap_num_add(%tb_bootstrap_num %sum, %tb_bootstrap_num %value)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret %tb_bootstrap_num %sum
}

define private %tb_bootstrap_num @tb_bootstrap_num_array_product(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %product = phi %tb_bootstrap_num [{i64 1, i64 0}, %entry], [%next.product, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = call %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %array, i32 %index)
  %next.product = call %tb_bootstrap_num @tb_bootstrap_num_mul(%tb_bootstrap_num %product, %tb_bootstrap_num %value)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret %tb_bootstrap_num %product
}

define private i1 @tb_bootstrap_num_array_contains(ptr %array, %tb_bootstrap_num %needle) {
  %index = call i64 @tb_bootstrap_num_array_index_of(ptr %array, %tb_bootstrap_num %needle)
  %found = icmp sge i64 %index, 0
  ret i1 %found
}

define private i1 @tb_bootstrap_num_array_equals(ptr %left, ptr %right) {
entry:
  %len = call i32 @tb_bootstrap_num_array_length(ptr %left)
  %other = call i32 @tb_bootstrap_num_array_length(ptr %right)
  %same = icmp eq i32 %len, %other
  br i1 %same, label %loop, label %different
loop:
  %i = phi i32 [0, %entry], [%next, %compare]
  %done = icmp eq i32 %i, %len
  br i1 %done, label %equal, label %compare
compare:
  %a = call %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %left, i32 %i)
  %b = call %tb_bootstrap_num @tb_bootstrap_num_array_get(ptr %right, i32 %i)
  %order = call i64 @tb_bootstrap_num_cmp(%tb_bootstrap_num %a, %tb_bootstrap_num %b)
  %match = icmp eq i64 %order, 0
  %next = add i32 %i, 1
  br i1 %match, label %loop, label %different
equal:
  ret i1 true
different:
  ret i1 false
}

; Produce an equality key without changing the original element's scale.
define private void @tb_num_distinct_key(%tb_bootstrap_num %item, ptr %pair) {
entry:
  %value = extractvalue %tb_bootstrap_num %item, 0
  %scale = extractvalue %tb_bootstrap_num %item, 1
  %zero = icmp eq i64 %value, 0
  %initial = select i1 %zero, i64 0, i64 %scale
  br label %check
check:
  %coeff = phi i64 [%value, %entry], [%quotient, %strip]
  %digits = phi i64 [%initial, %entry], [%next, %strip]
  %fractional = icmp sgt i64 %digits, 0
  %rem = srem i64 %coeff, 10
  %exact = icmp eq i64 %rem, 0
  %trailing = and i1 %fractional, %exact
  br i1 %trailing, label %strip, label %done
strip:
  %quotient = sdiv i64 %coeff, 10
  %next = sub i64 %digits, 1
  br label %check
done:
  call void @tb_bootstrap_int_array_set(ptr %pair, i32 0, i64 %coeff)
  call void @tb_bootstrap_int_array_set(ptr %pair, i32 1, i64 %digits)
  ret void
}
