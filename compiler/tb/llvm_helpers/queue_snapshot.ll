; A queue owns every nested value, even when the source borrows it.
define private ptr __SNAPSHOT__(ptr %source) {
entry:
  %len = call i32 __LENGTH__(ptr %source)
  %result = call ptr __NEW__(i32 %len)
  br label %loop
loop:
  %i = phi i32 [0, %entry], [%next, %store]
  %done = icmp eq i32 %i, %len
  br i1 %done, label %finish, label %read
read:
  %item = call ptr __GET__(ptr %source, i32 %i)
  %missing = icmp eq ptr %item, null
  br i1 %missing, label %store, label %copy
copy:
  %owned = call ptr __COPY__(ptr %item)
  br label %store
store:
  %value = phi ptr [null, %read], [%owned, %copy]
  %present = xor i1 %missing, true
  call void __SET__(ptr %result, i32 %i, ptr %value, i1 %present)
  %next = add i32 %i, 1
  br label %loop
finish:
  ret ptr %result
}
