%tb_bootstrap_rc_header = type { i64, i64, i64 }
%tb_bootstrap_to_int_result = type { i64, i1 }
@tb_rt_sc = internal global i64 0
@tb_rt_sb = internal global i64 0
@tb_rt_xc = internal global i64 0
@tb_rt_xb = internal global i64 0
@tb_rt_ic = internal global i64 0
@tb_rt_ib = internal global i64 0
@tb_char_cache = internal global [256 x ptr] zeroinitializer

define private ptr @tb_retain(ptr %value) {
entry:
  %is.null = icmp eq ptr %value, null
  br i1 %is.null, label %done, label %retain
retain:
  %header = getelementptr inbounds i8, ptr %value, i64 -24
  %magic.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %header, i32 0, i32 0
  %magic = load i64, ptr %magic.ptr
  %is.managed = icmp eq i64 %magic, 6071506869271343153
  br i1 %is.managed, label %retain.managed, label %done
retain.managed:
  %refcount.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %header, i32 0, i32 1
  %refcount = atomicrmw add ptr %refcount.ptr, i64 1 seq_cst, align 8
  br label %done
done:
  ret ptr %value
}
define private void @tb_release(ptr %value) {
entry:
  %is.null = icmp eq ptr %value, null
  br i1 %is.null, label %done, label %release
release:
  %header = getelementptr inbounds i8, ptr %value, i64 -24
  %magic.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %header, i32 0, i32 0
  %magic = load i64, ptr %magic.ptr
  %is.managed = icmp eq i64 %magic, 6071506869271343153
  br i1 %is.managed, label %release.managed, label %done
release.managed:
  %refcount.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %header, i32 0, i32 1
  %refcount = atomicrmw sub ptr %refcount.ptr, i64 1 seq_cst, align 8
  %is.zero = icmp eq i64 %refcount, 1
  br i1 %is.zero, label %destroy, label %done
destroy:
  call void @free(ptr %header)
  br label %done
done:
  ret void
}
define ptr @tb_runtime_retain(ptr %value) {
entry:
  %retained = call ptr @tb_retain(ptr %value)
  ret ptr %retained
}
define void @tb_runtime_release(ptr %value) {
entry:
  call void @tb_release(ptr %value)
  ret void
}
define void @tb_runtime_longjmp(ptr %env, i32 %value) noreturn {
entry:
  call void @longjmp(ptr %env, i32 %value)
  unreachable
}
define private ptr @tb_string_new(i64 %length) {
entry:
  ; Reserve 24 bytes for the header and one for the terminator.
  ; The unsigned comparison also rejects negative signed lengths.
  %invalid.length = icmp ugt i64 %length, 9223372036854775782
  br i1 %invalid.length, label %invalid, label %allocate
invalid:
  call void @abort()
  unreachable
allocate:
  %total.size = add i64 %length, 25
  %allocation = call ptr @malloc(i64 %total.size)
  %allocation.failed = icmp eq ptr %allocation, null
  br i1 %allocation.failed, label %invalid, label %initialize
initialize:
  %magic.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %allocation, i32 0, i32 0
  %refcount.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %allocation, i32 0, i32 1
  %length.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %allocation, i32 0, i32 2
  store i64 6071506869271343153, ptr %magic.ptr
  store i64 1, ptr %refcount.ptr
  store i64 %length, ptr %length.ptr
  %payload = getelementptr inbounds i8, ptr %allocation, i64 24
  %terminator = getelementptr inbounds i8, ptr %payload, i64 %length
  store i8 0, ptr %terminator
  ret ptr %payload
}

; Byte lookup table for UTF-8 encoding in the embedded JSON module.
define private ptr @tb_nonzero_bytes() {
entry:
  %data = call ptr @tb_string_new(i64 255)
  br label %fill
fill:
  %i = phi i64 [0, %entry], [%next, %fill]
  %next = add i64 %i, 1
  %byte = trunc i64 %next to i8
  %slot = getelementptr inbounds i8, ptr %data, i64 %i
  store i8 %byte, ptr %slot
  %done = icmp eq i64 %next, 255
  br i1 %done, label %end, label %fill
end:
  ret ptr %data
}

