; Constructors and resizes both request max(8, 2 * size + 1) slots.
define private i32 @tb_map_capacity(i32 %size) {
entry:
  %invalid = icmp slt i32 %size, 0
  br i1 %invalid, label %fail, label %compute
fail:
  call void @abort()
  unreachable
compute:
  %size64 = zext i32 %size to i64
  %twice = mul i64 %size64, 2
  %requested = add i64 %twice, 1
  %small = icmp ult i64 %requested, 8
  %at.least.min = select i1 %small, i64 8, i64 %requested
  %large = icmp ugt i64 %at.least.min, 2147483647
  %bounded = select i1 %large, i64 2147483647, i64 %at.least.min
  %cap = trunc i64 %bounded to i32
  ret i32 %cap
}

define private i1 @tb_map_needs_growth(i32 %len, i32 %cap) {
entry:
  %len64 = zext i32 %len to i64
  %cap64 = zext i32 %cap to i64
  %next = add i64 %len64, 1
  %load = mul i64 %next, 10
  %limit = mul i64 %cap64, 7
  %grow = icmp ugt i64 %load, %limit
  %at.max = icmp eq i32 %cap, 2147483647
  %exhausted = and i1 %grow, %at.max
  br i1 %exhausted, label %fail, label %done
fail:
  call void @abort()
  unreachable
done:
  ret i1 %grow
}
