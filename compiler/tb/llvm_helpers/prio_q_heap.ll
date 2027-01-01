; The first field of each entry is passed to the existing comparator ABI.
%tb_prio_entry = type { i64, i64 }
%tb_prio_heap = type { ptr, ptr, i32, i32, i64, i64, ptr }

define private ptr @tb_prio_heap_new(i32 %len, ptr %cmp) {
  %heap = call ptr @tb_prio_heap_allocate(i32 %len, ptr %cmp, i64 32)
  ret ptr %heap
}

define private ptr @tb_prio_heap_allocate(i32 %len, ptr %cmp, i64 %header_bytes) {
entry:
  %negative = icmp slt i32 %len, 0
  br i1 %negative, label %abort, label %create
create:
  %heap = call ptr @malloc(i64 %header_bytes)
  %failed = icmp eq ptr %heap, null
  br i1 %failed, label %abort, label %check.empty
check.empty:
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %init, label %allocate
allocate:
  %small = icmp ult i32 %len, 8
  %initial = select i1 %small, i32 8, i32 %len
  %capacity64 = zext i32 %initial to i64
  %bytes = mul i64 %capacity64, 16
  %buffer = call ptr @malloc(i64 %bytes)
  %data.failed = icmp eq ptr %buffer, null
  br i1 %data.failed, label %abort, label %init
abort:
  call void @abort()
  unreachable
init:
  %data = phi ptr [null, %check.empty], [%buffer, %allocate]
  %capacity = phi i32 [0, %check.empty], [%initial, %allocate]
  %cmp.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 1
  %len.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 2
  %capacity.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 3
  %ticket.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 4
  %ticket = zext i32 %len to i64
  store ptr %data, ptr %heap
  store ptr %cmp, ptr %cmp.ptr
  store i32 %len, ptr %len.ptr
  store i32 %capacity, ptr %capacity.ptr
  store i64 %ticket, ptr %ticket.ptr
  ret ptr %heap
}

define private i32 @tb_prio_heap_length(ptr %heap) {
entry:
  %len.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 2
  %len = load i32, ptr %len.ptr
  ret i32 %len
}

define private void @tb_prio_heap_seed(ptr %heap, i32 %index, i64 %value) {
entry:
  %data = load ptr, ptr %heap
  %slot = getelementptr inbounds %tb_prio_entry, ptr %data, i32 %index
  %ticket.ptr = getelementptr inbounds %tb_prio_entry, ptr %slot, i32 0, i32 1
  %ticket = zext i32 %index to i64
  store i64 %value, ptr %slot
  store i64 %ticket, ptr %ticket.ptr
  ret void
}

define private i1 @tb_prio_heap_before(ptr %cmp, ptr %left, ptr %right) {
entry:
  %order = call i32 %cmp(ptr %left, ptr %right)
  %equal = icmp eq i32 %order, 0
  br i1 %equal, label %tie, label %ordered
ordered:
  %first = icmp slt i32 %order, 0
  ret i1 %first
tie:
  %left.ticket.ptr = getelementptr inbounds %tb_prio_entry, ptr %left, i32 0, i32 1
  %right.ticket.ptr = getelementptr inbounds %tb_prio_entry, ptr %right, i32 0, i32 1
  %left.ticket = load i64, ptr %left.ticket.ptr
  %right.ticket = load i64, ptr %right.ticket.ptr
  %older = icmp ult i64 %left.ticket, %right.ticket
  ret i1 %older
}

define private void @tb_prio_heap_swap(ptr %left, ptr %right) {
entry:
  %a = load %tb_prio_entry, ptr %left
  %b = load %tb_prio_entry, ptr %right
  store %tb_prio_entry %a, ptr %right
  store %tb_prio_entry %b, ptr %left
  ret void
}

define private void @tb_prio_heap_sift_down(ptr %data, ptr %cmp, i32 %len, i32 %start) {
entry:
  %parents = lshr i32 %len, 1
  br label %loop
loop:
  %index = phi i32 [%start, %entry], [%child, %swap]
  %has.child = icmp ult i32 %index, %parents
  br i1 %has.child, label %children, label %done
children:
  %twice = shl i32 %index, 1
  %left = add i32 %twice, 1
  %right = add i32 %left, 1
  %left.slot = getelementptr inbounds %tb_prio_entry, ptr %data, i32 %left
  %has.right = icmp ult i32 %right, %len
  br i1 %has.right, label %compare.children, label %compare.parent
compare.children:
  %right.slot = getelementptr inbounds %tb_prio_entry, ptr %data, i32 %right
  %right.first = call i1 @tb_prio_heap_before(ptr %cmp, ptr %right.slot, ptr %left.slot)
  %chosen = select i1 %right.first, i32 %right, i32 %left
  br label %compare.parent
compare.parent:
  %child = phi i32 [%left, %children], [%chosen, %compare.children]
  %child.slot = getelementptr inbounds %tb_prio_entry, ptr %data, i32 %child
  %parent.slot = getelementptr inbounds %tb_prio_entry, ptr %data, i32 %index
  %move = call i1 @tb_prio_heap_before(ptr %cmp, ptr %child.slot, ptr %parent.slot)
  br i1 %move, label %swap, label %done
swap:
  call void @tb_prio_heap_swap(ptr %parent.slot, ptr %child.slot)
  br label %loop
done:
  ret void
}

