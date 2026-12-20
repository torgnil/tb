define private ptr @tb_bootstrap_num_to_string(%tb_bootstrap_num %num) {
entry:
  %value = extractvalue %tb_bootstrap_num %num, 0
  %scale = extractvalue %tb_bootstrap_num %num, 1
  %scale.negative = icmp slt i64 %scale, 0
  %scale.too.large = icmp sgt i64 %scale, 2147483647
  %scale.invalid = or i1 %scale.negative, %scale.too.large
  br i1 %scale.invalid, label %invalid.scale, label %valid.scale
invalid.scale:
  call void @abort()
  unreachable
valid.scale:
  %is.scale.zero = icmp eq i64 %scale, 0
  br i1 %is.scale.zero, label %whole, label %fractional
whole:
  %whole.only.text = call ptr @tb_bootstrap_int_to_string(i64 %value)
  ret ptr %whole.only.text
fractional:
  %is.neg = icmp slt i64 %value, 0
  %neg.value = sub i64 0, %value
  %abs.value = select i1 %is.neg, i64 %neg.value, i64 %value
  %large.scale = icmp sge i64 %scale, 20
  br i1 %large.scale, label %large.fraction, label %small.fraction
small.fraction:
  %factor = call i64 @tb_bootstrap_num_pow10(i64 %scale)
  %small.whole.value = udiv i64 %abs.value, %factor
  %small.fraction.value = urem i64 %abs.value, %factor
  br label %fraction.ready
large.fraction:
  br label %fraction.ready
fraction.ready:
  %whole.value = phi i64 [%small.whole.value, %small.fraction], [0, %large.fraction]
  %fraction.value = phi i64 [%small.fraction.value, %small.fraction], [%abs.value, %large.fraction]
  ; The validated scale fits in i32 and the magnitude has at most 19 digits.
  %whole.len = call i64 @tb_bootstrap_uint_decimal_length(i64 %whole.value)
  %sign.len = zext i1 %is.neg to i64
  %dot.index = add i64 %whole.len, %sign.len
  %fraction.start = add i64 %dot.index, 1
  %text.len = add i64 %fraction.start, %scale
  %data = call ptr @tb_string_new(i64 %text.len)
  br i1 %is.neg, label %write.minus, label %write.digits
write.minus:
  store i8 45, ptr %data
  br label %write.digits
write.digits:
  %dot = getelementptr inbounds i8, ptr %data, i64 %dot.index
  %whole.first = call ptr @tb_write_uint_decimal_backwards(ptr %dot, i64 %whole.value)
  store i8 46, ptr %dot
  %end = getelementptr inbounds i8, ptr %data, i64 %text.len
  %first = call ptr @tb_write_uint_decimal_backwards(ptr %end, i64 %fraction.value)
  %start = getelementptr inbounds i8, ptr %data, i64 %fraction.start
  br label %pad
pad:
  %cursor = phi ptr [%first, %write.digits], [%previous, %zero]
  %complete = icmp eq ptr %cursor, %start
  br i1 %complete, label %done, label %zero
zero:
  %previous = getelementptr inbounds i8, ptr %cursor, i64 -1
  store i8 48, ptr %previous
  br label %pad
done:
  ret ptr %data
}
