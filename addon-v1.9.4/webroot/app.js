'use strict';

const base = '/sys/kernel/mm/memcomp';
const codecDirectory = '/data/adb/pulse-memguard';
const addonDirectory = '/data/adb/modules/pulse_kernel_addon';
const reclaimState = '/data/adb/pulse-kernel-addon';
const codecs = ['zstd', 'lz4'];
const codecLabel = codec => codec === 'zstd' ? 'Zstd' : codec.toUpperCase();
// 酷安昵称与主页由作者本人提供；url 留空时只显示昵称，不生成任何链接。
const coolapkProfile = { handle: '@天玑1100逆天功耗', url: 'https://www.coolapk.com/u/22591431' };
const canWrite = String.raw`writable() {
  [ -f "$1" ] && case "$(stat -c '%a' "$1" 2>/dev/null)" in
    [2367][0-7][0-7]) return 0 ;;
  esac
  return 1
}`;
const sampleCommand = String.raw`${canWrite}
section() {
  printf '@%s\n' "$1"
  if [ -r "$2" ]; then cat "$2"; fi
}
section memory /proc/meminfo
printf '@kernel\n'
uname -v
printf '@module\n'
cat ${addonDirectory}/module.prop 2>/dev/null || true
section cmdline /proc/cmdline
section stat ${base}/stat
section compressor ${base}/compressor
section boot-codec ${base}/boot_compressor
section next-codec ${codecDirectory}/codec
section async ${base}/async_enabled
section async-proactive ${base}/async_proactive
section exec-mode ${base}/exec_mode
section sync-batch ${base}/sync_batch
section async-default ${codecDirectory}/async
section events ${base}/events
printf '@reclaim-stats\n'
${addonDirectory}/control.sh status 2>/dev/null || true
printf '@reclaim-config\n'
grep -E '^[a-z_]+=' ${addonDirectory}/config/reclaim.conf 2>/dev/null || true
section reclaim-mempsi /proc/pressure/memory
section reclaim-cpupsi /proc/pressure/cpu
printf '@reclaim-vmstat\n'
grep -E '^(pgscan_direct|pgsteal_direct|allocstall_normal|allocstall_movable|workingset_refault_anon|workingset_activate_anon) ' /proc/vmstat 2>/dev/null || true
printf '@reclaim-proc\n'
pid=$(cat ${reclaimState}/pulse-reclaim.pid 2>/dev/null)
if [ -n "$pid" ] && [ -d "/proc/$pid" ]; then
  printf 'pid=%s\n' "$pid"
  grep -E 'VmRSS|voluntary_ctxt_switches|nonvoluntary_ctxt_switches' "/proc/$pid/status" 2>/dev/null || true
  awk '{print "utime="$14" stime="$15}' "/proc/$pid/stat" 2>/dev/null || true
fi
printf '@reclaim-log\n'
tail -n 40 ${reclaimState}/reclaim.log 2>/dev/null || true
printf '@vmstat\n'
grep '^oom_kill ' /proc/vmstat
printf '@profiles\n'
profiles=/my_stock/etc/extension
overlay=/data/adb/modules/pulse_kernel_addon$profiles
if cmp -s "$overlay/sys_osense_memory_config.xml" "$profiles/sys_osense_memory_config.xml"; then printf 'osense 1\n'; fi
if cmp -s "$overlay/sys_memory_nirvana_config.xml" "$profiles/sys_memory_nirvana_config.xml"; then printf 'nirvana 1\n'; fi
printf '@capabilities\n'
if writable ${base}/async_enabled; then printf 'async 1\n'; fi
if writable ${base}/async_proactive; then printf 'proactive 1\n'; fi
if writable ${base}/exec_mode; then printf 'exec 1\n'; fi
true`;

const themeCommand = String.raw`dark=$(dumpsys uimode 2>/dev/null | awk '{for (i = 1; i <= NF; i++) if ($i ~ /^mComputedNightMode=/) {split($i, value, "="); print value[2]; exit}}')
printf '@theme\n'
case "$dark" in
  true)
    printf 'dark 1\n'
    set -- accent1_200 accent1_800 accent1_800 accent1_100 neutral1_900 neutral1_800 neutral1_50 neutral2_200 neutral2_700
    ;;
  false)
    printf 'dark 0\n'
    set -- accent1_600 accent1_0 accent1_100 accent1_900 neutral1_10 neutral1_50 neutral1_900 neutral2_700 neutral2_200
    ;;
  *) exit 0 ;;
esac
for role in primary on-primary tonal on-tonal surface container on-surface muted outline; do
  color=$(cmd overlay lookup android "android:color/system_$1" 2>/dev/null | sed -n 's/.*#ff\([0-9a-fA-F]\{6\}\)$/#\1/p')
  [ -z "$color" ] || printf -- '--system-%s %s\n' "$role" "$color"
  shift
done`;

