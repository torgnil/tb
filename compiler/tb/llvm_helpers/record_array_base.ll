%tb_bootstrap_record_array___RECORD__ = type { i32, i32, ptr, ptr }
define private ptr @tb_bootstrap_record_array_new___RECORD__(i32 %len) {
entry:
  %len.negative = icmp slt i32 %len, 0
  br i1 %len.negative, label %invalid.length, label %allocate.object
invalid.length:
  call void @abort()
  unreachable
allocate.object:
  %array = call ptr @malloc(i64 24)
  %array.null = icmp eq ptr %array, null
  br i1 %array.null, label %array.failed, label %check.empty
array.failed:
  call void @abort()
  unreachable
check.empty:
  %is.empty = icmp eq i32 %len, 0
  br i1 %is.empty, label %empty, label %allocate.data
empty:
  call void @llvm.memset.p0.i64(ptr %array, i8 0, i64 24, i1 false)
  ret ptr %array
allocate.data:
  %len64 = zext i32 %len to i64
  %bytes = mul i64 %len64, 8
  %data = call ptr @malloc(i64 %bytes)
  %data.null = icmp eq ptr %data, null
  br i1 %data.null, label %data.failed, label %allocate.owned
data.failed:
  call void @free(ptr %array)
  call void @abort()
  unreachable
allocate.owned:
  %owned = call ptr @malloc(i64 %len64)
  %owned.null = icmp eq ptr %owned, null
  br i1 %owned.null, label %owned.failed, label %initialize
owned.failed:
  call void @free(ptr %data)
  call void @free(ptr %array)
  call void @abort()
  unreachable
initialize:
  call void @llvm.memset.p0.i64(ptr %data, i8 0, i64 %bytes, i1 false)
  call void @llvm.memset.p0.i64(ptr %owned, i8 0, i64 %len64, i1 false)
  %len.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 0
  %cap.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 1
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  store i32 %len, ptr %len.ptr
  store i32 %len, ptr %cap.ptr
  store ptr %data, ptr %data.ptr
  store ptr %owned, ptr %owned.ptr
  ret ptr %array
}
define private void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %array, i32 %index, ptr %value, i1 %is_owned) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  store ptr %value, ptr %slot
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = zext i1 %is_owned to i8
  store i8 %owned.byte, ptr %owned.slot
  ret void
}
define private ptr @tb_bootstrap_record_array_get___RECORD__(ptr %array, i32 %index) {
entry:
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %value = load ptr, ptr %slot
  ret ptr %value
}
define private void @tb_bootstrap_record_array_release_slot___RECORD__(ptr %array, i32 %index) {
entry:
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %free.item, label %done
free.item:
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %item.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %item.value = load ptr, ptr %item.slot
  call void @tb_bootstrap_record_free___RECORD__(ptr %item.value)
  store ptr null, ptr %item.slot
  store i8 0, ptr %owned.slot
  br label %done
done:
  ret void
}
define private void @tb_bootstrap_record_array_remove_at___RECORD__(ptr %array, i32 %index) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  call void @tb_bootstrap_record_array_release_slot___RECORD__(ptr %array, i32 %index)
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %last.index = sub i32 %len, 1
  %to = zext i32 %index to i64
  %from = add i64 %to, 1
  %remaining = sub i32 %last.index, %index
  %count = zext i32 %remaining to i64
  call void @tb_array_move_owned_slots(ptr %data, ptr %owned, i64 %from, i64 %to, i64 %count)
  %tail.slot = getelementptr inbounds ptr, ptr %data, i32 %last.index
  store ptr null, ptr %tail.slot
  %tail.owned.slot = getelementptr inbounds i8, ptr %owned, i32 %last.index
  store i8 0, ptr %tail.owned.slot
  store i32 %last.index, ptr %len.ptr
  ret void
}
define private ptr @tb_bootstrap_record_array_take_at___RECORD__(ptr %array, i32 %index) {
entry:
  %value = call ptr @tb_bootstrap_record_array_get___RECORD__(ptr %array, i32 %index)
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %flag = load i8, ptr %slot
  %is.owned = icmp ne i8 %flag, 0
  br i1 %is.owned, label %transfer, label %clone
transfer:
  store i8 0, ptr %slot
  br label %remove
clone:
  %copy = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %value)
  br label %remove
