define private void @tb_bootstrap___ARRAY___reverse(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap___ARRAY___length(ptr %array)
  %pairs = lshr i32 %len, 1
  %empty = icmp eq i32 %pairs, 0
  br i1 %empty, label %done, label %setup
setup:
  %data.ptr = getelementptr inbounds %tb_bootstrap___ARRAY__, ptr %array, i32 0, i32 __DATA_INDEX__
  %data = load ptr, ptr %data.ptr
__OWNED_SETUP__
  %last = sub i32 %len, 1
  br label %swap
swap:
  %left = phi i32 [0, %setup], [%next, %swap]
  %right = sub i32 %last, %left
  %a = getelementptr inbounds __SLOT__, ptr %data, i32 %left
  %b = getelementptr inbounds __SLOT__, ptr %data, i32 %right
  %av = load __SLOT__, ptr %a
  %bv = load __SLOT__, ptr %b
  store __SLOT__ %av, ptr %b
  store __SLOT__ %bv, ptr %a
__OWNED_SWAP__
  %next = add i32 %left, 1
  %more = icmp ult i32 %next, %pairs
  br i1 %more, label %swap, label %done
done:
  ret void
}
