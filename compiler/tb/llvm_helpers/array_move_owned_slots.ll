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