define private i64 @tb_managed_string_length(ptr %src) {
entry:
  %is.null = icmp eq ptr %src, null
  br i1 %is.null, label %empty, label %read
empty:
  ret i64 0
read:
  %header = getelementptr inbounds i8, ptr %src, i64 -24
  %length.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %header, i32 0, i32 2
  %length = load i64, ptr %length.ptr
  ret i64 %length
}
define private i8 @tb_managed_string_byte_at_or_zero(ptr %src, i64 %index) {
entry:
  %is.null = icmp eq ptr %src, null
  br i1 %is.null, label %empty, label %read
empty:
  ret i8 0
read:
  %len = call i64 @tb_managed_string_length(ptr %src)
  %index.negative = icmp slt i64 %index, 0
  %index.from.end = add i64 %len, %index
  %index.effective = select i1 %index.negative, i64 %index.from.end, i64 %index
  %in.bounds.low = icmp sge i64 %index.effective, 0
  %in.bounds.high = icmp slt i64 %index.effective, %len
  %in.bounds = and i1 %in.bounds.low, %in.bounds.high
  br i1 %in.bounds, label %load, label %empty
load:
  %ch.ptr = getelementptr inbounds i8, ptr %src, i64 %index.effective
  %ch = load i8, ptr %ch.ptr
  ret i8 %ch
}
define private ptr @tb_managed_string_char_at(ptr %src, i64 %index) {
entry:
  %ch = call i8 @tb_managed_string_byte_at_or_zero(ptr %src, i64 %index)
  %is.empty = icmp eq i8 %ch, 0
  br i1 %is.empty, label %empty, label %copy
empty:
  %empty.data = call ptr @tb_string_new(i64 0)
  ret ptr %empty.data
copy:
  %data = call ptr @tb_bootstrap_cached_char(i8 %ch)
  ret ptr %data
}
define private ptr @tb_string_clone_len(ptr %source, i64 %length) {
entry:
  %buffer = call ptr @tb_string_new(i64 %length)
  call void @llvm.memcpy.p0.p0.i64(ptr %buffer, ptr %source, i64 %length, i1 false)
  %terminator = getelementptr inbounds i8, ptr %buffer, i64 %length
  store i8 0, ptr %terminator
  ret ptr %buffer
}
define private i1 @tb_bootstrap_is_space(i8 %ch) {
entry:
  %is.space = icmp eq i8 %ch, 32
  %is.tab = icmp eq i8 %ch, 9
  %is.nl = icmp eq i8 %ch, 10
  %is.cr = icmp eq i8 %ch, 13
  %space.or.tab = or i1 %is.space, %is.tab
  %nl.or.cr = or i1 %is.nl, %is.cr
  %result = or i1 %space.or.tab, %nl.or.cr
  ret i1 %result
}
define private ptr @tb_bootstrap_string_copy(ptr %src) {
entry:
  %len = call i64 @strlen(ptr %src)
  %bytes = add i64 %len, 1
  %sc.old = atomicrmw add ptr @tb_rt_sc, i64 1 seq_cst, align 8
  %sb.old = atomicrmw add ptr @tb_rt_sb, i64 %bytes seq_cst, align 8
  %data = call ptr @tb_string_clone_len(ptr %src, i64 %len)
  ret ptr %data
}
define private ptr @tb_bootstrap_string_empty() {
entry:
  %data = call ptr @tb_string_new(i64 0)
  ret ptr %data
}
define private i1 @tb_bootstrap_managed_string_equals(ptr %left, ptr %right) {
entry:
  %same.ptr = icmp eq ptr %left, %right
  br i1 %same.ptr, label %true, label %check.null
check.null:
  %left.null = icmp eq ptr %left, null
  %right.null = icmp eq ptr %right, null
  %has.null = or i1 %left.null, %right.null
  br i1 %has.null, label %false, label %lengths
lengths:
  %left.fast.len = call i64 @tb_managed_string_length(ptr %left)
  %right.fast.len = call i64 @tb_managed_string_length(ptr %right)
  br label %length.compare
length.compare:
  %len.match = icmp eq i64 %left.fast.len, %right.fast.len
  br i1 %len.match, label %loop.cond, label %false
loop.cond:
  %index = phi i64 [0, %length.compare], [%next.index, %loop.step]
  %keep.loop = icmp slt i64 %index, %left.fast.len
  br i1 %keep.loop, label %loop.body, label %true
loop.body:
  %left.ptr = getelementptr inbounds i8, ptr %left, i64 %index
  %left.ch = load i8, ptr %left.ptr
  %right.ptr = getelementptr inbounds i8, ptr %right, i64 %index
  %right.ch = load i8, ptr %right.ptr
  %match = icmp eq i8 %left.ch, %right.ch
  br i1 %match, label %loop.step, label %false
loop.step:
  %next.index = add i64 %index, 1
  br label %loop.cond
true:
  ret i1 true
false:
  ret i1 false
}
define private ptr @tb_bootstrap_cached_char(i8 %ch) {
entry:
  %index = zext i8 %ch to i64
  %slot = getelementptr inbounds [256 x ptr], ptr @tb_char_cache, i32 0, i64 %index
  %cached = load atomic ptr, ptr %slot seq_cst, align 8
  %has.cached = icmp ne ptr %cached, null
  br i1 %has.cached, label %reuse, label %create
reuse:
  %retained = call ptr @tb_retain(ptr %cached)
  ret ptr %retained
create:
  %data = call ptr @tb_string_new(i64 1)
  store i8 %ch, ptr %data
  %term = getelementptr inbounds i8, ptr %data, i64 1
  store i8 0, ptr %term
  ; The published allocation keeps its initial reference for the process-long cache.
  %publication = cmpxchg ptr %slot, ptr null, ptr %data seq_cst seq_cst, align 8
  %winner = extractvalue { ptr, i1 } %publication, 0
  %published = extractvalue { ptr, i1 } %publication, 1
  br i1 %published, label %published.owner, label %lost
published.owner:
  %owner = call ptr @tb_retain(ptr %data)
  ret ptr %owner
lost:
  call void @tb_release(ptr %data)
  %winner.owner = call ptr @tb_retain(ptr %winner)
  ret ptr %winner.owner
}
define private i8 @tb_bootstrap_string_byte_at_or_zero(ptr %src, i64 %index) {
entry:
  %len = call i64 @strlen(ptr %src)
  %index.negative = icmp slt i64 %index, 0
  %index.from.end = add i64 %len, %index
  %index.effective = select i1 %index.negative, i64 %index.from.end, i64 %index
  %in.bounds.low = icmp sge i64 %index.effective, 0
  %in.bounds.high = icmp slt i64 %index.effective, %len
  %in.bounds = and i1 %in.bounds.low, %in.bounds.high
  br i1 %in.bounds, label %load, label %empty
empty:
  ret i8 0
load:
  %ch.ptr = getelementptr inbounds i8, ptr %src, i64 %index.effective
  %ch = load i8, ptr %ch.ptr
  ret i8 %ch
}
define private ptr @tb_bootstrap_string_char_at(ptr %src, i64 %index) {
entry:
  %ch = call i8 @tb_bootstrap_string_byte_at_or_zero(ptr %src, i64 %index)
  %is.empty = icmp eq i8 %ch, 0
  br i1 %is.empty, label %empty, label %copy
empty:
  %empty.data = call ptr @tb_string_new(i64 0)
  ret ptr %empty.data
copy:
  %data = call ptr @tb_bootstrap_cached_char(i8 %ch)
  ret ptr %data
}
define private i1 @tb_bootstrap_string_is_alpha(ptr %src) {
entry:
  %ch = load i8, ptr %src
  %is.empty = icmp eq i8 %ch, 0
  br i1 %is.empty, label %false, label %len.check
len.check:
  %next.ptr = getelementptr inbounds i8, ptr %src, i64 1
  %next = load i8, ptr %next.ptr
  %len.ok = icmp eq i8 %next, 0
  br i1 %len.ok, label %check, label %false
check:
  %lower.lo = icmp sge i8 %ch, 97
  %lower.hi = icmp sle i8 %ch, 122
  %is.lower = and i1 %lower.lo, %lower.hi
  %upper.lo = icmp sge i8 %ch, 65
  %upper.hi = icmp sle i8 %ch, 90
  %is.upper = and i1 %upper.lo, %upper.hi
  %result = or i1 %is.lower, %is.upper
  ret i1 %result
false:
  ret i1 false
}
define private i1 @tb_bootstrap_string_is_digit(ptr %src) {
entry:
  %ch = load i8, ptr %src
  %is.empty = icmp eq i8 %ch, 0
  br i1 %is.empty, label %false, label %len.check
len.check:
  %next.ptr = getelementptr inbounds i8, ptr %src, i64 1
  %next = load i8, ptr %next.ptr
  %len.ok = icmp eq i8 %next, 0
  br i1 %len.ok, label %check, label %false
check:
  %digit.lo = icmp sge i8 %ch, 48
  %digit.hi = icmp sle i8 %ch, 57
  %result = and i1 %digit.lo, %digit.hi
  ret i1 %result
false:
  ret i1 false
}
define private i1 @tb_bootstrap_string_is_space(ptr %src) {
entry:
  %ch = load i8, ptr %src
  %is.empty = icmp eq i8 %ch, 0
  br i1 %is.empty, label %false, label %len.check
len.check:
  %next.ptr = getelementptr inbounds i8, ptr %src, i64 1
  %next = load i8, ptr %next.ptr
  %len.ok = icmp eq i8 %next, 0
  br i1 %len.ok, label %check, label %false
check:
  %result = call i1 @tb_bootstrap_is_space(i8 %ch)
  ret i1 %result
false:
  ret i1 false
}
define private i1 @tb_bootstrap_starts_with_at(ptr %src, ptr %prefix, i64 %start) {
entry:
  %src.len = call i64 @strlen(ptr %src)
  %prefix.len = call i64 @strlen(ptr %prefix)
  %start.nonneg = icmp sge i64 %start, 0
  %remaining = sub i64 %src.len, %start
  %fits = icmp sge i64 %remaining, %prefix.len
  %can.match = and i1 %start.nonneg, %fits
  br i1 %can.match, label %loop.cond, label %false
loop.cond:
  %index = phi i64 [0, %entry], [%next.index, %loop.step]
  %done = icmp eq i64 %index, %prefix.len
  br i1 %done, label %true, label %loop.body
loop.body:
  %src.offset = add i64 %start, %index
  %src.ptr = getelementptr inbounds i8, ptr %src, i64 %src.offset
  %src.ch = load i8, ptr %src.ptr
  %prefix.ptr = getelementptr inbounds i8, ptr %prefix, i64 %index
  %prefix.ch = load i8, ptr %prefix.ptr
  %same = icmp eq i8 %src.ch, %prefix.ch
  br i1 %same, label %loop.step, label %false
loop.step:
  %next.index = add i64 %index, 1
  br label %loop.cond
true:
  ret i1 true
false:
  ret i1 false
}
define private i1 @tb_bootstrap_starts_with(ptr %src, ptr %prefix) {
entry:
  %result = call i1 @tb_bootstrap_starts_with_at(ptr %src, ptr %prefix, i64 0)
  ret i1 %result
}
define private i1 @tb_bootstrap_ends_with(ptr %src, ptr %suffix) {
entry:
  %src.len = call i64 @strlen(ptr %src)
  %suffix.len = call i64 @strlen(ptr %suffix)
  %fits = icmp sge i64 %src.len, %suffix.len
  br i1 %fits, label %check, label %false
check:
  %start = sub i64 %src.len, %suffix.len
  %result = call i1 @tb_bootstrap_starts_with_at(ptr %src, ptr %suffix, i64 %start)
  ret i1 %result
false:
  ret i1 false
}
define private ptr @tb_bootstrap_substring_start(ptr %src, i64 %start) {
entry:
  %len = call i64 @strlen(ptr %src)
  %start.negative = icmp slt i64 %start, 0
  %start.from.end = add i64 %len, %start
  %start.adjusted = select i1 %start.negative, i64 %start.from.end, i64 %start
  %start.before.zero = icmp slt i64 %start.adjusted, 0
  %start.clamped.low = select i1 %start.before.zero, i64 0, i64 %start.adjusted
  %start.past.end = icmp sgt i64 %start.clamped.low, %len
  %start.clamped = select i1 %start.past.end, i64 %len, i64 %start.clamped.low
  %start.ptr = getelementptr inbounds i8, ptr %src, i64 %start.clamped
  %copy.len = sub i64 %len, %start.clamped
  %copy.value = call ptr @tb_string_clone_len(ptr %start.ptr, i64 %copy.len)
  ret ptr %copy.value
}
define private ptr @tb_bootstrap_substring_range(ptr %src, i64 %start, i64 %end) {
entry:
  %len = call i64 @strlen(ptr %src)
  %start.negative = icmp slt i64 %start, 0
  %start.from.end = add i64 %len, %start
  %start.adjusted = select i1 %start.negative, i64 %start.from.end, i64 %start
  %start.before.zero = icmp slt i64 %start.adjusted, 0
  %start.clamped.low = select i1 %start.before.zero, i64 0, i64 %start.adjusted
  %start.past.end = icmp sgt i64 %start.clamped.low, %len
  %start.clamped = select i1 %start.past.end, i64 %len, i64 %start.clamped.low
  %end.negative = icmp slt i64 %end, 0
  %end.from.end = add i64 %len, %end
  %end.adjusted = select i1 %end.negative, i64 %end.from.end, i64 %end
  %end.before.zero = icmp slt i64 %end.adjusted, 0
  %end.clamped.low = select i1 %end.before.zero, i64 0, i64 %end.adjusted
  %end.past.end = icmp sgt i64 %end.clamped.low, %len
  %end.clamped.high = select i1 %end.past.end, i64 %len, i64 %end.clamped.low
  %end.before.start = icmp slt i64 %end.clamped.high, %start.clamped
  %end.clamped = select i1 %end.before.start, i64 %start.clamped, i64 %end.clamped.high
  %slice.len = sub i64 %end.clamped, %start.clamped
  %slice.bytes = add i64 %slice.len, 1
  %data = call ptr @tb_string_new(i64 %slice.len)
  %src.ptr = getelementptr inbounds i8, ptr %src, i64 %start.clamped
  call void @llvm.memcpy.p0.p0.i64(ptr %data, ptr %src.ptr, i64 %slice.len, i1 false)
  %term = getelementptr inbounds i8, ptr %data, i64 %slice.len
  store i8 0, ptr %term
  ret ptr %data
}
define private i64 @tb_bootstrap_string_index_of(ptr %haystack, ptr %needle) {
entry:
  %needle.len = call i64 @strlen(ptr %needle)
  %is.empty = icmp eq i64 %needle.len, 0
  br i1 %is.empty, label %empty, label %setup
empty:
  ret i64 0
setup:
  %haystack.len = call i64 @strlen(ptr %haystack)
  %needle.longer = icmp sgt i64 %needle.len, %haystack.len
  br i1 %needle.longer, label %notfound, label %loop.cond
loop.cond:
  %index = phi i64 [0, %setup], [%next.index, %loop.step]
  %remaining = sub i64 %haystack.len, %index
  %can.match = icmp sge i64 %remaining, %needle.len
  br i1 %can.match, label %loop.body, label %notfound
loop.body:
  br label %cmp.cond
cmp.cond:
  %cmp.index = phi i64 [0, %loop.body], [%cmp.next, %cmp.step]
  %cmp.done = icmp eq i64 %cmp.index, %needle.len
  br i1 %cmp.done, label %found, label %cmp.body
cmp.body:
  %haystack.offset = add i64 %index, %cmp.index
  %haystack.ptr = getelementptr inbounds i8, ptr %haystack, i64 %haystack.offset
  %haystack.ch = load i8, ptr %haystack.ptr
  %needle.ptr = getelementptr inbounds i8, ptr %needle, i64 %cmp.index
  %needle.ch = load i8, ptr %needle.ptr
  %chars.match = icmp eq i8 %haystack.ch, %needle.ch
  br i1 %chars.match, label %cmp.step, label %loop.step
cmp.step:
  %cmp.next = add i64 %cmp.index, 1
  br label %cmp.cond
loop.step:
  %next.index = add i64 %index, 1
  br label %loop.cond
found:
  br label %count.cond
count.cond:
  %char.index = phi i64 [0, %found], [%next.char.index, %count.step]
  %byte.index = phi i64 [0, %found], [%next.byte.index, %count.step]
  %done.count = icmp eq i64 %byte.index, %index
  br i1 %done.count, label %count.done, label %count.body
count.body:
  %byte.ptr = getelementptr inbounds i8, ptr %haystack, i64 %byte.index
  %byte.value = load i8, ptr %byte.ptr
  %is.cont.mask = and i8 %byte.value, -64
  %is.cont = icmp eq i8 %is.cont.mask, -128
  %next.char.bump = add i64 %char.index, 1
  %next.char.index = select i1 %is.cont, i64 %char.index, i64 %next.char.bump
  %next.byte.index = add i64 %byte.index, 1
  br label %count.step
count.step:
  br label %count.cond
count.done:
  ret i64 %char.index
notfound:
  ret i64 -1
}
define private i64 @tb_bootstrap_string_index_of_char(ptr %haystack, i8 %needle) {
entry:
  br label %loop.cond
loop.cond:
  %char.index = phi i64 [0, %entry], [%next.char.index, %loop.step]
  %byte.index = phi i64 [0, %entry], [%next.byte.index, %loop.step]
  %byte.ptr = getelementptr inbounds i8, ptr %haystack, i64 %byte.index
  %byte.value = load i8, ptr %byte.ptr
  %is.end = icmp eq i8 %byte.value, 0
  br i1 %is.end, label %notfound, label %loop.body
loop.body:
  %is.match = icmp eq i8 %byte.value, %needle
  br i1 %is.match, label %found, label %loop.step
loop.step:
  %is.cont.mask = and i8 %byte.value, -64
  %is.cont = icmp eq i8 %is.cont.mask, -128
  %next.char.bump = add i64 %char.index, 1
  %next.char.index = select i1 %is.cont, i64 %char.index, i64 %next.char.bump
  %next.byte.index = add i64 %byte.index, 1
  br label %loop.cond
found:
  ret i64 %char.index
notfound:
  ret i64 -1
}
define private ptr @tb_skip_leading_space(ptr %src) {
entry:
  br label %scan
scan:
  %current = phi ptr [%src, %entry], [%next, %advance]
  %ch = load i8, ptr %current
  %space = call i1 @tb_bootstrap_is_space(i8 %ch)
  br i1 %space, label %advance, label %done
advance:
  %next = getelementptr inbounds i8, ptr %current, i64 1
  br label %scan
done:
  ret ptr %current
}
define private ptr @tb_bootstrap_trim_left(ptr %src) {
entry:
  %start = call ptr @tb_skip_leading_space(ptr %src)
  %length = call i64 @strlen(ptr %start)
  %result = call ptr @tb_string_clone_len(ptr %start, i64 %length)
  ret ptr %result
}
define private ptr @tb_bootstrap_trim_right(ptr %src) {
entry:
  %len = call i64 @strlen(ptr %src)
  %is.empty = icmp eq i64 %len, 0
  br i1 %is.empty, label %empty, label %loop.start
empty:
  %empty.copy = call ptr @tb_string_clone_len(ptr %src, i64 0)
  ret ptr %empty.copy
loop.start:
  %last = sub i64 %len, 1
  br label %loop.cond
loop.cond:
  %index = phi i64 [%last, %loop.start], [%next.index, %loop.step]
  %ch.ptr = getelementptr inbounds i8, ptr %src, i64 %index
  %ch = load i8, ptr %ch.ptr
  %is.space = call i1 @tb_bootstrap_is_space(i8 %ch)
  br i1 %is.space, label %loop.check, label %copy
loop.check:
  %at.start = icmp eq i64 %index, 0
  br i1 %at.start, label %all.space, label %loop.step
loop.step:
  %next.index = sub i64 %index, 1
  br label %loop.cond
all.space:
  %data.empty = call ptr @tb_string_new(i64 0)
  ret ptr %data.empty
copy:
  %copy.len = add i64 %index, 1
  %copy.bytes = add i64 %copy.len, 1
  %data = call ptr @tb_string_new(i64 %copy.len)
  call void @llvm.memcpy.p0.p0.i64(ptr %data, ptr %src, i64 %copy.len, i1 false)
  %term = getelementptr inbounds i8, ptr %data, i64 %copy.len
  store i8 0, ptr %term
  ret ptr %data
}
define private ptr @tb_bootstrap_trim(ptr %src) {
entry:
  %start = call ptr @tb_skip_leading_space(ptr %src)
  %right = call ptr @tb_bootstrap_trim_right(ptr %start)
  ret ptr %right
}
define private ptr @tb_bootstrap_string_replace(ptr %src, ptr %old, ptr %new) {
entry:
  %old.len = call i64 @strlen(ptr %old)
  %src.len = call i64 @strlen(ptr %src)
  %old.empty = icmp eq i64 %old.len, 0
  br i1 %old.empty, label %copy.src, label %search
search:
  %first = call ptr @strstr(ptr %src, ptr %old)
  %absent = icmp eq ptr %first, null
  br i1 %absent, label %copy.src, label %setup
copy.src:
  %src.copy = call ptr @tb_string_clone_len(ptr %src, i64 %src.len)
  ret ptr %src.copy
setup:
  %new.len = call i64 @strlen(ptr %new)
  %end = getelementptr inbounds i8, ptr %src, i64 %src.len
  br label %measure
measure:
  %match = phi ptr [%first, %setup], [%next.match, %measure]
  %length = phi i64 [%src.len, %setup], [%next.length, %measure]
  %without.old = sub i64 %length, %old.len
  %next.length = call i64 @tb_checked_string_append_length(i64 %without.old, i64 %new.len)
  %after = getelementptr inbounds i8, ptr %match, i64 %old.len
  %next.match = call ptr @strstr(ptr %after, ptr %old)
  %measured = icmp eq ptr %next.match, null
  br i1 %measured, label %alloc, label %measure
alloc:
  %data = call ptr @tb_string_new(i64 %next.length)
  br label %write
write:
  %cursor = phi ptr [%src, %alloc], [%rest, %write]
  %found = phi ptr [%first, %alloc], [%following, %write]
  %dest = phi ptr [%data, %alloc], [%next.dest, %write]
  %cursor.addr = ptrtoint ptr %cursor to i64
  %found.addr = ptrtoint ptr %found to i64
  %span = sub i64 %found.addr, %cursor.addr
  call void @llvm.memcpy.p0.p0.i64(ptr %dest, ptr %cursor, i64 %span, i1 false)
  %replacement = getelementptr inbounds i8, ptr %dest, i64 %span
  call void @llvm.memcpy.p0.p0.i64(ptr %replacement, ptr %new, i64 %new.len, i1 false)
  %next.dest = getelementptr inbounds i8, ptr %replacement, i64 %new.len
  %rest = getelementptr inbounds i8, ptr %found, i64 %old.len
  %following = call ptr @strstr(ptr %rest, ptr %old)
  %finished = icmp eq ptr %following, null
  br i1 %finished, label %tail, label %write
tail:
  %end.addr = ptrtoint ptr %end to i64
  %rest.addr = ptrtoint ptr %rest to i64
  %tail.len = sub i64 %end.addr, %rest.addr
  %tail.bytes = add i64 %tail.len, 1
  call void @llvm.memcpy.p0.p0.i64(ptr %next.dest, ptr %rest, i64 %tail.bytes, i1 false)
  ret ptr %data
}
define private i64 @tb_checked_string_append_length(i64 %left, i64 %right) {
entry:
  ; The managed header and trailing NUL require 25 extra bytes.
  %left.invalid = icmp ugt i64 %left, 9223372036854775782
  %remaining = sub i64 9223372036854775782, %left
  %right.invalid = icmp ugt i64 %right, %remaining
  %invalid = or i1 %left.invalid, %right.invalid
  br i1 %invalid, label %fail, label %sum
fail:
  call void @abort()
  unreachable
sum:
  %length = add i64 %left, %right
  ret i64 %length
}
define private ptr @tb_resize_unique_string(ptr %header, i64 %checked.length) {
entry:
  %size = add i64 %checked.length, 25
  %resized = call ptr @realloc(ptr %header, i64 %size)
  %failed = icmp eq ptr %resized, null
  br i1 %failed, label %fail, label %done
fail:
  call void @abort()
  unreachable
done:
  ret ptr %resized
}
define private ptr @tb_bootstrap_string_concat(ptr %left, ptr %right) {
entry:
  %left.len = call i64 @strlen(ptr %left)
  %right.len = call i64 @strlen(ptr %right)
  %total.len = call i64 @tb_checked_string_append_length(i64 %left.len, i64 %right.len)
  %total.bytes = add i64 %total.len, 1
  %xc.old = atomicrmw add ptr @tb_rt_xc, i64 1 seq_cst, align 8
  %xb.old = atomicrmw add ptr @tb_rt_xb, i64 %total.bytes seq_cst, align 8
  %data = call ptr @tb_string_new(i64 %total.len)
  call void @llvm.memcpy.p0.p0.i64(ptr %data, ptr %left, i64 %left.len, i1 false)
  %right.dst = getelementptr inbounds i8, ptr %data, i64 %left.len
  call void @llvm.memcpy.p0.p0.i64(ptr %right.dst, ptr %right, i64 %right.len, i1 false)
  %term = getelementptr inbounds i8, ptr %data, i64 %total.len
  store i8 0, ptr %term
  ret ptr %data
}
define private ptr @tb_bootstrap_string_append_consume(ptr %left, ptr %right) {
entry:
  %left.len = call i64 @tb_managed_string_length(ptr %left)
  %right.len = call i64 @strlen(ptr %right)
  %same.string = icmp eq ptr %left, %right
  %total.len = call i64 @tb_checked_string_append_length(i64 %left.len, i64 %right.len)
  %total.bytes = add i64 %total.len, 1
  %xc.old = atomicrmw add ptr @tb_rt_xc, i64 1 seq_cst, align 8
  %xb.old = atomicrmw add ptr @tb_rt_xb, i64 %total.bytes seq_cst, align 8
  %header = getelementptr inbounds i8, ptr %left, i64 -24
  %refcount.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %header, i32 0, i32 1
  %refcount = load atomic i64, ptr %refcount.ptr seq_cst, align 8
  %is.unique = icmp eq i64 %refcount, 1
  br i1 %is.unique, label %reuse, label %copy
reuse:
  %realloced = call ptr @tb_resize_unique_string(ptr %header, i64 %total.len)
  %data.reuse = getelementptr inbounds i8, ptr %realloced, i64 24
  %right.source.reuse = select i1 %same.string, ptr %data.reuse, ptr %right
  %length.ptr.reuse = getelementptr inbounds %tb_bootstrap_rc_header, ptr %realloced, i32 0, i32 2
  store i64 %total.len, ptr %length.ptr.reuse
  %right.dst.reuse = getelementptr inbounds i8, ptr %data.reuse, i64 %left.len
  call void @llvm.memcpy.p0.p0.i64(ptr %right.dst.reuse, ptr %right.source.reuse, i64 %right.len, i1 false)
  %term.reuse = getelementptr inbounds i8, ptr %data.reuse, i64 %total.len
  store i8 0, ptr %term.reuse
  ret ptr %data.reuse
copy:
  %data = call ptr @tb_string_new(i64 %total.len)
  call void @llvm.memcpy.p0.p0.i64(ptr %data, ptr %left, i64 %left.len, i1 false)
  %right.dst = getelementptr inbounds i8, ptr %data, i64 %left.len
  call void @llvm.memcpy.p0.p0.i64(ptr %right.dst, ptr %right, i64 %right.len, i1 false)
  %term = getelementptr inbounds i8, ptr %data, i64 %total.len
  store i8 0, ptr %term
  call void @tb_release(ptr %left)
  ret ptr %data
}
define private ptr @tb_bootstrap_string_append_int(ptr %left, i64 %value) {
entry:
  %left.len = call i64 @strlen(ptr %left)
  %right.len = call i64 @tb_bootstrap_int_decimal_length(i64 %value)
  %total.len = call i64 @tb_checked_string_append_length(i64 %left.len, i64 %right.len)
  %total.bytes = add i64 %total.len, 1
  %xc.old = atomicrmw add ptr @tb_rt_xc, i64 1 seq_cst, align 8
  %xb.old = atomicrmw add ptr @tb_rt_xb, i64 %total.bytes seq_cst, align 8
  %data = call ptr @tb_string_new(i64 %total.len)
  call void @llvm.memcpy.p0.p0.i64(ptr %data, ptr %left, i64 %left.len, i1 false)
  %right.dst = getelementptr inbounds i8, ptr %data, i64 %left.len
  call void @tb_bootstrap_write_int_decimal(ptr %right.dst, i64 %value)
  ret ptr %data
}
define private ptr @tb_bootstrap_string_append_int_consume(ptr %left, i64 %value) {
entry:
  %left.len = call i64 @tb_managed_string_length(ptr %left)
  %right.len = call i64 @tb_bootstrap_int_decimal_length(i64 %value)
  %total.len = call i64 @tb_checked_string_append_length(i64 %left.len, i64 %right.len)
  %total.bytes = add i64 %total.len, 1
  %xc.old = atomicrmw add ptr @tb_rt_xc, i64 1 seq_cst, align 8
  %xb.old = atomicrmw add ptr @tb_rt_xb, i64 %total.bytes seq_cst, align 8
  %header = getelementptr inbounds i8, ptr %left, i64 -24
  %refcount.ptr = getelementptr inbounds %tb_bootstrap_rc_header, ptr %header, i32 0, i32 1
  %refcount = load atomic i64, ptr %refcount.ptr seq_cst, align 8
  %is.unique = icmp eq i64 %refcount, 1
  br i1 %is.unique, label %reuse, label %copy
reuse:
  %realloced = call ptr @tb_resize_unique_string(ptr %header, i64 %total.len)
  %data.reuse = getelementptr inbounds i8, ptr %realloced, i64 24
  %length.ptr.reuse = getelementptr inbounds %tb_bootstrap_rc_header, ptr %realloced, i32 0, i32 2
  store i64 %total.len, ptr %length.ptr.reuse
  %right.dst.reuse = getelementptr inbounds i8, ptr %data.reuse, i64 %left.len
  call void @tb_bootstrap_write_int_decimal(ptr %right.dst.reuse, i64 %value)
  ret ptr %data.reuse
copy:
  %data = call ptr @tb_string_new(i64 %total.len)
  call void @llvm.memcpy.p0.p0.i64(ptr %data, ptr %left, i64 %left.len, i1 false)
  %right.dst = getelementptr inbounds i8, ptr %data, i64 %left.len
  call void @tb_bootstrap_write_int_decimal(ptr %right.dst, i64 %value)
  call void @tb_release(ptr %left)
  ret ptr %data
}
; __TB_TO_INT_HELPERS_BEGIN__
@.msg.to_int.invalid = private unnamed_addr constant [24 x i8] c"to_int: invalid integer\00"
define private void @tb_bootstrap_to_int_failure() {
entry:
  %handler = load ptr, ptr @__tb_exception_handler
  %has.handler = icmp ne ptr %handler, null
  br i1 %has.handler, label %unwind, label %fatal
unwind:
  %message = call ptr @tb_bootstrap_string_copy(ptr @.msg.to_int.invalid)
  store ptr %message, ptr @__tb_exception_message
  call void @longjmp(ptr %handler, i32 1)
  unreachable
fatal:
  call i32 @puts(ptr @.msg.to_int.invalid)
  call void @exit(i32 1)
  unreachable
}
define private %tb_bootstrap_to_int_result @tb_bootstrap_to_int_parse(ptr %src) {
entry:
  %src.null = icmp eq ptr %src, null
  br i1 %src.null, label %invalid, label %leading.start
leading.start:
  br label %leading.cond
leading.cond:
  %leading.index = phi i64 [0, %leading.start], [%leading.next, %leading.step]
  %leading.ptr = getelementptr inbounds i8, ptr %src, i64 %leading.index
  %leading.char = load i8, ptr %leading.ptr
  %leading.space = icmp eq i8 %leading.char, 32
  %leading.tab = icmp eq i8 %leading.char, 9
  %leading.lf = icmp eq i8 %leading.char, 10
  %leading.cr = icmp eq i8 %leading.char, 13
  %leading.vt = icmp eq i8 %leading.char, 11
  %leading.ff = icmp eq i8 %leading.char, 12
  %leading.ws.a = or i1 %leading.space, %leading.tab
  %leading.ws.b = or i1 %leading.lf, %leading.cr
  %leading.ws.c = or i1 %leading.vt, %leading.ff
  %leading.ws.d = or i1 %leading.ws.a, %leading.ws.b
  %leading.ws = or i1 %leading.ws.d, %leading.ws.c
  br i1 %leading.ws, label %leading.step, label %sign.check
leading.step:
  %leading.next = add i64 %leading.index, 1
  br label %leading.cond
sign.check:
  %negative = icmp eq i8 %leading.char, 45
  %positive = icmp eq i8 %leading.char, 43
  %has.sign = or i1 %negative, %positive
  %digit.start = zext i1 %has.sign to i64
  %digit.index.start = add i64 %leading.index, %digit.start
  br label %digits.cond
digits.cond:
  %index = phi i64 [%digit.index.start, %sign.check], [%next.index, %digits.next]
  %magnitude = phi i64 [0, %sign.check], [%next.magnitude, %digits.next]
  %has.digit = phi i1 [false, %sign.check], [true, %digits.next]
  %char.ptr = getelementptr inbounds i8, ptr %src, i64 %index
  %char = load i8, ptr %char.ptr
  %end = icmp eq i8 %char, 0
  br i1 %end, label %digits.done, label %classify
classify:
  %digit.low = icmp uge i8 %char, 48
  %digit.high = icmp ule i8 %char, 57
  %is.digit = and i1 %digit.low, %digit.high
  br i1 %is.digit, label %overflow.check, label %trailing.start
overflow.check:
  %digit.byte = sub i8 %char, 48
  %digit.value = zext i8 %digit.byte to i64
  %magnitude.too.large = icmp ugt i64 %magnitude, 922337203685477580
  %magnitude.at.limit = icmp eq i64 %magnitude, 922337203685477580
  %last.limit = select i1 %negative, i64 8, i64 7
  %digit.too.large = icmp ugt i64 %digit.value, %last.limit
  %limit.overflow = and i1 %magnitude.at.limit, %digit.too.large
  %overflow = or i1 %magnitude.too.large, %limit.overflow
  br i1 %overflow, label %invalid, label %digits.next
digits.next:
  %times.ten = mul i64 %magnitude, 10
  %next.magnitude = add i64 %times.ten, %digit.value
  %next.index = add i64 %index, 1
  br label %digits.cond
trailing.start:
  br label %trailing.cond
trailing.cond:
  %trailing.index = phi i64 [%index, %trailing.start], [%trailing.next, %trailing.step]
  %trailing.ptr = getelementptr inbounds i8, ptr %src, i64 %trailing.index
  %trailing.char = load i8, ptr %trailing.ptr
  %trailing.end = icmp eq i8 %trailing.char, 0
  %trailing.space = icmp eq i8 %trailing.char, 32
  %trailing.tab = icmp eq i8 %trailing.char, 9
  %trailing.lf = icmp eq i8 %trailing.char, 10
  %trailing.cr = icmp eq i8 %trailing.char, 13
  %trailing.vt = icmp eq i8 %trailing.char, 11
  %trailing.ff = icmp eq i8 %trailing.char, 12
  %trailing.ws.a = or i1 %trailing.space, %trailing.tab
  %trailing.ws.b = or i1 %trailing.lf, %trailing.cr
  %trailing.ws.c = or i1 %trailing.vt, %trailing.ff
  %trailing.ws.d = or i1 %trailing.ws.a, %trailing.ws.b
  %trailing.ws = or i1 %trailing.ws.d, %trailing.ws.c
  br i1 %trailing.end, label %digits.done, label %trailing.classify
trailing.classify:
  br i1 %trailing.ws, label %trailing.step, label %invalid
trailing.step:
  %trailing.next = add i64 %trailing.index, 1
  br label %trailing.cond
digits.done:
  br i1 %has.digit, label %success, label %invalid
success:
  %negative.value = sub i64 0, %magnitude
  %value = select i1 %negative, i64 %negative.value, i64 %magnitude
  %result.value = insertvalue %tb_bootstrap_to_int_result undef, i64 %value, 0
  %result.valid = insertvalue %tb_bootstrap_to_int_result %result.value, i1 true, 1
  ret %tb_bootstrap_to_int_result %result.valid
invalid:
  ret %tb_bootstrap_to_int_result zeroinitializer
}
; __TB_TO_INT_HELPERS_END__
define private i64 @tb_bootstrap_to_int_start(ptr %src, i64 %start) {
entry:
  %len = call i64 @strlen(ptr %src)
  %start.negative = icmp slt i64 %start, 0
  %start.from.end = add i64 %len, %start
  %start.adjusted = select i1 %start.negative, i64 %start.from.end, i64 %start
  %start.before.zero = icmp slt i64 %start.adjusted, 0
  %start.clamped.low = select i1 %start.before.zero, i64 0, i64 %start.adjusted
  %start.past.end = icmp sgt i64 %start.clamped.low, %len
  %index.start = select i1 %start.past.end, i64 %len, i64 %start.clamped.low
  br label %skip.cond
skip.cond:
  %skip.index = phi i64 [%index.start, %entry], [%skip.next, %skip.step]
  %skip.more = icmp slt i64 %skip.index, %len
  br i1 %skip.more, label %skip.body, label %sign.check
skip.body:
  %skip.ptr = getelementptr inbounds i8, ptr %src, i64 %skip.index
  %skip.ch = load i8, ptr %skip.ptr
  %is.space = icmp eq i8 %skip.ch, 32
  %is.tab = icmp eq i8 %skip.ch, 9
  %is.nl = icmp eq i8 %skip.ch, 10
  %is.cr = icmp eq i8 %skip.ch, 13
  %is.ws.a = or i1 %is.space, %is.tab
  %is.ws.b = or i1 %is.nl, %is.cr
  %is.ws = or i1 %is.ws.a, %is.ws.b
  br i1 %is.ws, label %skip.step, label %sign.check
skip.step:
  %skip.next = add i64 %skip.index, 1
  br label %skip.cond
sign.check:
  %parse.start = phi i64 [%skip.index, %skip.body], [%skip.index, %skip.cond]
  %has.sign.char = icmp slt i64 %parse.start, %len
  br i1 %has.sign.char, label %sign.body, label %parse.init
sign.body:
  %sign.ptr = getelementptr inbounds i8, ptr %src, i64 %parse.start
  %sign.ch = load i8, ptr %sign.ptr
  %is.minus = icmp eq i8 %sign.ch, 45
  %is.plus = icmp eq i8 %sign.ch, 43
  %is.signed = or i1 %is.minus, %is.plus
  %parse.index.start = select i1 %is.signed, i64 %parse.start, i64 %parse.start
  %parse.index.next = add i64 %parse.start, 1
  %parse.index = select i1 %is.signed, i64 %parse.index.next, i64 %parse.index.start
  br label %parse.init
parse.init:
  %negative = phi i1 [false, %sign.check], [%is.minus, %sign.body]
  %index0 = phi i64 [%parse.start, %sign.check], [%parse.index, %sign.body]
  br label %parse.cond
parse.cond:
  %index = phi i64 [%index0, %parse.init], [%next.index, %parse.step]
  %value = phi i64 [0, %parse.init], [%next.value, %parse.step]
  %keep.loop = icmp slt i64 %index, %len
  br i1 %keep.loop, label %parse.body, label %parse.done
parse.body:
  %digit.ptr = getelementptr inbounds i8, ptr %src, i64 %index
  %digit.ch = load i8, ptr %digit.ptr
  %digit.low = icmp sge i8 %digit.ch, 48
  %digit.high = icmp sle i8 %digit.ch, 57
  %is.digit = and i1 %digit.low, %digit.high
  br i1 %is.digit, label %parse.step, label %parse.done
parse.step:
  %digit.value = sub i8 %digit.ch, 48
  %digit.i64 = sext i8 %digit.value to i64
  %value.times10 = mul i64 %value, 10
  %next.value = add i64 %value.times10, %digit.i64
  %next.index = add i64 %index, 1
  br label %parse.cond
parse.done:
  %signed.value = sub i64 0, %value
  %result = select i1 %negative, i64 %signed.value, i64 %value
  ret i64 %result
}
define private i64 @tb_bootstrap_to_int_range(ptr %src, i64 %start, i64 %end) {
entry:
  %len = call i64 @strlen(ptr %src)
  %start.negative = icmp slt i64 %start, 0
  %start.from.end = add i64 %len, %start
  %start.adjusted = select i1 %start.negative, i64 %start.from.end, i64 %start
  %start.before.zero = icmp slt i64 %start.adjusted, 0
  %start.clamped.low = select i1 %start.before.zero, i64 0, i64 %start.adjusted
  %start.past.end = icmp sgt i64 %start.clamped.low, %len
  %start.clamped = select i1 %start.past.end, i64 %len, i64 %start.clamped.low
  %end.negative = icmp slt i64 %end, 0
  %end.from.end = add i64 %len, %end
  %end.adjusted = select i1 %end.negative, i64 %end.from.end, i64 %end
  %end.before.zero = icmp slt i64 %end.adjusted, 0
  %end.clamped.low = select i1 %end.before.zero, i64 0, i64 %end.adjusted
  %end.past.end = icmp sgt i64 %end.clamped.low, %len
  %end.clamped.high = select i1 %end.past.end, i64 %len, i64 %end.clamped.low
  %end.before.start = icmp slt i64 %end.clamped.high, %start.clamped
  %limit = select i1 %end.before.start, i64 %start.clamped, i64 %end.clamped.high
  br label %skip.cond
skip.cond:
  %skip.index = phi i64 [%start.clamped, %entry], [%skip.next, %skip.step]
  %skip.more = icmp slt i64 %skip.index, %limit
  br i1 %skip.more, label %skip.body, label %sign.check
skip.body:
  %skip.ptr = getelementptr inbounds i8, ptr %src, i64 %skip.index
  %skip.ch = load i8, ptr %skip.ptr
  %is.space = icmp eq i8 %skip.ch, 32
  %is.tab = icmp eq i8 %skip.ch, 9
  %is.nl = icmp eq i8 %skip.ch, 10
  %is.cr = icmp eq i8 %skip.ch, 13
  %is.ws.a = or i1 %is.space, %is.tab
  %is.ws.b = or i1 %is.nl, %is.cr
  %is.ws = or i1 %is.ws.a, %is.ws.b
  br i1 %is.ws, label %skip.step, label %sign.check
skip.step:
  %skip.next = add i64 %skip.index, 1
  br label %skip.cond
sign.check:
  %parse.start = phi i64 [%skip.index, %skip.body], [%skip.index, %skip.cond]
  %has.sign.char = icmp slt i64 %parse.start, %limit
  br i1 %has.sign.char, label %sign.body, label %parse.init
sign.body:
  %sign.ptr = getelementptr inbounds i8, ptr %src, i64 %parse.start
  %sign.ch = load i8, ptr %sign.ptr
  %is.minus = icmp eq i8 %sign.ch, 45
  %is.plus = icmp eq i8 %sign.ch, 43
  %is.signed = or i1 %is.minus, %is.plus
  %parse.index.next = add i64 %parse.start, 1
  %parse.index = select i1 %is.signed, i64 %parse.index.next, i64 %parse.start
  br label %parse.init
parse.init:
  %negative = phi i1 [false, %sign.check], [%is.minus, %sign.body]
  %index0 = phi i64 [%parse.start, %sign.check], [%parse.index, %sign.body]
  br label %parse.cond
parse.cond:
  %index = phi i64 [%index0, %parse.init], [%next.index, %parse.step]
  %value = phi i64 [0, %parse.init], [%next.value, %parse.step]
  %keep.loop = icmp slt i64 %index, %limit
  br i1 %keep.loop, label %parse.body, label %parse.done
parse.body:
  %digit.ptr = getelementptr inbounds i8, ptr %src, i64 %index
  %digit.ch = load i8, ptr %digit.ptr
  %digit.low = icmp sge i8 %digit.ch, 48
  %digit.high = icmp sle i8 %digit.ch, 57
  %is.digit = and i1 %digit.low, %digit.high
  br i1 %is.digit, label %parse.step, label %parse.done
parse.step:
  %digit.value = sub i8 %digit.ch, 48
  %digit.i64 = sext i8 %digit.value to i64
  %value.times10 = mul i64 %value, 10
  %next.value = add i64 %value.times10, %digit.i64
  %next.index = add i64 %index, 1
  br label %parse.cond
parse.done:
  %signed.value = sub i64 0, %value
  %result = select i1 %negative, i64 %signed.value, i64 %value
  ret i64 %result
}
define private i64 @tb_bootstrap_uint_decimal_length(i64 %value) {
entry:
  br label %digits.cond
digits.cond:
  %current = phi i64 [%value, %entry], [%next.current, %digits.step]
  %digits = phi i64 [1, %entry], [%next.digits, %digits.step]
  %has.more = icmp ugt i64 %current, 9
  br i1 %has.more, label %digits.step, label %done
digits.step:
  %next.current = udiv i64 %current, 10
  %next.digits = add i64 %digits, 1
  br label %digits.cond
done:
  ret i64 %digits
}
define private i64 @tb_bootstrap_int_decimal_length(i64 %value) {
entry:
  %is.negative = icmp slt i64 %value, 0
  %magnitude.neg = sub i64 0, %value
  %magnitude = select i1 %is.negative, i64 %magnitude.neg, i64 %value
  %digits = call i64 @tb_bootstrap_uint_decimal_length(i64 %magnitude)
  %sign.len = select i1 %is.negative, i64 1, i64 0
  %total.len = add i64 %digits, %sign.len
  ret i64 %total.len
}
; Write a magnitude backwards from the exclusive end, returning its first digit.
define private ptr @tb_write_uint_decimal_backwards(ptr %term, i64 %magnitude) {
entry:
  br label %digits.cond
digits.cond:
  %current = phi i64 [%magnitude, %entry], [%next.current, %digits.step]
  %write.ptr = phi ptr [%term, %entry], [%prev.ptr, %digits.step]
  %digit = urem i64 %current, 10
  %digit.ascii = add i64 %digit, 48
  %digit.byte = trunc i64 %digit.ascii to i8
  %prev.ptr = getelementptr inbounds i8, ptr %write.ptr, i64 -1
  store i8 %digit.byte, ptr %prev.ptr
  %has.more = icmp ugt i64 %current, 9
  br i1 %has.more, label %digits.step, label %digits.done
digits.step:
  %next.current = udiv i64 %current, 10
  br label %digits.cond
digits.done:
  ret ptr %prev.ptr
}
define private void @tb_bootstrap_write_int_decimal(ptr %dst, i64 %value) {
entry:
  %is.negative = icmp slt i64 %value, 0
  %magnitude.neg = sub i64 0, %value
  %magnitude = select i1 %is.negative, i64 %magnitude.neg, i64 %value
  %digit.count = call i64 @tb_bootstrap_uint_decimal_length(i64 %magnitude)
  %sign.len = select i1 %is.negative, i64 1, i64 0
  %total.len = add i64 %digit.count, %sign.len
  %term = getelementptr inbounds i8, ptr %dst, i64 %total.len
  store i8 0, ptr %term
  %first = call ptr @tb_write_uint_decimal_backwards(ptr %term, i64 %magnitude)
  br i1 %is.negative, label %write.sign, label %done
write.sign:
  store i8 45, ptr %dst
  br label %done
done:
  ret void
}
define private ptr @tb_bootstrap_int_to_base(i64 %value, i64 %shift) {
entry:
  %buffer = alloca [24 x i8], align 1
  %end = getelementptr inbounds i8, ptr %buffer, i64 23
  store i8 0, ptr %end
  %negative = icmp slt i64 %value, 0
  %negated = sub i64 0, %value
  %magnitude = select i1 %negative, i64 %negated, i64 %value
  %base = shl i64 1, %shift
  %mask = sub i64 %base, 1
  br label %digits
digits:
  %remaining = phi i64 [%magnitude, %entry], [%next, %digits]
  %cursor = phi ptr [%end, %entry], [%digit.ptr, %digits]
  %digit = and i64 %remaining, %mask
  %decimal = icmp ult i64 %digit, 10
  %offset = select i1 %decimal, i64 48, i64 87
  %code = add i64 %digit, %offset
  %byte = trunc i64 %code to i8
  %digit.ptr = getelementptr inbounds i8, ptr %cursor, i64 -1
  store i8 %byte, ptr %digit.ptr
  %next = lshr i64 %remaining, %shift
  %more = icmp ne i64 %next, 0
  br i1 %more, label %digits, label %sign
sign:
  br i1 %negative, label %minus, label %done
minus:
  %minus.ptr = getelementptr inbounds i8, ptr %digit.ptr, i64 -1
  store i8 45, ptr %minus.ptr
  br label %done
done:
  %start = phi ptr [%digit.ptr, %sign], [%minus.ptr, %minus]
  %text = call ptr @tb_bootstrap_string_copy(ptr %start)
  ret ptr %text
}
define private ptr @tb_bootstrap_int_to_string(i64 %value) {
entry:
  %len = call i64 @tb_bootstrap_int_decimal_length(i64 %value)
  %bytes = add i64 %len, 1
  %ic.old = atomicrmw add ptr @tb_rt_ic, i64 1 seq_cst, align 8
  %ib.old = atomicrmw add ptr @tb_rt_ib, i64 %bytes seq_cst, align 8
  %data = call ptr @tb_string_new(i64 %len)
  call void @tb_bootstrap_write_int_decimal(ptr %data, i64 %value)
  ret ptr %data
}
define private i1 @tb_bootstrap_has_flag(ptr %args, ptr %flag) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %args)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %missing
loop.body:
  %arg = call ptr @tb_bootstrap_string_array_get(ptr %args, i32 %index)
  %cmp = call i32 @strcmp(ptr %arg, ptr %flag)
  %matches = icmp eq i32 %cmp, 0
  br i1 %matches, label %found, label %loop.step
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
found:
  ret i1 true
