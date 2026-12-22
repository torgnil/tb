%tb_fifo = type { i64, i64, i64, ptr, ptr, i64 }

define private ptr @tb_fifo_new(ptr %destroy, i64 %capacity) {
entry:
  %q = call ptr @tb_checked_alloc(i64 48)
  store %tb_fifo zeroinitializer, ptr %q
  %destroy.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 4
  store ptr %destroy, ptr %destroy.ptr
  %refs.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 5
  store i64 1, ptr %refs.ptr
  %empty = icmp eq i64 %capacity, 0
  br i1 %empty, label %done, label %reserve
reserve:
  %bytes = mul i64 %capacity, 8
  %data = call ptr @tb_checked_alloc(i64 %bytes)
  %cap.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 2
  %data.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 3
  store i64 %capacity, ptr %cap.ptr
  store ptr %data, ptr %data.ptr
  br label %done
done:
  ret ptr %q
}

define private ptr @tb_fifo_retain(ptr %q) {
entry:
  %refs.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 5
  %refs = load i64, ptr %refs.ptr
  %next = add i64 %refs, 1
  store i64 %next, ptr %refs.ptr
  ret ptr %q
}

define private i64 @tb_fifo_length(ptr %q) {
entry:
  %len = load i64, ptr %q
  ret i64 %len
}

define private i64 @tb_fifo_push(ptr %q, i64 %value) {
entry:
  %len = load i64, ptr %q
  %head.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 1
  %cap.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 2
  %data.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 3
  %head = load i64, ptr %head.ptr
  %cap = load i64, ptr %cap.ptr
  %data = load ptr, ptr %data.ptr
  %full = icmp eq i64 %len, %cap
  br i1 %full, label %grow, label %append
grow:
  %overflow = icmp uge i64 %cap, 576460752303423488
  br i1 %overflow, label %abort, label %allocate
allocate:
  %empty = icmp eq i64 %cap, 0
  %twice = mul i64 %cap, 2
  %new.cap = select i1 %empty, i64 8, i64 %twice
  %bytes = mul i64 %new.cap, 8
  %new.data = call ptr @tb_checked_alloc(i64 %bytes)
  br label %copy
abort:
  call void @abort()
  unreachable
copy:
  %i = phi i64 [0, %allocate], [%next.i, %copy.item]
  %done = icmp eq i64 %i, %len
  br i1 %done, label %install, label %copy.item
copy.item:
  %offset = add i64 %head, %i
  %mask = sub i64 %cap, 1
  %index = and i64 %offset, %mask
  %src = getelementptr inbounds i64, ptr %data, i64 %index
  %dst = getelementptr inbounds i64, ptr %new.data, i64 %i
  %item = load i64, ptr %src
  store i64 %item, ptr %dst
  %next.i = add i64 %i, 1
  br label %copy
install:
  call void @free(ptr %data)
  store ptr %new.data, ptr %data.ptr
  store i64 %new.cap, ptr %cap.ptr
  store i64 0, ptr %head.ptr
  br label %append
append:
  %slots = phi ptr [%data, %entry], [%new.data, %install]
  %capacity = phi i64 [%cap, %entry], [%new.cap, %install]
  %first = phi i64 [%head, %entry], [0, %install]
  %tail.offset = add i64 %first, %len
  %tail.mask = sub i64 %capacity, 1
  %tail = and i64 %tail.offset, %tail.mask
  %slot = getelementptr inbounds i64, ptr %slots, i64 %tail
  store i64 %value, ptr %slot
  %next.len = add i64 %len, 1
  store i64 %next.len, ptr %q
  ret i64 %next.len
}

define private i64 @tb_fifo_pop_left(ptr %q) {
entry:
  %len = load i64, ptr %q
  %empty = icmp eq i64 %len, 0
  br i1 %empty, label %abort, label %take
abort:
  call void @abort()
  unreachable
take:
  %head.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 1
  %cap.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 2
  %data.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 3
  %head = load i64, ptr %head.ptr
  %cap = load i64, ptr %cap.ptr
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds i64, ptr %data, i64 %head
  %value = load i64, ptr %slot
  store i64 0, ptr %slot
  %incremented = add i64 %head, 1
  %mask = sub i64 %cap, 1
  %next.head = and i64 %incremented, %mask
  %next.len = sub i64 %len, 1
  store i64 %next.head, ptr %head.ptr
  store i64 %next.len, ptr %q
  ret i64 %value
}

define private void @tb_fifo_release(ptr %q) {
entry:
  %null = icmp eq ptr %q, null
  br i1 %null, label %done, label %decrement
decrement:
  %refs.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 5
  %refs = load i64, ptr %refs.ptr
  %next = sub i64 %refs, 1
  store i64 %next, ptr %refs.ptr
  %last = icmp eq i64 %next, 0
  br i1 %last, label %cleanup, label %done
cleanup:
  %destroy.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 4
  %destroy = load ptr, ptr %destroy.ptr
  %plain = icmp eq ptr %destroy, null
  br i1 %plain, label %free, label %drain
drain:
  %len = load i64, ptr %q
  %empty = icmp eq i64 %len, 0
  br i1 %empty, label %free, label %destroy.item
destroy.item:
  %bits = call i64 @tb_fifo_pop_left(ptr %q)
  %item = inttoptr i64 %bits to ptr
  call void %destroy(ptr %item)
  br label %drain
free:
  %data.ptr = getelementptr inbounds %tb_fifo, ptr %q, i32 0, i32 3
  %data = load ptr, ptr %data.ptr
  call void @free(ptr %data)
  call void @free(ptr %q)
  br label %done
done:
  ret void
}

; Both queue families store boxed decimals in their 64-bit slots.
define private %tb_bootstrap_num @tb_queue_num(i64 %bits, i1 %peek) {
entry:
  %empty = icmp eq i64 %bits, 0
  br i1 %empty, label %none, label %read
none:
  ret %tb_bootstrap_num zeroinitializer
read:
  %box = inttoptr i64 %bits to ptr
  %value = load %tb_bootstrap_num, ptr %box
  br i1 %peek, label %done, label %drop
drop:
  call void @free(ptr %box)
  br label %done
done:
  ret %tb_bootstrap_num %value
}
