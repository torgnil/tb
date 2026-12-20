define private ptr @tb_bootstrap_create_prio_q_generic___RECORD___by(ptr %array, ptr %cmp) {
entry:
  %len = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array)
  %heap = call ptr @tb_prio_heap_new(i32 %len, ptr %cmp)
  br label %loop
loop:
  %index = phi i32 [0, %entry], [%next, %item]
  %done = icmp eq i32 %index, %len
  br i1 %done, label %build, label %item
item:
  %borrowed = call ptr @tb_bootstrap_record_array_get___RECORD__(ptr %array, i32 %index)
  %owned = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %borrowed)
  %value = ptrtoint ptr %owned to i64
  call void @tb_prio_heap_seed(ptr %heap, i32 %index, i64 %value)
  %next = add i32 %index, 1
  br label %loop
build:
  call void @tb_prio_heap_build(ptr %heap, i32 %len, ptr %cmp)
  ret ptr %heap
}

define private i32 @tb_bootstrap_prio_q_generic___RECORD___length(ptr %heap) {
entry:
  %len = call i32 @tb_prio_heap_length(ptr %heap)
  ret i32 %len
}

define private i1 @tb_bootstrap_prio_q_generic___RECORD___is_empty(ptr %heap) {
entry:
  %len = call i32 @tb_prio_heap_length(ptr %heap)
  %empty = icmp eq i32 %len, 0
  ret i1 %empty
}

define private i32 @tb_bootstrap_prio_q_generic___RECORD___push(ptr %heap, ptr %value, i1 %is_owned) {
entry:
  br i1 %is_owned, label %push, label %clone
clone:
  %copy = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %value)
  br label %push
push:
  %owned = phi ptr [%value, %entry], [%copy, %clone]
  %bits = ptrtoint ptr %owned to i64
  %len = call i32 @tb_prio_heap_push(ptr %heap, i64 %bits)
  ret i32 %len
}

define private ptr @tb_bootstrap_prio_q_generic___RECORD___pop(ptr %heap) {
entry:
  %bits = call i64 @tb_prio_heap_pop(ptr %heap)
  %value = inttoptr i64 %bits to ptr
  ret ptr %value
}

define private ptr @tb_bootstrap_prio_q_generic___RECORD___peek(ptr %heap) {
entry:
  %bits = call i64 @tb_prio_heap_peek(ptr %heap)
  %value = inttoptr i64 %bits to ptr
  %copy = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %value)
  ret ptr %copy
}
