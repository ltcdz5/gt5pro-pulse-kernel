# Patchset v4: independent fixes, experiments and attribution tools

**Not a production series.** Each numbered patch is an independent candidate against reconstructed #95; the numbering is for review, not a required application sequence. Overlapping context between patches is possible. Do not apply all at once. The R6 native-controller release archive and exact running phone binary have not been independently checked.

## Review index

| Patch | Type | Code and intent | Default / scope |
|---|---|---|---|
| [0001](0001-mm-memcomp-opt-in-unbound-software-async.patch) | Placement experiment | mm/memcomp.c, memcomp_async_init/start: WQ_UNBOUND + WORK_CPU_UNBOUND | memcomp.async_unbound=1; off by default; software worker only |
| [0002](0002-mm-memcomp-opt-in-late-proactive-ctx.patch) | Redundant-work experiment | mm/vmscan.c, skip unused eager context for eligible owned fill; acquire context for inline fallback; NULL guard in deferred store | memcomp.async_late_ctx=1; off by default, except defensive NULL guard; proactive only |
| [0003](0003-mm-memcomp-account-only-outstanding-busy-pages.patch) | Accounting correction candidate | mm/vmscan.c, decrement busy.nr_pages when partial harvest removes a folio | independent patch; no switch |
| [0004](0004-mm-memcomp-opt-in-worker-cpu-accounting.patch) | Diagnostic | mm/memcomp.c, software worker task_sched_runtime versus elapsed loop, attempted pages | memcomp.async_cpu_account=1; off by default; separate sysfs attribute |
| [0005](0005-mm-vmscan-opt-in-pipeline-phase-accounting.patch) | Diagnostic | mm/vmscan.c, request-local TLB flush, request prep, queue, wait, full store, batch return, partial prefix store; scan calls/pages, withheld peak, eager context get/unused put and completed-batch harvest opportunities | memcomp.pipeline_diag=1; off by default; both proactive modes, request >=8192 pages |
| [0006](0006-mm-vmscan-opt-in-proactive-overlap.patch) | Pipeline experiment | mm/vmscan.c, defer eager full-batch harvest until next fill submit when a spare/owned compatible batch is available | memcomp.async_overlap=1; off by default; non-urgent persistent proactive only |
| [0007](0007-mm-memcomp-avoid-software-scatterlist-setup.patch) | Mechanical optimization candidate | mm/memcomp.c, store a direct source page pointer for software requests instead of initializing an SG entry | independent patch; hardware acomp still uses SG |

## 0005: resolve the 10.81 seconds requester CPU gap

The existing queue/work/wait counters cannot explain requester CPU, and worker elapsed is not worker CPU. New request-local structure avoids global atomic updates per measured stage; the only global diagnostic selector is a boot flag. Timers bracket operations that are already in the request thread:

- TLB: mandatory flush before reading reserved source pages.
- prepare: list traversal, validation, same-fill scan, request setup.
- queue: worth-start and work submission.
- wait: owner-reference wait; wall can contain sleep/preemption.
- store: full-batch list walk and per-folio context acquisition, payload publication and release.
- put: batch return including mandatory flush_work.
- prefix: actual ready-prefix harvest attempt when ready is nonzero.
- eager_get: CPU/wall time and calls for the pre-unmap context acquisition in both arms; eager_get_fail counts NULL results.
- unused_put: CPU/wall time and calls for the context release immediately after successful deferral. For this baseline each such release proves an unused eager lease, but aggregate eager_get includes legitimate inline leases, so do not attribute all eager_get time to redundancy.
- eager_harvests / eager_fill_pages: completed non-NULL busy batches immediately stored by memcomp_defer_room, and aggregate fill pages at those events. These are opportunities to inspect, not proof that every event lost overlap or that retaining them is safe.
- scan_calls / scan_pages: number of shrink_folio_list invocations and accumulated within-call sc->nr_scanned deltas, not necessarily total VM scans.
- withheld_peak: maximum observed d->nr_reclaimed before the persistent target drain; not pending pages.
- batch_pages: submitted fill pages, not necessarily useful compression results.
- prefix_polls / prefix_pages: nonempty busy checks and successfully reclaimed pages via prefix path.

