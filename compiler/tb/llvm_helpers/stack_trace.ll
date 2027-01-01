; Store only pointers to static labels. Exception cleanup may longjmp across
; any number of native frames before the outermost handler prints the trace.
@__tb_trace_depth = thread_local global i32 0
@tb.trace.frames = private thread_local global [257 x ptr] zeroinitializer
@tb.trace.title = private constant [13 x i8] c"Stack trace:\00"
@tb.trace.omitted = private constant [25 x i8] c"  ... frames omitted ...\00"

define private void @tb.trace.dump() {
entry:
  %depth = load i32, ptr @__tb_trace_depth
  %empty = icmp eq i32 %depth, 0
  br i1 %empty, label %done, label %title
title:
  call i32 @puts(ptr @tb.trace.title)
  %overflow = icmp ugt i32 %depth, 256
  br i1 %overflow, label %deep, label %loop
deep:
  %leaf = load ptr, ptr getelementptr ([257 x ptr], ptr @tb.trace.frames, i32 0, i32 256)
  call i32 @puts(ptr %leaf)
  call i32 @puts(ptr @tb.trace.omitted)
  br label %loop
loop:
  %remaining = phi i32 [ %depth, %title ], [ 256, %deep ], [ %index, %loop ]
  %index = sub i32 %remaining, 1
  %slot = getelementptr inbounds [257 x ptr], ptr @tb.trace.frames, i32 0, i32 %index
  %label = load ptr, ptr %slot
  call i32 @puts(ptr %label)
  %more = icmp ne i32 %index, 0
  br i1 %more, label %loop, label %done
done:
  call i32 @fflush(ptr null)
  ret void
}

@tb.trace.index = private constant [26 x i8] c"array index out of bounds\00"

@tb.trace.zero = private constant [25 x i8] c"integer division by zero\00"

@tb.trace.overflow = private constant [26 x i8] c"integer division overflow\00"
