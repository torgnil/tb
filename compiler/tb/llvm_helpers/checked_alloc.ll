define private ptr @tb_checked_alloc(i64 %bytes) {
entry:
  %storage = call ptr @malloc(i64 %bytes)
  %failed = icmp eq ptr %storage, null
  br i1 %failed, label %abort, label %done
abort:
  call void @abort()
  unreachable
done:
  ret ptr %storage
}
