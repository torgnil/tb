define private i64 __MAP_KEY_HASH_NAME__(ptr %value) {
entry:
  %len32 = call i32 @tb_bootstrap_int_array_length(ptr %value)
  %len = sext i32 %len32 to i64
  %hash.seed.raw = mul i64 5381, 33
  %hash.seed = add i64 %hash.seed.raw, %len
  br label %loop
loop:
  %index = phi i32 [0, %entry], [%next.index, %body]
  %hash = phi i64 [%hash.seed, %entry], [%next.hash, %body]
  %done = icmp sge i32 %index, %len32
  br i1 %done, label %exit, label %body
body:
  %item = call i64 @tb_bootstrap_int_array_get(ptr %value, i32 %index)
  %hash.item = mul i64 %hash, 33
  %next.hash = add i64 %hash.item, %item
  %next.index = add i32 %index, 1
  br label %loop
exit:
  ret i64 %hash
}