const element = id => document.getElementById(id);
const text = (id, value) => {
  if (element(id).textContent !== value) element(id).textContent = value;
};
const formatCount = new Intl.NumberFormat('zh-CN');
const bytes = value => {
  if (!Number.isFinite(value)) return '—';
  if (value >= 2 ** 30) return `${(value / 2 ** 30).toFixed(2)} GiB`;
  if (value >= 2 ** 20) return `${(value / 2 ** 20).toFixed(1)} MiB`;
  if (value > 0) return `${(value / 1024).toFixed(1)} KiB`;
  return '0 B';
};

let requestId = 0;
let timer;
let sampling = false;
let changing = false;
let themePending = false;
let reclaimBusy = false;
let updateBusy = false;
let reclaimHistory = [];
let latest;
const darkQuery = matchMedia('(prefers-color-scheme: dark)');

function exec(command) {
  return new Promise((resolve, reject) => {
    const callback = `pulseMemGuardResult${++requestId}`;
    const timeout = setTimeout(() => finish(new Error('请求超时')), 8000);
    function finish(error, result) {
      clearTimeout(timeout);
      delete window[callback];
      if (error) reject(error);
      else resolve(result);
    }
    window[callback] = (code, stdout) => {
      finish(Number(code) === 0 ? null : new Error('内核接口拒绝请求'), stdout);
    };
    try {
      window.ksu.exec(command, '{}', callback);
    } catch (error) {
      finish(error);
    }
  });
}

function sections(output) {
  const result = Object.create(null);
  for (const section of output.split(/^@/m).slice(1)) {
    const end = section.indexOf('\n');
    if (end !== -1) result[section.slice(0, end).trim()] = section.slice(end + 1).trim();
  }
  return result;
}

function counters(output = '') {
  const result = Object.create(null);
  for (const line of output.split('\n')) {
    const match = /^([A-Za-z_0-9]+):?\s+([0-9]+)(?:\s+kB)?\s*$/.exec(line);
    if (match) result[match[1]] = Number(match[2]);
  }
  return result;
}

function keyValues(output = '') {
  const result = Object.create(null);
  for (const line of output.split('\n')) {
    const match = /^([A-Za-z_0-9]+)=(.*)$/.exec(line.trim());
    if (match) result[match[1]] = match[2];
  }
  return result;
}

function pressure(output = '') {
  const result = Object.create(null);
  for (const line of output.split('\n')) {
    const match = /^(some|full)\s+avg10=([\d.]+)\s+avg60=([\d.]+)\s+avg300=([\d.]+)/.exec(line);
    if (match) result[match[1]] = {
      avg10: Number(match[2]),
      avg60: Number(match[3]),
      avg300: Number(match[4]),
    };
  }
  return result;
}

function parseReclaim(data) {
  return {
    stats: keyValues(data['reclaim-stats']),
    config: keyValues(data['reclaim-config']),
    mempsi: pressure(data['reclaim-mempsi']),
    cpupsi: pressure(data['reclaim-cpupsi']),
    proc: { ...counters(data['reclaim-proc']), ...keyValues(data['reclaim-proc']) },
    vm: counters(data['reclaim-vmstat']),
    log: (data['reclaim-log'] || '').trim(),
  };
}

function kernelBuildTag(output) {
  const first = String(output || '').trim().split(/\s+/)[0] || '';
  return /^#[0-9A-Za-z._-]+$/.test(first) ? first : '—';
}

