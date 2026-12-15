const assert = require('node:assert/strict');
const { mkdir, readFile } = require('node:fs/promises');
const http = require('node:http');
const path = require('node:path');
const { chromium } = require('playwright');

const webroot = process.env.PULSE_WEBUI_ROOT || path.resolve(__dirname, '../webroot');
const shotDirectory = process.env.PULSE_WEBUI_SHOTS === '0' ? '' :
  (process.env.PULSE_WEBUI_SHOTS || path.resolve(__dirname, 'out'));
const snapshot = `@memory
MemTotal: 10485760 kB
MemAvailable: 4194304 kB
SwapTotal: 0 kB
@kernel
#47 SMP PREEMPT
@module
version=1.9.4
versionCode=194
@cmdline
memcomp.async=0
@exec-mode
page
@capabilities
exec 1
@stat
6442450944 1073741824 2147483648
@compressor
lz4
@async
unavailable
@sync-batch
batches 12
pages 384
@events
enabled 1
bg_store_ok 5000
direct_store_ok 10
async_batches 0
compress_fail 0
@reclaim-stats
backend=addon
execution=page
running=1
enabled=1
actions=0
effective=0
released_kb=0
scans=1
sync_batches=12
sync_pages=384
uptime_s=3
@reclaim-config
backend=auto
enabled=1
compression=sync
step_kb=8192
window_kb=131072
window_sec=60
low_pct=8
high_pct=28
psi_start=0.45
psi_stop=0.12
cpu_busy=25.0
active_ms=1000
min_anon_mb=32
app_cooldown_sec=90
secondary_enabled=0
@reclaim-mempsi
some avg10=1.25 avg60=0.80 avg300=0.40
full avg10=0.35 avg60=0.20 avg300=0.10
@reclaim-cpupsi
some avg10=3.10 avg60=2.40 avg300=1.90
full avg10=0.00 avg60=0.00 avg300=0.00
@reclaim-log
[12:41:07] scan apps=18 candidates=2 psi=1.25%
[12:41:07] reclaim com.example.app 8192 KB
[12:42:10] scan apps=18 candidates=0 psi=0.40%
@vmstat
oom_kill 0
@profiles
osense 1
nirvana 1
@theme
dark 0
--system-primary #445f89
`;

