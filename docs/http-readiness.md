# Public HTTP server readiness

**Public HTTP serving is unsupported.** tb has no built-in HTTP listener or
request parser. A thread pool can run handlers, but it does not isolate a
request failure or enforce a resource budget.

## What the runtime covers

| Area | Current behavior | Implication for a server |
| --- | --- | --- |
| Bounds and allocation | [Array indexing](../compiler/tb/llvm_helpers/array_index.ll), [checked allocation](../compiler/tb/llvm_helpers/checked_alloc.ll) and [string growth](../compiler/tb/llvm_helpers/string_base.ll) can abort the process. | A handler cannot catch an abort. Validate sizes before allocating and isolate worker failure. |
| Ownership | The [language reference](tb.md) describes cleanup for recognized temporaries and exception paths. Foreign handles require explicit cleanup. | Verify resource release on every exit, including disconnects and timeouts. |
| Concurrency | [Thread pools](../compiler/tb/runtime/thread_pool_runtime.c) limit workers but enqueue tasks without a capacity check. Array snapshots consume additional memory. | Reserve capacity before submission or copying arguments. Keep shared state read-only while workers use it. |
| Waiting | A future's `wait_for` uses the wall clock and does not cancel work. Releasing the last pool handle waits for workers. | A timed-out task still consumes capacity until it stops. Shutdown can block on it. |

[Fixtures 1246](../tests/fixtures/1246.tb) and [1247](../tests/fixtures/1247.tb)
exercise concurrent results and exceptions. [Fixture 1249](../tests/fixtures/1249.tb)
covers shared reads and [1251](../tests/fixtures/1251.tb) covers nested string
temporaries. These tests do not establish bounded memory use over a server's
lifetime.

## Foreign-code boundary

Treat linked native code as trusted code with full access to the process.
For a future adapter, keep sockets, TLS and parsing in a maintained HTTP
implementation. Pass validated data to tb with explicit byte lengths. Reject
embedded NULs before converting text to native tb strings. Keep binary bodies
in length-aware storage.

For each buffer or handle, specify who owns it, which thread may use it and
which operation releases it. Copy borrowed data before the callback returns
if a task can outlive it. Release native resources exactly once on success,
error, cancellation or disconnect. Translate errors at the boundary so a tb
exception never jumps across a native frame that still owns resources.

## Proposed acceptance profile

These are illustrative test budgets for a small, buffered service. tb enforces
none of them. The categories follow [OWASP guidance on request size, timeouts
and load limits](https://cheatsheetseries.owasp.org/cheatsheets/Denial_of_Service_Cheat_Sheet.html).
Choose deployment values from measured workloads.

| Scope | Proposed limit | On exhaustion |
| --- | --- | --- |
| Request target and headers | 8 KiB target, 64 fields, 16 KiB total headers | Reject before dispatch. |
| Request body | 1 MiB each for received and decoded body bytes | Count incrementally even without a declared length. Stop before buffering excess bytes. |
| Time | 5 s for headers, 30 s total from first byte through response, 10 s idle between requests | Use monotonic deadlines. Stop I/O and cancel work or terminate an isolated worker. |
| Per service instance | 64 open connections, 8 active handlers, 16 queued requests | Refuse excess work before creating a task. Keep timed-out work counted until it exits. |
| Buffered data | 1 MiB response per request, 32 MiB aggregate for request and response buffers including copies | Reserve bytes before allocation and release the reservation with the buffer. |

Before changing the support status, test the actual adapter at, below and
above each limit. Include slow reads, disconnected clients, queue saturation
and worker failure. Verify that outstanding tasks, handles and buffer
reservations return to baseline after draining, and that repeated failures
leave the service able to accept new requests.
