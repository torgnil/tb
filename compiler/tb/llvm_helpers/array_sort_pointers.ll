; Rows and records share a length, capacity, data and ownership layout.
define private ptr @tb_sort_pointer_array(ptr %array, ptr %cmp) {
entry:
  %missing = icmp eq ptr %array, null
  br i1 %missing, label %done, label %read
read:
  %len = load i32, ptr %array
  %needs.sort = icmp sgt i32 %len, 1
  br i1 %needs.sort, label %prepare, label %done
prepare:
  %data.ptr = getelementptr inbounds { i32, i32, ptr, ptr }, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds { i32, i32, ptr, ptr }, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %len64 = sext i32 %len to i64
  %pair.size.ptr = getelementptr { ptr, i8 }, ptr null, i32 1
  %pair.size = ptrtoint ptr %pair.size.ptr to i64
  %pairs.bytes = mul i64 %len64, %pair.size
  %pairs = call ptr @tb_checked_alloc(i64 %pairs.bytes)
  br label %copy.cond
copy.cond:
  %copy.i = phi i32 [0, %prepare], [%copy.next.i, %copy.step]
  %copy.keep = icmp slt i32 %copy.i, %len
  br i1 %copy.keep, label %copy.body, label %copy.done
copy.body:
  %pair.slot = getelementptr inbounds { ptr, i8 }, ptr %pairs, i32 %copy.i
  %pair.item.ptr = getelementptr inbounds { ptr, i8 }, ptr %pair.slot, i32 0, i32 0
  %data.slot = getelementptr inbounds ptr, ptr %data, i32 %copy.i
  %item = load ptr, ptr %data.slot
  store ptr %item, ptr %pair.item.ptr
  %pair.owned.ptr = getelementptr inbounds { ptr, i8 }, ptr %pair.slot, i32 0, i32 1
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %copy.i
  %owned.value = load i8, ptr %owned.slot
  store i8 %owned.value, ptr %pair.owned.ptr
  br label %copy.step
copy.step:
  %copy.next.i = add i32 %copy.i, 1
  br label %copy.cond
copy.done:
  call void @qsort(ptr %pairs, i64 %len64, i64 %pair.size, ptr %cmp)
  br label %write.cond
write.cond:
  %write.i = phi i32 [0, %copy.done], [%write.next.i, %write.step]
  %write.keep = icmp slt i32 %write.i, %len
  br i1 %write.keep, label %write.body, label %done.sort
write.body:
  %write.pair.slot = getelementptr inbounds { ptr, i8 }, ptr %pairs, i32 %write.i
  %write.item.ptr = getelementptr inbounds { ptr, i8 }, ptr %write.pair.slot, i32 0, i32 0
  %write.item = load ptr, ptr %write.item.ptr
  %write.data.slot = getelementptr inbounds ptr, ptr %data, i32 %write.i
  store ptr %write.item, ptr %write.data.slot
  %write.owned.ptr = getelementptr inbounds { ptr, i8 }, ptr %write.pair.slot, i32 0, i32 1
  %write.owned = load i8, ptr %write.owned.ptr
  %write.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %write.i
  store i8 %write.owned, ptr %write.owned.slot
  br label %write.step
write.step:
  %write.next.i = add i32 %write.i, 1
  br label %write.cond
done.sort:
  call void @free(ptr %pairs)
  br label %done
done:
  ret ptr %array
}
