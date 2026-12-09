# Third pass: account for the missing 26.9 seconds before changing the pipeline

## Quantitative constraint (two 5 GiB runs per mode)

| Quantity | Sync | Async | Delta |
|---|---:|---:|---:|
| Reclaim elapsed s | 18.476187 | 45.393998 | +26.917811 |
| Requester CPU s | 18.223165 | 29.032270 | +10.809105 |
| Elapsed minus requester CPU s | 0.253022 | 16.361728 | +16.108706 |

The latter delta is about 59.8% of extra elapsed time. It is not a measured scheduler wait breakdown: it includes all off-CPU time (including sleep, preemption and accounting uncertainty). Global async_wait_ns delta is 16.785056217 s, close in scale but not equal; it is wall time around waits, can contain on-CPU wakeup work and unrelated reclaimers. Do not add global queue/work/wait times to requester CPU.

Normalize to 81,879 async batches (~32 pages per batch):
- sync whole reclaim wall ~226 us per equivalent batch; requester CPU ~223 us.
- async whole reclaim wall ~554 us per batch; requester CPU ~355 us.
- global worker elapsed ~277 us/batch, queue ~307 us/batch, wait ~205 us/batch.
- requester net CPU increase ~132 us/batch (~4.12 us per 4 KiB page for ~2.62 million pages), **even though codec work moved out of this thread**. Extra requester CPU work or lower on-CPU execution rate must account for more than this net difference if compression was truly offloaded. The redundant lease alone has no measured cost yet.
- worker elapsed alone exceeds the entire synchronous reclaim per equivalent batch. It may include time descheduled, so it is not evidence of a slower codec.

## Further verified code distinctions

0006 introduces zstd_encoder_compress() wrapping __zstd_compress(). The synchronous memcomp_compress_ctx_run() and software worker both use this wrapper for built-in Zstd (CONFIG_CRYPTO_ZSTD=y in public R95 config). No evidence of different compression algorithm/level in these wrappers. Async path does re-map source pages, construct requests, publish ready prefixes and walk deferred lists. On successful precomp use, memcomp_prepare_payload_locked() jumps to have_payload, rather than calling the codec again. No justification for deleting source validation or assuming all attempts are successful stores: async_payloads is counted before actual store and includes -E2BIG/-ENOSPC. Need collect async_store_fail_pages, async_fail and refresh/finish failures.

The existing worker timer uses ktime_get() around the work function, including off-CPU time; the synchronous per-source context timer already uses task_sched_runtime(current) for sampled compression CPU. These cannot be directly compared as if both were codec CPU measurements. R95 has CONFIG_MEMCOMP_DEBUG_STATS=y. Collect context_sources, context_events, execution_events, events, and placement_events immediately before and after the reclaim interval (not the full allocation/readback cycle), plus target memory.stat / vmstat and scheduler/frequency/thermal trace in a separate diagnosis run. The context_sources proactive_compress_cpu_ns, proactive_samples, proactive_pages, proactive_store_samples, proactive_zs_ns, proactive_store_other_ns, proactive_pre_store_ns are sampled; do not equate samples with all pages. Compare per sampled page and sampling coverage; extra eager leases bias lease samples in async mode. CPU time per actual net MiB is the primary system cost metric.

There is a workload/scheduling distinction: a userspace requester can have Android cpuset/uclamp/nice properties different from the kernel worker; no measured core residency or frequency is provided. CPU runtime in seconds is not CPU cycles. Lower effective frequency/cache locality can increase requester CPU time even for identical work, and switching between two Zstd workspaces plus reclaim metadata may increase cache misses. The ~20% readback regression on the identical decoding path is a useful environmental warning, not proof of thermal throttling. Record actual core residency, cycles/instructions and frequency; do not force high priority or disable safety gates to mask the cause.

## 0004: diagnostic code, not optimization

[0004-mm-memcomp-opt-in-worker-cpu-accounting.patch](0004-mm-memcomp-opt-in-worker-cpu-accounting.patch) adds a default-off boot parameter memcomp.async_cpu_account=1. When enabled, measure task_sched_runtime(current) and ktime_get_ns() around the software worker loop once per batch; report cumulative worker_cpu_ns, worker_loop_ns, worker_pages (non-same-filled attempts), worker_samples via /sys/kernel/mm/memcomp/async_worker_cpu. No change in placement, pool, compression, pending references, publication or completion ordering. Separate read-only attribute avoids expanding an existing sysfs page. Read idle before/after and use deltas; counter snapshots are not atomic across fields. Timer sampling overhead exists (two runtime reads each batch), so keep it disabled in final throughput runs. If measured loop elapsed is less than measured runtime in short samples due to timer boundary/accounting jitter, do not interpret a negative off-CPU duration.

1. Baseline 0001/0002 off; diagnostic 0004 on. Compare sync and async on same boot; capture above existing context/source counters and worker stats, plus target pgscan/pgsteal and request CPU.
2. If worker elapsed greatly exceeds its CPU, prioritize queue placement/preemption (0001). Trace queue/start/end and sched_switch to determine actual overlap. If worker CPU per attempted page is high, profile Zstd, cache and frequency before changing batch size.
3. If requester CPU per net MiB is still high at comparable frequency, use callgraph or sampled function CPU to split eager leases (0002), publication, folio isolation/repeated scanning, TLB flush, and batch management. Compare pgscan/actual freed pages. Do not add wall stage timers as CPU.
4. Test 8/32/128 MiB and 5 GiB, plus dual memcg and kswapd. A 5 GiB synthetic regression is not evidence that R6's small budget controller always loses. Keep the final acceptance and production decision separate.

Validation: 0004 seven unique patch contexts matched reconstructed public R95 mm/memcomp.c; forward/reverse equality checked. No complete tree build, git apply on full source, phone, QEMU or R6 preimage confirmation. Apply to independent candidate, not production; all patches standalone on R95, combining may require context refresh. Do not describe the regression as explained until these measurements exist.
