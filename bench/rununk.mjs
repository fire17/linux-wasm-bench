// Read-only boot of the public unkernel.dev demo (aarch64 Linux in wasm) in Chromium + WebKit.
// Records console lines, bytes transferred, page text and a screenshot at 20 s / 60 s.
import { chromium, webkit } from 'playwright';
import fs from 'node:fs';
const out = [];
for (const [bname, bt] of [['chromium', chromium], ['webkit', webkit]]) {
  const browser = await bt.launch(); const page = await browser.newPage({ viewport: { width: 1000, height: 700 } });
  let bytes = 0; const con = []; const t0 = Date.now(); const big = {};
  page.on('console', m => con.push([Date.now() - t0, m.type(), m.text().slice(0, 300)]));
  page.on('pageerror', e => con.push([Date.now() - t0, 'pageerror', String(e).slice(0, 300)]));
  page.on('response', async r => { try { const b = (await r.body()).length; bytes += b; if (b > 300000) big[r.url().split('/').pop().slice(0, 60)] = b; } catch {} });
  const r = { browser: bname, version: browser.version() };
  try {
    await page.goto('https://unkernel.dev/?cpus=1', { timeout: 120000 });
    r.coi = await page.evaluate(() => ({ coi: self.crossOriginIsolated, jspi: typeof WebAssembly.Suspending, ua: navigator.userAgent }));
    await page.waitForTimeout(20000); await page.screenshot({ path: `unk-${bname}-20s.png` });
    r.text20 = (await page.evaluate(() => document.body.innerText)).slice(0, 1500);
    await page.waitForTimeout(40000); await page.screenshot({ path: `unk-${bname}-60s.png` });
    r.text60 = (await page.evaluate(() => document.body.innerText)).slice(0, 1500);
  } catch (e) { r.error = e.message.split('\n')[0]; }
  r.bytes = bytes; r.big = big; r.console = con.slice(0, 80);
  console.log(JSON.stringify({ browser: bname, version: r.version, coi: r.coi, bytes, error: r.error }));
  out.push(r); fs.writeFileSync('unk.json', JSON.stringify(out, null, 1)); await browser.close();
}
