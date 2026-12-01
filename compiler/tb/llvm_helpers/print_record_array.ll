define private i32 @tb_print_array___RECORD__(ptr %array) {
entry:
  call i32 (ptr, ...) @printf(ptr @.record.array.open)
  %len = call i32 @tb_bootstrap_record_array_length___RECORD__(ptr %array)
  br label %loop
loop:
  %i = phi i32 [0, %entry], [%next, %advance]
  %more = icmp slt i32 %i, %len
  br i1 %more, label %item, label %done
item:
  %first = icmp eq i32 %i, 0
  br i1 %first, label %read, label %separator
separator:
  call i32 (ptr, ...) @printf(ptr @.record.array.sep)
  br label %read
read:
  %record = call ptr @tb_bootstrap_record_array_get___RECORD__(ptr %array, i32 %i)
  %missing = icmp eq ptr %record, null
  br i1 %missing, label %absent, label %fields
absent:
  call i32 (ptr, ...) @printf(ptr @.record.array.null)
  br label %advance
fields:
__PRINT_FIELDS__
  br label %advance
advance:
  %next = add i32 %i, 1
  br label %loop
done:
  %result = call i32 (ptr, ...) @printf(ptr @.record.array.close)
  ret i32 %result
}