function applyTheme(output) {
  if (!output) return;
  const match = /^dark ([01])$/m.exec(output);
  if (!match) return;
  const root = document.documentElement;
  root.dataset.theme = match[1] === '1' ? 'dark' : 'light';
  for (const item of output.matchAll(/^(--system-[a-z-]+) (#[0-9a-f]{6})$/gmi)) {
    root.style.setProperty(item[1], item[2]);
  }
  try {
    window.ksu?.setLightSystemBars?.(match[1] === '0');
  } catch {}
}

async function readTheme() {
  if (themePending || document.hidden || !window.ksu?.exec) return;
  themePending = true;
  try {
    applyTheme(sections(await exec(themeCommand)).theme);
  } catch {} finally {
    themePending = false;
  }
}

function parse(output) {
  const data = sections(output);
  const memory = counters(data.memory);
  if (!memory.MemTotal || memory.MemAvailable === undefined) throw new Error('缺少内存数据');
  const usage = /^\d+\s+\d+\s+\d+$/.test(data.stat || '') ? data.stat.split(/\s+/).map(Number) : null;
  const event = counters(data.events);
  const capability = counters(data.capabilities);
  const module = keyValues(data.module || '');
  const codec = /^[a-z0-9_-]{1,24}$/i.test(data.compressor || '') ? data.compressor : '';
  const nextCodec = codecs.includes(data['next-codec']) ? data['next-codec'] : '';
  const legacyMode = /^(0|1)$/.test(data.async || '') ? data.async : undefined;
  const execMode = /^(page|batch|async)$/.test(data['exec-mode'] || '') ? data['exec-mode'] :
    legacyMode === '0' ? 'page' : legacyMode === '1' ? 'async' : undefined;
  const asyncSupported = (data.async || '').trim() !== 'unavailable';
  const syncBatchPresent = Boolean(data['sync-batch']);
  const syncBatch = counters(data['sync-batch']);
  const asyncProactive = /^(0|1)$/.test(data['async-proactive'] || '') ? data['async-proactive'] : undefined;
  const bootMode = /^(0|1)$/.test(data['async-default'] || '') ? data['async-default'] : undefined;
  const profiles = counters(data.profiles);
  return {
    memory, usage, event, codec, nextCodec, mode: execMode, asyncSupported,
    syncBatchPresent, syncBatch, bootMode, asyncProactive,
    moduleVersion: module.version || '—',
    syncBoot: /(?:^|\s)memcomp\.async=(?:0|n|no|off|false)(?:\s|$)/i.test(data.cmdline || ''),
    execWritable: (capability.exec === 1 || capability.async === 1) &&
      execMode !== undefined && event.enabled !== 0 && Boolean(usage),
    batchWritable: capability.exec === 1 && event.enabled !== 0 && Boolean(usage),
    backendWritable: /^backend=/m.test(data['reclaim-config'] || '') && event.enabled !== 0,
    codecWritable: ['pending', 'starting', 'locked'].includes(data['boot-codec']),
    osense: profiles.osense === 1,
    nirvana: profiles.nirvana === 1,
    oom: counters(data.vmstat).oom_kill,
    kernel: kernelBuildTag(data.kernel),
    kernelVersion: kernelBuildTag(data.kernel),
    theme: data.theme,
    reclaim: parseReclaim(data),
  };
}

function select(ids, active, enabled) {
  ids.forEach((id, index) => {
    const button = element(id);
    button.disabled = !enabled;
    button.setAttribute('aria-pressed', String(index === active));
  });
}

function renderControls(data) {
  const modes = data.asyncSupported ? ['page', 'batch', 'async'] : ['page', 'batch'];
  const mode = data.mode === 'async' && !data.asyncSupported ? 'page' :
    data.mode ?? (data.syncBoot ? 'page' : data.event.async_batches > 0 ? 'async' : undefined);
  const batchLabel = data.syncBatchPresent ? 'MSB' : '批量同步';
  element('mode-batch').textContent = batchLabel;
  text('sync-batch-label', data.syncBatchPresent ? 'MSB 批量' : '批量同步');
  select(['mode-page', 'mode-batch'], mode === undefined ? -1 : modes.indexOf(mode),
    data.execWritable && !changing);
  const asyncButton = element('mode-async');
  asyncButton.hidden = !data.asyncSupported;
  asyncButton.disabled = !data.asyncSupported || !data.execWritable || changing;
  asyncButton.setAttribute('aria-pressed', String(mode === 'async'));
  asyncButton.textContent = data.asyncSupported ? '后台异步' : '后台异步（已移除）';
  if (!data.batchWritable) element('mode-batch').disabled = true;
  const nextCodec = data.codecWritable ? data.nextCodec : '';
  select(['codec-zstd', 'codec-lz4'], codecs.indexOf(nextCodec || data.codec), data.codecWritable && !changing);
  text('mode-text', !data.usage || data.event.enabled === 0 ? '不可用' :
    mode === 'page' ? '逐页同步 · 即时生效' :
    mode === 'batch' ? `${batchLabel} 批量同步 · 即时生效` :
    mode === 'async' && data.asyncSupported ? '后台异步（实验） · 即时生效' :
    data.asyncSupported ? '内核未开放调节' : '本内核仅支持逐页/批量');
  const configuredBackend = data.reclaim?.config?.backend || 'auto';
  const backendModes = ['auto', 'kernel', 'addon'];
  select(['backend-auto', 'backend-kernel', 'backend-addon'],
    backendModes.indexOf(configuredBackend), data.backendWritable && !changing);
  text('backend-text', data.reclaim?.stats?.backend === 'kernel' ? '当前：内核控制' :
    data.reclaim?.stats?.backend === 'addon' ? '当前：模块控制' :
    configuredBackend === 'none' ? '当前：关闭' : '自动选择');
  const codecStatus = data.codecWritable
    ? nextCodec && nextCodec !== data.codec ? `待重启 · ${codecLabel(nextCodec)}` : '重启后生效'
    : data.codec ? '由启动参数决定' : '不可用';
  text('codec-text', codecStatus);
}

function actionDelta(previous, current) {
  const diff = current - previous;
  // 计数器只增不减；守护进程或内核控制面重启后计数归零，此时按新计数计为本次新增。
  return diff >= 0 ? diff : current;
}

function renderReclaim(reclaim, memory) {
  const stats = reclaim.stats || {};
  const config = reclaim.config || {};
  const running = stats.running === '1';
  const enabled = config.enabled === '1';
  const backend = stats.backend || '';
  const backendLabel = backend === 'kernel' ? '内核控制' : backend === 'addon' ? '模块控制' : '';
  const state = element('reclaim-state');
  state.textContent = running
    ? (backendLabel ? `${backendLabel} · 运行中` : '运行中')
    : enabled ? '已启用' : '已停用';
  state.className = `chip ${running ? 'on' : 'off'}`;
  text('reclaim-backend', backendLabel || '—');

  const total = memory.MemTotal || 0;
  const available = memory.MemAvailable || 0;
  const used = Math.max(0, total - available);
  const percent = total ? used / total * 100 : 0;
  const memSome = reclaim.mempsi.some?.avg10;
  const memFull = reclaim.mempsi.full?.avg10;
  text('reclaim-psi', Number.isFinite(memSome)
    ? `${memSome.toFixed(2)}% / ${Number.isFinite(memFull) ? memFull.toFixed(2) : '—'}%`
    : '—');
  const cpuSome = reclaim.cpupsi.some?.avg10;
  text('reclaim-cpu', Number.isFinite(cpuSome) ? `${cpuSome.toFixed(2)}%` : '—');
  text('reclaim-actions', `${formatCount.format(Number(stats.actions) || 0)} / ${formatCount.format(Number(stats.effective) || 0)}`);
  text('reclaim-released', bytes((Number(stats.released_kb) || 0) * 1024));
  text('reclaim-scans', Number.isFinite(Number(stats.scans)) ? formatCount.format(Number(stats.scans)) : '—');
  text('reclaim-uptime', stats.uptime_s ? `${Math.floor(Number(stats.uptime_s) / 60)} 分钟` : '—');
  const syncBatches = Number(stats.sync_batches);
  const syncPages = Number(stats.sync_pages);
  text('sync-batches', stats.sync_batches === undefined ? '—' :
    `${formatCount.format(syncBatches)} 批 / ${formatCount.format(syncPages)} 页`);
  const actions = Number(stats.actions) || 0;
  const previous = reclaimHistory[reclaimHistory.length - 1];
  const delta = previous ? actionDelta(previous.actions, actions) : 0;
  text('chart-used', `${percent.toFixed(1)}%`);
  text('chart-psi', Number.isFinite(memSome) ? `${memSome.toFixed(2)}%` : '—');
  text('chart-cpu', Number.isFinite(cpuSome) ? `${cpuSome.toFixed(2)}%` : '—');
  text('chart-actions-delta', formatCount.format(delta));
  text('chart-actions-total', formatCount.format(actions));

  const water = config.low_pct && config.high_pct
    ? `低 ${config.low_pct}% · 高 ${config.high_pct}%`
    : '—';
  text('reclaim-water', water);
  text('reclaim-psi-threshold', `启动 ${config.psi_start || '—'} · 停止 ${config.psi_stop || '—'}`);
  const step = config.step_kb ? `${Number(config.step_kb) / 1024} MB` : '—';
  const cooldown = config.app_cooldown_sec ? `${config.app_cooldown_sec} s` : '—';
  text('reclaim-step', `${step} · ${cooldown}`);
  const cpu = config.cpu_busy ? `${config.cpu_busy}%` : '—';
  const anon = config.min_anon_mb ? `${config.min_anon_mb} MB` : '—';
  text('reclaim-limits', `CPU ${cpu} · anon ${anon}`);
  const secondaryStep = config.secondary_step_kb ? `${Number(config.secondary_step_kb) / 1024} MB` : '—';
  const secondaryCooldown = config.secondary_cooldown_sec ? `${config.secondary_cooldown_sec} s` : '—';
  text('reclaim-secondary', config.secondary_enabled === '1'
    ? `开 · ${secondaryStep} · ${secondaryCooldown}`
    : '关');

  const active = running || enabled;
  const toggle = element('reclaim-toggle');
  toggle.textContent = active ? '停用' : '启用';
  toggle.className = active ? 'plain' : 'primary';
  toggle.disabled = reclaimBusy;
  element('reclaim-once').disabled = reclaimBusy || !running;
  element('reclaim-restart').disabled = reclaimBusy;
  text('reclaim-log', reclaim.log || '暂无动作记录');

  if (Number.isFinite(percent)) {
    reclaimHistory.push({
      percent,
      psi: Number.isFinite(memSome) ? memSome : 0,
      psiFull: Number.isFinite(memFull) ? memFull : 0,
      cpu: Number.isFinite(Number(cpuSome)) ? Number(cpuSome) : 0,
      actions,
      delta,
    });
    if (reclaimHistory.length > 60) reclaimHistory.shift();
  }
  drawReclaimChart();
}

function drawReclaimChart() {
  const canvas = element('reclaim-chart');
  if (!canvas) return;
  const rect = canvas.getBoundingClientRect();
  if (!rect.width || !rect.height) return;
  const ratio = window.devicePixelRatio || 1;
  canvas.width = Math.max(1, Math.round(rect.width * ratio));
  canvas.height = Math.max(1, Math.round(rect.height * ratio));
  const context = canvas.getContext('2d');
  if (!context) return;
  const width = canvas.width;
  const height = canvas.height;
  const pad = 10 * ratio;
  context.clearRect(0, 0, width, height);
  const style = getComputedStyle(document.documentElement);
  const line = style.getPropertyValue('--ui-line').trim() || '#c4c6d2';
  const primary = style.getPropertyValue('--ui-primary').trim() || '#415d91';
  const onSurface = style.getPropertyValue('--ui-on-surface').trim() || '#191b22';
  const muted = style.getPropertyValue('--ui-muted').trim() || '#777b86';
  context.strokeStyle = line;
  context.lineWidth = ratio;
  for (let index = 1; index < 5; index += 1) {
    const y = pad + (height - pad * 2) * index / 4;
    context.beginPath();
    context.moveTo(pad, y);
    context.lineTo(width - pad, y);
    context.stroke();
  }
  if (reclaimHistory.length < 2) {
    context.fillStyle = muted;
    context.font = `${12 * ratio}px sans-serif`;
    context.textAlign = 'center';
    context.fillText('等待采样…', width / 2, height / 2);
    return;
  }
  const points = reclaimHistory.slice(-60);
  const x = index => pad + (width - pad * 2) * index / (points.length - 1);
  const plotBottom = height - pad - 10 * ratio;
  const yPercent = value => pad + (plotBottom - pad) * (1 - Math.max(0, Math.min(100, value)) / 100);
  const yPsi = value => pad + (plotBottom - pad) * (1 - Math.max(0, Math.min(20, value)) / 20);
  const drawLine = (key, color, y, dash = []) => {
    context.beginPath();
    points.forEach((point, index) => {
      const px = x(index);
      const py = y(point[key]);
      if (index) context.lineTo(px, py);
      else context.moveTo(px, py);
    });
    context.strokeStyle = color;
    context.lineWidth = 2 * ratio;
    context.lineJoin = 'round';
    context.setLineDash(dash.map(value => value * ratio));
    context.stroke();
    context.setLineDash([]);
  };
  const area = context.createLinearGradient(0, pad, 0, plotBottom);
  area.addColorStop(0, `${primary}55`);
  area.addColorStop(1, `${primary}08`);
  context.beginPath();
  points.forEach((point, index) => {
    const px = x(index);
    const py = yPercent(point.percent);
    if (index) context.lineTo(px, py);
    else context.moveTo(px, py);
  });
  context.lineTo(x(points.length - 1), plotBottom);
  context.lineTo(x(0), plotBottom);
  context.closePath();
  context.fillStyle = area;
  context.fill();
  drawLine('percent', primary, yPercent);
  drawLine('psi', onSurface, yPsi, [4, 4]);
  drawLine('cpu', muted, yPsi, [1, 3]);

  // 柱高 = 相邻采样之间的动作数差值（本次新增），与图例数值同源。
  const maxDelta = Math.max(1, ...points.map(point => point.delta));
  const barWidth = Math.max(2 * ratio, (width - pad * 2) / Math.max(1, points.length * 2));
  points.forEach((point, index) => {
    if (!index || !point.delta) return;
    const px = x(index) - barWidth / 2;
    const barHeight = (plotBottom - pad) * 0.32 * point.delta / maxDelta;
    context.fillStyle = `${primary}99`;
    context.fillRect(px, plotBottom - barHeight, barWidth, barHeight);
  });
}

function render(data) {
  const { memory, usage, event } = data;
  const available = Math.min(memory.MemAvailable, memory.MemTotal);
  const used = memory.MemTotal - available;
  const usedPercent = memory.MemTotal ? 100 * used / memory.MemTotal : 0;
  const gauge = element('gauge');
  gauge.style.setProperty('--used-angle', `${Math.max(0, Math.min(100, usedPercent)) * 3.6}deg`);
  gauge.setAttribute('aria-valuenow', String(Math.round(usedPercent)));
  text('available-percent', `${usedPercent.toFixed(1)}%`);
  text('used', bytes(used * 1024));
  text('total', bytes(memory.MemTotal * 1024));
  text('codec', codecLabel(data.codec) || '—');
  const message = !usage ? '当前内核未提供 Memcomp 统计' : event.enabled === 0 ? 'Memcomp 当前未启用' : '';
  text('memcomp-message', message);
  element('memcomp-message').hidden = !message;
  text('logical', bytes(usage?.[0]));
  text('payload', bytes(usage?.[1]));
  text('pool', bytes(usage?.[2]));
  const ratio = usage?.[2] > 0 ? usage[0] / usage[2] : 0;
  text('ratio', usage?.[2] > 0 ? `${ratio.toFixed(2)}∶1` : '—');
  const ratioBar = element('ratio-bar');
  if (ratioBar) ratioBar.style.width = `${Math.min(100, Math.max(0, ratio / 5 * 100))}%`;
  text('ratio-note', usage?.[2] > 0 ? `节省 ${Math.max(0, 100 - (usage[2] / usage[0] * 100)).toFixed(1)}%` : '压缩前 / 池占用');
  for (const [id, value] of Object.entries({
    background: event.bg_store_ok, direct: event.direct_store_ok,
    batches: event.async_batches, failures: event.compress_fail, oom: data.oom,
  })) {
    text(id, Number.isFinite(value) ? formatCount.format(value) : '—');
  }
  text('swap', bytes(memory.SwapTotal * 1024));
  text('guard-status', `${Number(data.osense) + Number(data.nirvana)} / 2 已生效`);
  text('guard-osense', data.osense ? '已生效' : '未检测到生效');
  text('guard-nirvana', data.nirvana ? '已生效' : '未检测到生效');
  text('reclaim-kernel-async', !data.asyncSupported ? '已移除' :
    data.mode === 'batch' ? '批量同步（不适用）' :
    data.asyncProactive === '1' ? '已启用' :
    data.asyncProactive === '0' ? '未启用' : '内核不支持');
  text('kernel-version', data.kernelVersion || '—');
  text('module-version', data.moduleVersion && data.moduleVersion !== '—' ? `v${data.moduleVersion}` : '—');
  text('kernel', data.kernelVersion || data.kernel);
  const now = new Date();
  element('updated').dateTime = now.toISOString();
  text('updated', `更新于 ${now.toLocaleTimeString('zh-CN', { hour12: false })}`);
  renderReclaim(data.reclaim, memory);
  applyTheme(data.theme);
  renderControls(data);
}

function status(message, live = false) {
  text('sample-state', message);
  element('sample-state').dataset.live = String(live);
}

async function refresh() {
  clearTimeout(timer);
  if (sampling || changing || document.hidden) return;
  if (!window.ksu?.exec) {
    status('请在 KernelSU 打开');
    element('refresh').disabled = true;
    return;
  }
  sampling = exec(sampleCommand);
  element('refresh').disabled = true;
  try {
    latest = parse(await sampling);
    render(latest);
    status('实时', true);
  } catch {
    latest = undefined;
    status('读取失败');
    select(['mode-page', 'mode-batch', 'mode-async'], -1, false);
    select(['backend-auto', 'backend-kernel', 'backend-addon'], -1, false);
    select(['codec-zstd', 'codec-lz4'], -1, false);
  } finally {
    sampling = false;
    element('refresh').disabled = false;
    if (!document.hidden) timer = setTimeout(refresh, 3000);
  }
}

async function setOption(group, value) {
  if (!latest || changing) return;
  if (group === 'exec' && (!latest.execWritable || !['sync', 'batch', 'async'].includes(value) ||
    (value === 'async' && !latest.asyncSupported))) return;
  if (group === 'backend' && (!latest.backendWritable || !['auto', 'kernel', 'addon'].includes(value))) return;
  if (group === 'codec' && (!latest.codecWritable || !codecs.includes(value))) return;
  const target = `${base}/async_enabled`;
  changing = true;
  renderControls(latest);
  element('operation').hidden = false;
  text('operation', group === 'codec' ? '正在保存…' : '正在应用…');
  try {
    if (sampling) await sampling.catch(() => {});
    const command = group === 'exec' ? String.raw`${addonDirectory}/control.sh set-mode ${value}` :
      group === 'backend' ? String.raw`${addonDirectory}/control.sh set-backend ${value}` :
      String.raw`case "$(cat '${base}/boot_compressor')" in
  pending|starting|locked) ;;
  *) exit 1 ;;
esac
umask 077
mkdir -p '${codecDirectory}' || exit 1
stage=$(mktemp '${codecDirectory}/.codec.XXXXXX') || exit 1
trap 'rm -f "$stage"' EXIT
printf '%s\n' '${value}' > "$stage" || exit 1
mv -f "$stage" '${codecDirectory}/codec' || exit 1
cat '${codecDirectory}/codec'`;
    const result = await exec(command);
    if (group === 'exec' && !result.includes(`execution=${value === 'sync' ? 'page' : value}`)) {
      throw new Error('执行方式读回不一致');
    }
    if (group === 'backend' && !result.includes(`backend=${value}`)) {
      throw new Error('回收控制权读回不一致');
    }
    if (group === 'codec' && result.trim() !== value) throw new Error('读回值与选择不一致');
    text('operation', group === 'codec' ? `已保存，下次重启使用 ${codecLabel(value)}` : '已应用');
  } catch {
    text('operation', group === 'codec' ? '保存失败，请查看当前值。' : '切换失败，请查看当前值。');
  } finally {
    changing = false;
    await refresh();
  }
}

async function reclaimAction(command, message) {
  if (!window.ksu?.exec || reclaimBusy) return;
  reclaimBusy = true;
  if (latest) renderReclaim(latest.reclaim, latest.memory);
  try {
    await exec(command);
    window.ksu.toast?.(message);
    await refresh();
  } catch {
    window.ksu.toast?.('主动回收操作失败');
  } finally {
    reclaimBusy = false;
    if (latest) renderReclaim(latest.reclaim, latest.memory);
  }
}

function openExternal(id, url, failure) {
  const link = element(id);
  if (!link) return;
  link.addEventListener('click', async event => {
    if (!window.ksu?.exec) return;
    event.preventDefault();
    try {
      await exec(`am start --user current -a android.intent.action.VIEW -d '${url}'`);
    } catch {
      window.ksu.toast?.(failure);
    }
  });
}

function renderAuthors() {
  const host = element('author-coolapk');
  host.textContent = '';
  if (coolapkProfile.url) {
    const link = document.createElement('a');
    link.id = 'author-coolapk-link';
    link.href = coolapkProfile.url;
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
    link.textContent = coolapkProfile.handle;
    const icon = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    icon.setAttribute('viewBox', '0 0 24 24');
    icon.setAttribute('aria-hidden', 'true');
    const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    path.setAttribute('d', 'M7 17 17 7M8 7h9v9');
    icon.append(path);
    link.append(icon);
    host.append(link);
    openExternal('author-coolapk-link', coolapkProfile.url, '无法打开酷安主页');
    return;
  }
  const handle = document.createElement('span');
  handle.className = 'author-handle';
  handle.textContent = coolapkProfile.handle;
  const pending = document.createElement('span');
  pending.className = 'author-pending';
  pending.textContent = '主页链接待补充';
  host.append(handle, pending);
}

let copyTimer;
async function writeClipboard(content) {
  if (navigator.clipboard?.writeText) {
    try {
      await navigator.clipboard.writeText(content);
      return true;
    } catch {}
  }
  const area = document.createElement('textarea');
  area.className = 'copy-proxy';
  area.value = content;
  area.readOnly = true;
  document.body.append(area);
  area.select();
  let copied = false;
  try {
    copied = typeof document.execCommand === 'function' && document.execCommand('copy');
  } catch {}
  area.remove();
  return copied;
}

async function copyLog() {
  const content = element('reclaim-log').textContent || '';
  const ok = await writeClipboard(content);
  const status = element('copy-log-status');
  status.dataset.state = ok ? 'ok' : 'error';
  status.textContent = ok ? '已复制日志内容' : '复制失败，请展开日志手动选择复制';
  clearTimeout(copyTimer);
  copyTimer = setTimeout(() => {
    status.dataset.state = '';
    status.textContent = '';
  }, 2600);
}

function versionParts(value) {
  return value.split('.').map(part => Number.parseInt(part, 10)).map(part => Number.isFinite(part) ? part : 0);
}

function hasNewerVersion(current, latest) {
  const left = versionParts(latest);
  const right = versionParts(current);
  for (let index = 0; index < Math.max(left.length, right.length); index += 1) {
    if ((left[index] || 0) !== (right[index] || 0)) return (left[index] || 0) > (right[index] || 0);
  }
  return false;
}

async function checkUpdate() {
  if (!window.ksu?.exec || updateBusy) return;
  updateBusy = true;
  const button = element('check-update');
  button.disabled = true;
  text('update-status', '正在检查 GitHub 最新发布…');
  element('update-details').hidden = true;
  try {
    const moduleText = await exec(`cat ${addonDirectory}/module.prop 2>/dev/null`);
    const current = keyValues(moduleText).version || '—';
    const response = await fetch('https://api.github.com/repos/ltcdz5/gt5pro-pulse-kernel/releases?per_page=10', {
      headers: { Accept: 'application/vnd.github+json' },
      cache: 'no-store',
    });
    if (!response.ok) throw new Error(`GitHub HTTP ${response.status}`);
    const releases = await response.json();
    const latest = Array.isArray(releases) ? releases.find(release => release && !release.draft) : null;
    if (!latest) throw new Error('没有可用发布');
    const addonName = (latest.assets || []).map(asset => asset.name).find(name => /^Pulse-Kernel-Addon-v[\d.]+\.zip$/.test(name));
    const latestVersion = addonName ? addonName.match(/^Pulse-Kernel-Addon-v([\d.]+)\.zip$/)[1] : '';
    const statusText = !latestVersion
      ? `当前 Addon v${current} · 最新发布 ${latest.tag_name}`
      : hasNewerVersion(current, latestVersion)
        ? `发现新版本 Addon v${latestVersion}`
        : `当前 Addon v${current} 已是最新`;
    text('update-status', statusText);
    text('update-body', `${latest.name || latest.tag_name}\n${latest.tag_name}\n\n${latest.body || '暂无发布说明'}`);
    element('update-details').hidden = false;
    window.ksu.toast?.(statusText);
  } catch {
    text('update-status', '检查失败：请确认网络可访问 GitHub 后重试');
  } finally {
    updateBusy = false;
    button.disabled = false;
  }
}

element('refresh').addEventListener('click', refresh);
element('mode-page').addEventListener('click', () => setOption('exec', 'sync'));
element('mode-batch').addEventListener('click', () => setOption('exec', 'batch'));
element('mode-async').addEventListener('click', () => setOption('exec', 'async'));
element('backend-auto').addEventListener('click', () => setOption('backend', 'auto'));
element('backend-kernel').addEventListener('click', () => setOption('backend', 'kernel'));
element('backend-addon').addEventListener('click', () => setOption('backend', 'addon'));
element('codec-zstd').addEventListener('click', () => setOption('codec', 'zstd'));
element('codec-lz4').addEventListener('click', () => setOption('codec', 'lz4'));
element('reclaim-toggle').addEventListener('click', () => {
  const active = latest?.reclaim?.stats?.running === '1' || latest?.reclaim?.config?.enabled === '1';
  reclaimAction(`${addonDirectory}/control.sh ${active ? 'disable' : 'enable'}`, active ? '已停用' : '已启用');
});
element('reclaim-once').addEventListener('click', () =>
  reclaimAction(`${addonDirectory}/control.sh once`, '已执行一次检查'));
element('reclaim-restart').addEventListener('click', () =>
  reclaimAction(`${addonDirectory}/control.sh stop; sleep 1; ${addonDirectory}/control.sh enable`, '守护进程已重启'));
element('check-update').addEventListener('click', checkUpdate);
element('copy-log').addEventListener('click', copyLog);
openExternal('author-github', 'https://github.com/ltcdz5', '无法打开 GitHub 主页');
openExternal('project-link', 'https://github.com/ltcdz5/gt5pro-pulse-kernel', '无法打开项目地址');
renderAuthors();
document.addEventListener('visibilitychange', () => {
  if (document.hidden) clearTimeout(timer);
  else {
    refresh();
    readTheme();
  }
});
darkQuery.addEventListener('change', readTheme);
window.addEventListener('focus', readTheme);
window.addEventListener('resize', drawReclaimChart);
refresh();
readTheme();