missing:
  ret i1 false
}
define private ptr @tb_bootstrap_option_value(ptr %args, ptr %option) {
entry:
  %len = call i32 @tb_bootstrap_string_array_length(ptr %args)
  %option.len = call i64 @strlen(ptr %option)
  br label %loop.cond
loop.cond:
  %index = phi i32 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i32 %index, %len
  br i1 %keep.loop, label %loop.body, label %missing
loop.body:
  %arg = call ptr @tb_bootstrap_string_array_get(ptr %args, i32 %index)
  %cmp = call i32 @strcmp(ptr %arg, ptr %option)
  %exact = icmp eq i32 %cmp, 0
  br i1 %exact, label %exact.match, label %check.inline
exact.match:
  %value.index = add i32 %index, 1
  %has.value = icmp slt i32 %value.index, %len
  br i1 %has.value, label %return.next, label %missing
return.next:
  %value = call ptr @tb_bootstrap_string_array_get(ptr %args, i32 %value.index)
  ret ptr %value
check.inline:
  %arg.len = call i64 @strlen(ptr %arg)
  %long.enough = icmp sgt i64 %arg.len, %option.len
  br i1 %long.enough, label %check.prefix, label %loop.step
check.prefix:
  %prefix = call i1 @tb_bootstrap_starts_with(ptr %arg, ptr %option)
  br i1 %prefix, label %check.equals, label %loop.step
check.equals:
  %equals.ptr = getelementptr inbounds i8, ptr %arg, i64 %option.len
  %equals.byte = load i8, ptr %equals.ptr
  %is.equals = icmp eq i8 %equals.byte, 61
  br i1 %is.equals, label %return.inline, label %loop.step
return.inline:
  %inline.value = getelementptr inbounds i8, ptr %equals.ptr, i64 1
  ret ptr %inline.value
loop.step:
  %next.index = add i32 %index, 1
  br label %loop.cond
missing:
  %empty = call ptr @tb_string_new(i64 0)
  ret ptr %empty
}
define private i64 @tb_bootstrap_hash_string(ptr %value) {
entry:
  br label %loop
loop:
  %index = phi i64 [0, %entry], [%next.index, %body]
  %hash = phi i64 [5381, %entry], [%next.hash, %body]
  %char.ptr = getelementptr inbounds i8, ptr %value, i64 %index
  %char = load i8, ptr %char.ptr
  %done = icmp eq i8 %char, 0
  br i1 %done, label %exit, label %body
body:
  %char.ext = zext i8 %char to i64
  %hash.mul = mul i64 %hash, 33
  %next.hash = add i64 %hash.mul, %char.ext
  %next.index = add i64 %index, 1
  br label %loop
exit:
  ret i64 %hash
}
define private i64 @tb_bootstrap_hash_string_range(ptr %value, i64 %start, i64 %end) {
entry:
  br label %loop
loop:
  %index = phi i64 [%start, %entry], [%next.index, %body]
  %hash = phi i64 [5381, %entry], [%next.hash, %body]
  %done = icmp sge i64 %index, %end
  br i1 %done, label %exit, label %body
body:
  %char.ptr = getelementptr inbounds i8, ptr %value, i64 %index
  %char = load i8, ptr %char.ptr
  %char.ext = zext i8 %char to i64
  %hash.mul = mul i64 %hash, 33
  %next.hash = add i64 %hash.mul, %char.ext
  %next.index = add i64 %index, 1
  br label %loop
exit:
  ret i64 %hash
}
define private i1 @tb_bootstrap_managed_string_equals_range(ptr %managed, ptr %src, i64 %start, i64 %end) {
entry:
  %len = call i64 @tb_managed_string_length(ptr %managed)
  %range.len = sub i64 %end, %start
  %len.match = icmp eq i64 %len, %range.len
  br i1 %len.match, label %loop.cond, label %false
loop.cond:
  %index = phi i64 [0, %entry], [%next.index, %loop.step]
  %keep.loop = icmp slt i64 %index, %len
  br i1 %keep.loop, label %loop.body, label %true
loop.body:
  %managed.ptr = getelementptr inbounds i8, ptr %managed, i64 %index
  %managed.ch = load i8, ptr %managed.ptr
  %src.index = add i64 %start, %index
  %src.ptr = getelementptr inbounds i8, ptr %src, i64 %src.index
  %src.ch = load i8, ptr %src.ptr
  %match = icmp eq i8 %managed.ch, %src.ch
  br i1 %match, label %loop.step, label %false
loop.step:
  %next.index = add i64 %index, 1
  br label %loop.cond
true:
  ret i1 true
false:
  ret i1 false
}
define private i64 @tb_bootstrap_hash_int(i64 %value) {
entry:
  %mix1.shift = lshr i64 %value, 33
  %mix1 = xor i64 %value, %mix1.shift
  %mix2 = mul i64 %mix1, -49064778989728563
  %mix2.shift = lshr i64 %mix2, 33
  %mix3 = xor i64 %mix2, %mix2.shift
  %mix4 = mul i64 %mix3, -4265267296055464877
  %mix4.shift = lshr i64 %mix4, 33
  %hash = xor i64 %mix4, %mix4.shift
  ret i64 %hash
}
define private ptr @tb_bootstrap_split_char(ptr %src, i8 %sep) {
entry:
  %len = call i64 @strlen(ptr %src)
  br label %count.cond
count.cond:
  %count.index = phi i64 [0, %entry], [%count.next, %count.step]
  %count.parts = phi i64 [1, %entry], [%count.parts.next, %count.step]
  %count.keep = icmp slt i64 %count.index, %len
  br i1 %count.keep, label %count.body, label %count.done
count.body:
  %count.ch.ptr = getelementptr inbounds i8, ptr %src, i64 %count.index
  %count.ch = load i8, ptr %count.ch.ptr
  %count.is.sep = icmp eq i8 %count.ch, %sep
  %count.parts.bump = add i64 %count.parts, 1
  %count.parts.next = select i1 %count.is.sep, i64 %count.parts.bump, i64 %count.parts
  br label %count.step
count.step:
  %count.next = add i64 %count.index, 1
  br label %count.cond
count.done:
  %parts32 = call i32 @tb_checked_split_count(i64 %count.parts)
  %array = call ptr @tb_bootstrap_string_array_new(i32 %parts32)
  br label %fill.cond
fill.cond:
  %fill.index = phi i64 [0, %count.done], [%fill.next.char, %fill.step.char], [%fill.next.emit, %fill.step.emit]
  %fill.start = phi i64 [0, %count.done], [%fill.start.keep, %fill.step.char], [%fill.start.bump, %fill.step.emit]
  %fill.out = phi i32 [0, %count.done], [%fill.out.keep, %fill.step.char], [%fill.out.bump, %fill.step.emit]
  %fill.more = icmp ule i64 %fill.index, %len
  br i1 %fill.more, label %fill.body, label %fill.done
fill.body:
  %fill.at.end = icmp eq i64 %fill.index, %len
  br i1 %fill.at.end, label %fill.emit, label %fill.char
fill.char:
  %fill.ch.ptr = getelementptr inbounds i8, ptr %src, i64 %fill.index
  %fill.ch = load i8, ptr %fill.ch.ptr
  %fill.is.sep = icmp eq i8 %fill.ch, %sep
  br i1 %fill.is.sep, label %fill.emit, label %fill.step.char
fill.emit:
  %segment.len = sub i64 %fill.index, %fill.start
  %segment.data = call ptr @tb_string_new(i64 %segment.len)
  %segment.src = getelementptr inbounds i8, ptr %src, i64 %fill.start
  call void @llvm.memcpy.p0.p0.i64(ptr %segment.data, ptr %segment.src, i64 %segment.len, i1 false)
  %segment.term = getelementptr inbounds i8, ptr %segment.data, i64 %segment.len
  store i8 0, ptr %segment.term
  call void @tb_bootstrap_string_array_set_owned(ptr %array, i32 %fill.out, ptr %segment.data, i1 true)
  %fill.out.bump = add i32 %fill.out, 1
  %fill.start.bump = add i64 %fill.index, 1
  br label %fill.step.emit
fill.step.char:
  %fill.next.char = add i64 %fill.index, 1
  %fill.start.keep = add i64 %fill.start, 0
  %fill.out.keep = add i32 %fill.out, 0
  br label %fill.cond
fill.step.emit:
  %fill.next.emit = add i64 %fill.index, 1
  br label %fill.cond
fill.done:
  ret ptr %array
}
define private ptr @tb_bootstrap_split_string(ptr %src, ptr %sep) {
entry:
  %sep.len = call i64 @strlen(ptr %sep)
  %sep.empty = icmp eq i64 %sep.len, 0
  br i1 %sep.empty, label %split.chars, label %check.one
split.chars:
  %chars = call ptr @tb_bootstrap_split_chars(ptr %src)
  ret ptr %chars
check.one:
  %sep.one = icmp eq i64 %sep.len, 1
  br i1 %sep.one, label %split.one, label %generic
split.one:
  %sep.ch = load i8, ptr %sep
  %single = call ptr @tb_bootstrap_split_char(ptr %src, i8 %sep.ch)
  ret ptr %single
generic:
  br label %count.cond
count.cond:
  %count.cursor = phi ptr [%src, %generic], [%count.next.cursor, %count.step]
  %count.parts = phi i64 [1, %generic], [%count.next.parts, %count.step]
  %count.found = call ptr @strstr(ptr %count.cursor, ptr %sep)
  %count.done = icmp eq ptr %count.found, null
  br i1 %count.done, label %count.finish, label %count.step
count.step:
  %count.next.parts = add i64 %count.parts, 1
  %count.next.cursor = getelementptr inbounds i8, ptr %count.found, i64 %sep.len
  br label %count.cond
count.finish:
  %parts32 = call i32 @tb_checked_split_count(i64 %count.parts)
  %array = call ptr @tb_bootstrap_string_array_new(i32 %parts32)
  br label %fill.cond
fill.cond:
  %fill.cursor = phi ptr [%src, %count.finish], [%fill.next.cursor, %fill.step]
  %fill.out = phi i32 [0, %count.finish], [%fill.next.out, %fill.step]
  %fill.found = call ptr @strstr(ptr %fill.cursor, ptr %sep)
  %fill.done = icmp eq ptr %fill.found, null
  br i1 %fill.done, label %fill.tail, label %fill.body
fill.body:
  %fill.start.int = ptrtoint ptr %fill.cursor to i64
  %fill.found.int = ptrtoint ptr %fill.found to i64
  %fill.segment.len = sub i64 %fill.found.int, %fill.start.int
  %fill.segment.data = call ptr @tb_string_new(i64 %fill.segment.len)
  call void @llvm.memcpy.p0.p0.i64(ptr %fill.segment.data, ptr %fill.cursor, i64 %fill.segment.len, i1 false)
  %fill.segment.term = getelementptr inbounds i8, ptr %fill.segment.data, i64 %fill.segment.len
  store i8 0, ptr %fill.segment.term
  call void @tb_bootstrap_string_array_set_owned(ptr %array, i32 %fill.out, ptr %fill.segment.data, i1 true)
  %fill.next.cursor = getelementptr inbounds i8, ptr %fill.found, i64 %sep.len
  %fill.next.out = add i32 %fill.out, 1
  br label %fill.step
fill.tail:
  %fill.tail.len = call i64 @strlen(ptr %fill.cursor)
  %fill.tail.data = call ptr @tb_string_new(i64 %fill.tail.len)
  call void @llvm.memcpy.p0.p0.i64(ptr %fill.tail.data, ptr %fill.cursor, i64 %fill.tail.len, i1 false)
  %fill.tail.term = getelementptr inbounds i8, ptr %fill.tail.data, i64 %fill.tail.len
  store i8 0, ptr %fill.tail.term
  call void @tb_bootstrap_string_array_set_owned(ptr %array, i32 %fill.out, ptr %fill.tail.data, i1 true)
  ret ptr %array
fill.step:
  br label %fill.cond
}
