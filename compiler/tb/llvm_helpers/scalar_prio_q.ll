; The heap stores bool bits, managed string references or boxed decimals.
; Only the new scalar queues use the reference count and destructor.
define private ptr @tb_scalar_heap_new(ptr %source, i32 %len, ptr %cmp, ptr %read, ptr %destroy, ptr %snapshot) {
entry:
  %plain = icmp eq ptr %snapshot, null
  %heap = call ptr @tb_prio_heap_allocate(i32 %len, ptr %cmp, i64 48)
  %refs = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 5
  store i64 1, ptr %refs
  %dtor = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 6
  store ptr %destroy, ptr %dtor
  br label %loop
loop:
  %i = phi i32 [0, %entry], [%next, %seed]
  %done = icmp eq i32 %i, %len
  br i1 %done, label %build, label %item
item:
  br i1 %plain, label %scalar, label %row
scalar:
  %raw = call i64 %read(ptr %source, i32 %i)
  br label %seed
row:
  %borrowed = call ptr %read(ptr %source, i32 %i)
  %owned = call ptr %snapshot(ptr %borrowed)
  %copy = ptrtoint ptr %owned to i64
  br label %seed
seed:
  %bits = phi i64 [%raw, %scalar], [%copy, %row]
  call void @tb_prio_heap_seed(ptr %heap, i32 %i, i64 %bits)
  %next = add i32 %i, 1
  br label %loop
build:
  call void @tb_prio_heap_build(ptr %heap, i32 %len, ptr %cmp)
  ret ptr %heap
}

define private i64 @tb_heap_read_bool(ptr %source, i32 %i) {
  %value = call i1 @tb_bootstrap_bool_array_get(ptr %source, i32 %i)
  %bits = zext i1 %value to i64
  ret i64 %bits
}

define private i64 @tb_heap_read_string(ptr %source, i32 %i) {
  %value = call ptr @tb_bootstrap_string_array_get(ptr %source, i32 %i)
  %copy = call ptr @tb_bootstrap_string_copy(ptr %value)
  %bits = ptrtoint ptr %copy to i64
  ret i64 %bits
}

define private i64 @tb_heap_read_fifo(ptr %source, i32 %i) {
  %bits = call i64 @tb_fifo_pop_left(ptr %source)
  ret i64 %bits
}

define private ptr @tb_scalar_heap_retain(ptr %heap) {
  %refs = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 5
  %old = load i64, ptr %refs
  %new = add i64 %old, 1
  store i64 %new, ptr %refs
  ret ptr %heap
}

define private void @tb_scalar_heap_release(ptr %heap) {
entry:
  %null = icmp eq ptr %heap, null
  br i1 %null, label %done, label %release
release:
  %refs = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 5
  %old = load i64, ptr %refs
  %new = sub i64 %old, 1
  store i64 %new, ptr %refs
  %last = icmp eq i64 %new, 0
  br i1 %last, label %cleanup, label %done
cleanup:
  %data = load ptr, ptr %heap
  %len = call i32 @tb_prio_heap_length(ptr %heap)
  %dtor = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 6
  %destroy = load ptr, ptr %dtor
  %plain = icmp eq ptr %destroy, null
  br i1 %plain, label %free, label %loop
loop:
  %i = phi i32 [0, %cleanup], [%next, %item]
  %end = icmp eq i32 %i, %len
  br i1 %end, label %free, label %item
item:
  %slot = getelementptr inbounds %tb_prio_entry, ptr %data, i32 %i
  %value = load ptr, ptr %slot
  call void %destroy(ptr %value)
  %next = add i32 %i, 1
  br label %loop
free:
  call void @free(ptr %data)
  call void @free(ptr %heap)
  br label %done
done:
  ret void
}

define private ptr @tb_heap_string(i64 %bits, i1 %peek) {
  %empty = icmp eq i64 %bits, 0
  br i1 %empty, label %none, label %read
none:
  %blank = call ptr @tb_bootstrap_string_empty()
  ret ptr %blank
read:
  %value = inttoptr i64 %bits to ptr
  br i1 %peek, label %copy, label %take
copy:
  %owned = call ptr @tb_retain(ptr %value)
  ret ptr %owned
take:
  ret ptr %value
}

define private ptr @tb_heap_array(i64 %bits, i1 %peek, ptr %new, ptr %snapshot) {
entry:
  %empty = icmp eq i64 %bits, 0
  br i1 %empty, label %none, label %read
none:
  %blank = call ptr %new(i32 0)
  ret ptr %blank
read:
  %value = inttoptr i64 %bits to ptr
  br i1 %peek, label %copy, label %take
copy:
  %owned = call ptr %snapshot(ptr %value)
  ret ptr %owned
take:
  ret ptr %value
}