define private void @tb_prio_heap_build(ptr %heap, i32 %len, ptr %cmp) {
entry:
  %data = load ptr, ptr %heap
  %parents = lshr i32 %len, 1
  br label %loop
loop:
  %remaining = phi i32 [%parents, %entry], [%index, %sift]
  %done = icmp eq i32 %remaining, 0
  br i1 %done, label %exit, label %sift
sift:
  %index = sub i32 %remaining, 1
  call void @tb_prio_heap_sift_down(ptr %data, ptr %cmp, i32 %len, i32 %index)
  br label %loop
exit:
  ret void
}

define private i32 @tb_prio_heap_push(ptr %heap, i64 %value) {
entry:
  %len.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 2
  %capacity.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 3
  %ticket.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 4
  %cmp.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 1
  %cmp = load ptr, ptr %cmp.ptr
  %len = load i32, ptr %len.ptr
  %capacity = load i32, ptr %capacity.ptr
  %ticket = load i64, ptr %ticket.ptr
  %data = load ptr, ptr %heap
  %full = icmp eq i32 %len, %capacity
  br i1 %full, label %grow, label %append
grow:
  %limit = icmp eq i32 %capacity, 2147483647
  br i1 %limit, label %abort, label %allocate
allocate:
  %large = icmp ugt i32 %capacity, 1073741823
  %double = shl i32 %capacity, 1
  %bounded = select i1 %large, i32 2147483647, i32 %double
  ; The first push into an empty queue uses realloc(null, bytes).
  %first = icmp eq i32 %capacity, 0
  %new.capacity = select i1 %first, i32 8, i32 %bounded
  %capacity64 = zext i32 %new.capacity to i64
  %bytes = mul i64 %capacity64, 16
  %new.data = call ptr @realloc(ptr %data, i64 %bytes)
  %failed = icmp eq ptr %new.data, null
  br i1 %failed, label %abort, label %install
abort:
  call void @abort()
  unreachable
install:
  store ptr %new.data, ptr %heap
  store i32 %new.capacity, ptr %capacity.ptr
  br label %append
append:
  %slots = phi ptr [%data, %entry], [%new.data, %install]
  %slot = getelementptr inbounds %tb_prio_entry, ptr %slots, i32 %len
  %slot.ticket = getelementptr inbounds %tb_prio_entry, ptr %slot, i32 0, i32 1
  store i64 %value, ptr %slot
  store i64 %ticket, ptr %slot.ticket
  %next.ticket = add i64 %ticket, 1
  %next.len = add i32 %len, 1
  store i64 %next.ticket, ptr %ticket.ptr
  store i32 %next.len, ptr %len.ptr
  br label %loop
loop:
  %index = phi i32 [%len, %append], [%parent, %swap]
  %root = icmp eq i32 %index, 0
  br i1 %root, label %done, label %compare
compare:
  %before = sub i32 %index, 1
  %parent = lshr i32 %before, 1
  %child.slot = getelementptr inbounds %tb_prio_entry, ptr %slots, i32 %index
  %parent.slot = getelementptr inbounds %tb_prio_entry, ptr %slots, i32 %parent
  %move = call i1 @tb_prio_heap_before(ptr %cmp, ptr %child.slot, ptr %parent.slot)
  br i1 %move, label %swap, label %done
swap:
  call void @tb_prio_heap_swap(ptr %child.slot, ptr %parent.slot)
  br label %loop
done:
  ret i32 %next.len
}

define private i64 @tb_prio_heap_peek(ptr %heap) {
entry:
  %len = call i32 @tb_prio_heap_length(ptr %heap)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %none, label %read
none:
  ret i64 0
read:
  %data = load ptr, ptr %heap
  %value = load i64, ptr %data
  ret i64 %value
}

define private i64 @tb_prio_heap_pop(ptr %heap) {
entry:
  %len.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 2
  %len = load i32, ptr %len.ptr
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %none, label %pop
none:
  ret i64 0
pop:
  %data = load ptr, ptr %heap
  %value = load i64, ptr %data
  %last = sub i32 %len, 1
  store i32 %last, ptr %len.ptr
  %last.slot = getelementptr inbounds %tb_prio_entry, ptr %data, i32 %last
  %replacement = load %tb_prio_entry, ptr %last.slot
  store %tb_prio_entry %replacement, ptr %data
  store %tb_prio_entry zeroinitializer, ptr %last.slot
  %cmp.ptr = getelementptr inbounds %tb_prio_heap, ptr %heap, i32 0, i32 1
  %cmp = load ptr, ptr %cmp.ptr
  call void @tb_prio_heap_sift_down(ptr %data, ptr %cmp, i32 %last, i32 0)
  ret i64 %value
}