async function main() {
  const html = await readFile(path.join(webroot, 'index.html'));
  const server = http.createServer(async (request, response) => {
    const routes = {
      '/': ['text/html', 'index.html'],
      '/app.js': ['text/javascript', 'app.js'],
      '/style.css': ['text/css', 'style.css'],
      '/noto-sans-sc.woff2': ['font/woff2', 'noto-sans-sc.woff2'],
      '/flyme-latin.woff2': ['font/woff2', 'flyme-latin.woff2'],
      '/flyme-hans.woff2': ['font/woff2', 'flyme-hans.woff2'],
    };
    if (request.url === '/internal/insets.css') {
      response.setHeader('Content-Type', 'text/css');
      return response.end(':root { --safe-area-inset-top: 28px; --safe-area-inset-bottom: 24px; }');
    }
    if (request.url === '/internal/colors.css') {
      response.setHeader('Content-Type', 'text/css');
      return response.end(':root { --primary: #4940ac; }');
    }
    const route = routes[request.url];
    if (!route) return response.writeHead(404).end();
    response.setHeader('Content-Type', route[0]);
    response.end(request.url === '/' ? html : await readFile(path.join(webroot, route[1])));
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  let browser;
  try {
    browser = await chromium.launch({ channel: 'chrome' });
    const page = await browser.newPage({ viewport: { width: 390, height: 844 }, isMobile: true, deviceScaleFactor: 1 });
    page.setDefaultTimeout(6000);
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.addInitScript(data => {
      window.fixture = data;
      window.commands = [];
      window.clipboardFixture = { text: '', fail: false };
      window.execCommandResult = true;
      Object.defineProperty(navigator, 'clipboard', {
        configurable: true,
        value: {
          writeText: async value => {
            if (window.clipboardFixture.fail) throw new Error('clipboard denied');
            window.clipboardFixture.text = value;
          },
        },
      });
      document.execCommand = () => window.execCommandResult;
      // 3 秒自动轮询改为 200ms：差值断言仍然可重复，后续等待自动刷新的步骤不会被饿死。
      const nativeSetTimeout = window.setTimeout.bind(window);
      window.setTimeout = (callback, delay, ...args) =>
        nativeSetTimeout(callback, delay === 3000 ? 200 : delay, ...args);
      window.ksu = {
        exec(command, options, callback) {
          window.commands.push(command);
          if (command.includes('module.prop') && !command.includes('meminfo')) {
            setTimeout(() => window[callback](0, 'version=1.9.4\nversionCode=194\n', ''), 10);
            return;
          }
          if (command.includes('control.sh set-mode')) {
            const match = command.match(/set-mode (sync|batch|async)/);
            const value = match ? match[1] : 'sync';
            const mode = value === 'sync' ? 'page' : value;
            window.fixture = window.fixture.replace(/@exec-mode\n(page|batch|async)/, `@exec-mode\n${mode}`);
            setTimeout(() => window[callback](0, `execution=${mode}\n`, ''), 10);
            return;
          }
          if (command.includes('control.sh set-backend')) {
            const match = command.match(/set-backend (auto|kernel|addon)/);
            const value = match ? match[1] : 'auto';
            window.fixture = window.fixture.replace(/^backend=.*$/m, `backend=${value}`);
            setTimeout(() => window[callback](0, `backend=${value}\n`, ''), 10);
            return;
          }
          if (command.includes("printf '%s\\n' '1' >")) {
            window.fixture = window.fixture.replace('@async\n0', '@async\n1');
            window.fixture = window.fixture.replace('@async-default\n0', '@async-default\n1');
            setTimeout(() => window[callback](0, '1', ''), 10);
            return;
          }
          if (command.includes("printf '%s\\n' 'zstd' >")) {
            if (!window.rejectCodec) window.fixture += '@next-codec\nzstd\n';
            setTimeout(() => window[callback](0, window.rejectCodec ? 'lz4' : 'zstd', ''), 10);
            return;
          }
          if (command.includes('meminfo')) {
            const current = window.fixture;
            setTimeout(() => window[callback](0, current, ''), window.slowSample ? 500 : 10);
            return;
          }
          if (command.includes('dumpsys uimode') || command.startsWith('am start ')) {
            setTimeout(() => window[callback](0, '', ''), 10);
            return;
          }
          throw new Error('Unexpected command');
        },
      };
      window.fetch = async () => ({
        ok: true,
        json: async () => [{
          tag_name: 'pulse-stable-1215',
          name: 'Pulse Stable 1215',
          body: 'Addon v1.9.4\n\n- generic metamodule profile mounting',
          assets: [{ name: 'Pulse-Kernel-Addon-v1.9.4.zip' }],
        }],
      });
    }, snapshot);
    await page.goto(`http://127.0.0.1:${server.address().port}`);
    await page.getByText('6.00 GiB', { exact: false }).first().waitFor();
    assert.equal(await page.locator('#available-percent').textContent(), '60.0%');
    assert.equal(await page.locator('#used').textContent(), '6.00 GiB');
    assert.equal(await page.locator('#total').textContent(), '10.00 GiB');
    assert.equal(await page.locator('#ratio').textContent(), '3.00∶1');
    assert.equal(await page.locator('#guard-status').textContent(), '2 / 2 已生效');
    assert.equal(await page.locator('#mode-page').isDisabled(), false);
    assert.equal(await page.locator('#codec-zstd').isDisabled(), true);
    assert.equal(await page.evaluate(() => getComputedStyle(document.querySelector('.top-bar')).paddingTop), '28px');
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    assert.equal(await page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--system-primary').trim()), '#445f89');

    // 内核版本必须来自设备 uname -v，而不是写死的 #47。
    assert.equal(await page.locator('#kernel-version').textContent(), '#47');
    assert.equal(await page.locator('#module-version').textContent(), 'v1.9.4');
    assert.equal(await page.locator('#sync-batches').textContent(), '12 批 / 384 页');
    assert.equal(await page.locator('#mode-batch').textContent(), 'MSB');
    assert.equal(await page.locator('#sync-batch-label').textContent(), 'MSB 批量');
    await page.evaluate(() => {
      window.fixture = window.fixture.replace('#47 SMP PREEMPT', '#95-pulse-stable-1215 SMP PREEMPT Tue Dec 15 21:30:00 CST 2026');
    });
    await page.locator('#refresh').click();
    await page.waitForFunction(() => document.querySelector('#kernel-version').textContent === '#95-pulse-stable-1215');
    assert.equal(await page.locator('#kernel-version').textContent(), '#95-pulse-stable-1215');

    // 作者信息：GitHub 与酷安都必须是真实链接。
    const githubLink = page.locator('#author-github');
    assert.equal(await githubLink.getAttribute('href'), 'https://github.com/ltcdz5');
    assert.equal(await githubLink.getAttribute('target'), '_blank');
    assert.match(await githubLink.getAttribute('rel') || '', /noopener/);
    assert.match(await githubLink.getAttribute('rel') || '', /noreferrer/);
    await githubLink.focus();
    assert.equal(await page.evaluate(() => document.activeElement?.id), 'author-github');
    const coolapkLink = page.locator('#author-coolapk-link');
    assert.equal(await coolapkLink.getAttribute('href'), 'https://www.coolapk.com/u/22591431');
    assert.equal(await coolapkLink.getAttribute('target'), '_blank');
    assert.equal(await page.locator('#author-coolapk').innerText(), '@天玑1100逆天功耗');

    // 图例：四项、位于画布之前，且带图形与单位说明。
    assert.equal(await page.locator('.chart-legend li').count(), 4);
    const legendText = (await page.locator('.chart-legend').innerText()).replace(/\s+/g, ' ');
    for (const token of ['面积', '%', '虚线', '点线', '柱', '个']) {
      assert.equal(legendText.includes(token), true, `图例缺少 ${token}`);
    }
    assert.equal(await page.evaluate(() => {
      const legend = document.querySelector('.chart-legend');
      const canvas = document.querySelector('#reclaim-chart');
      return Boolean(legend.compareDocumentPosition(canvas) & Node.DOCUMENT_POSITION_FOLLOWING);
    }), true);
    assert.equal(legendText.includes('累计'), false);
    assert.match(await page.locator('.chart-total').innerText(), /累计动作\s+0\s+个/);

    // 柱状数值必须是相邻采样差值，累计值只出现在图头。
    await page.evaluate(() => { window.fixture = window.fixture.replace('actions=0', 'actions=5'); });
    await page.locator('#refresh').click();
    await page.waitForFunction(() =>
      document.querySelector('#chart-actions-total').textContent === '5' &&
      document.querySelector('#chart-actions-delta').textContent === '5');
    await page.evaluate(() => { window.fixture = window.fixture.replace('actions=5', 'actions=8'); });
    await page.locator('#refresh').click();
    await page.waitForFunction(() =>
      document.querySelector('#chart-actions-total').textContent === '8' &&
      document.querySelector('#chart-actions-delta').textContent === '3');

    // 控制方式：模块控制 / 内核控制，不得出现“原生内核”。
    assert.equal(await page.locator('#reclaim-state').textContent(), '模块控制 · 运行中');
    assert.equal(await page.locator('#reclaim-backend').textContent(), '模块控制');
    await page.evaluate(() => { window.fixture = window.fixture.replace('backend=addon', 'backend=kernel'); });
    await page.locator('#refresh').click();
    await page.waitForFunction(() => document.querySelector('#reclaim-state').textContent === '内核控制 · 运行中');
    assert.equal(await page.locator('#reclaim-backend').textContent(), '内核控制');
    assert.equal((await page.locator('body').innerText()).includes('原生内核'), false);
    assert.equal((await page.locator('body').innerText()).includes('Addon 运行中'), false);

    // 复制日志：成功与失败路径都不能改变 details 展开状态。
    const logDetails = page.locator('details:has(#reclaim-log)');
    const detailsOpen = await logDetails.evaluate(node => node.open);
    await page.locator('#copy-log').click();
    await page.getByText('已复制日志内容', { exact: true }).waitFor();
    assert.equal(await page.evaluate(() => window.clipboardFixture.text), await page.locator('#reclaim-log').textContent());
    assert.equal(await page.locator('#copy-log-status').getAttribute('data-state'), 'ok');
    assert.equal(await logDetails.evaluate(node => node.open), detailsOpen);
    await page.evaluate(() => {
      window.clipboardFixture.fail = true;
      window.execCommandResult = false;
    });
    await page.locator('#copy-log').click();
    await page.getByText('复制失败，请展开日志手动选择复制', { exact: true }).waitFor();
    assert.equal(await page.locator('#copy-log-status').getAttribute('data-state'), 'error');
    assert.equal(await logDetails.evaluate(node => node.open), detailsOpen);
    await page.evaluate(() => {
      window.clipboardFixture.fail = false;
      window.execCommandResult = true;
    });

    // 底栏：风险提示在最后一项，About 内没有风险提示，也没有备份提示或“实验版本”。
    assert.equal(await page.evaluate(() => document.querySelector('footer').lastElementChild?.className), 'footer-risk');
    assert.match(await page.locator('footer').innerText(), /风险自担/);
    assert.equal((await page.locator('footer').innerText()).includes('实验版本'), false);
    assert.equal((await page.locator('.about').innerText()).includes('风险自担'), false);
    assert.equal((await page.locator('body').innerText()).includes('安装前请备份当前 boot'), false);

    await page.locator('#check-update').click();
    await page.getByText('当前 Addon v1.9.4 已是最新', { exact: true }).waitFor();
    assert.equal(await page.locator('#update-details').isVisible(), true);
    assert.equal(await page.locator('#update-status').textContent(), '当前 Addon v1.9.4 已是最新');

    const loadedFonts = await page.evaluate(async () => {
      await document.fonts.ready;
      return [...document.fonts].filter(font => font.status === 'loaded').map(font => font.family);
    });
    assert.equal(loadedFonts.filter(font => font === 'Pulse Flyme').length, 2);

    if (shotDirectory) {
      await mkdir(shotDirectory, { recursive: true });
      await page.evaluate(() => {
        window.scrollTo(0, 0);
        const status = document.querySelector('#copy-log-status');
        status.textContent = '';
        delete status.dataset.state;
      });
      await page.screenshot({ path: path.join(shotDirectory, 'webui-390.png'), fullPage: true });
    }
    if (process.env.PULSE_WEBUI_SECTIONS) {
      const sectionDirectory = process.env.PULSE_WEBUI_SECTIONS;
      await mkdir(sectionDirectory, { recursive: true });
      await page.evaluate(() => {
        window.scrollTo(0, 0);
        document.querySelector('.top-bar').style.position = 'static';
        const status = document.querySelector('#copy-log-status');
        status.textContent = '';
        delete status.dataset.state;
      });
      const sections = {
        'addon-overview.png': '.overview',
        'addon-memcomp.png': 'section[aria-labelledby="memcomp-heading"]',
        'addon-controls.png': 'section[aria-labelledby="controls-heading"]',
        'addon-guard.png': 'section[aria-labelledby="guard-heading"]',
        'addon-reclaim.png': 'section[aria-labelledby="reclaim-heading"]',
        'addon-about.png': 'section.about',
      };
      for (const [name, selector] of Object.entries(sections)) {
        await page.locator(selector).screenshot({ path: path.join(sectionDirectory, name) });
      }
      await page.evaluate(() => {
        document.querySelector('.top-bar').style.position = '';
      });
    }
    if (process.env.PULSE_WEBUI_SCREENSHOT) {
      await page.evaluate(() => {
        window.fixture = window.fixture.replace(/#\S+ SMP PREEMPT/, '#51 SMP PREEMPT') +
          '@async\n0\n@capabilities\nasync 1\n@boot-codec\nlocked\n';
      });
      await page.locator('#refresh').click();
      await page.getByText('重启后生效', { exact: true }).waitFor();
      await page.screenshot({ path: process.env.PULSE_WEBUI_SCREENSHOT, fullPage: true });
      await page.evaluate(data => { window.fixture = data; }, snapshot);
    }

    await page.evaluate(() => {
      window.fixture = window.fixture.replace('MemAvailable: 4194304', 'MemAvailable: 3145728')
        .replace('dark 0\n--system-primary #445f89', 'dark 1\n--system-primary #acc8f8');
    });
    await page.waitForFunction(() => document.querySelector('#available-percent').textContent === '70.0%');
    assert.equal(await page.locator('html').getAttribute('data-theme'), 'dark');
    assert.equal(await page.locator('#mode-batch').isEnabled(), true);
    await page.locator('#mode-batch').click();
    await page.waitForFunction(() => document.querySelector('#mode-batch').getAttribute('aria-pressed') === 'true');
    assert.equal(await page.evaluate(() => window.commands.some(command => command.includes('control.sh set-mode batch'))), true);
    await page.getByText('MSB 批量同步 · 即时生效', { exact: true }).waitFor();
    assert.equal(await page.evaluate(() => window.commands.some(command =>
      command.includes('control.sh set-mode batch'))), true);

    await page.evaluate(() => {
      window.fixture = window.fixture.replace(/#\S+ SMP PREEMPT/, '#51 SMP PREEMPT') +
        '@boot-codec\nlocked\n';
      window.rejectCodec = true;
    });
    await page.locator('#refresh').click();
    await page.getByRole('button', { name: 'Zstd' }).click();
    await page.getByText('保存失败，请查看当前值。').waitFor();
    assert.equal(await page.locator('#codec').textContent(), 'LZ4');
    await page.evaluate(() => {
      window.rejectCodec = false;
      window.slowSample = true;
    });
    await page.locator('#refresh').click();
    await page.getByRole('button', { name: 'Zstd' }).click();
    await page.getByText('已保存，下次重启使用 Zstd').waitFor();
    assert.equal(await page.locator('#codec').textContent(), 'LZ4');
    await page.getByText('待重启 · Zstd').waitFor();
    assert.equal(await page.locator('#codec-zstd').getAttribute('aria-pressed'), 'true');
    assert.equal(await page.evaluate(() => window.commands.filter(command =>
      command.includes("printf '%s\\n' 'zstd' >") &&
      !command.includes('cat \'/sys/kernel/mm/memcomp/compressor\'')).length), 2);
    await page.evaluate(() => { window.slowSample = false; });
    await page.waitForFunction(() => !document.querySelector('#refresh').disabled);
    if (process.env.PULSE_WEBUI_DARK_SCREENSHOT) {
      await page.screenshot({ path: process.env.PULSE_WEBUI_DARK_SCREENSHOT, fullPage: true });
    }

    await page.evaluate(() => { window.fixture = '@memory\nMemTotal: 1024 kB\nMemAvailable: 1024 kB\n'; });
    await page.locator('#refresh').click();
    await page.getByText('当前内核未提供 Memcomp 统计').waitFor();
    assert.equal(await page.locator('#ratio').textContent(), '—');
    assert.equal(await page.locator('#mode-page').isDisabled(), true);
    assert.equal(await page.locator('#guard-status').textContent(), '0 / 2 已生效');

    // 320px：长内核版本必须动态显示、不溢出，标签左值右且同一行。
    await page.setViewportSize({ width: 320, height: 740 });
    await page.evaluate(data => {
      window.fixture = data.replace('#47 SMP PREEMPT', '#95-pulse-stable-1215-long-build-tag SMP PREEMPT Tue Dec 15 21:30:00 CST 2026');
    }, snapshot);
    await page.locator('#refresh').click();
    await page.waitForFunction(() => document.querySelector('#kernel-version').textContent === '#95-pulse-stable-1215-long-build-tag');
    const kernelRow = await page.evaluate(() => {
      const dd = document.querySelector('#kernel-version');
      const dt = dd.parentElement.querySelector('dt');
      const label = dt.getBoundingClientRect();
      const value = dd.getBoundingClientRect();
      return {
        labelLeftOfValue: label.left < value.left,
        labelBeforeValue: label.right <= value.left + 1,
        sameRow: label.top < value.bottom && value.top < label.bottom,
        textAlign: getComputedStyle(dd).textAlign,
        scrollWidth: document.documentElement.scrollWidth,
        innerWidth,
      };
    });
    assert.equal(kernelRow.labelLeftOfValue, true);
    assert.equal(kernelRow.labelBeforeValue, true);
    assert.equal(kernelRow.sameRow, true);
    assert.equal(kernelRow.textAlign, 'right');
    assert.equal(kernelRow.scrollWidth <= kernelRow.innerWidth, true);
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    if (shotDirectory) {
      await page.screenshot({ path: path.join(shotDirectory, 'webui-320.png'), fullPage: true });
    }

    await page.locator('#project-link').click();
    assert.equal(await page.evaluate(() => window.commands.some(command =>
      command.startsWith('am start ') && command.includes('https://github.com/ltcdz5/gt5pro-pulse-kernel'))), true);
    await page.locator('#author-coolapk-link').click();
    assert.equal(await page.evaluate(() => window.commands.some(command =>
      command.startsWith('am start ') && command.includes('https://www.coolapk.com/u/22591431'))), true);
    assert.deepEqual(errors, []);
  } finally {
    await browser?.close();
    server.close();
  }
}

main().then(() => console.log('PASS: live sample, dynamic kernel version, legend/delta, copy log, authors, footer risk, 320px layout'))
  .catch(error => { console.error(error); process.exitCode = 1; });
