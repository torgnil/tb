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
  %array = call ptr @tb_bootstrap_int_array_new(i32 0)
  br label %read
read:
  %count = call i64 @fread(ptr %buffer, i64 1, i64 2048, ptr %file)
  %empty = icmp eq i64 %count, 0
  br i1 %empty, label %finish, label %reserve
reserve:
  %size = trunc i64 %count to i32
  %slots = call ptr @tb_int_array_append_slots(ptr %array, i32 %size)
  br label %expand
expand:
  %i = phi i64 [0, %reserve], [%next, %expand]
  %src = getelementptr i8, ptr %buffer, i64 %i
  %byte = load i8, ptr %src
  %value = zext i8 %byte to i64
  %dest = getelementptr i64, ptr %slots, i64 %i
  store i64 %value, ptr %dest
  %next = add i64 %i, 1
  %more = icmp ult i64 %next, %count
  br i1 %more, label %expand, label %read
finish:
  %status = call i32 @ferror(ptr %file)
  %closed = call i32 @fclose(ptr %file)
  %flags = or i32 %status, %closed
  %ok = icmp eq i32 %flags, 0
  br i1 %ok, label %done, label %discard
discard:
  call void @tb_bootstrap_int_array_free(ptr %array)
  br label %error
error:
  call void @tb_bytes_error(ptr @.bytes.read, ptr %path, ptr %owned.path)
  unreachable
done:
  call void @tb_release(ptr %owned.path)
  ret ptr %array
}

define private void @tb_write_bytes(ptr %path, ptr %array, ptr %owned.path, ptr %owned.array) {
entry:
  %buffer = alloca [2048 x i8]
  %len = call i32 @tb_bootstrap_int_array_length(ptr %array)
  %empty = icmp eq i32 %len, 0
  br i1 %empty, label %open, label %validate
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
  br i1 %empty, label %finish, label %chunk
chunk:
  %base = phi i32 [0, %start], [%end, %advance]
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
  %partial = phi i1 [false, %start], [true, %write], [false, %advance]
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