Revision: 0005 now attaches request-local diagnostics via an appended CONFIG_MEMCOMP pointer in scan_control, including synchronous proactive requests (without setting sc.memcomp or changing persistent batching). Local deferred state inherits the diagnostic pointer. total_cpu_ns and total_wall_ns bracket do_try_to_free_pages plus final deferred flush, excluding log emission and userspace setup/readback. This permits comparing total requester CPU and scan_calls/scan_pages in both arms; the named pipeline phases do not instrument the ordinary synchronous inline compression/store path, so their sum is not an apples-to-apples phase breakdown. The added private scan_control tail field preserves existing member offsets but changes sizeof; check vendor hooks, stack frame size and KMI on the actual target. Revised 0005 was checked against reconstructed #95 with 21 matching hunks and exact reverse reconstruction, not compiled.

Find log lines with `dmesg | grep 'memcomp pipeline'`. Each qualifying try_to_free_mem_cgroup_pages invocation emits one summary plus nine phase lines at its end. An external memory.reclaim write can invoke this function multiple times; sum matched request records, not only the final record. PID helps distinguish competing requests; still stop competing controllers. This logging is opt-in and may perturb timing, and kernel logging restrictions may hide lines. The phase intervals exclude several paths (normal scanning, reserve/unmap, early-free operations, fallback work outside the measured intervals, reporting and instrumentation itself); they are **not an exhaustive CPU ledger**. Do not add worker wall or wait wall to requester CPU. CPU/elapsed stamp boundaries differ slightly; rounding/jitter is possible. This patch increases stack usage in try_to_free_mem_cgroup_pages and adds one pointer in deferred state; check frame-size warnings on the target compiler. Disable it in final throughput runs.

## 0006: pipeline overlap control

Current memcomp_defer_room() harvests a completed busy batch before filling the next batch. When worker completes early, the next worker may not be queued until after synchronous publication of the previous batch. This can serialize publication and compression despite two logical buffers. The baseline deliberately minimizes locked folio lifetime; it is a tradeoff, not an unconditional bug.

Candidate retains only the existing completed busy batch when the request is non-urgent persistent proactive, async_proactive remains enabled, next folio fits, source/target match, and the next fill batch is already owned or a spare is obtainable without violating the existing pool rule. If any condition fails, original immediate harvest remains. A full fill is submitted before busy is harvested by the original memcomp_submit_deferred path. Final flush, partial prefix harvest, full-batch ordering, locks, completion, capacity, budget and fallback semantics remain in place. This experiment may hold up to one existing completed batch (32 pages) locked longer; do not claim a wall-time upper bound when scanning or scheduling stalls. Under memory pressure or small/fragmented reclaim, delayed publication can hurt latency, so test independently with 0001 off and on. Reject on worsening fault latency, memory pressure or concurrent reclaim even if bulk throughput improves. No new third batch or larger batch.

## 0007: software-only source representation

Software worker ultimately calls kmap_local_page(sg_page(&request->src)). No hardware DMA or scatterlist traversal is needed for that backend. An anonymous union overlays the existing source SG with a page pointer; the software submit path writes the source page directly and the worker maps it directly. Hardware acomp uses the original SG initialization and API. The original folio reference/lock and TLB flush still cover its lifetime. Same-filled pages do not access the source pointer. No extra allocation, no persistent kmap, no altered publication or completion. On the target ABI a pointer should fit in the existing SG storage; verify sizeof/offsets and full KUnit fixtures, particularly software prefix and hardware late registration, on the actual source. This is a small per-page optimization, not a claim that it explains seconds of regression.

## Source checking and measurement utilities

- `python3 check-candidates.py /path/to/kernel/common` copies only affected files to temporary directories and runs independent git apply check, apply, reverse check, reverse apply and SHA256 roundtrip. The original tree is not modified. Run against the actual R95 and R6 trees separately. Do not use fuzz to silently mask mismatches.
- `sh collect-snapshot.sh [isolated-cgroup-dir]` reads memcomp stats, context sources, VM/PSI, CPU frequency policies/time-in-state, thermal data and optional target memory.stat. It does not create cgroups, change controls or run reclaim. Invoke immediately before/after the actual reclaim interval in the benchmark (after setup and before fault-in); if taken outside the full benchmark, label the broader interval and do not attribute deltas solely to reclaim. Frequencies and thermal values are instantaneous unless a cumulative counter is present. Review snapshots for sensitive paths before sharing.

