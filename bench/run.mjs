// Drives bench.html (v86 i686 guests) and JSLinux x86_64 in headless Chromium + WebKit; prints JSON.
import { chromium, webkit } from 'playwright';
import fs from 'node:fs';
const BASE = process.env.BASE || 'http://127.0.0.1:8080';
const RELAY = process.env.RELAY || 'wisp://127.0.0.1:5001/';
const out = [];
const save = () => fs.writeFileSync('results.json', JSON.stringify(out, null, 1));

async function v86case(browser, bname, os, mem, net, timeoutS) {
  const page = await browser.newPage();
  const url = `${BASE}/bench.html?os=${os}&mem=${mem}&net=${net ? 1 : 0}&relay=${encodeURIComponent(RELAY)}`;
  const t0 = Date.now(); let r;
  try {
    await page.goto(url);
    await page.waitForFunction(() => window.BENCH && window.BENCH.done, null, { timeout: timeoutS * 1000, polling: 500 });
  } catch (e) { console.log(`[${bname} ${os}] ${e.message.split('\n')[0]}`); }
  r = await page.evaluate(() => window.BENCH).catch(e => ({ error: String(e) }));
  r.browser = bname; r.wall_s = (Date.now() - t0) / 1000;
  r.tail = (r.lines || []).slice(-25); delete r.lines;
  console.log(JSON.stringify({ browser: bname, os, mem, net, marks: r.marks, error: r.error }));
  out.push(r); save(); await page.close();
}

async function jslinux(browser, bname) {
  const page = await browser.newPage();
  const res = { browser: bname, os: 'jslinux-alpine-x86_64', marks: {} };
  const text = () => page.evaluate(() => document.getElementById('term_container').innerText);
  const waitFor = async (re, s) => { const end = Date.now() + s * 1000; while (Date.now() < end) { const t = await text(); if (re.test(t)) return t; await page.waitForTimeout(250); } throw new Error('timeout ' + re); };
  const t0 = Date.now();
  try {
    await page.goto('https://bellard.org/jslinux/vm.html?cpu=x86_64&url=alpine-x86_64.cfg&mem=256');
    await waitFor(/localhost:~#\s*$/m, 300); res.marks.PROMPT = Date.now() - t0;
    await page.click('#term_container');
    const run = async (name, cmd, re, s) => { const a = Date.now(); await page.keyboard.type(cmd + '\n', { delay: 5 }); await waitFor(re, s); res.marks[name] = Date.now() - a; };
    await run('UNAME', 'echo U=$(uname -m)', /U=x86_64/, 30);
    await run('CPU', 'dd if=/dev/zero bs=1M count=16 2>/dev/null | md5sum; echo CPUDONE', /CPUDONE\s*\n/, 300);
    await run('PY', "python3 -c 'print(sum(i*i for i in range(200000)))' 2>&1; echo PYDONE", /PYDONE\s*\n/, 300);
    res.tail = (await text()).split('\n').slice(-20);
  } catch (e) { res.error = e.message; res.tail = (await text().catch(() => '')).split('\n').slice(-20); }
  res.wall_s = (Date.now() - t0) / 1000;
  console.log(JSON.stringify(res)); out.push(res); save(); await page.close();
}

for (const [bname, bt] of [['chromium', chromium], ['webkit', webkit]]) {
  const browser = await bt.launch();
  await v86case(browser, bname, 'alpine', 128, false, 240);
  await v86case(browser, bname, 'debian', 256, false, 400);
  await jslinux(browser, bname);
  if (bname === 'chromium') {
    await v86case(browser, bname, 'alpine', 128, true, 400);
    await v86case(browser, bname, 'debian', 256, true, 1500);
  }
  await browser.close();
}
save();
