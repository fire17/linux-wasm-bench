// Drives bench64.html (v86_64 fork, Alpine x86_64) in headless Chromium + WebKit; prints JSON.
import { chromium, webkit } from 'playwright';
import fs from 'node:fs';
const BASE = process.env.BASE || 'http://127.0.0.1:8080';
const RELAY = process.env.RELAY || 'wisp://127.0.0.1:5001/';
const out = [];
async function one(bt, bname, net, timeoutS, extra = '') {
  const browser = await bt.launch(); const page = await browser.newPage();
  const t0 = Date.now();
  try {
    await page.goto(`${BASE}/bench64.html?net=${net ? 1 : 0}&relay=${encodeURIComponent(RELAY)}${extra}`);
    await page.waitForFunction(() => window.BENCH && window.BENCH.done, null, { timeout: timeoutS * 1000, polling: 1000 });
  } catch (e) { console.log(`[${bname} net=${net}] ${e.message.split('\n')[0]}`); }
  const r = await page.evaluate(() => window.BENCH).catch(e => ({ error: String(e) }));
  r.browser = bname; r.wall_s = (Date.now() - t0) / 1000; r.tail = (r.lines || []).slice(-30); delete r.lines;
  console.log(JSON.stringify({ browser: bname, net, marks: r.marks, wall_s: r.wall_s }));
  out.push(r); fs.writeFileSync('results64.json', JSON.stringify(out, null, 1));
  await browser.close();
}
await one(chromium, 'chromium', false, 900, '&codex=1');
await one(webkit, 'webkit', false, 1200, '&codex=1');
await one(chromium, 'chromium', true, 1200);
