; Copy rows in insertion order. Match against another set for algebra,
; or against a single excluded row when rebuilding after removal.
define private void @tb_row_set_select(ptr %dest, ptr %source, ptr %other, ptr %excluded, i1 %keep.matches) {
entry:
  %len = call i32 __MAP_LENGTH_NAME__(ptr %source)
  %single = icmp eq ptr %other, null
  %order.ptr = getelementptr inbounds __MAP_STRUCT__, ptr %source, i32 0, i32 6
  %order = load ptr, ptr %order.ptr
  %keys.ptr = getelementptr inbounds __MAP_STRUCT__, ptr %source, i32 0, i32 2
  %keys = load ptr, ptr %keys.ptr
  br label %loop
loop:
  %i = phi i32 [0, %entry], [%next, %step]
  %more = icmp ult i32 %i, %len
  br i1 %more, label %read, label %done
read:
  %position = getelementptr inbounds i32, ptr %order, i32 %i
  %slot = load i32, ptr %position
  %address = getelementptr inbounds ptr, ptr %keys, i32 %slot
  %row = load ptr, ptr %address
  br i1 %single, label %compare, label %lookup
compare:
  %equal = call i1 __MAP_KEY_EQUALS_NAME__(ptr %row, ptr %excluded)
  br label %choose
lookup:
  %present = call i1 __MAP_CONTAINS_NAME__(ptr %other, ptr %row)
  br label %choose
choose:
  %match = phi i1 [%equal, %compare], [%present, %lookup]
  %keep = icmp eq i1 %match, %keep.matches
  br i1 %keep, label %insert, label %step
insert:
  call void __MAP_SET_BY_KEY_NAME__(ptr %dest, ptr %row, i1 true, i1 false)
  br label %step
step:
  %next = add i32 %i, 1
  br label %loop
done:
  ret void
}

define private ptr @tb_row_set_union(ptr %left, ptr %right) {
entry:
  %result = call ptr __MAP_CLONE_NAME__(ptr %left)
  call void @tb_row_set_select(ptr %result, ptr %right, ptr %left, ptr null, i1 false)
  ret ptr %result
}

define private ptr @tb_row_set_intersection(ptr %left, ptr %right) {
entry:
  %result = call ptr __MAP_NEW_NAME__(i32 0)
  call void @tb_row_set_select(ptr %result, ptr %left, ptr %right, ptr null, i1 true)
  ret ptr %result
}

define private ptr @tb_row_set_difference(ptr %left, ptr %right) {
entry:
  %result = call ptr __MAP_NEW_NAME__(i32 0)
  call void @tb_row_set_select(ptr %result, ptr %left, ptr %right, ptr null, i1 false)
  ret ptr %result
}

define private i1 @tb_row_set_remove(ptr %set, ptr %row) {
entry:
  %found = call i1 __MAP_CONTAINS_NAME__(ptr %set, ptr %row)
  br i1 %found, label %rebuild, label %done
rebuild:
  %len = call i32 __MAP_LENGTH_NAME__(ptr %set)
  %replacement = call ptr __MAP_NEW_NAME__(i32 %len)
  call void @tb_row_set_select(ptr %replacement, ptr %set, ptr null, ptr %row, i1 false)
  ; Keep the receiver address stable and release its former storage.
  %old = load __MAP_STRUCT__, ptr %set
  %new = load __MAP_STRUCT__, ptr %replacement
  store __MAP_STRUCT__ %new, ptr %set
  store __MAP_STRUCT__ %old, ptr %replacement
  call void __MAP_FREE_NAME__(ptr %replacement)
  br label %done
done:
  ret i1 %found
}