remove:
  %result = phi ptr [%value, %transfer], [%copy, %clone]
  call void @tb_bootstrap_record_array_remove_at___RECORD__(ptr %array, i32 %index)
  ret ptr %result
}
define private i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %null, label %read
null:
  ret i32 0
read:
  %len.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  ret i32 %len
}
; Reserve a suffix for immediate initialization and return its first index.
define private i32 @tb_bootstrap_record_array_append_slots___RECORD__(ptr %array, i32 %count) {
entry:
  %len.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %remaining = sub i32 2147483647, %len
  %at.limit = icmp ugt i32 %count, %remaining
  br i1 %at.limit, label %length.failed, label %check.capacity
length.failed:
  call void @abort()
  unreachable
check.capacity:
  %cap.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 1
  %cap = load i32, ptr %cap.ptr
  %next.len = add i32 %len, %count
  %has.capacity = icmp ule i32 %next.len, %cap
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data.old = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned.old = load ptr, ptr %owned.ptr
  br i1 %has.capacity, label %append, label %grow
grow:
  %cap64 = sext i32 %cap to i64
  %cap.twice64 = mul i64 %cap64, 2
  %cap.too.large = icmp sgt i64 %cap.twice64, 2147483647
  %next.len64 = sext i32 %next.len to i64
  %cap.growth64 = select i1 %cap.too.large, i64 %next.len64, i64 %cap.twice64
  %cap.is.zero = icmp eq i32 %cap, 0
  %cap.base64 = select i1 %cap.is.zero, i64 1, i64 %cap.growth64
  %cap.big.enough = icmp sge i64 %cap.base64, %next.len64
  %new.cap64 = select i1 %cap.big.enough, i64 %cap.base64, i64 %next.len64
  %new.cap = trunc i64 %new.cap64 to i32
  %data.bytes = mul i64 %new.cap64, 8
  %data.new = call ptr @realloc(ptr %data.old, i64 %data.bytes)
  %data.failed = icmp eq ptr %data.new, null
  br i1 %data.failed, label %growth.failed, label %grow.owned
grow.owned:
  store ptr %data.new, ptr %data.ptr
  %owned.new = call ptr @realloc(ptr %owned.old, i64 %new.cap64)
  %owned.failed = icmp eq ptr %owned.new, null
  br i1 %owned.failed, label %growth.failed, label %initialize.spare
growth.failed:
  call void @abort()
  unreachable
initialize.spare:
  %spare = sub i64 %new.cap64, %next.len64
  %spare.bytes = mul i64 %spare, 8
  %data.spare = getelementptr inbounds ptr, ptr %data.new, i64 %next.len64
  %owned.spare = getelementptr inbounds i8, ptr %owned.new, i64 %next.len64
  call void @llvm.memset.p0.i64(ptr %data.spare, i8 0, i64 %spare.bytes, i1 false)
  call void @llvm.memset.p0.i64(ptr %owned.spare, i8 0, i64 %spare, i1 false)
  store ptr %owned.new, ptr %owned.ptr
  store i32 %new.cap, ptr %cap.ptr
  br label %append
append:
  store i32 %next.len, ptr %len.ptr
  ret i32 %len
}
define private i32 @tb_bootstrap_record_array_push___RECORD__(ptr %array, ptr %value, i1 %is_owned) {
entry:
  %index = call i32 @tb_bootstrap_record_array_append_slots___RECORD__(ptr %array, i32 1)
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %array, i32 %index, ptr %value, i1 %is_owned)
  %next.len = add i32 %index, 1
  ret i32 %next.len
}
define private void @tb_bootstrap_record_array_extend___RECORD__(ptr %result, ptr %source) {
entry:
  ; Snapshot the count before reserving slots, since source may be result.
  %count = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %source)
  %empty = icmp eq i32 %count, 0
  br i1 %empty, label %done, label %reserve
