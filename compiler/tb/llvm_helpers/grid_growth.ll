; The three grid types share the same header as their thread-pool snapshots.
%tb_grid = type { i32, i32, ptr, ptr }

; The caller has checked len <= index < INT32_MAX and writes the target row.
define private void @tb_grid_grow(ptr %grid, i32 %index) {
entry:
  %len = load i32, ptr %grid
  %next = add i32 %index, 1
  %cap.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 1
  %cap = load i32, ptr %cap.ptr
  %data.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 2
  %owned.ptr = getelementptr inbounds %tb_grid, ptr %grid, i32 0, i32 3
  %fits = icmp ule i32 %next, %cap
  br i1 %fits, label %check.gap, label %grow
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
  br label %check.gap
check.gap:
  %append = icmp eq i32 %index, %len
  br i1 %append, label %done, label %clear.gap
clear.gap:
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
