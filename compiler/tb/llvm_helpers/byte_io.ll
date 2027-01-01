declare i64 @fread(ptr, i64, i64, ptr)
declare i64 @fwrite(ptr, i64, i64, ptr)

@.bytes.rb = private constant [3 x i8] c"rb\00"
@.bytes.wb = private constant [3 x i8] c"wb\00"
@.bytes.read = private constant [28 x i8] c"read_bytes: unable to read \00"
@.bytes.write = private constant [30 x i8] c"write_bytes: unable to write \00"
@.bytes.range = private constant [39 x i8] c"write_bytes: value outside 0..255 for \00"
@.bytes.fmt = private constant [6 x i8] c"%s%s\0A\00"

define private void @tb_bytes_error(ptr %prefix, ptr %path, ptr %owned.path) noreturn {
entry:
  %handler = load ptr, ptr @__tb_exception_handler
  %caught = icmp ne ptr %handler, null
  br i1 %caught, label %raise, label %fatal
raise:
  %message = call ptr @tb_bootstrap_string_concat(ptr %prefix, ptr %path)
  call void @tb_release(ptr %owned.path)
  store ptr %message, ptr @__tb_exception_message
  call void @longjmp(ptr %handler, i32 1)
  unreachable
fatal:
  call i32 (ptr, ...) @printf(ptr @.bytes.fmt, ptr %prefix, ptr %path)
  call void @tb_release(ptr %owned.path)
  call void @exit(i32 1)
  unreachable
}

define private ptr @tb_read_bytes(ptr %path, ptr %owned.path) {
entry:
  %buffer = alloca [2048 x i8]
  %file = call ptr @fopen(ptr %path, ptr @.bytes.rb)
  %failed = icmp eq ptr %file, null
  br i1 %failed, label %error, label %setup
setup:
  %array = call ptr @tb_bootstrap_bool_array_new(i32 0)
  br label %read
read:
  %count = call i64 @fread(ptr %buffer, i64 1, i64 2048, ptr %file)
  %empty = icmp eq i64 %count, 0
  br i1 %empty, label %finish, label %reserve
reserve:
  %size = trunc i64 %count to i32
  %len = load i32, ptr %array
  %data = call ptr @tb_grow_bool_array(ptr %array, i32 %len, i32 %size)
  %dest = getelementptr i8, ptr %data, i32 %len
  call void @llvm.memcpy.p0.p0.i64(ptr %dest, ptr %buffer, i64 %count, i1 false)
  br label %read
finish:
  %status = call i32 @ferror(ptr %file)
  %closed = call i32 @fclose(ptr %file)
  %flags = or i32 %status, %closed
  %ok = icmp eq i32 %flags, 0
  br i1 %ok, label %done, label %discard
discard:
  call void @tb_bootstrap_bool_array_free(ptr %array)
  br label %error
error:
  call void @tb_bytes_error(ptr @.bytes.read, ptr %path, ptr %owned.path)
  unreachable
done:
  call void @tb_release(ptr %owned.path)
  ret ptr %array
}

define private void @tb_write_bytes(ptr %path, ptr %array, ptr %owned.path, ptr %owned.array, i1 %packed) {
entry:
  %buffer = alloca [2048 x i8]
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  %ready = or i1 %packed, %empty
  br i1 %ready, label %open, label %validate
; Opening in wb mode truncates immediately. Check every element first.
validate:
  %i = phi i32 [0, %entry], [%next, %valid]
  %value = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %i)
  %bad = icmp ugt i64 %value, 255
  br i1 %bad, label %invalid, label %valid
invalid:
  call void @tb_bootstrap_int_array_free(ptr %owned.array)
  call void @tb_bytes_error(ptr @.bytes.range, ptr %path, ptr %owned.path)
  unreachable
valid:
  %next = add i32 %i, 1
  %more = icmp ult i32 %next, %len
  br i1 %more, label %validate, label %open
open:
  %file = call ptr @fopen(ptr %path, ptr @.bytes.wb)
  %failed = icmp eq ptr %file, null
  br i1 %failed, label %error, label %start
start:
  br i1 %empty, label %finish, label %select.source