## Execution-model follow-up

See [host mechanism checks](HOST-MECHANISM-TESTS.md) and [PR #16](https://github.com/ltcdz5/gt5pro-pulse-kernel/pull/16) for vendor workqueue per-pwq max_active semantics and the proposed inline-batch arm. Prioritize diagnostics before stacking placement/overlap experiments. The new 0005 measurements are part of the diagnostic patch, not a new optimization or performance claim.

## Verification sequence (Codex)

1. Reconcile exact #95/R6 source hashes/config/cmdline and apply independent checks. Run baseline boot on same hardware, AFDO profile held fixed or both ThinLTO-only; record ambient and idle temperatures, CPU affinity/uclamp/nice and frequency policy. Verify current compressor and no real swap, native/addon proactive controllers paused, restore their prior state after experiments.
2. Baseline repeat ABBA using same isolated memory.reclaim harness, >=3 pairs for each accepted candidate, 5 GiB and a realistic small 8/32/128 MiB workload. Use the same number of rounds (not only minimum wall duration); record errors, actual packed pages, ratio, wall and requester CPU. Same synthetic payload cannot represent real application data; add representative compressibility and mixed workloads.
3. Diagnostic-only build 0004 / revised 0005 separately or after a context-aware rebase. Collect existing source stats and the new worker CPU / request phase counters. Trace scheduler and workqueue separately (avoid tracing formal throughput). Quantify overlap, core residency/frequency, worker on-CPU time, prepare/store cost and scan efficiency. Report median and dispersion, net MiB per CPU second, and foreground latency/PSI.
4. 0001 alone, boot 0 versus 1; 0002 alone, boot 0 versus 1. Then 2x2 if both pass; no simultaneous unrelated tuning. 0006 separately, then with accepted placement candidate to test whether actual overlap improves. Existing early_free and partial_harvest boot flags can be tested separately without new code. 0007 alone, then after accepted changes only if measurable.
5. 0003 correctness validation independent of throughput. Test full/partial/failed harvest, all-harvested list with owner reference still held, late tail, threshold around 16/32/64 pages, repeated drain and no pending leak. Verify actual committed counts, not only estimated target.
6. All code candidates: compile with released configs, KMI CRC/symbol checks, KUnit async prefix and storage lifecycle including failure injection, QEMU boot and page integrity. Phone: large and small requests, concurrent memcgs, urgent kswapd, low memory and CPU hotplug, abort/fallback, foreground frame-time and power/temperature. For 0002 explicitly test failed precheck, lease failure after unmap, ordinary swap/no swap, remap and token rollback. For 0006 test spare refusal, disabled async during request and tail flush.
7. Reject if integrity, progress, KMI, or stall safety regresses. As a provisional performance gate, require repeated benefit beyond baseline dispersion (e.g. >=5% median improvement with no meaningful increase in CPU/net MiB or foreground tail latency), not a guarantee that 5% is sufficient. 0003 may be accepted on correctness independent of throughput. Document no-benefit candidates as rejected; diagnostics do not become production hot-path features by default.

## Unresolved and intentionally not patched

- Delayed completion reporting across scans: confirmed code behavior, but cross-lruvec accounting, PGSTEAL attribution and classic/MGLRU loop semantics need review; no speculative global progress rewrite.
- Removing flush_work, TLB flush, folio ref checks or token publication safeguards: unsafe without a redesign/proof.
- Increasing 32-page capacity or pool size: no pool exhaustion in this benchmark; larger batch may alter resident workspace and latency. Existing 64-page candidate requires separate phone A/B, not a default fix.
- Arbitrary worker high priority, disabling thermal limits, forcing big cores, changing Zstd level, or changing foreground reclaim policy: would confound diagnosis and may regress power/latency.

## Actual validation status

All seven numbered candidates were generated from public R95 source reconstructed by applying the matching vendor and port patch hunks. For each, edit contexts matched uniquely and forward/reverse reconstruction restored the exact preimage. No complete kernel git apply, compile, KUnit, QEMU or phone run has been performed for these candidates here. The provided checker is intended to run on the actual trees; it is not evidence that those trees already pass. Source archive access, target build environment, current R6 exact preimage and real scheduler/thermal observations remain missing. This PR changes only proposals and diagnostic tools, not main or the released build chain.
