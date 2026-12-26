// 화면 테스트: 브라우저에서 실제로 눌러가며 완주, 패배, 이어하기를 확인한다. node tests/ui.js [스크린샷 폴더]
const { chromium } = require('playwright'), path = require('path'), assert = require('assert');
const url = 'file://' + path.resolve(__dirname, '../index.html'), shots = process.argv[2];
(async () => {
  const b = await chromium.launch();
  const play = async (name, viewport, win, rs) => {
    const c = await b.newContext({ viewport }), p = await c.newPage(), err = []; p.setDefaultTimeout(5000);
    let s = rs; const rnd = (n) => { s = (s * 16807) % 2147483647; return s % n; };
    p.on('pageerror', (e) => err.push(e.message)); p.on('console', (m) => m.type() === 'error' && err.push(m.text()));
    const mode = () => p.evaluate(() => GUSEUL.debug.mode), wide = async (at) => assert((await p.evaluate(() => document.documentElement.scrollWidth - innerWidth)) <= 0, at + ' 가로 넘침');
    await p.goto(url); await p.click('[data-a=help]'); await p.click('[data-a=close]'); await p.click('[data-a=new]'); await p.click(`.card >> nth=${rnd(3)}`);
    let seen = new Set(), resumed = false, m;
    for (let i = 0; i < 120; i++) {
      m = await mode(); seen.add(m); await wide(m);
      if (m === 'battle') { await p.evaluate((w) => { const s = GUSEUL.debug.sim; if (s.over) return; if (w) GUSEUL.debug.win(); else s.units.forEach((u) => { if (!u.team) { u.revived = true; s.hurt(u, 1e7, null, { shared: 1 }); } }); }, win); await p.waitForFunction(() => GUSEUL.debug.mode !== 'battle', null, { timeout: 9000 }); }
      else if (m === 'reward') {
        const cards = p.locator('.card:not([disabled])'), n = await cards.count();
        if (n && !(await p.locator('[data-a=leave].big').count())) { await cards.nth(rnd(n)).click(); if (await p.locator('.swaps [data-a=target]').count()) { seen.add('target'); await p.locator('.swaps [data-a=target]').first().click(); } }
        else await p.click('[data-a=leave]');
      } else if (m === 'door') {
        if (!resumed && (await p.locator('.mates [data-a=hero]').count()) > 1) { await p.locator('.mates [data-a=hero]').first().click(); await p.locator('[data-a=swap]').first().click(); await p.click('[data-a=close]'); await p.reload(); await p.click('[data-a=resumeRun]'); assert.strictEqual(await mode(), 'door'); resumed = true; seen.add('resume+swap'); }
        const d = p.locator('.card'); let k = rnd(await d.count()); for (let j = 0; j < (await d.count()); j++) if ((await d.nth(j).textContent()).includes('동료')) k = j; await d.nth(k).click();
      } else break;
    }
    assert.strictEqual(m, win ? 'clear' : 'dead');
    if (shots) await p.screenshot({ path: `${shots}/ui-${name}.png`, fullPage: true });
    await p.click('[data-a=home]'); await p.click('[data-a=book]'); if (shots) await p.screenshot({ path: `${shots}/ui-${name}-book.png` });
    assert.deepStrictEqual(err, []); console.log('통과', name, m, [...seen].join(' ')); await c.close();
  };
  await Promise.all([play('pc', { width: 1280, height: 720 }, true, 11), play('phone', { width: 360, height: 740 }, true, 23), play('lose', { width: 720, height: 900 }, false, 5)]);
  await b.close();
})().catch((e) => { console.error(e); process.exit(1); });
