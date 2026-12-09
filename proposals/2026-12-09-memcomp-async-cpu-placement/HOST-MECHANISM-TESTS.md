# Host-side mechanism checks (2026-12-09)

These are independently compiled userspace C mechanism tests. They do not execute kernel workqueue, memcomp, Zstd, R6 or phone reclaim; passing them does not validate any candidate patch. Run on a Linux host with two allowed logical CPUs. The log below is from the previous completed host run, not a new kernel result.

## Affinity test

Build: `gcc -O2 -Wall -Wextra -pthread mc_affinity_test.c -o mc_affinity_test`. Each thread executes 150 ms of measured thread CPU time. The barrier aligns start, and CPU affinity is checked. Same CPU prevents simultaneous execution; different logical CPU allows it, subject to host scheduling. This is not an estimate of SM8650 throughput.

```c
#define _GNU_SOURCE
#include <pthread.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <assert.h>
#include <errno.h>
static pthread_barrier_t barrier;
static uint64_t ns(clockid_t c){struct timespec t;assert(!clock_gettime(c,&t));return (uint64_t)t.tv_sec*1000000000+t.tv_nsec;}
struct stage {int cpu, actual_cpu;uint64_t cpu_ns, begin,end;};
static void *run(void *ptr){struct stage *s=ptr;cpu_set_t mask;CPU_ZERO(&mask);CPU_SET(s->cpu,&mask);assert(!pthread_setaffinity_np(pthread_self(),sizeof(mask),&mask));s->actual_cpu=sched_getcpu();int r=pthread_barrier_wait(&barrier);assert(r==0||r==PTHREAD_BARRIER_SERIAL_THREAD);s->begin=ns(CLOCK_MONOTONIC);uint64_t c=ns(CLOCK_THREAD_CPUTIME_ID);volatile unsigned long x=1;do {for(int k=0;k<2048;k++) x=x*1664525+1013904223;}while(ns(CLOCK_THREAD_CPUTIME_ID)-c<150000000);s->cpu_ns=ns(CLOCK_THREAD_CPUTIME_ID)-c;s->end=ns(CLOCK_MONOTONIC);return 0;}
int main(void){cpu_set_t allowed;assert(!sched_getaffinity(0,sizeof(allowed),&allowed));int a=-1,b=-1;for(int i=0;i<CPU_SETSIZE;i++)if(CPU_ISSET(i,&allowed)){if(a<0)a=i;else {b=i;break;}}assert(b>=0);for(int i=0;i<6;i++){int same=i%2==0;struct stage x={.cpu=a},y={.cpu=same?a:b};pthread_t t,u;assert(!pthread_barrier_init(&barrier,0,2));assert(!pthread_create(&t,0,run,&x));assert(!pthread_create(&u,0,run,&y));assert(!pthread_join(t,0));assert(!pthread_join(u,0));assert(!pthread_barrier_destroy(&barrier));uint64_t first=x.begin<y.begin?x.begin:y.begin,last=x.end>y.end?x.end:y.end;printf("%s CPUs=%d/%d stage_cpu=%.3f/%.3fms wall=%.3fms aggregate_cpu/wall=%.3f\n",same?"same":"split",x.actual_cpu,y.actual_cpu,x.cpu_ns/1e6,y.cpu_ns/1e6,(last-first)/1e6,(double)(x.cpu_ns+y.cpu_ns)/(last-first));}}
```

## Baseline batch-control model

Build: `gcc -O2 -Wall -Wextra -Werror mc_batch_test.c -o mc_batch_test`. The function body is copied from reconstructed #95; all called functions are stubs. Enumerates 64 baseline states with one-page addition and spare available. It does not test patch 0006, a full batch overflow, spare refusal, pending references, release/rollback, pressure or token correctness.

```c
#include <stdio.h>
#include <stdbool.h>
#include <assert.h>
#define MEMCOMP_ASYNC_PAGES 32
struct memcomp_async { bool done; } spare,old;
struct memcomp_deferred_batch { unsigned nr_pages; struct memcomp_async *async; };
struct memcomp_deferred { struct memcomp_deferred_batch fill,busy; };
static unsigned submit,store,get_spare,get;
static bool memcomp_async_complete(struct memcomp_async *a){return !a||a->done;}
static void memcomp_submit_deferred(struct memcomp_deferred *d,bool allow){assert(allow);submit++;d->busy=d->fill;d->fill=(struct memcomp_deferred_batch){0};}
static void memcomp_store_batch(struct memcomp_deferred *d,struct memcomp_deferred_batch *b){(void)d;if(b->async)store++;*b=(struct memcomp_deferred_batch){0};}
static struct memcomp_async *memcomp_async_get_spare(void){get_spare++;return &spare;}
static struct memcomp_async *memcomp_async_get(void){get++;return &spare;}
static void memcomp_defer_room(struct memcomp_deferred *d,
                               unsigned int nr_pages)
{
        if (d->fill.nr_pages + nr_pages > MEMCOMP_ASYNC_PAGES)
                memcomp_submit_deferred(d, true);
        if (memcomp_async_complete(d->busy.async))
                memcomp_store_batch(d, &d->busy);
        if (d->fill.async || !d->busy.async ||
            nr_pages > MEMCOMP_ASYNC_PAGES)
                return;
        d->fill.async = memcomp_async_get_spare();
        if (!d->fill.async) {
                memcomp_store_batch(d, &d->busy);
                d->fill.async = memcomp_async_get();
        }
}
int main(void){for(unsigned n=0;n<32;n++){for(int complete=0;complete<2;complete++){old.done=complete;struct memcomp_deferred d={.fill={n,n?&spare:NULL},.busy={32,&old}};submit=store=get_spare=get=0;memcomp_defer_room(&d,1);assert(!submit);assert(store==(unsigned)complete);assert((d.busy.async==NULL)==complete);if(!complete&&!n)assert(get_spare==1);if(n)assert(get_spare==0);}}puts("PASS: 64 cases, every completed busy batch is drained before submitting an incomplete fill (0..31 pages); in-flight busy batch is retained when a spare is available.");}
```

## Recorded run

```text
same CPUs=0/0 stage_cpu=150.001/150.001ms wall=300.457ms aggregate_cpu/wall=0.998
split CPUs=0/1 stage_cpu=150.002/150.002ms wall=150.311ms aggregate_cpu/wall=1.996
same CPUs=0/0 stage_cpu=150.001/150.002ms wall=300.104ms aggregate_cpu/wall=1.000
split CPUs=0/1 stage_cpu=150.000/150.002ms wall=150.478ms aggregate_cpu/wall=1.994
same CPUs=0/0 stage_cpu=150.002/150.002ms wall=300.258ms aggregate_cpu/wall=0.999
split CPUs=0/1 stage_cpu=150.002/150.002ms wall=150.097ms aggregate_cpu/wall=1.999
PASS: 64 cases, every completed busy batch is drained before submitting an incomplete fill (0..31 pages); in-flight busy batch is retained when a spare is available.
```

Median elapsed: same CPU 300.258 ms, different logical CPU 150.311 ms. The original control flow shows an eager completed-batch harvest before the incomplete fill can be submitted. Its motivation is shorter locked-folio lifetime. Neither mechanism check measures how often these conditions happen on the phone or how much regression they explain.

See [#16](https://github.com/ltcdz5/gt5pro-pulse-kernel/pull/16) for further attribution and concurrency-budget design. Real-source compile, KUnit, QEMU and phone A/B are still required.
