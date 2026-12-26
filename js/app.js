// 화면과 입력. 규칙 판정은 sim.js / run.js 에서만 한다.
(function (G) {
  'use strict';
  const B = G.BAL, D = G.draw, A = G.audio, DT = 1 / 60, $ = (id) => document.getElementById(id);
  const cv = $('cv'), cx = cv.getContext('2d'), screen = $('screen'), sheet = $('sheet');
  const store = { get(k, d) { try { return JSON.parse(localStorage.getItem('guseul.' + k)) || d; } catch (e) { return d; } }, set(k, v) { try { localStorage.setItem('guseul.' + k, JSON.stringify(v)); } catch (e) { /* 저장이 막혀도 게임은 된다 */ } } };
  const meta = Object.assign({ best: 0, clears: 0, grade: 1, combos: [], flung: false, mute: false, speed: 1, plays: 0 }, store.get('meta', {}));
  const saveMeta = () => store.set('meta', meta);
  let run = null, sim = null, mode = 'title', acc = 0, clock = 0, aim = null, paused = false, hold = 0, intro = 0, outro = 0, pick = -1, grade = meta.grade, report = '', demoWait = 1;
  const fx = { list: [], bubbles: [], shake: 0 };
  A.muted = meta.mute;

  // ───────── 크기 맞추기 ─────────
  let scale = 1;
  function fit() {
    const el = $('field'), st = getComputedStyle(el), k = Math.min((el.clientWidth - 2 * parseFloat(st.paddingLeft)) / B.W, (el.clientHeight - 2 * parseFloat(st.paddingTop)) / B.H), dpr = Math.min(2, window.devicePixelRatio || 1);
    if (k <= 0) return;
    cv.style.width = B.W * k + 'px'; cv.style.height = B.H * k + 'px'; scale = k * dpr;
    cv.width = Math.round(B.W * scale); cv.height = Math.round(B.H * scale);
  }
  const ro = new ResizeObserver(fit); ro.observe($('field'));

  // ───────── 연출 ─────────
  const add = (o) => { if (fx.list.length < 170) fx.list.push(Object.assign({ t: 0 }, o)); };
  const num = (x, y, text, color, size, d) => add({ type: 'num', x, y, text, color, size, d: d || 0.75 });
  const ring = (x, y, r, color, w, fill) => add({ type: 'ring', x, y, r, color, w: w || 8, d: 0.38, fill });
  function bits(x, y, n, color, v) { if (D.reduce) n = Math.min(n, 3); for (let i = 0; i < n; i++) { const a = Math.random() * 6.3, s = v * (0.4 + Math.random() * 0.8); add({ type: 'bit', x, y, vx: Math.cos(a) * s, vy: Math.sin(a) * s - 60, r: 3 + Math.random() * 4, color, d: 0.5 }); } }
  const SKIP = { burn: 1, poison: 1 };
  function consume(ev) {
    for (const e of ev) {
      switch (e.type) {
        case 'dmg': {
          const big = e.crit || e.kind === 'fling' || e.kind === 'meteor';
          num(e.x + (Math.random() - 0.5) * 24, e.y - 6, String(e.n), e.team === 0 ? '#ff8d7d' : e.crit ? '#ffe14d' : SKIP[e.kind] ? '#c7f08a' : '#fff', big ? 31 : e.team === 0 ? 22 : 20);
          if (e.crit) { A.play('crit'); hold = Math.max(hold, 0.035); } else if (!SKIP[e.kind]) A.play('hit'); break;
        }
        case 'heal': if (e.n >= 2) num(e.x, e.y - 14, '+' + e.n, '#7be495', 20); break;
        case 'wall': if (e.v > 130) A.play('tick', Math.min(1, e.v / 500)); if (e.v > 380) bits(e.x, e.y, 4, '#fff', 120); break;
        case 'tick': A.play('tick', 0.5); break;
        case 'pin': A.play('tick', 1); break;
        case 'bump': A.play('tick', 1); if (e.flung) { ring(e.x, e.y, 46, '#fff', 9); bits(e.x, e.y, 9, '#ffe14d', 230); hold = Math.max(hold, 0.055); fx.shake = Math.max(fx.shake, 9); } break;
        case 'slam': ring(e.x, e.y, e.r, '#ffd23f', 12, 1); A.play('boom'); fx.shake = Math.max(fx.shake, 5); break;
        case 'blast': { const col = { magic: '#7ff0e4', bless: '#fff3a6', poison: '#9be05a', frost: '#c4f1ff', hap: '#ff8b3d', bomb: '#ff6a3d', meteor: '#ff8b3d' }[e.kind] || '#fff'; ring(e.x, e.y, e.r, col, 12, 1); bits(e.x, e.y, 7, col, 200); A.play(e.kind === 'frost' ? 'law' : 'boom'); if (e.kind === 'bomb' || e.kind === 'meteor') fx.shake = Math.max(fx.shake, 10); break; }
        case 'bolt': { const p = [[e.x, e.y]]; for (let i = 1; i < 6; i++) p.push([e.x + (e.x2 - e.x) * i / 6 + (Math.random() - 0.5) * 34, e.y + (e.y2 - e.y) * i / 6 + (Math.random() - 0.5) * 34]); p.push([e.x2, e.y2]); add({ type: 'bolt', p, d: 0.28 }); A.play('bolt'); break; }
        case 'link': add({ type: 'line', x: e.x, y: e.y, x2: e.x2, y2: e.y2, color: '#7be495', d: 0.5 }); break;
        case 'hap': num(e.x, e.y - 26, '합!', '#ffe14d', 34, 0.9); ring(e.x, e.y, 58, '#ffe14d', 9); A.play('hap'); break;
        case 'bell': ring(e.x, e.y, 150, '#fff3a6', 5); break;
        case 'coin': A.play('coin'); num(e.x, e.y - 8, '+1', '#ffd23f', 18, 0.5); break;
        case 'fling': A.play('fling'); ring(e.x, e.y, 50, '#fff', 6); break;
        case 'block': ring(e.x, e.y, 22, '#a0ebff', 6); A.play('tick', 1); break;
        case 'wake': ring(e.x, e.y, 60, '#ffe14d', 8); break;
        case 'revive': num(e.x, e.y - 30, '부활!', '#ffb066', 34, 1.1); ring(e.x, e.y, 90, '#ff8b3d', 12, 1); A.play('win'); break;
        case 'ko': ring(e.x, e.y, e.r * 2, e.team ? '#fff' : '#ff4b2e', 9); bits(e.x, e.y, e.boss ? 26 : 9, e.team ? '#ffd23f' : '#ff8d7d', e.boss ? 380 : 210); A.play(e.team ? 'pop' : 'ko'); if (!e.team || e.boss) { fx.shake = 14; hold = 0.12; } break;
        case 'law': if (mode === 'battle') { A.play('law'); const el = $('laws').children[e.i]; if (el) { el.classList.remove('go'); void el.offsetWidth; el.classList.add('go'); } } break;
        case 'say': { const u = sim.get(e.id); fx.bubbles = fx.bubbles.filter((b) => b.id !== e.id).slice(-3); if (u) fx.bubbles.push({ id: e.id, text: e.text, t: 1.3, x: u.x, y: u.y - u.r }); break; }
        case 'whim': banner(G.WORLDS[e.world].name, '변덕대왕이 규칙을 바꿨어요'); showWorld(); A.play('law'); break;
        case 'ring': if (mode === 'battle') { banner('땡땡땡!', '아무도 도망 못 가요. 점점 아파져요'); A.play('hap'); } break;
        case 'spawn': ring(e.x, e.y, 110, '#8fd14f', 10); break;
      }
    }
    ev.length = 0;
  }
  function stepFx(dt) {
    for (const f of fx.list) f.t += dt;
    fx.list = fx.list.filter((f) => f.t < f.d);
    for (const b of fx.bubbles) { b.t -= dt; const u = sim && sim.get(b.id); if (u) { b.x = u.x; b.y = u.y - u.r; } }
    fx.bubbles = fx.bubbles.filter((b) => b.t > 0); fx.shake = Math.max(0, fx.shake - dt * 45);
  }
  let bannerT = 0;
  function banner(a, b) { const e = $('banner'); e.innerHTML = `<b>${a}</b><span>${b || ''}</span>`; e.className = 'on'; clearTimeout(bannerT); bannerT = setTimeout(() => (e.className = ''), 1900); }

  // ───────── 메인 루프 ─────────
  let prev = 0;
  function frame(now) {
    requestAnimationFrame(frame);
    const dt = Math.min(0.05, (now - prev) / 1000 || 0); prev = now;
    if (!sim || !(mode === 'battle' || mode === 'title')) return;
    if (!paused) clock += dt;
    let k = mode === 'title' ? 1 : meta.speed;
    if (paused) k = 0; else if (aim) k = 0.07;
    if (mode === 'battle') {
      if (intro > 0) { intro -= dt; k = 0; }
      else if (!meta.flung && run.stage === 1 && sim.flings === 0 && sim.t > 1.1 && !aim) k = 0;
      if (hold > 0) { hold -= dt; k *= 0.08; }
    }
    acc += dt * k; let n = 0;
    while (acc >= DT && n++ < 8) { acc -= DT; sim.step(DT); if (mode === 'title') demo(); }
    if (n > 8) acc = 0;
    consume(sim.events); if (!paused) stepFx(dt);
    cx.setTransform(scale, 0, 0, scale, 0, 0);
    D.scene(cx, sim, fx, { t: clock, lead: k ? acc : 0, aim });
    if (mode === 'battle') {
      hint(); hudTick();
      if (sim.over) { outro += dt; if (outro > 1.3) finish(); else if (outro - dt <= 0) { aim = null; banner(sim.over === 'win' ? '이겼다!' : '졌다…', ''); A.play(sim.over); } }
    }
  }
  function hint() { // 첫 전투에서만 나오는 조작 안내
    if (meta.flung || run.stage !== 1 || sim.flings || sim.t <= 1.1 || aim || sim.over) return;
    const u = sim.alive(0)[0], f = u && sim.near(u, 1); if (!f) return;
    const s = u.trait === 'rebel' ? -1 : 1, d = Math.hypot(f.x - u.x, f.y - u.y) || 1, k = (Math.sin(clock * 3) + 1) / 2;
    const x = u.x - s * (f.x - u.x) / d * (24 + k * 66), y = Math.min(B.H - 20, u.y - s * (f.y - u.y) / d * (24 + k * 66));
    cx.strokeStyle = '#fff'; cx.lineWidth = 5; cx.setLineDash([8, 8]); cx.beginPath(); cx.moveTo(u.x, u.y); cx.lineTo(x, y); cx.stroke(); cx.setLineDash([]);
    cx.fillStyle = '#ffe14d'; cx.strokeStyle = '#1b2036'; cx.lineWidth = 4; cx.beginPath(); cx.arc(x, y, 15, 0, 7); cx.fill(); cx.stroke();
    cx.beginPath(); cx.arc(u.x, u.y, u.r + 9 + k * 6, 0, 7); cx.strokeStyle = '#ffe14d'; cx.stroke();
    cx.font = '27px Jua, sans-serif'; cx.textAlign = 'center'; cx.lineWidth = 7; cx.strokeStyle = '#1b2036'; cx.lineJoin = 'round';
    [`${G.josa(u.name, '을', '를')} 잡고 뒤로 당겼다 놓으세요`, s < 0 ? '청개구리라서 반대로 날아가요!' : '새총처럼 튕겨 나가요'].forEach((t, i) => { cx.strokeText(t, B.W / 2, 290 + i * 36); cx.fillStyle = i ? '#fff' : '#ffe14d'; cx.fillText(t, B.W / 2, 290 + i * 36); });
  }

  // 첫 화면 뒤에서 저절로 벌어지는 구경거리
  function demoStart() {
    const seed = (Math.random() * 1e9) | 0, r = { rng: seed, stage: 4, used: [], party: [], laws: [], offers: [] };
    const ts = Object.keys(G.TRAITS).sort(() => Math.random() - 0.5), js = Object.keys(G.JOBS).sort(() => Math.random() - 0.5);
    for (let i = 0; i < 4; i++) r.party.push(G.makeHero(r, { trait: ts[i], job: js[i] }));
    sim = G.createBattle({ seed, stage: 4, grade: 1, party: r.party, laws: [], world: ['calm', 'pins', 'gold'][seed % 3], enemies: G.makeEnemies(r, 4) });
    fx.list = []; fx.bubbles = []; demoWait = 1.5;
  }
  function demo() {
    if (sim.over) { if ((demoWait -= DT) < -1) demoStart(); return; }
    if ((demoWait -= DT) > 0 || sim.energy < 1) return;
    demoWait = 2.4; const hs = sim.alive(0), h = hs[Math.floor(Math.random() * hs.length)], f = h && sim.near(h, 1);
    if (f) { const s = h.trait === 'rebel' ? -1 : 1; sim.fling(h.id, (f.x - h.x) * s, (f.y - h.y) * s, 0.7); }
  }

  // ───────── 입력: 당겨서 튕기기 ─────────
  const pos = (e) => { const r = cv.getBoundingClientRect(); return [(e.clientX - r.left) * B.W / r.width, (e.clientY - r.top) * B.H / r.height]; };
  const ready = () => mode === 'battle' && sim && !sim.over && !paused && intro <= 0;
  const noEnergy = () => { A.play('no'); const e = $('energy'); e.classList.remove('no'); void e.offsetWidth; e.classList.add('no'); };
  cv.addEventListener('pointerdown', (e) => {
    A.wake(); if (!ready() || aim) return;
    const [x, y] = pos(e); let b = null, bd = 1e9;
    for (const h of sim.alive(0)) { const d = Math.hypot(h.x - x, h.y - y) - h.r; if (d < bd) { bd = d; b = h; } }
    if (!b || bd > 46) return;
    e.preventDefault();
    if (sim.energy < 1) { noEnergy(); return; }
    aim = { id: b.id, pid: e.pointerId, sx: x, sy: y, dx: 0, dy: -1, len: 0, power: 0 }; A.play('aim');
    try { cv.setPointerCapture(e.pointerId); } catch (_) { /* 합성 이벤트 */ }
  });
  cv.addEventListener('pointermove', (e) => {
    if (!aim || e.pointerId !== aim.pid) return;
    const [x, y] = pos(e), dx = aim.sx - x, dy = aim.sy - y, l = Math.hypot(dx, dy);
    aim.len = l; if (l > 1) { aim.dx = dx / l; aim.dy = dy / l; } aim.power = Math.min(1, l / 130);
  });
  function release(e, cancel) {
    if (!aim || e.pointerId !== aim.pid) return;
    const a = aim; aim = null;
    if (!cancel && a.len > 14 && ready()) flingOne(a.id, a.dx, a.dy, a.power);
  }
  cv.addEventListener('pointerup', (e) => release(e)); cv.addEventListener('pointercancel', (e) => release(e, 1));
  function flingOne(id, dx, dy, p) {
    if (sim.energy < 1) return noEnergy();
    if (sim.fling(id, dx, dy, p) && !meta.flung) { meta.flung = true; saveMeta(); }
  }
  addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !sheet.hidden) { closeSheet(); return; }
    if (mode !== 'battle') return;
    if (e.code === 'Space' && e.target.tagName !== 'BUTTON') { e.preventDefault(); togglePause(); }
    const n = +e.key; if (!(n >= 1 && n <= 4) || !ready()) return;
    const h = sim.units.find((u) => u.team === 0 && u.slot === n - 1 && !u.dead), f = h && sim.near(h, 1); // 숫자 키: 가까운 적에게 튕기기
    if (f) { A.wake(); const s = h.trait === 'rebel' ? -1 : 1; flingOne(h.id, (f.x - h.x) * s, (f.y - h.y) * s, 0.8); }
  });
  function togglePause(v) { paused = v === undefined ? !paused : v; aim = null; $('btnPause').innerHTML = D.icon(paused ? 'play' : 'pause'); const p = $('paused'); p.hidden = !paused; if (paused) p.innerHTML = '<b>잠깐 멈춤</b><button data-a="resume" type="button">계속하기</button><button data-a="quit" class="ghost" type="button">첫 화면으로</button>'; }
  document.addEventListener('visibilitychange', () => { if (document.hidden && mode === 'battle' && sim && !sim.over) togglePause(true); });

  // ───────── 전투 화면의 글자들 ─────────
  function showWorld() { const w = G.WORLDS[sim.world]; $('world').innerHTML = `<b>${w.name}</b><span>${w.desc}</span>`; }
  function steps() {
    const e = $('steps'); e.setAttribute('aria-label', `${B.STAGES}번 중 ${run.stage}번째 전투, 남은 기회 ${run.lives}번`);
    e.innerHTML = Array.from({ length: B.STAGES }, (_, i) => `<i class="${i + 1 < run.stage ? 'done' : i + 1 === run.stage ? 'now' : ''} ${i === 4 || i === 9 ? 'boss' : ''}"></i>`).join('') + `<em>${D.icon('hp')}${run.lives}</em><em class="c">${D.icon('coins')}<span id="cn">${run.coins}</span></em>`;
  }
  function buildHud() {
    steps(); showWorld(); $('btnSpeed').textContent = meta.speed + '배';
    $('team').innerHTML = run.party.map((h, i) => `<button type="button" data-a="hero" data-i="${i}"><img src="${D.bust(h)}" alt=""><span><b>${h.name}</b><small>${G.TRAITS[h.trait].name} ${G.JOBS[h.job].name}</small><u><s></s></u></span></button>`).join('');
    $('laws').innerHTML = run.laws.map((l) => `<div style="--c:${D.fxColor[l.effect]}"><span class="dot">${D.icon(l.effect)}</span><span><b>${G.EFFECTS[l.effect].name}</b><small>${G.CAUSES[l.cause].name}</small></span><em></em><u><s></s></u></div>`).join('');
  }
  let hudN = 0;
  function hudTick() {
    if (hudN++ % 4) return;
    [...$('energy').querySelectorAll('i')].forEach((e, i) => { const v = Math.max(0, Math.min(1, sim.energy - i)); e.style.setProperty('--v', v); e.className = v >= 1 ? 'full' : ''; });
    const cards = $('team').children;
    for (const u of sim.units) if (u.team === 0 && cards[u.slot]) { const c = cards[u.slot]; c.classList.toggle('dead', u.dead); c.querySelector('s').style.width = Math.max(0, u.hp / u.maxHp * 100) + '%'; }
    sim.laws.forEach((l, i) => { const c = $('laws').children[i]; if (!c) return; c.querySelector('s').style.width = Math.min(100, l.c / l.n * 100) + '%'; c.querySelector('em').textContent = `${Math.floor(l.c)}/${l.n}`; });
    const n = $('cn'); if (n) n.textContent = run.coins + sim.coinsGot;
  }

  // ───────── 진행 ─────────
  const saveRun = () => store.set('run', run && (run.phase === 'dead' || run.phase === 'clear') ? null : run);
  function setSky() { const s = D.sky(run ? run.stage : 1), r = document.documentElement.style; r.setProperty('--track', s.track); r.setProperty('--deep', s.trackDeep); r.setProperty('--court', s.court); }
  function go() {
    closeSheet(); setSky(); saveRun(); pick = -1;
    if (run.phase === 'battle') return battle();
    mode = run.phase; document.body.className = mode; sim = null; render(); screen.scrollTop = 0; window.scrollTo(0, 0);
  }
  function battle() {
    mode = 'battle'; document.body.className = 'battle'; screen.innerHTML = ''; sim = G.battleOf(run);
    fx.list = []; fx.bubbles = []; fx.shake = 0; acc = 0; hold = 0; outro = 0; aim = null; intro = 1.1; hudN = 0; togglePause(false);
    buildHud(); hudTick(); fit(); const w = G.WORLDS[run.door.world]; banner(run.door.boss ? G.ENEMIES[run.door.enemies[0]].name : w.name, run.door.boss ? '대장이 나타났어요!' : w.desc);
  }
  function finish() {
    const best = sim.units.filter((u) => u.team === 0).sort((a, b) => b.stat.trait - a.stat.trait)[0], n = Math.round(best.stat.trait);
    report = n > 1 ? `${G.josa(best.name, '은', '는')} ${G.TRAITS[best.trait].report.replace('N', n)}.` : '';
    run.stats = run.stats || {};
    for (const u of sim.units) if (u.team === 0) { const s = (run.stats[u.name] = run.stats[u.name] || { dmg: 0, heal: 0, fling: 0, trait: 0, hap: 0 }); for (const k in s) s[k] += u.stat[k]; }
    run.fired = (run.fired || 0) + sim.laws.reduce((a, l) => a + l.fired, 0);
    const reached = run.stage; run.lost = sim.over === 'lose'; G.endBattle(run, sim);
    meta.best = Math.max(meta.best, reached); meta.combos = [...new Set(meta.combos.concat(run.combos))];
    if (run.phase === 'clear') { meta.clears++; if (run.grade === meta.grade && meta.grade < 6) meta.grade++; }
    saveMeta(); go();
  }
  function startRun(seed) { A.wake(); meta.plays++; saveMeta(); run = G.newRun(seed, grade); go(); }

  // ───────── 화면들 ─────────
  const goodBad = (c) => `<p class="good">${c.good}</p>${c.bad ? `<p class="bad">${c.bad}</p>` : ''}`;
  const comboHtml = (job, w) => { const c = G.COMBOS[job][w]; return `<div class="combo"><b>${c.name}</b><small>${G.josa(G.JOBS[job].name, '이', '가')} ${G.josa(G.WEAPONS[w].name, '을', '를')} 들면${c.std ? ', 정석' : ''}</small>${goodBad(c)}</div>`; };
  const heroCard = (h) => `<img class="pt" src="${D.portrait(h)}" alt=""><h3>${h.name}</h3><p class="who">${G.TRAITS[h.trait].name} ${G.JOBS[h.job].name}</p><p class="rule">${G.TRAITS[h.trait].rule}</p>${comboHtml(h.job, h.weapon)}<p class="tal">${D.icon('talent')}<span><b>${h.talents.map((t) => G.TALENTS[t].name).join(', ')}</b> ${h.talents.length === 1 ? G.TALENTS[h.talents[0]].desc : ''}</span></p>`;
  const lawCard = (l) => `<div class="lawpic" style="--c:${D.fxColor[l.effect]}">${D.icon(l.effect)}</div><h3>${G.EFFECTS[l.effect].name}</h3><p class="cause">${G.lawText(l)}</p><p class="rule">${G.EFFECTS[l.effect].desc}</p>`;
  const lvName = (n) => (n ? ` +${n}` : '');
  const top = () => `<div class="top"><div>${Array.from({ length: B.STAGES }, (_, i) => `<i class="${i + 1 < run.stage ? 'done' : i + 1 === run.stage ? 'now' : ''} ${i === 4 || i === 9 ? 'boss' : ''}"></i>`).join('')}</div><span class="stat">${D.icon('hp')}기회 ${run.lives}</span><span class="stat">${D.icon('coins')}동전 ${run.coins}</span></div>`;
  const teamRow = () => `<section class="bag"><h2>우리 편</h2><div class="mates">${run.party.map((h, i) => `<button type="button" data-a="hero" data-i="${i}"><img src="${D.bust(h)}" alt=""><span><b>${h.name}</b><small>${G.COMBOS[h.job][h.weapon].name}${lvName(h.weaponLv)}</small></span></button>`).join('')}${run.party.length < B.SLOTS ? `<div class="empty">빈자리 ${B.SLOTS - run.party.length}칸<small>모두 공격력 +${Math.round((B.SLOTS - run.party.length) * B.solo.atk * 100)}%, 체력 +${Math.round((B.SLOTS - run.party.length) * B.solo.hp * 100)}%</small></div>` : ''}</div>${run.laws.length ? `<h2>내 법칙</h2><div class="mylaws">${run.laws.map((l) => `<span style="--c:${D.fxColor[l.effect]}">${D.icon(l.effect)}${G.lawText(l)} <b>${G.EFFECTS[l.effect].name}</b></span>`).join('')}</div>` : ''}</section>`;

  const today = () => { const d = new Date(); return `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`; };
  const SC = {
    title() {
      const saved = store.get('run', null), can = saved && saved.v === 1 && saved.party && saved.phase !== 'start';
      return `<div class="hero"><h1>제멋대로 <br>구슬단</h1><p>성격은 못 고쳐요. 대신 튕길 수는 있어요.</p>
      <div class="btns">${can ? `<button data-a="resumeRun" class="big" type="button">이어하기<small>${saved.stage}번째 전투, ${saved.party.map((h) => h.name).join(' ')}</small></button>` : ''}<button data-a="new" class="${can ? '' : 'big'}" type="button">새로 시작</button><button data-a="daily" type="button">오늘의 판<small>오늘은 모두 같은 구슬이 나와요</small></button></div>
      ${meta.grade > 1 ? `<div class="grades" role="group" aria-label="학년(난이도)">${Array.from({ length: meta.grade }, (_, i) => `<button type="button" data-a="grade" data-i="${i + 1}" aria-pressed="${grade === i + 1}">${i + 1}학년</button>`).join('')}</div>` : ''}
      <div class="links"><button data-a="book" class="ghost" type="button">도감 ${meta.combos.length}/25</button><button data-a="help" class="ghost" type="button">노는 법</button></div></div>`;
    },
    start: () => `<div class="wrap"><h1>누구랑 시작할까요?</h1><p class="lead">얼굴은 성향, 모자는 직업이에요. 무기는 아무나 들어요.</p><div class="cards">${run.offers.map((o, i) => `<button type="button" class="card" data-a="start" data-i="${i}">${heroCard(o.hero)}</button>`).join('')}</div><button class="ghost" data-a="home" type="button">첫 화면으로</button></div>`,
    reward() {
      const R = G.REWARDS[run.door.reward], solo = run.party.length === 1, done = run.picks <= 0, open = run.offers.some((o) => !o.taken);
      const cards = run.offers.map((o, i) => {
        let h = '';
        if (o.type === 'ally') h = heroCard(o.hero);
        else if (o.type === 'law') h = lawCard(o.law);
        else if (o.type === 'weapon') h = `<img class="pt" src="${D.weaponImg(o.weapon)}" alt=""><h3>${G.WEAPONS[o.weapon].name}${lvName(o.lv)}</h3><p class="rule">공격력 +${Math.round(o.lv * B.weaponLv * 100)}%</p>${solo ? comboHtml(run.party[0].job, o.weapon) : `<p class="rule">누가 드느냐에 따라 달라져요</p>`}`;
        else { const T = G.TRAININGS[o.kind]; h = `<div class="lawpic" style="--c:#4d5a78">${D.icon(o.kind)}</div><h3>${o.kind === 'talent' ? G.TALENTS[o.talent].name : o.kind === 'trait' ? G.josa(G.TRAITS[o.trait].name, '으로', '로') : T.name}</h3><p class="cause">${T.desc}</p>${o.talent ? `<p class="rule">${G.TALENTS[o.talent].desc}</p>` : ''}${o.trait ? `<p class="rule">${G.TRAITS[o.trait].rule}</p>` : ''}`; }
        return `<button type="button" class="card ${o.taken ? 'taken' : ''}" data-a="offer" data-i="${i}" ${o.taken || done ? 'disabled' : ''}>${h}${o.taken ? '<em class="got">골랐어요</em>' : ''}</button>`;
      }).join('');
      const c = G.rerollCost(run);
      return `<div class="wrap">${top()}<h1>${run.stage}번째 전투 승리!</h1><p class="lead">${report ? report + ' ' : ''}${done ? '' : `${R.name} ${run.picks > 1 ? run.picks + '개를' : '하나를'} 골라요.`}</p><div class="cards">${cards}</div>
      <div class="btns row">${done ? '' : `<button data-a="reroll" type="button" ${run.coins < c ? 'disabled' : ''}>다시 뽑기<small>동전 ${c}</small></button>`}${!run.bought && open ? `<button data-a="more" type="button" ${run.coins < B.extraPickCost ? 'disabled' : ''}>하나 더 고르기<small>동전 ${B.extraPickCost}</small></button>` : ''}<button data-a="leave" class="${done ? 'big' : 'ghost'}" type="button">${done ? '다음으로' : '안 고르고 가기'}</button></div>${teamRow()}</div>`;
    },
    door: () => `<div class="wrap">${top()}<h1>${run.lost ? '다시 일어나요!' : run.doors[0].boss ? '대장이 기다려요' : '어디로 갈까요?'}</h1><p class="lead">${run.lost ? `기회가 ${run.lives}번 남았어요. ` : ''}${run.doors[0].boss ? '준비가 됐는지 확인하세요.' : '운동장 규칙은 우리도 적도 똑같이 받아요.'}</p><div class="cards doors">${run.doors.map((d, i) => { const w = G.WORLDS[d.world], n = {}; d.enemies.forEach((k) => (n[k] = (n[k] || 0) + 1)); return `<button type="button" class="card" data-a="door" data-i="${i}"><img class="mini" src="${D.mini(d.world, d.enemies, run.stage)}" alt=""><h3>${w.name}</h3><p class="rule">${w.desc}</p><p class="foes">${Object.keys(n).map((k) => `${G.ENEMIES[k].name} ${n[k]}`).join(', ')}</p><p class="prize">${D.icon(d.reward)}<span><b>${G.REWARDS[d.reward].name}${w.bonus ? ',' : ''}</b>${w.bonus ? ` 동전 +${w.bonus}` : ''}</span></p></button>`; }).join('')}</div>${teamRow()}</div>`,
    end() {
      const win = run.phase === 'clear', st = run.stats || {}, max = Math.max(1, ...Object.values(st).map((s) => s.dmg));
      return `<div class="wrap end"><h1>${win ? '운동장을 되찾았어요!' : `${run.stage}번째 전투에서 멈췄어요`}</h1><p class="lead">${win ? `변덕대왕도 우리 변덕은 못 이겼네요.${run.grade < 6 ? ` ${run.grade + 1}학년이 열렸어요.` : ''}` : report || '구슬은 또 굴리면 돼요.'}</p>
      <div class="rows">${Object.keys(st).sort((a, b) => st[b].dmg - st[a].dmg).map((n) => { const s = st[n], h = run.party.find((p) => p.name === n); return `<div>${h ? `<img src="${D.bust(h)}" alt="">` : '<span class="gone"></span>'}<b>${n}</b><u><s style="width:${s.dmg / max * 100}%"></s></u><span>피해 ${Math.round(s.dmg)}${s.heal > 20 ? `, 회복 ${Math.round(s.heal)}` : ''}, 튕김 ${s.fling}번</span></div>`; }).join('')}</div>
      <p class="lead">내 법칙이 ${run.fired || 0}번 터졌어요.</p><div class="btns row"><button data-a="new" class="big" type="button">한 판 더</button><button data-a="home" class="ghost" type="button">첫 화면으로</button></div></div>`;
    },
  };
  SC.dead = SC.clear = SC.end;
  function render() { screen.innerHTML = SC[mode](); }
  function title() { if (mode === 'battle') togglePause(false); run = null; mode = 'title'; document.body.className = 'title'; setSky(); demoStart(); render(); fit(); }

  // ───────── 겹쳐 뜨는 안내 창 ─────────
  let back = null;
  function openSheet(html) { back = back || document.activeElement; sheet.innerHTML = `<div class="box" role="dialog" aria-modal="true"><button class="x" data-a="close" type="button" aria-label="닫기">닫기</button>${html}</div>`; sheet.hidden = false; sheet.querySelector('.x').focus(); }
  function closeSheet() { if (sheet.hidden) return; sheet.hidden = true; sheet.innerHTML = ''; pick = -1; if (back && back.isConnected) back.focus(); back = null; }
  function heroSheet(i) {
    const h = run.party[i], J = G.JOBS[h.job], others = run.party.map((o, j) => j).filter((j) => j !== i);
    openSheet(`<div class="detail"><img class="pt" src="${D.portrait(h)}" alt=""><div><h2>${h.name}</h2><p class="who">${G.TRAITS[h.trait].name} ${J.name}</p></div></div>
      <h3>${G.TRAITS[h.trait].name}</h3><p>${G.TRAITS[h.trait].rule}</p><p class="hintline">${G.TRAITS[h.trait].tip}</p>${comboHtml(h.job, h.weapon)}<h3>소질</h3>${h.talents.map((t) => `<p><b>${G.TALENTS[t].name}</b> ${G.TALENTS[t].desc}</p>`).join('')}<h3>합: ${J.hap}</h3><p>${J.hapDesc}</p>
      ${others.length && mode !== 'battle' ? `<h3>무기 바꿔 들기</h3><div class="swaps">${others.map((j) => { const o = run.party[j]; return `<button type="button" data-a="swap" data-i="${i}" data-j="${j}"><b>${o.name}의 ${G.WEAPONS[o.weapon].name}${lvName(o.weaponLv)}</b><small>${h.name}: ${G.COMBOS[h.job][o.weapon].name}</small><small>${o.name}: ${G.COMBOS[o.job][h.weapon].name}</small></button>`; }).join('')}</div>` : ''}`);
  }
  function targetSheet(i) {
    const o = run.offers[i]; pick = i;
    openSheet(`<h2>${o.type === 'ally' ? '누구 대신 데려올까요?' : o.type === 'weapon' ? `${G.WEAPONS[o.weapon].name}${lvName(o.lv)}, 누가 들까요?` : '누구를 단련할까요?'}</h2><div class="swaps">${run.party.map((h, j) => `<button type="button" data-a="target" data-j="${j}"><img src="${D.bust(h)}" alt=""><span><b>${h.name}</b><small>${G.TRAITS[h.trait].name} ${G.JOBS[h.job].name}, 지금 ${G.COMBOS[h.job][h.weapon].name}${lvName(h.weaponLv)}</small>${o.type === 'weapon' ? comboHtml(h.job, o.weapon) : ''}</span></button>`).join('')}</div>`);
  }
  function book() {
    const jobs = Object.keys(G.JOBS), ws = Object.keys(G.WEAPONS);
    openSheet(`<h2>도감</h2><p>직업과 무기의 만남 25가지 중 ${meta.combos.length}가지를 찾았어요.</p>${jobs.map((j) => `<h3>${G.JOBS[j].name}</h3><div class="dex">${ws.map((w) => { const c = G.COMBOS[j][w], on = meta.combos.includes(j + '-' + w); return `<div class="${on ? 'on' : ''}"><img src="${D.weaponImg(w)}" alt="${G.WEAPONS[w].name}"><span><b>${on ? c.name : '아직 몰라요'}</b>${on ? goodBad(c) : ''}</span></div>`; }).join('')}</div>`).join('')}<h2>성향 10가지</h2>${Object.keys(G.TRAITS).map((t) => `<div class="tr"><img src="${D.bust({ job: 'rogue', trait: t })}" alt=""><p><b>${G.TRAITS[t].name}</b> ${G.TRAITS[t].rule}</p></div>`).join('')}`);
  }
  const help = () => openSheet(`<h2>노는 법</h2><ol><li><b>구슬들은 알아서 싸워요.</b> 성향대로 움직이고, 그 규칙은 꼭 지켜요.</li><li><b>내가 하는 건 튕기기 하나예요.</b> 구슬을 잡고 뒤로 당겼다 놓으면 날아가요. 날아가는 동안은 부딪쳐도 안 다치고 더 아프게 때려요.</li><li><b>동료끼리 부딪치면 합!</b> 전사는 보호막, 궁수는 빠른 손, 마법사는 폭발, 도적은 치명타, 사제는 회복을 줘요.</li><li><b>누구나 아무 무기나 들어요.</b> 직업에 따라 전혀 다른 무기가 돼요.</li><li><b>법칙을 모아요.</b> "벽에 12번마다 번개"처럼 정해진 횟수를 채우면 터져요. 법칙이 다른 법칙을 부르기도 해요.</li><li><b>혼자여도 괜찮아요.</b> 빈자리마다 강해지고 튕기기 기운도 빨리 차요.</li><li><b>성향이 겹치면 끼리끼리</b>, 둘 다 공격력과 체력 +20%. <b>셋 이상이 모두 다르면 오합지졸</b>, 튕기기 기운이 35% 빨리 차요.</li><li><b>35초가 지나면 종이 울려요.</b> 그때부터 아무도 도망가지 않고, 모두 점점 아파져요.</li></ol><p>키보드: 숫자 1~4는 가까운 적에게 튕기기, 스페이스는 멈춤.</p>`);

  // ───────── 버튼 ─────────
  const act = {
    new: () => startRun((Math.random() * 2 ** 31) | 0), daily: () => startRun(G.hashSeed('guseul-' + today())), home: title, book, help, close: closeSheet,
    resumeRun() { A.wake(); run = store.get('run', null); if (run) go(); else title(); }, resume: () => togglePause(false), quit: title,
    grade(d) { grade = +d.i; render(); },
    start(d) { G.chooseStart(run, +d.i); go(); }, door(d) { G.chooseDoor(run, +d.i); go(); },
    offer(d) { const o = run.offers[+d.i]; if (o.type === 'law' || (o.type === 'ally' && run.party.length < B.SLOTS) || (o.type !== 'ally' && run.party.length === 1)) take(+d.i, 0); else targetSheet(+d.i); },
    target(d) { const i = pick; closeSheet(); take(i, +d.j); },
    reroll() { if (G.reroll(run)) { saveRun(); render(); } }, more() { if (G.buyPick(run)) { saveRun(); render(); } }, leave() { G.leaveReward(run); run.lost = false; go(); },
    hero(d) { if (mode === 'battle') togglePause(true); heroSheet(+d.i); },
    swap(d) { G.swapWeapons(run, +d.i, +d.j); saveRun(); render(); heroSheet(+d.i); },
  };
  function take(i, j) {
    G.applyOffer(run, i, j); meta.combos = [...new Set(meta.combos.concat(run.combos))]; saveMeta(); A.play('hap');
    if (run.picks <= 0 && (run.bought || run.coins < B.extraPickCost || run.offers.every((o) => o.taken))) act.leave(); else { saveRun(); render(); }
  }
  document.addEventListener('click', (e) => {
    if (e.target === sheet) return closeSheet();
    const b = e.target.closest('[data-a]'); if (!b || b.disabled) return;
    A.wake(); A.play('ui'); act[b.dataset.a](b.dataset);
  });
  $('btnPause').onclick = () => togglePause();
  $('btnSpeed').onclick = () => { meta.speed = meta.speed === 1 ? 2 : 1; saveMeta(); $('btnSpeed').textContent = meta.speed + '배'; };
  const snd = () => ($('btnSound').innerHTML = D.icon(meta.mute ? 'mute' : 'sound'));
  $('btnSound').onclick = () => { meta.mute = !meta.mute; A.muted = meta.mute; A.wake(); saveMeta(); snd(); };
  snd();

  title(); requestAnimationFrame(frame);
  if (document.fonts && document.fonts.load) document.fonts.load('20px Jua', '구슬').then(() => D.resetCache()).catch(() => {});
  G.debug = { get run() { return run; }, get sim() { return sim; }, get mode() { return mode; }, set(r) { run = r; go(); }, win() { for (let u; (u = sim.alive(1)[0]); ) sim.hurt(u, 1e6, null, {}); } /* 시험용 */ };
})(globalThis.GUSEUL);