reserve:
  %start = call i32 @tb_bootstrap_record_array_append_slots___RECORD__(ptr %result, i32 %count)
  br label %copy
copy:
  %index = phi i32 [0, %reserve], [%next, %copy]
  %item = call ptr @tb_bootstrap_record_array_get___RECORD__(ptr %source, i32 %index)
  %clone = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %item)
  %dest = add i32 %start, %index
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %result, i32 %dest, ptr %clone, i1 true)
  %next = add i32 %index, 1
  %finished = icmp eq i32 %next, %count
  br i1 %finished, label %done, label %copy
done:
  ret void
}
define private ptr @tb_bootstrap_record_array_clone___RECORD__(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array)
  %clone = call ptr @tb_bootstrap_record_array_new___RECORD__(i32 %len)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %loop.done
loop.body:
  %item = call ptr @tb_bootstrap_record_array_get___RECORD__(ptr %array, i32 %index)
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %clone.owned, label %clone.borrowed
clone.owned:
  %item.copy = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %item)
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %clone, i32 %index, ptr %item.copy, i1 true)
  br label %loop.step
clone.borrowed:
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %clone, i32 %index, ptr %item, i1 false)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
loop.done:
  ret ptr %clone
}
define private ptr @tb_bootstrap_record_array_slice___RECORD__(ptr %array, i64 %start, i64 %end) {
entry:
  %len32 = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array)
  %len64 = sext i32 %len32 to i64
  %start.negative = icmp slt i64 %start, 0
  %start.offset = add i64 %start, %len64
  %start.normalized = select i1 %start.negative, i64 %start.offset, i64 %start
  %start.below = icmp slt i64 %start.normalized, 0
  %start.nonnegative = select i1 %start.below, i64 0, i64 %start.normalized
  %start.above = icmp sgt i64 %start.nonnegative, %len64
  %start.clamped = select i1 %start.above, i64 %len64, i64 %start.nonnegative
  %end.negative = icmp slt i64 %end, 0
  %end.offset = add i64 %end, %len64
  %end.normalized = select i1 %end.negative, i64 %end.offset, i64 %end
  %end.below = icmp slt i64 %end.normalized, 0
  %end.nonnegative = select i1 %end.below, i64 0, i64 %end.normalized
  %end.above = icmp sgt i64 %end.nonnegative, %len64
  %end.clamped = select i1 %end.above, i64 %len64, i64 %end.nonnegative
  %has.items = icmp sgt i64 %end.clamped, %start.clamped
  %slice.len.raw = sub i64 %end.clamped, %start.clamped
  %slice.len64 = select i1 %has.items, i64 %slice.len.raw, i64 0
  %slice.len32 = trunc i64 %slice.len64 to i32
  %result = call ptr @tb_bootstrap_record_array_new___RECORD__(i32 %slice.len32)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %slice.len32
  br i1 %keep.loop, label %loop.body, label %loop.done
loop.body:
  %index64 = sext i32 %index to i64
  %source.index64 = add i64 %start.clamped, %index64
  %source.index = trunc i64 %source.index64 to i32
  %item = call ptr @tb_bootstrap_record_array_get___RECORD__(ptr %array, i32 %source.index)
  %source.owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %source.owned = load ptr, ptr %source.owned.ptr
  %source.owned.slot = getelementptr inbounds i8, ptr %source.owned, i32 %source.index
  %source.owned.byte = load i8, ptr %source.owned.slot
  %item.is.owned = icmp ne i8 %source.owned.byte, 0
  br i1 %item.is.owned, label %clone.owned, label %copy.borrowed
clone.owned:
  %item.clone = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %item)
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %result, i32 %index, ptr %item.clone, i1 true)
  br label %loop.step
