define private void @tb_array_move_owned_slots(ptr %data, ptr %owned, i64 %from, i64 %to, i64 %count) {
entry:
  %source = getelementptr inbounds ptr, ptr %data, i64 %from
  %dest = getelementptr inbounds ptr, ptr %data, i64 %to
  %bytes = mul i64 %count, 8
  call void @llvm.memmove.p0.p0.i64(ptr %dest, ptr %source, i64 %bytes, i1 false)
  %source.flags = getelementptr inbounds i8, ptr %owned, i64 %from
  %dest.flags = getelementptr inbounds i8, ptr %owned, i64 %to
  call void @llvm.memmove.p0.p0.i64(ptr %dest.flags, ptr %source.flags, i64 %count, i1 false)
  ret void
}

; Record arrays and grids share this layout. Push has already reserved space
; and stored an owned value at the end. Move it into place with its flag.
define private void @tb_array_place_appended(ptr %array, i64 %index, i32 %length) {
entry:
  %last32 = sub i32 %length, 1
  %last = zext i32 %last32 to i64
  %append = icmp sge i64 %index, %last
  br i1 %append, label %done, label %shift
shift:
  %negative = icmp slt i64 %index, 0
  %pos = select i1 %negative, i64 0, i64 %index
  %next = add i64 %pos, 1
  %count = sub i64 %last, %pos
  %data.ptr = getelementptr inbounds { i32, i32, ptr, ptr }, ptr %array, i32 0, i32 2
  %flags.ptr = getelementptr inbounds { i32, i32, ptr, ptr }, ptr %array, i32 0, i32 3
  %data = load ptr, ptr %data.ptr
  %flags = load ptr, ptr %flags.ptr
  %end = getelementptr inbounds ptr, ptr %data, i64 %last
  %value = load ptr, ptr %end
  call void @tb_array_move_owned_slots(ptr %data, ptr %flags, i64 %pos, i64 %next, i64 %count)
  %slot = getelementptr inbounds ptr, ptr %data, i64 %pos
  %flag = getelementptr inbounds i8, ptr %flags, i64 %pos
  store ptr %value, ptr %slot
  store i8 1, ptr %flag
  br label %done
done:
  ret void
}

; Grids and record arrays have a length followed by capacity and pointer slots.
define private i64 @tb_array_find_ptr(ptr %array, ptr %needle, ptr %equals) {
entry:
  %null = icmp eq ptr %array, null
  br i1 %null, label %miss, label %start
start:
  %len = load i32, ptr %array
  %data.ptr = getelementptr inbounds { i32, i32, ptr, ptr }, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  br label %check
check:
  %index = phi i32 [ 0, %start ], [ %next, %compare ]
  %more = icmp slt i32 %index, %len
  br i1 %more, label %compare, label %miss
compare:
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %item = load ptr, ptr %slot
  %same = call i1 %equals(ptr %item, ptr %needle)
  %next = add i32 %index, 1
  br i1 %same, label %found, label %check
found:
  %result = zext i32 %index to i64
  ret i64 %result
miss:
  ret i64 -1
}