select.source:
  br i1 %packed, label %direct, label %chunk
direct:
  %data = call ptr @tb_byte_data(ptr %array)
  %length = zext i32 %len to i64
  %actual = call i64 @fwrite(ptr %data, i64 1, i64 %length, ptr %file)
  %failed.direct = icmp ne i64 %actual, %length
  br label %finish
chunk:
  %base = phi i32 [0, %select.source], [%end, %advance]
  %remaining = sub i32 %len, %base
  %small = icmp ult i32 %remaining, 2048
  %size = select i1 %small, i32 %remaining, i32 2048
  br label %pack
pack:
  %j = phi i32 [0, %chunk], [%step, %pack]
  %index = add i32 %base, %j
  %item = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %index)
  %byte = trunc i64 %item to i8
  %slot = getelementptr i8, ptr %buffer, i32 %j
  store i8 %byte, ptr %slot
  %step = add i32 %j, 1
  %again = icmp ult i32 %step, %size
  br i1 %again, label %pack, label %write
write:
  %count = zext i32 %size to i64
  %written = call i64 @fwrite(ptr %buffer, i64 1, i64 %count, ptr %file)
  %short = icmp ne i64 %written, %count
  br i1 %short, label %finish, label %advance
advance:
  %end = add i32 %base, %size
  %pending = icmp ult i32 %end, %len
  br i1 %pending, label %chunk, label %finish
finish:
  %partial = phi i1 [%failed.direct, %direct], [false, %start], [true, %write], [false, %advance]
  %status = call i32 @ferror(ptr %file)
  %closed = call i32 @fclose(ptr %file)
  %flags = or i32 %status, %closed
  %io = icmp ne i32 %flags, 0
  %failure = or i1 %partial, %io
  br i1 %failure, label %error, label %done
error:
  call void @tb_bootstrap_int_array_free(ptr %owned.array)
  call void @tb_bytes_error(ptr @.bytes.write, ptr %path, ptr %owned.path)
  unreachable
done:
  call void @tb_bootstrap_int_array_free(ptr %owned.array)
  call void @tb_release(ptr %owned.path)
  ret void
}

; Scalar bytes use zero-extended registers. Only the buffer holds packed i8 slots.
@.byte.range = private constant [27 x i8] c"byte: value outside 0..255\00"
@.byte.empty = private constant [1 x i8] zeroinitializer

define private i64 @tb_to_byte(i64 %value) {
entry:
  %bad = icmp ugt i64 %value, 255
  br i1 %bad, label %invalid, label %done
invalid:
  call void @tb_bytes_error(ptr @.byte.range, ptr @.byte.empty, ptr null)
  unreachable
done:
  ret i64 %value
}

define private ptr @tb_byte_data(ptr %array) {
entry:
  %slot = getelementptr inbounds %tb_bootstrap_bool_array, ptr %array, i32 0, i32 2
  %data = load ptr, ptr %slot
  ret ptr %data
}

define private i64 @tb_byte_get(ptr %array, i32 %index) {
entry:
  %data = call ptr @tb_byte_data(ptr %array)
  %slot = getelementptr inbounds i8, ptr %data, i32 %index
  %raw = load i8, ptr %slot
  %value = zext i8 %raw to i64
  ret i64 %value
}

define private void @tb_byte_set(ptr %array, i32 %index, i64 %value) {
entry:
  %data = call ptr @tb_byte_data(ptr %array)
  %slot = getelementptr inbounds i8, ptr %data, i32 %index
  %raw = trunc i64 %value to i8
  store i8 %raw, ptr %slot
  ret void
}

define private void @tb_byte_fill(ptr %array, i64 %value) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %done, label %fill
fill:
  %data = call ptr @tb_byte_data(ptr %array)
  %raw = trunc i64 %value to i8
  %count = zext i32 %len to i64
  call void @llvm.memset.p0.i64(ptr %data, i8 %raw, i64 %count, i1 false)
  br label %done
done:
  ret void
}

