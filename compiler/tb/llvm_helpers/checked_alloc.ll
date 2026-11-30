define private ptr @tb_checked_alloc(i64 %bytes) {
entry:
  ; Empty records still need a distinct, releasable object.
  %empty = icmp eq i64 %bytes, 0
  %size = select i1 %empty, i64 1, i64 %bytes
  %storage = call ptr @malloc(i64 %size)
  %failed = icmp eq ptr %storage, null
  br i1 %failed, label %abort, label %done
abort:
  call void @abort()
  unreachable
done:
  ret ptr %storage
}