copy.borrowed:
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %result, i32 %index, ptr %item, i1 false)
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
loop.done:
  ret ptr %result
}
define private void @tb_bootstrap_record_array_clear___RECORD__(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %prepare
prepare:
  %len.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 0
  %len = load i32, ptr %len.ptr
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %prepare], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %loop.done
loop.body:
  %item.slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %owned.slot = getelementptr inbounds i8, ptr %owned, i32 %index
  %owned.byte = load i8, ptr %owned.slot
  %item.owned = icmp ne i8 %owned.byte, 0
  br i1 %item.owned, label %loop.free.item, label %loop.step
loop.free.item:
  %item.value = load ptr, ptr %item.slot
  call void @tb_bootstrap_record_free___RECORD__(ptr %item.value)
  br label %loop.step
loop.step:
  store ptr null, ptr %item.slot
  store i8 0, ptr %owned.slot
  %next.index = add i32 %index, 1
  br label %loop.cond
loop.done:
  store i32 0, ptr %len.ptr
  br label %done
done:
  ret void
}

define private void @tb_bootstrap_record_array_free___RECORD__(ptr %array) {
entry:
  %is.null = icmp eq ptr %array, null
  br i1 %is.null, label %done, label %free
free:
  call void @tb_bootstrap_record_array_clear___RECORD__(ptr %array)
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  call void @free(ptr %owned)
  call void @free(ptr %data)
  call void @free(ptr %array)
  br label %done
done:
  ret void
}

define private void @tb_bootstrap_record_array_reverse___RECORD__(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array)
  %pairs = lshr i32 %len, 1
  %last = sub i32 %len, 1
  br label %loop
loop:
  %left = phi i32 [0, %entry], [%next, %swap]
  %more = icmp ult i32 %left, %pairs
  br i1 %more, label %swap, label %done
swap:
  %right = sub i32 %last, %left
  %data.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %a = getelementptr inbounds ptr, ptr %data, i32 %left
  %b = getelementptr inbounds ptr, ptr %data, i32 %right
  %av = load ptr, ptr %a
  %bv = load ptr, ptr %b
  store ptr %av, ptr %b
  store ptr %bv, ptr %a
  %owned.ptr = getelementptr inbounds %tb_bootstrap_record_array___RECORD__, ptr %array, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %af = getelementptr inbounds i8, ptr %owned, i32 %left
  %bf = getelementptr inbounds i8, ptr %owned, i32 %right
  %ao = load i8, ptr %af
  %bo = load i8, ptr %bf
  store i8 %ao, ptr %bf
  store i8 %bo, ptr %af
  %next = add i32 %left, 1
  br label %loop
done:
  ret void
}

define private ptr @tb_bootstrap_record_array_last___RECORD__(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array)
  %index = call i32 @tb_checked_array_index(i64 -1, i32 %len)
  %item = call ptr @tb_bootstrap_record_array_get___RECORD__(ptr %array, i32 %index)
  %copy = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %item)
  ret ptr %copy
}

define private void @tb_bootstrap_record_array_fill___RECORD__(ptr %array, ptr %value) {
entry:
  %len = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %done, label %first
first:
  ; The source may be any slot in this array. Keep the first copy as the template.
  %snapshot = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %value)
  call void @tb_bootstrap_record_array_release_slot___RECORD__(ptr %array, i32 0)
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %array, i32 0, ptr %snapshot, i1 true)
  br label %check
check:
  %index = phi i32 [ 1, %first ], [ %next, %replace ]
  %more = icmp slt i32 %index, %len
  br i1 %more, label %replace, label %done
replace:
  %copy = call ptr @tb_bootstrap_record_clone___RECORD__(ptr %snapshot)
  call void @tb_bootstrap_record_array_release_slot___RECORD__(ptr %array, i32 %index)
  call void @tb_bootstrap_record_array_set_owned___RECORD__(ptr %array, i32 %index, ptr %copy, i1 true)
  %next = add i32 %index, 1
  br label %check
done:
  ret void
}
