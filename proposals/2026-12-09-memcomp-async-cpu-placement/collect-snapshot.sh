#!/system/bin/sh
# Read-only snapshot. Capture immediately around the reclaim interval when
# integrated into the benchmark, or label full-round snapshots as such.
# Optional argument: isolated benchmark cgroup directory (not an app cgroup).
set -eu
base=/sys/kernel/mm/memcomp
cg=${1:-}
dump() {
    [ -r "$1" ] || return 0
    printf '\n=== %s ===\n' "$1"
    cat "$1" || printf 'READ_FAILED\n'
}
printf '=== kernel ===\n'
uname -a
printf '\n=== memcomp boot arguments ===\n'
tr ' ' '\n' </proc/cmdline | grep '^memcomp\.' || true
dump /proc/uptime
for f in compressor async_enabled async_proactive stat events context_sources context_events execution_events placement_events admission_events async_worker_cpu; do
    dump "$base/$f"
done
dump /proc/stat
dump /proc/vmstat
dump /proc/pressure/memory
dump /proc/pressure/cpu
dump /proc/meminfo
if [ -n "$cg" ]; then
    if [ ! -d "$cg" ]; then
        printf 'Requested cgroup unavailable: %s\n' "$cg" >&2
        exit 2
    fi
    for f in memory.current memory.stat memory.events memory.pressure; do
        dump "$cg/$f"
    done
fi
for p in /sys/devices/system/cpu/cpufreq/policy*; do
    [ -d "$p" ] || continue
    for f in related_cpus scaling_cur_freq scaling_min_freq scaling_max_freq scaling_governor stats/time_in_state; do
        dump "$p/$f"
    done
done
for z in /sys/class/thermal/thermal_zone*; do
    [ -d "$z" ] || continue
    dump "$z/type"
    dump "$z/temp"
done
