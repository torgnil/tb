define private ptr @tb_bootstrap_string_set_new() {
entry:
  %set = call ptr @tb_bootstrap_string_array_new(i32 0)
  ret ptr %set
}
define private i32 @tb_bootstrap_string_set_length(ptr %set) {
entry:
  %length = call i32 @tb_bootstrap_string_array_length(ptr %set)
  ret i32 %length
}
define private ptr @tb_bootstrap_string_set_get(ptr %set, i32 %index) {
entry:
  %value = call ptr @tb_bootstrap_string_array_get(ptr %set, i32 %index)
  ret ptr %value
}
define private i1 @tb_bootstrap_string_set_contains(ptr %set, ptr %value) {
entry:
  %contains = call i1 @tb_bootstrap_string_array_contains(ptr %set, ptr %value)
  ret i1 %contains
}
define private i32 @tb_bootstrap_string_set_add(ptr %set, ptr %value, i1 %is_owned) {
entry:
  %contains = call i1 @tb_bootstrap_string_set_contains(ptr %set, ptr %value)
  br i1 %contains, label %duplicate, label %insert
duplicate:
  br i1 %is_owned, label %release.duplicate, label %return.length
release.duplicate:
  call void @tb_release(ptr %value)
  br label %return.length
return.length:
  %duplicate.length = call i32 @tb_bootstrap_string_set_length(ptr %set)
  ret i32 %duplicate.length
insert:
  br i1 %is_owned, label %transfer, label %copy
transfer:
  br label %store
copy:
  %copied.value = call ptr @tb_bootstrap_string_copy(ptr %value)
  br label %store
store:
  %stored.value = phi ptr [ %value, %transfer ], [ %copied.value, %copy ]
  %length = call i32 @tb_bootstrap_string_array_push(ptr %set, ptr %stored.value, i1 true)
  ret i32 %length
}
define private i1 @tb_bootstrap_string_set_remove(ptr %set, ptr %value) {
entry:
  %index = call i64 @tb_bootstrap_string_array_index_of(ptr %set, ptr %value)
  %present = icmp sge i64 %index, 0
  br i1 %present, label %remove, label %missing
remove:
  %removed.value = call ptr @tb_bootstrap_string_array_remove_at(ptr %set, i64 %index)
  call void @tb_release(ptr %removed.value)
  ret i1 true
missing:
  ret i1 false
}
define private ptr @tb_bootstrap_string_set_clone(ptr %set) {
entry:
  %clone = call ptr @tb_bootstrap_string_array_clone(ptr %set)
  ret ptr %clone
}
define private void @tb_bootstrap_string_set_free(ptr %set) {
entry:
  call void @tb_bootstrap_string_array_free(ptr %set)
  ret void
}
define private ptr @tb_bootstrap_string_set_union(ptr %left, ptr %right) {
entry:
  ; Left entries are already unique. A zero-length range also handles a null set.
  %left.length = call i32 @tb_bootstrap_string_set_length(ptr %left)
  %result = call ptr @tb_string_array_copy_range(ptr %left, i32 0, i32 %left.length)
  call void @tb_string_set_append_filtered(ptr %result, ptr %right, ptr %left, i1 false)
  ret ptr %result
}
define private ptr @tb_bootstrap_string_set_intersection(ptr %left, ptr %right) {
entry:
  %result = call ptr @tb_bootstrap_string_set_new()
  call void @tb_string_set_append_filtered(ptr %result, ptr %left, ptr %right, i1 true)
  ret ptr %result
}
define private ptr @tb_bootstrap_string_set_difference(ptr %left, ptr %right) {
entry:
  %result = call ptr @tb_bootstrap_string_set_new()
  call void @tb_string_set_append_filtered(ptr %result, ptr %left, ptr %right, i1 false)
  ret ptr %result
}
; Source entries are unique. For union, exclude everything in the initial result.
define private void @tb_string_set_append_filtered(ptr %result, ptr %source, ptr %other, i1 %keep.present) {
entry:
  %length = call i32 @tb_bootstrap_string_set_length(ptr %source)
  br label %condition
condition:
  %index = phi i32 [0, %entry], [%next, %step]
  %more = icmp slt i32 %index, %length
  br i1 %more, label %body, label %done
body:
  %value = call ptr @tb_bootstrap_string_set_get(ptr %source, i32 %index)
  %present = call i1 @tb_bootstrap_string_set_contains(ptr %other, ptr %value)
  %keep = icmp eq i1 %present, %keep.present
  br i1 %keep, label %prepare, label %step
prepare:
  %owned.ptr = getelementptr inbounds %tb_bootstrap_string_array, ptr %source, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %flag.ptr = getelementptr inbounds i8, ptr %owned, i32 %index
  %flag = load i8, ptr %flag.ptr
  %managed = icmp ne i8 %flag, 0
  br i1 %managed, label %retain, label %copy
retain:
  %retained = call ptr @tb_retain(ptr %value)
  br label %append
copy:
  %copied = call ptr @tb_bootstrap_string_copy(ptr %value)
  br label %append
append:
  %item = phi ptr [%retained, %retain], [%copied, %copy]
  %ignored = call i32 @tb_bootstrap_string_array_push(ptr %result, ptr %item, i1 true)
  br label %step
step:
  %next = add i32 %index, 1
  br label %condition
done:
  ret void
}
