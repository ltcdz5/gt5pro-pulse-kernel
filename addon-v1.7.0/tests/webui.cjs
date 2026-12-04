const assert = require('node:assert/strict');
const { readFile } = require('node:fs/promises');
const http = require('node:http');
const path = require('node:path');
const { chromium } = require('playwright');

const webroot = process.env.PULSE_WEBUI_ROOT || path.resolve(__dirname, '../webroot');
const snapshot = `@memory
MemTotal: 10485760 kB
MemAvailable: 4194304 kB
SwapTotal: 0 kB
@kernel
#47 SMP PREEMPT
@cmdline
memcomp.async=0
@stat
6442450944 1073741824 2147483648
@compressor
lz4
@events
enabled 1
bg_store_ok 5000
direct_store_ok 10
async_batches 0
compress_fail 0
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
      window.ksu = {
        exec(command, options, callback) {
          window.commands.push(command);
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
    }, snapshot);
    await page.goto(`http://127.0.0.1:${server.address().port}`);
    await page.getByText('6.00 GiB', { exact: false }).first().waitFor();
    assert.equal(await page.locator('#used-percent').textContent(), '60%');
    assert.equal(await page.locator('#ratio').textContent(), '3.00∶1');
    assert.equal(await page.locator('#guard-status').textContent(), '2 / 2 已生效');
    assert.equal(await page.locator('#mode-hybrid').isDisabled(), true);
    assert.equal(await page.locator('#codec-zstd').isDisabled(), true);
    assert.equal(await page.evaluate(() => getComputedStyle(document.querySelector('.top-bar')).paddingTop), '28px');
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth === innerWidth), true);
    assert.equal(await page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--system-primary').trim()), '#445f89');
    assert.equal(await page.locator('#project-link').getAttribute('href'), 'https://github.com/ltcdz5/gt5pro-pulse-kernel');
    assert.equal(await page.getByText('· ltcdz5', { exact: true }).isVisible(), true);
    const loadedFonts = await page.evaluate(async () => {
      await document.fonts.ready;
      return [...document.fonts].filter(font => font.status === 'loaded').map(font => font.family);
    });
    assert.equal(loadedFonts.filter(font => font === 'Pulse Flyme').length, 2);
    if (process.env.PULSE_WEBUI_SCREENSHOT) {
      await page.evaluate(() => {
        window.fixture = window.fixture.replace('#47 SMP PREEMPT', '#51 SMP PREEMPT') +
          '@async\n0\n@capabilities\nasync 1\n@boot-codec\nlocked\n';
      });
      await page.locator('#refresh').click();
      await page.getByText('重启后生效', { exact: true }).waitFor();
      await page.screenshot({ path: process.env.PULSE_WEBUI_SCREENSHOT, fullPage: true });
      await page.evaluate(data => { window.fixture = data; }, snapshot);
    }

    await page.evaluate(() => {
      window.fixture = window.fixture.replace('MemAvailable: 4194304', 'MemAvailable: 3145728')
        .replace('dark 0\n--system-primary #445f89', 'dark 1\n--system-primary #acc8f8') +
        '@async\n0\n@async-default\n0\n@capabilities\nasync 1\n';
    });
    await page.waitForFunction(() => document.querySelector('#used-percent').textContent === '70%');
    assert.equal(await page.locator('html').getAttribute('data-theme'), 'dark');
    assert.equal(await page.locator('#mode-hybrid').isEnabled(), true);
    await page.locator('#mode-hybrid').click();
    await page.waitForFunction(() => document.querySelector('#mode-hybrid').getAttribute('aria-pressed') === 'true');
    assert.equal(await page.evaluate(() => window.commands.filter(command => command.includes("printf '%s\\n' '1' >")).length), 1);
    await page.getByText('默认混合 · 即时生效', { exact: true }).waitFor();
    assert.equal(await page.evaluate(() => window.commands.some(command =>
      command.includes("'/data/adb/pulse-memguard/async'"))), true);

    await page.evaluate(() => {
      window.fixture = window.fixture.replace('#47 SMP PREEMPT', '#51 SMP PREEMPT') +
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
    assert.equal(await page.locator('#mode-hybrid').isDisabled(), true);
    assert.equal(await page.locator('#guard-status').textContent(), '0 / 2 已生效');
    await page.setViewportSize({ width: 320, height: 740 });
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth === innerWidth), true);
    await page.locator('#project-link').click();
    assert.equal(await page.evaluate(() => window.commands.filter(command => command.startsWith('am start ')).length), 1);
    assert.deepEqual(errors, []);
  } finally {
    await browser?.close();
    server.close();
  }
}

main().then(() => console.log('PASS: live sample, safe insets, Monet, dark theme, fonts, saved boot codec and unavailable states'))
  .catch(error => { console.error(error); process.exitCode = 1; });
