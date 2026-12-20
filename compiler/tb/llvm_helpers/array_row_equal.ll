define private i1 @tb_row_equal___NAME__(ptr %a, ptr %b) {
entry:
  %len = call i32 __LENGTH__(ptr %a)
  %other = call i32 __LENGTH__(ptr %b)
  %same.length = icmp eq i32 %len, %other
  br i1 %same.length, label %check, label %different
check:
  %index = phi i32 [ 0, %entry ], [ %next, %compare ]
  %more = icmp slt i32 %index, %len
  br i1 %more, label %compare, label %equal
compare:
  %x = call __TYPE__ __GET__(ptr %a, i32 %index)
  %y = call __TYPE__ __GET__(ptr %b, i32 %index)
__COMPARE__
  %next = add i32 %index, 1
  br i1 %same, label %check, label %different
equal:
  ret i1 true
different:
  ret i1 false
}