define private i32 @tb_byte_push(ptr %array, i64 %value) {
entry:
  %len = load i32, ptr %array
  %data = call ptr @tb_grow_bool_array(ptr %array, i32 %len, i32 1)
  call void @tb_byte_set(ptr %array, i32 %len, i64 %value)
  %next = add i32 %len, 1
  ret i32 %next
}

define private ptr @tb_to_bytes(ptr %array, ptr %owned) {
entry:
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %result = call ptr @tb_bootstrap_bool_array_new(i32 %len)
  br label %test
test:
  %i = phi i32 [0, %entry], [%next, %store]
  %more = icmp ult i32 %i, %len
  br i1 %more, label %check, label %done
check:
  %value = call i64 @tb_bootstrap_int_array_get(ptr %array, i32 %i)
  %bad = icmp ugt i64 %value, 255
  br i1 %bad, label %invalid, label %store
invalid:
  call void @tb_bootstrap_bool_array_free(ptr %result)
  call void @tb_bootstrap_int_array_free(ptr %owned)
  call void @tb_bytes_error(ptr @.byte.range, ptr @.byte.empty, ptr null)
  unreachable
store:
  call void @tb_byte_set(ptr %result, i32 %i, i64 %value)
  %next = add i32 %i, 1
  br label %test
done:
  call void @tb_bootstrap_int_array_free(ptr %owned)
  ret ptr %result
}

define private ptr @tb_to_ints(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %result = call ptr @tb_bootstrap_int_array_new(i32 %len)
  br label %test
test:
  %i = phi i32 [0, %entry], [%next, %store]
  %more = icmp ult i32 %i, %len
  br i1 %more, label %store, label %done
store:
  %value = call i64 @tb_byte_get(ptr %array, i32 %i)
  call void @tb_bootstrap_int_array_set(ptr %result, i32 %i, i64 %value)
  %next = add i32 %i, 1
  br label %test
done:
  ret ptr %result
}

define private i1 @tb_byte_equals(ptr %a, ptr %b) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %a)
  %other = call i32 @tb_bootstrap_bool_array_length(ptr %b)
  %same = icmp eq i32 %len, %other
  br i1 %same, label %test, label %no
test:
  %i = phi i32 [0, %entry], [%next, %compare]
  %more = icmp ult i32 %i, %len
  br i1 %more, label %compare, label %yes
compare:
  %x = call i64 @tb_byte_get(ptr %a, i32 %i)
  %y = call i64 @tb_byte_get(ptr %b, i32 %i)
  %match = icmp eq i64 %x, %y
  %next = add i32 %i, 1
  br i1 %match, label %test, label %no
yes:
  ret i1 true
no:
  ret i1 false
}

define private i1 @tb_byte_contains(ptr %array, i64 %needle) {
entry:
  %i = call i64 @tb_byte_index_of(ptr %array, i64 %needle)
  %found = icmp sge i64 %i, 0
  ret i1 %found
}

define private i64 @tb_byte_last(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %empty.abort, label %nonempty
empty.abort:
  call void @abort()
  unreachable
nonempty:
  %last.index = sub i32 %len, 1
  %value = call i64 @tb_byte_get(ptr %array, i32 %last.index)
  ret i64 %value
}

define private i64 @tb_byte_index_of(ptr %array, i64 %needle) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %notfound
loop.body:
  %item = call i64 @tb_byte_get(ptr %array, i32 %index)
  %matches = icmp eq i64 %item, %needle
  br i1 %matches, label %found, label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
found:
  %found.index = sext i32 %index to i64
  ret i64 %found.index
notfound:
  ret i64 -1
}

define private i64 @tb_byte_sum(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %sum = phi i64 [0, %entry], [%next.sum, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %done
loop.body:
  %value = call i64 @tb_byte_get(ptr %array, i32 %index)
  %next.sum = add i64 %sum, %value
  br label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
done:
  ret i64 %sum
}

define private i64 @tb_byte_pop(ptr %array) {
entry:
  %len = call i32 @tb_bootstrap_bool_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %zero, label %pop
zero:
  ret i64 0
pop:
  %last = sub i32 %len, 1
  %value = call i64 @tb_byte_get(ptr %array, i32 %last)
  store i32 %last, ptr %array
  ret i64 %value
}
