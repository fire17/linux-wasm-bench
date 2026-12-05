// Boots public x86_64 browser emulators (qemu-wasm demo, JSLinux x86_64) in headless Chromium; measures
// time-to-prompt, bytes transferred, a small CPU test. Read-only use of public demo pages.
import { chromium } from 'playwright';
import fs from 'node:fs';
const out = [];
async function run(name, url, termSel, promptRe, login, cmds, timeoutS) {
  const browser = await chromium.launch(); const ctx = await browser.newContext(); const page = await ctx.newPage();
  let bytes = 0; const big = {};
  page.on('response', async r => { try { const b = (await r.body()).length; bytes += b; if (b > 500000) big[r.url().split('/').slice(-2).join('/')] = b; } catch {} });
  const res = { name, marks: {} }; const t0 = Date.now();
  const text = () => page.evaluate(s => (document.querySelector(s) || document.body).innerText, termSel);
  const waitFor = async (re, s) => { const end = Date.now() + s * 1000; while (Date.now() < end) { const t = await text().catch(() => ''); if (re.test(t)) return t; await page.waitForTimeout(500); } throw new Error('timeout ' + re); };
  try {
    await page.goto(url, { timeout: 120000 });
    if (login) { await waitFor(/login:\s*$/m, timeoutS); res.marks.LOGIN = Date.now() - t0; await page.click(termSel); await page.keyboard.type('root\n'); }
    await waitFor(promptRe, timeoutS); res.marks.PROMPT = Date.now() - t0;
    await page.click(termSel);
    for (const [k, cmd, re, s] of cmds) { const a = Date.now(); await page.keyboard.type(cmd + '\n', { delay: 5 }); await waitFor(re, s); res.marks[k] = Date.now() - a; }
  } catch (e) { res.error = e.message; }
  res.tail = (await text().catch(() => '')).split('\n').slice(-25);
  res.bytes = bytes; res.big = big; res.wall_s = (Date.now() - t0) / 1000;
  console.log(JSON.stringify(res)); out.push(res); fs.writeFileSync('remote.json', JSON.stringify(out, null, 1));
  await browser.close();
}
const cmds = [
  ['UNAME', 'echo U=$(uname -m) M=$(grep MemTotal /proc/meminfo | tr -s " ")', /U=x86_64/, 60],
  ['CPU', 'time sh -c "dd if=/dev/zero bs=1M count=16 2>/dev/null | md5sum"; echo CPU""DONE', /CPUDONE/, 600],
  ['PY', 'time python3 -c "print(sum(i*i for i in range(200000)))"; echo PY""DONE', /PYDONE/, 600],
];
await run('qemu-wasm-alpine-x86_64', 'https://ktock.github.io/qemu-wasm-demo/alpine-x86_64.html', '#terminal-alpine-x86_64', /#\s*$/m, true, cmds, 900);
await run('jslinux-alpine-x86_64', 'https://bellard.org/jslinux/vm.html?cpu=x86_64&url=alpine-x86_64.cfg&mem=256', '#term_container', /localhost:~#\s*$/m, false, cmds, 600);
