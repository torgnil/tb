@.fmt.int.array.map.open = private unnamed_addr constant [2 x i8] c"{\00"
@.fmt.int.array.map.close = private unnamed_addr constant [3 x i8] c"}\0A\00"
@.fmt.int.array.map.key = private unnamed_addr constant [7 x i8] c"%lld: \00"
@.fmt.int.array.map.row.close = private unnamed_addr constant [2 x i8] c"]\00"

define private i32 @tb_print_int_array_map(ptr %map) {
entry:
  call i32 (ptr, ...) @printf(ptr @.fmt.int.array.map.open)
  %missing = icmp eq ptr %map, null
  br i1 %missing, label %done, label %read
read:
  %len = call i32 __MAP_LENGTH_NAME__(ptr %map)
  %keys.ptr = getelementptr inbounds __MAP_STRUCT__, ptr %map, i32 0, i32 1
  %keys = load ptr, ptr %keys.ptr
  %values.ptr = getelementptr inbounds __MAP_STRUCT__, ptr %map, i32 0, i32 2
  %values = load ptr, ptr %values.ptr
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %read], [%next.index, %print.entry]
  %has.entry = icmp slt i32 %index, %len
  br i1 %has.entry, label %loop.body, label %done
loop.body:
  %first = icmp eq i32 %index, 0
  br i1 %first, label %print.entry, label %print.separator
print.separator:
  call i32 (ptr, ...) @printf(ptr @.fmt.array.sep)
  br label %print.entry
print.entry:
  %key.slot = getelementptr inbounds i64, ptr %keys, i32 %index
  %key = load i64, ptr %key.slot
  %value.slot = getelementptr inbounds ptr, ptr %values, i32 %index
  %row = load ptr, ptr %value.slot
  call i32 (ptr, ...) @printf(ptr @.fmt.int.array.map.key, i64 %key)
  call i32 @tb_bootstrap_print_int_array_with_close(ptr %row, ptr @.fmt.int.array.map.row.close)
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  %close = call i32 (ptr, ...) @printf(ptr @.fmt.int.array.map.close)
  ret i32 %close
}
