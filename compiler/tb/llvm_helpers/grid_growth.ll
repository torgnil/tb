; The three grid types share the same header as their thread-pool snapshots.
%tb_grid = type { i32, i32, ptr, ptr }

define private void @tb_grid_reserve(ptr %grid, i32 %next) {
entry:
  %cap.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 1
  %cap = load i32, ptr %cap.ptr
  %data.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 2
  %owned.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 3
  %fits = icmp ule i32 %next, %cap
  br i1 %fits, label %done, label %grow
grow:
  %large = icmp ugt i32 %cap, 1073741823
  %twice = shl i32 %cap, 1
  %bounded = select i1 %large, i32 2147483647, i32 %twice
  %sparse = icmp ugt i32 %next, %bounded
  %capacity = select i1 %sparse, i32 %next, i32 %bounded
  %count = zext i32 %capacity to i64
  %bytes = mul i64 %count, 8
  %old.data = load ptr, ptr %data.ptr
  %new.data = call ptr @realloc(ptr %old.data, i64 %bytes)
  %data.failed = icmp eq ptr %new.data, null
  br i1 %data.failed, label %fail, label %grow.flags
grow.flags:
  store ptr %new.data, ptr %data.ptr
  %old.owned = load ptr, ptr %owned.ptr
  %new.owned = call ptr @realloc(ptr %old.owned, i64 %count)
  %owned.failed = icmp eq ptr %new.owned, null
  br i1 %owned.failed, label %fail, label %install
fail:
  call void @abort()
  unreachable
install:
  store ptr %new.owned, ptr %owned.ptr
  store i32 %capacity, ptr %cap.ptr
  br label %done
done:
  ret void
}

; The caller has checked len <= index < INT32_MAX and writes the target row.
define private void @tb_grid_grow(ptr %grid, i32 %index) {
entry:
  %len = load i32, ptr %grid
  %next = add i32 %index, 1
  call void @tb_grid_reserve(ptr %grid, i32 %next)
  %append = icmp eq i32 %index, %len
  br i1 %append, label %done, label %clear.gap
clear.gap:
  %data.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 2
  %owned.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 3
  %gap = sub i32 %index, %len
  %gap64 = zext i32 %gap to i64
  %gap.bytes = mul i64 %gap64, 8
  %data = load ptr, ptr %data.ptr
  %owned = load ptr, ptr %owned.ptr
  %gap.data = getelementptr inbounds ptr, ptr %data, i32 %len
  %gap.owned = getelementptr inbounds i8, ptr %owned, i32 %len
  call void @llvm.memset.p0.i64(ptr %gap.data, i8 0, i64 %gap.bytes, i1 false)
  call void @llvm.memset.p0.i64(ptr %gap.owned, i8 0, i64 %gap64, i1 false)
  br label %done
done:
  store i32 %next, ptr %grid
  ret void
}

define private void @tb_grid_extend(ptr %grid, ptr %source, ptr %clone.row) {
entry:
  %null = icmp eq ptr %source, null
  br i1 %null, label %done, label %check
check:
  %count = load i32, ptr %source
  %empty = icmp eq i32 %count, 0
  br i1 %empty, label %done, label %check.length
check.length:
  %len = load i32, ptr %grid
  %remaining = sub i32 2147483647, %len
  %invalid = icmp ugt i32 %count, %remaining
  br i1 %invalid, label %fail, label %reserve
fail:
  call void @abort()
  unreachable
reserve:
  %total = add i32 %len, %count
  call void @tb_grid_reserve(ptr %grid, i32 %total)
  ; Self-extension can move both buffers. Read the source after reserving.
  %src.ptr = getelementptr inbounds %tb_grid, ptr %source, i32 0, i32 2
  %src = load ptr, ptr %src.ptr
  %data.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  br label %copy
copy:
  %i = phi i32 [0, %reserve], [%next, %copy]
  %slot = getelementptr inbounds ptr, ptr %src, i32 %i
  %row = load ptr, ptr %slot
  %clone = call ptr %clone.row(ptr %row)
  %dest = add i32 %len, %i
  %out = getelementptr inbounds ptr, ptr %data, i32 %dest
  store ptr %clone, ptr %out
  %flag = getelementptr inbounds i8, ptr %owned, i32 %dest
  %present = icmp ne ptr %clone, null
  %byte = zext i1 %present to i8
  store i8 %byte, ptr %flag
  %next = add i32 %i, 1
  %finished = icmp eq i32 %next, %count
  br i1 %finished, label %commit, label %copy
commit:
  store i32 %total, ptr %grid
  br label %done
done:
  ret void
}

; The caller has checked the index. Transfer owned rows and copy borrowed rows
; before moving the remaining pointers and ownership flags together.
define private ptr @tb_grid_take_at(ptr %grid, i32 %index, ptr %clone.row) {
entry:
  %len = load i32, ptr %grid
  %last = sub i32 %len, 1
  %data.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 2
  %data = load ptr, ptr %data.ptr
  %owned.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 3
  %owned = load ptr, ptr %owned.ptr
  %slot = getelementptr inbounds ptr, ptr %data, i32 %index
  %row = load ptr, ptr %slot
  %flag.ptr = getelementptr inbounds i8, ptr %owned, i32 %index
  %flag = load i8, ptr %flag.ptr
  %borrowed = icmp eq i8 %flag, 0
  br i1 %borrowed, label %clone, label %remove
clone:
  %copy = call ptr %clone.row(ptr %row)
  br label %remove
remove:
  %result = phi ptr [%row, %entry], [%copy, %clone]
  %tail = sub i32 %last, %index
  %at.end = icmp eq i32 %tail, 0
  br i1 %at.end, label %finish, label %shift
shift:
  %to = zext i32 %index to i64
  %from = add i64 %to, 1
  %count = zext i32 %tail to i64
  call void @tb_array_move_owned_slots(ptr %data, ptr %owned, i64 %from, i64 %to, i64 %count)
  br label %finish
finish:
  %last.slot = getelementptr inbounds ptr, ptr %data, i32 %last
  %last.flag = getelementptr inbounds i8, ptr %owned, i32 %last
  store ptr null, ptr %last.slot
  store i8 0, ptr %last.flag
  store i32 %last, ptr %grid
  ret ptr %result
}
