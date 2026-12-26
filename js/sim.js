// 전투 시뮬레이션. 화면을 모르며, 같은 씨앗 + 같은 튕기기 입력이면 결과가 항상 같다.
(function (G) {
  'use strict';
  const B = G.BAL, TAU = Math.PI * 2;
  const hyp = Math.hypot, clamp = (v, a, b) => (v < a ? a : v > b ? b : v);

  G.nextRand = function (box) { // mulberry32, box.rng 에 상태 저장
    let t = (box.rng = (box.rng + 0x6d2b79f5) | 0);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };

  class Battle {
    constructor(cfg) {
      Object.assign(this, {
        cfg, rng: cfg.seed | 0, stage: cfg.stage, t: 0, over: null, nextId: 1,
        units: [], shots: [], coins: [], zones: [], bombs: [], pins: [], events: [],
        energy: B.energyStart, coinsGot: 0, pairCd: new Map(), queue: [],
        box: { x0: 0, y0: 0, x1: B.W, y1: B.H }, tiltDir: 0, spawnT: 0, flings: 0,
      });
      this.laws = cfg.laws.map((l) => ({ cause: l.cause, effect: l.effect, n: l.n, c: 0, cd: 0, fired: 0 }));
      this.setWorld(cfg.world);
      const party = cfg.party, empty = B.SLOTS - party.length;
      this.empty = empty;
      const traits = party.map((h) => h.trait);
      const uniq = new Set(traits).size;
      this.same = traits.filter((t, i) => traits.indexOf(t) !== i);
      this.mix = party.length >= 3 && uniq === party.length;
      this.energyRate = B.energyRegen * (1 + empty * B.solo.energy) * (this.mix ? 1 + B.mixEnergy : 1);
      party.forEach((h, i) => this.addHero(h, i, party.length));
      this.addEnemies(cfg.enemies);
    }

    rand() { return G.nextRand(this); }
    ev(type, o) { this.events.push(Object.assign({ type }, o)); }
    say(u, i) { // 말풍선은 한 명당 2.5초에 한 번
      if (this.t < u.sayT) return;
      u.sayT = this.t + 2.5;
      this.ev('say', { id: u.id, text: G.TRAITS[u.trait].say[i === undefined ? Math.floor(this.rand() * 3) : i] });
    }

    base(o) {
      return Object.assign({
        id: this.nextId++, vx: 0, vy: 0, dead: false, shield: 0, stunT: 0, freezeT: 0, slowT: 0, burnT: 0, burnD: 0,
        flungT: 0, giantT: 0, face: 0, sayT: 0, dirT: 0, dx: 0, dy: 0, atkCd: 0.6, hitCd: {}, wallT: 0, hurtT: -9,
      }, o);
    }

    addHero(h, i, n) {
      const J = G.JOBS[h.job], e = this.empty, w = G.weaponOf(h.job, h.weapon);
      const same = this.same.includes(h.trait) ? 1 + B.sameTrait : 1;
      const hp = Math.round(J.hp * h.hpMul * (1 + e * B.solo.hp) * same);
      const u = this.base({
        team: 0, slot: i, name: h.name, job: h.job, trait: h.trait, talents: h.talents, weapon: w,
        x: B.W * ((i + 1) / (n + 1)), y: B.H - 90 - (i % 2) * 60, r0: J.r * (1 + e * B.solo.size), mass0: J.mass * (1 + e * 0.12),
        hp, maxHp: hp, atk: J.atk * h.atkMul * (1 + e * B.solo.atk) * same * (1 + (h.lateWins || 0) * 0.07) * (1 + B.weaponLv * h.weaponLv),
        speed: J.speed * (w.move || 1), spin: this.rand() * TAU, out: false,
        hasteT: 0, boomNext: false, critN: 0, flickT: 0, greed: 0, rage: 0, rageT: 0, rageId: 0,
        sleep: 0, sleepT: 0, powerT: 0, wallN: 0, prank: 0, thunderN: 0, hitN: 0, revived: false, frostCd: 0, fleeing: false,
        stat: { dmg: 0, heal: 0, trait: 0, fling: 0, hap: 0, kill: 0 },
      });
      u.r = u.r0; u.mass = u.mass0; u.face = -Math.PI / 2;
      if (h.trait === 'sleepy') { u.sleep = 1; u.sleepT = 4; u.stat.trait = 1; }
      const a = this.rand() * TAU; u.vx = Math.cos(a) * 60; u.vy = Math.sin(a) * 60;
      this.units.push(u);
    }

    addEnemies(list) {
      list.forEach((k, i) => {
        const boss = G.ENEMIES[k].boss;
        const cols = 5, col = i % cols, row = Math.floor(i / cols);
        this.addEnemy(k, boss ? B.W / 2 : 62 + col * 98 + this.rand() * 24, boss ? 140 : 66 + row * 64 + this.rand() * 24);
      });
    }

    addEnemy(kind, x, y, scale) {
      const E = G.ENEMIES[kind], g = this.cfg.grade - 1, s = this.stage - 1, k = scale || 1;
      const hpM = B.enemyHp * (E.boss ? 1 : 1 + s * B.hpPerStage) * (1 + g * B.gradeHp) * k;
      const hp = Math.round(E.hp * hpM);
      const u = this.base({
        team: 1, kind, name: E.name, ai: E.ai, x, y, r0: E.r * (k < 1 ? 0.72 : 1), mass0: E.mass * k, hp, maxHp: hp,
        atk: E.atk * B.enemyAtk * (1 + s * B.atkPerStage) * (1 + g * B.gradeAtk), speed: E.speed, boss: !!E.boss, mini: k < 1,
        cd: 1 + this.rand() * 1.5, tele: 0, teleA: 0, chargeT: 0, phase: 0, whimT: 8,
      });
      u.r = u.r0; u.mass = u.mass0; u.face = Math.PI / 2;
      this.units.push(u);
      return u;
    }

    setWorld(id) {
      this.world = id; this.pins = []; this.spawnT = 2;
      if (id === 'pins') {
        this.pins = [[0.25, 0.33], [0.75, 0.33], [0.5, 0.51], [0.25, 0.68], [0.75, 0.68]].map(([x, y]) => ({ x: x * B.W, y: y * B.H, r: 22, t: -9 }));
      }
      if (id !== 'shrink') this.box = { x0: 0, y0: 0, x1: B.W, y1: B.H };
    }

    alive(team) { return this.units.filter((u) => !u.dead && u.team === team); }
    get(id) { return this.units.find((u) => u.id === id); }
    near(u, team, max) {
      let best = null, bd = max || 1e9;
      for (const o of this.units) {
        if (o.dead || o.team !== team || o === u) continue;
        const d = hyp(o.x - u.x, o.y - u.y) - o.r;
        if (d < bd) { bd = d; best = o; }
      }
      return best;
    }

    has(u, t) { return u.team === 0 && u.talents.includes(t); }

    atkOf(u) {
      let a = u.atk;
      if (u.team === 0) {
        let m = 1;
        if (u.trait === 'greedy') m += Math.min(u.greed, 12) * 0.08;
        if (u.trait === 'hothead') m += u.rage * 0.12;
        if (u.trait === 'sleepy' && u.powerT > 0) m += 1.2;
        if (u.trait === 'loyal' && this.alive(0).length === 1) m += 0.3;
        if (u.trait === 'neat' && !this.near(u, 0, 95)) m += 0.45;
        if (u.trait === 'star') m += Math.min(5, this.units.filter((o) => !o.dead && o.team === 1 && hyp(o.x - u.x, o.y - u.y) < 170 + o.r).length) * 0.12;
        if (u.flickT > 0) m += 0.7;
        if (u.giantT > 0) m += 0.6;
        a *= m;
      }
      return a;
    }

    // ───────── 피해와 회복 ─────────
    hurt(tgt, amt, src, o) {
      o = o || {};
      if (tgt.dead || this.over) return 0;
      const hero = src && src.team === 0 ? src : null;
      let crit = false;
      if (hero && o.direct) {
        const w = hero.weapon;
        let p = (this.has(hero, 'lucky') ? 0.22 : 0) + (o.weapon && w.crit ? w.crit : 0), cm = B.critMul;
        if (o.weapon && w.critMul) cm = w.critMul;
        if (hero.critN > 0) { hero.critN--; crit = true; } else if (p > 0 && this.rand() < p) crit = true;
        if (crit) amt *= cm;
        if (hero.trait === 'showoff' && tgt === this.toughest()) { amt *= 1.4; hero.stat.trait++; }
        if (hero.prank) { hero.prank = 0; hero.wallN = 0; amt *= 3.5; crit = true; hero.stat.trait++; this.say(hero, 0); }
      }
      if (this.world === 'glass') amt *= 1.6;
      if (this.t > B.frenzyAt) amt *= 1 + (this.t - B.frenzyAt) * B.frenzy;
      if (tgt.team === 0) {
        if (tgt.fleeing) amt *= 0.5;
        if (tgt.trait === 'hothead') amt *= 1.1;
        if (!o.shared) {
          for (const a of this.units) if (!a.dead && a.team === 0 && a.weapon.aura && hyp(a.x - tgt.x, a.y - tgt.y) < a.weapon.aura) { amt *= 0.75; break; }
          const l = this.units.find((a) => !a.dead && a.team === 0 && a !== tgt && a.trait === 'loyal' && a.wardId === tgt.id);
          if (l) { this.hurt(l, amt * 0.4, null, { shared: 1 }); amt *= 0.6; l.stat.trait++; this.say(l); }
        }
        if (tgt.sleep) this.wake(tgt, 2);
        tgt.hurtT = this.t;
        if (src && src.team === 1) this.enrage(src);
      }
      if (tgt.shield > 0) { const s = Math.min(tgt.shield, amt); tgt.shield -= s; amt -= s; }
      const real = Math.min(amt, tgt.hp);
      tgt.hp -= amt;
      if (hero) hero.stat.dmg += real;
      this.ev('dmg', { id: tgt.id, x: tgt.x, y: tgt.y - tgt.r, n: Math.max(1, Math.round(amt)), team: tgt.team, crit, kind: o.kind || '' });
      if (tgt.team === 0 && !o.shared) this.count('hurt');
      if (hero && o.direct) {
        if (this.has(hero, 'vamp')) this.heal(hero, real * 0.12, hero, true);
        if (this.has(hero, 'ember') || (o.weapon && hero.weapon.burn)) { tgt.burnT = 2; tgt.burnD = Math.max(tgt.burnD, this.atkOf(hero) * 0.3); tgt.burnBy = hero.id; }
        if (this.has(hero, 'frost')) tgt.slowT = 1.5;
        if (o.weapon && hero.weapon.mend) {
          const f = this.alive(0).sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0];
          if (f) this.heal(f, real * hero.weapon.mend, hero);
        }
        if (hero.boomNext) {
          hero.boomNext = false;
          this.blast(tgt.x, tgt.y, 78, this.atkOf(hero) * 1.2, hero, 'hap');
        }
        this.count(o.weapon ? 'hit' : 'slam', hero);
        hero.hitN++;
        if (!o.echo && this.has(hero, 'echo') && hero.hitN % 4 === 0 && !tgt.dead && tgt.hp > 0) this.hurt(tgt, o.raw || amt, hero, { direct: 1, weapon: o.weapon, echo: 1, kind: 'echo' });
      }
      if (tgt.hp <= 0 && !tgt.dead) this.kill(tgt, hero);
      return real;
    }

    heal(u, n, by, quiet) {
      if (u.dead || n <= 0) return;
      const v = Math.min(n, u.maxHp - u.hp);
      if (v < 0.5) { u.hp += v; return; }
      u.hp += v;
      if (by && by.stat) by.stat.heal += v;
      if (!quiet) this.ev('heal', { id: u.id, x: u.x, y: u.y - u.r, n: Math.round(v) });
    }

    kill(u, by) {
      if (this.has(u, 'phoenix') && !u.revived) {
        u.revived = true; u.hp = u.maxHp * 0.4;
        this.ev('revive', { id: u.id, x: u.x, y: u.y });
        return;
      }
      u.dead = true; u.hp = 0;
      this.ev('ko', { id: u.id, x: u.x, y: u.y, r: u.r, team: u.team, boss: u.boss });
      if (u.team === 0) {
        if (this.has(u, 'bomb')) this.blast(u.x, u.y, 150, this.atkOf(u) * 6, u, 'bomb');
        return;
      }
      if (by) by.stat.kill++;
      const E = G.ENEMIES[u.kind];
      if (!u.mini) this.dropCoins(u.x, u.y, u.boss ? 10 : 1);
      if (E.split && !u.mini) for (const s of [-1, 1]) this.addEnemy(u.kind, u.x + s * 16, u.y, 0.4).vx = s * 200;
      if (E.boom) this.zones.push({ kind: 'boom', x: u.x, y: u.y, r: 92, t: 0.35, dmg: u.atk * E.boom, both: 1 });
      this.count('kill', by);
    }

    toughest() {
      let b = null;
      for (const o of this.units) if (!o.dead && o.team === 1 && (!b || o.maxHp > b.maxHp)) b = o;
      return b;
    }
    enrage(src) {
      for (const h of this.units) {
        if (h.dead || h.team !== 0 || h.trait !== 'hothead' || h.rageT > 1.5) continue;
        h.rage = Math.min(5, h.rage + 1); h.rageT = 3; h.rageId = src.id; h.stat.trait++;
        this.say(h);
      }
    }
    wake(u, line) {
      u.sleep = 0; u.sleepT = 9; u.powerT = 4;
      this.say(u, line); this.ev('wake', { id: u.id, x: u.x, y: u.y });
    }
    blast(x, y, r, dmg, src, kind) { // 적만 다치는 폭발
      this.ev('blast', { x, y, r, kind });
      for (const o of this.units.slice()) {
        if (o.dead || o.team !== 1 || hyp(o.x - x, o.y - y) > r + o.r) continue;
        this.hurt(o, dmg, src, { kind });
        this.push(o, x, y, 160);
      }
    }
    push(o, x, y, f) {
      const d = hyp(o.x - x, o.y - y) || 1;
      o.vx += ((o.x - x) / d) * f / o.mass; o.vy += ((o.y - y) / d) * f / o.mass;
    }
    dropCoins(x, y, n) {
      for (let i = 0; i < n && this.coins.length < 40; i++) {
        const a = this.rand() * TAU, d = 14 + this.rand() * (n > 1 ? 80 : 20);
        this.coins.push({ x: clamp(x + Math.cos(a) * d, this.box.x0 + 14, this.box.x1 - 14), y: clamp(y + Math.sin(a) * d, this.box.y0 + 14, this.box.y1 - 14), t: this.t });
      }
    }

    // ───────── 내 법칙 ─────────
    count(cause, by) {
      for (const l of this.laws) {
        if (l.cause !== cause) continue;
        l.c++;
        if (l.c >= l.n && l.cd <= 0) { l.c = 0; l.cd = 0.3; l.fired++; this.queue.push([l, by]); }
        else if (l.c > l.n) l.c = l.n;
      }
    }
    fire(l, by) {
      const hs = this.alive(0);
      if (!hs.length) return;
      if (!by || by.dead || by.team !== 0) by = hs[Math.floor(this.rand() * hs.length)];
      const pow = Math.max(...hs.map((h) => h.atk)) * 1.5, foes = this.alive(1);
      this.ev('law', { i: this.laws.indexOf(l), effect: l.effect });
      const e = l.effect;
      if (e === 'bolt') {
        foes.sort((a, b) => hyp(a.x - by.x, a.y - by.y) - hyp(b.x - by.x, b.y - by.y)).slice(0, 3).forEach((f) => this.bolt(by, f, pow));
      } else if (e === 'meteor') {
        const f = foes[Math.floor(this.rand() * foes.length)];
        if (f) this.zones.push({ kind: 'meteor', x: f.x, y: f.y, r: 95, t: 0.7, dmg: pow * 1.7, by: by.id });
      } else if (e === 'shield') hs.forEach((h) => { h.shield = Math.max(h.shield, h.maxHp * 0.14); this.ev('shield', { id: h.id }); });
      else if (e === 'heal') hs.forEach((h) => this.heal(h, h.maxHp * 0.08, null));
      else if (e === 'freeze') foes.forEach((f) => { f.freezeT = Math.max(f.freezeT, f.boss ? 0.6 : 1.3); });
      else if (e === 'coins') this.dropCoins(by.x, by.y, 3);
      else if (e === 'dash') hs.forEach((h) => {
        const f = this.near(h, 1); if (!f) return;
        const d = hyp(f.x - h.x, f.y - h.y) || 1;
        if (h.sleep) this.wake(h, 2);
        h.vx = (f.x - h.x) / d * 620; h.vy = (f.y - h.y) / d * 620; h.flungT = 0.7;
      });
      else if (e === 'giant') { by.giantT = 4; this.ev('giant', { id: by.id }); }
      else if (e === 'arrows') for (let i = 0; i < 10; i++) this.shoot(by, (i / 10) * TAU, { speed: 420, dmg: pow * 0.55, size: 4, law: 1 });
      else if (e === 'energy') this.energy = Math.min(B.energyMax, this.energy + 1);
    }
    bolt(a, b, dmg) {
      this.ev('bolt', { x: a.x, y: a.y, x2: b.x, y2: b.y });
      this.hurt(b, dmg, a.team === 0 ? a : null, { kind: 'bolt' });
    }

    // ───────── 튕기기: 플레이어의 유일한 조작 ─────────
    fling(id, dx, dy, power) {
      const u = this.get(id);
      if (!u || u.dead || this.over || this.energy < 1) return false;
      const d = hyp(dx, dy); if (d < 0.001) return false;
      this.energy -= 1; this.flings++;
      let v = B.flingMin + (B.flingMax - B.flingMin) * clamp(power, 0, 1), s = 1;
      if (u.trait === 'rebel') { s = -1; v *= 1.4; u.stat.trait++; this.say(u); }
      if (u.sleep) this.wake(u, 2);
      u.vx = (dx / d) * v * s; u.vy = (dy / d) * v * s;
      u.flungT = B.flingTime; u.stunT = 0; u.freezeT = 0; u.stat.fling++;
      if (this.has(u, 'flick')) u.flickT = 4;
      this.ev('fling', { id, x: u.x, y: u.y });
      this.count('fling', u);
      return true;
    }

    // ───────── 움직임: 성향이 곧 조종사 ─────────
    steer(u) {
      const st = { x: 0, y: 0, m: 1 };
      const to = (o, k) => { const d = hyp(o.x - u.x, o.y - u.y) || 1; st.x += ((o.x - u.x) / d) * k; st.y += ((o.y - u.y) / d) * k; return d; };
      return u.team === 0 ? this.steerHero(u, st, to) : this.steerEnemy(u, st, to);
    }
    steerHero(u, st, to) {
      let foe = this.near(u, 1);
      u.fleeing = false;
      if (u.trait === 'showoff') foe = this.toughest();
      if (u.trait === 'hothead' && u.rageT > 0) {
        const r = this.get(u.rageId);
        if (r && !r.dead) { foe = r; st.m = 1.75; }
      }
      u.foe = foe ? foe.id : 0;
      if (!foe) return st;
      if (u.trait === 'coward' && u.hp < u.maxHp * 0.5 && !this.bell) {
        u.fleeing = true;
        const n = this.near(u, 1); to(n, -1);
        const cx = (this.box.x0 + this.box.x1) / 2, cy = (this.box.y0 + this.box.y1) / 2;
        const edge = Math.max(Math.abs(u.x - cx) / (cx - this.box.x0), Math.abs(u.y - cy) / (cy - this.box.y0));
        if (edge > 0.7) to({ x: cx, y: cy }, 1.3);
        st.m = 1.6;
        if (!u.wasFlee) { u.stat.trait++; this.say(u); }
        u.wasFlee = true;
        return st;
      }
      u.wasFlee = false;
      if (u.trait === 'greedy' && this.coins.length) {
        let c = null, bd = 1e9;
        for (const k of this.coins) { const d = hyp(k.x - u.x, k.y - u.y); if (d < bd) { bd = d; c = k; } }
        to(c, 1); st.m = 1.35;
        return st;
      }
      if (u.trait === 'prank') { // 가던 길을 계속 간다
        const v = hyp(u.vx, u.vy);
        if (v > 5) { st.x = u.vx / v; st.y = u.vy / v; } else to(foe, 1);
        st.m = 1.7;
        return st;
      }
      if (u.trait === 'loyal') {
        const w = this.alive(0).filter((a) => a !== u).sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0];
        u.wardId = w ? w.id : 0;
        if (w && hyp(w.x - u.x, w.y - u.y) > 120) { to(w, 1); st.m = 1.3; return st; }
      }
      const k = u.weapon.kind, ranged = k === 'shot' || k === 'orb' || k === 'throw';
      const d = hyp(foe.x - u.x, foe.y - u.y) - foe.r;
      if (ranged && !(u.trait === 'hothead' && u.rageT > 0)) {
        if (d < 130) to(foe, -1); else if (d > 270) to(foe, 1);
        else { const s = u.id % 2 ? 1 : -1; st.x = (-(foe.y - u.y) / d) * s; st.y = ((foe.x - u.x) / d) * s; st.m = 0.6; }
        const cx = (this.box.x0 + this.box.x1) / 2, cy = (this.box.y0 + this.box.y1) / 2;
        to({ x: cx, y: cy }, hyp(cx - u.x, cy - u.y) / 440);
      } else to(foe, 1);
      if (u.trait === 'neat') {
        const a = this.near(u, 0, 130);
        if (a) { to(a, -1.1); if (hyp(a.x - u.x, a.y - u.y) < 80 && this.t > u.sayT) { u.stat.trait++; this.say(u); } }
      }
      return st;
    }
    steerEnemy(u, st, to) {
      const star = this.units.find((h) => !h.dead && h.team === 0 && h.trait === 'star');
      const h = star || this.near(u, 0);
      if (!h) return st;
      u.foe = h.id;
      const d = hyp(h.x - u.x, h.y - u.y) - h.r;
      if (u.ai === 'zigzag') { to(h, 1); const s = Math.sin(this.t * 4 + u.id * 2) * 1.3; const x = st.x; st.x += -st.y * s; st.y += x * s; }
      else if (u.ai === 'shoot' && !this.bell) { if (d < 170) to(h, -1); else if (d > 300) to(h, 1); }
      else if (u.ai === 'away' && !this.bell) { if (d < 220) to(h, -1); const f = this.near(u, 1); if (f) to(f, 0.6); }
      else to(h, 1);
      return st;
    }

    move(u, dt) {
      const W = this.world, bx = this.box;
      const stuck = u.stunT > 0 || u.freezeT > 0;
      let sp = u.speed * (W === 'fast' ? 1.35 : 1) * (W === 'ice' ? 1.2 : 1) * (u.slowT > 0 ? 0.6 : 1);
      const v = hyp(u.vx, u.vy);
      if (stuck || u.sleep || u.tele > 0) { const k = Math.exp(-(W === 'ice' ? 0.8 : 4) * dt); u.vx *= k; u.vy *= k; }
      else if (u.flungT > 0 || u.chargeT > 0) { const k = Math.exp(-(W === 'ice' ? 0 : 0.55) * dt); u.vx *= k; u.vy *= k; }
      else {
        const s = this.steer(u), l = hyp(s.x, s.y);
        sp *= s.m;
        const tx = l > 0.01 ? (s.x / l) * sp : 0, ty = l > 0.01 ? (s.y / l) * sp : 0;
        const ax = tx - u.vx, ay = ty - u.vy, al = hyp(ax, ay), mx = (W === 'ice' ? 190 : 430) * dt * (v > sp * 1.3 ? 1.6 : 1);
        if (al > 0.01) { const k = Math.min(1, mx / al); u.vx += ax * k; u.vy += ay * k; }
      }
      if (W === 'tilt') { const a = this.tiltDir * Math.PI / 2; u.vx += Math.cos(a) * 210 * dt; u.vy += Math.sin(a) * 210 * dt; }
      if (W === 'drain') {
        const cx = B.W / 2 - u.x, cy = B.H / 2 - u.y, d = hyp(cx, cy) || 1;
        u.vx += (cx / d) * 230 * dt - (cy / d) * 90 * dt; u.vy += (cy / d) * 230 * dt + (cx / d) * 90 * dt;
      }
      const cap = hyp(u.vx, u.vy); if (cap > 1500) { u.vx *= 1500 / cap; u.vy *= 1500 / cap; }
      u.x += u.vx * dt; u.y += u.vy * dt;
      let hit = 0;
      if (u.x < bx.x0 + u.r) { u.x = bx.x0 + u.r; if (u.vx < 0) { hit = -u.vx; u.vx *= -0.96; } }
      else if (u.x > bx.x1 - u.r) { u.x = bx.x1 - u.r; if (u.vx > 0) { hit = u.vx; u.vx *= -0.96; } }
      if (u.y < bx.y0 + u.r) { u.y = bx.y0 + u.r; if (u.vy < 0) { hit = Math.max(hit, -u.vy); u.vy *= -0.96; } }
      else if (u.y > bx.y1 - u.r) { u.y = bx.y1 - u.r; if (u.vy > 0) { hit = Math.max(hit, u.vy); u.vy *= -0.96; } }
      for (const p of this.pins) {
        const dx = u.x - p.x, dy = u.y - p.y, d = hyp(dx, dy) || 1, o = u.r + p.r - d;
        if (o <= 0) continue;
        const nx = dx / d, ny = dy / d; u.x += nx * o; u.y += ny * o;
        const vn = u.vx * nx + u.vy * ny;
        if (vn < 0) { hit = Math.max(hit, -vn); const b = Math.max(300, -vn * 1.25); u.vx += (b - vn) * nx; u.vy += (b - vn) * ny; p.t = this.t; this.ev('pin', { x: p.x, y: p.y }); }
      }
      if (hit > 55 && this.t > u.wallT) this.onWall(u, hit);
    }
    onWall(u, hit) {
      u.wallT = this.t + 0.12;
      if (this.world === 'ice') { u.vx *= 1.08; u.vy *= 1.08; }
      this.ev('wall', { x: u.x, y: u.y, v: hit, team: u.team });
      if (u.team !== 0) return;
      this.count('wall', u);
      if (this.has(u, 'rubber')) { this.heal(u, u.maxHp * 0.015, u, true); u.vx *= 1.12; u.vy *= 1.12; }
      if (this.has(u, 'thunder') && ++u.thunderN % 3 === 0) { const f = this.near(u, 1); if (f) this.bolt(u, f, this.atkOf(u) * 1.1); }
      if (u.trait === 'prank' && !u.prank && ++u.wallN >= 4) { u.prank = 1; this.ev('charge', { id: u.id }); }
    }

    collide() {
      const us = this.units;
      for (let i = 0; i < us.length; i++) for (let j = i + 1; j < us.length; j++) {
        const a = us[i], b = us[j];
        if (a.dead || b.dead) continue;
        const dx = b.x - a.x, dy = b.y - a.y, d = hyp(dx, dy) || 0.01, o = a.r + b.r - d;
        if (o <= 0) continue;
        const nx = dx / d, ny = dy / d, im = 1 / a.mass + 1 / b.mass;
        a.x -= nx * o * (1 / a.mass / im); a.y -= ny * o * (1 / a.mass / im);
        b.x += nx * o * (1 / b.mass / im); b.y += ny * o * (1 / b.mass / im);
        const vn = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (vn >= 0) continue;
        const rel = -vn, J = (1.93 * rel) / im;
        a.vx -= (J / a.mass) * nx; a.vy -= (J / a.mass) * ny; b.vx += (J / b.mass) * nx; b.vy += (J / b.mass) * ny;
        const key = a.id * 4096 + b.id;
        if ((this.pairCd.get(key) || 0) > this.t) continue;
        if (a.team !== b.team) {
          this.pairCd.set(key, this.t + 0.4);
          this.bump(a.team === 0 ? a : b, a.team === 0 ? b : a, rel, (a.x + b.x) / 2, (a.y + b.y) / 2);
        } else if (a.team === 0 && rel > 70 && !a.sleep && !b.sleep) {
          this.pairCd.set(key, this.t + B.hapCd);
          this.ev('hap', { a: a.id, b: b.id, x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 });
          this.gift(a, b); this.gift(b, a); a.stat.hap++; b.stat.hap++;
          this.count('hap', a);
        } else if (rel > 160) this.ev('tick', { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 });
      }
    }
    gift(from, to) { // 합: 직업마다 다른 선물
      const j = from.job;
      if (j === 'warrior') { to.shield = Math.max(to.shield, to.maxHp * 0.16); this.ev('shield', { id: to.id }); }
      else if (j === 'archer') to.hasteT = 3;
      else if (j === 'mage') to.boomNext = true;
      else if (j === 'rogue') to.critN = 3;
      else this.heal(to, to.maxHp * 0.08, from);
    }
    bump(h, e, rel, x, y) {
      const w = h.weapon, flung = h.flungT > 0;
      this.ev('bump', { x, y, v: rel, flung, id: h.id });
      const ea = e.atk * clamp(rel / 220, 0.7, 1.35) * (e.chargeT > 0 ? 2 : 1);
      if (!h.sleep || flung) {
        const n = this.atkOf(h) * 0.5 * clamp(rel / 260, 0.3, 2.4) * (w.ram || 1) * (flung ? B.flingBody : 1) * (flung && h.trait === 'rebel' ? 1.6 : 1) * (this.has(h, 'ironhead') ? 2.2 : 1);
        this.hurt(e, n, h, { direct: 1, kind: flung ? 'fling' : 'body' });
      }
      if (w.kind === 'slam' && h.atkCd <= 0 && !h.sleep && h.stunT <= 0) this.slam(h, e, x, y);
      if (w.thorns) this.hurt(e, this.atkOf(h) * w.thorns, h, { direct: 1, weapon: 1, kind: 'thorn' });
      if (!flung && !e.dead && e.freezeT <= 0 && e.stunT <= 0) this.hurt(h, ea * (w.block ? 1 - w.block : 1), e, { kind: 'body' });
    }
    slam(h, e, x, y) {
      const w = h.weapon;
      h.atkCd = w.cd / (h.hasteT > 0 ? 1.7 : 1);
      this.ev('slam', { x, y, r: w.radius, id: h.id });
      for (const o of this.units.slice()) {
        if (o.dead || o.team !== 1 || hyp(o.x - x, o.y - y) > w.radius + o.r) continue;
        this.hurt(o, this.atkOf(h) * w.dmg, h, { direct: 1, weapon: 1, kind: 'slam' });
        this.push(o, h.x, h.y, w.push);
      }
      if (w.meteor) this.zones.push({ kind: 'meteor', x, y, r: 85, t: 0.7, dmg: this.atkOf(h) * w.meteor, by: h.id });
      if (w.bell) { this.ev('bell', { x: h.x, y: h.y }); this.alive(0).forEach((a) => this.heal(a, a.maxHp * w.bell, h)); }
    }

    // ───────── 무기 ─────────
    shoot(u, ang, o) {
      this.shots.push(Object.assign({
        x: u.x + Math.cos(ang) * u.r, y: u.y + Math.sin(ang) * u.r, vx: Math.cos(ang) * o.speed, vy: Math.sin(ang) * o.speed,
        team: u.team, by: u.id, life: 3, pierce: 0, hit: {}, size: 4, kind: 'shot', spin: 0, wid: u.weapon ? u.weapon.id : '', job: u.job || '',
      }, o));
    }
    useWeapon(u, dt) {
      const w = u.weapon, haste = (u.hasteT > 0 ? 1.7 : 1) * (this.world === 'fast' ? 1.35 : 1);
      const foe = (u.foe && this.get(u.foe)) || this.near(u, 1);
      if (foe && !foe.dead) {
        const a = Math.atan2(foe.y - u.y, foe.x - u.x); let d = a - u.face;
        while (d > Math.PI) d -= TAU; while (d < -Math.PI) d += TAU;
        u.face += clamp(d, -7 * dt, 7 * dt);
      }
      u.atkCd -= dt; u.frostCd -= dt;
      if (u.sleep || u.stunT > 0 || u.freezeT > 0) return;
      if (w.kind === 'orbit') {
        u.spin += w.spin * haste * dt;
        for (let b = 0; b < w.blades; b++) {
          const a = u.spin + (b / w.blades) * TAU, c = Math.cos(a), s = Math.sin(a), r1 = u.r + w.gap, L = w.len * (u.r / 24);
          for (const e of this.units) {
            if (e.dead || e.team !== 1) continue;
            const ex = e.x - u.x, ey = e.y - u.y, p = clamp(ex * c + ey * s, r1, r1 + L);
            if (hyp(ex - c * p, ey - s * p) > e.r + 5) continue;
            const k = b * 4096 + e.id;
            if ((u.hitCd[k] || 0) > this.t) continue;
            u.hitCd[k] = this.t + w.hitCd / haste;
            this.hurt(e, this.atkOf(u) * w.dmg, u, { direct: 1, weapon: 1, kind: 'cut' });
            this.push(e, u.x, u.y, 60);
          }
        }
        return;
      }
      if (!foe || foe.dead || u.atkCd > 0) return;
      if (w.kind !== 'shot' && w.kind !== 'orb' && w.kind !== 'throw') return;
      if (w.kind === 'throw' && w.back && u.out) return;
      const near = u.trait === 'showoff' || u.trait === 'hothead' ? foe : this.near(u, 1) || foe;
      let tgt = near, healing = 0;
      if (w.healShot) {
        const f = this.alive(0).filter((a) => a !== u && a.hp < a.maxHp * 0.75).sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0];
        if (f) { tgt = f; healing = w.healShot; }
      }
      const ang = Math.atan2(tgt.y - u.y, tgt.x - u.x);
      u.atkCd = w.cd / haste;
      const n = w.count || 1;
      for (let i = 0; i < n; i++) {
        this.shoot(u, ang + (i - (n - 1) / 2) * (w.spread || 0), {
          kind: w.kind, speed: w.speed, dmg: w.dmg, size: w.size, pierce: w.pierce || 0, homing: w.homing || 0, push: w.push || 40,
          boom: w.boom || 0, cloud: w.cloud || 0, bless: w.bless || 0, stun: w.stun || 0, back: w.back || 0, hops: w.hops || 0,
          ray: w.ray || 0, healing, life: w.back ? 0.62 : 3, weapon: 1,
        });
      }
      if (w.back) u.out = true;
      this.ev('shoot', { id: u.id, kind: w.kind });
    }

    stepShots(dt) {
      const bx = this.box;
      for (const p of this.shots) {
        const by = this.get(p.by);
        p.life -= dt; p.spin += dt * 14;
        if (p.homing || p.hops) {
          const f = this.seek(p);
          if (f) {
            const v = hyp(p.vx, p.vy), k = Math.min(1, (p.homing || 6) * dt), d = hyp(f.x - p.x, f.y - p.y) || 1;
            p.vx += ((f.x - p.x) / d * v - p.vx) * k; p.vy += ((f.y - p.y) / d * v - p.vy) * k;
            const nv = hyp(p.vx, p.vy) || 1; p.vx *= v / nv; p.vy *= v / nv;
          }
        }
        if (p.back) {
          if (!by || by.dead) p.gone = 1;
          else if (p.life <= 0) {
            if (!p.home) { p.home = 1; p.hit = {}; }
            const d = hyp(by.x - p.x, by.y - p.y) || 1; p.vx = (by.x - p.x) / d * 520; p.vy = (by.y - p.y) / d * 520;
            if (d < by.r + 14) { p.gone = 1; by.out = false; }
          }
        } else if (p.life <= 0) p.gone = 1;
        p.x += p.vx * dt; p.y += p.vy * dt;
        if (!p.gone && (p.x < bx.x0 || p.x > bx.x1 || p.y < bx.y0 || p.y > bx.y1)) {
          if (p.back) p.life = Math.min(p.life, 0);
          else { if (p.kind === 'orb') this.burst(p, by); p.gone = 1; }
        }
        if (!p.gone) this.hitTest(p, by);
      }
      this.shots = this.shots.filter((p) => !p.gone);
      if (this.shots.length > 220) this.shots.splice(0, this.shots.length - 220);
    }
    seek(p) {
      let b = null, bd = 1e9;
      for (const o of this.units) {
        if (o.dead || o.team === p.team || p.hit[o.id]) continue;
        const d = hyp(o.x - p.x, o.y - p.y); if (d < bd) { bd = d; b = o; }
      }
      return b;
    }
    hitTest(p, by) {
      for (const o of this.units) {
        if (o.dead || p.hit[o.id]) continue;
        if (p.healing ? o.team !== 0 || o.id === p.by : o.team === p.team) continue;
        const dx = p.x - o.x, dy = p.y - o.y;
        const guard = o.team === 0 && p.team === 1 && o.weapon.kind === 'guard' && !o.sleep;
        if (hyp(dx, dy) > o.r + p.size + (guard ? 10 : 0)) continue;
        if (guard) { // 방패를 든 쪽에서 오면 되받아친다
          let a = Math.atan2(dy, dx) - o.face; while (a > Math.PI) a -= TAU; while (a < -Math.PI) a += TAU;
          if (Math.abs(a) < o.weapon.arc) { this.reflect(o, p); return; }
          if (hyp(dx, dy) > o.r + p.size) continue;
        }
        p.hit[o.id] = 1;
        if (p.healing) { this.heal(o, this.atkOf(by) * p.healing, by); p.gone = 1; return; }
        if (p.kind === 'orb') { this.burst(p, by); p.gone = 1; return; }
        if (p.team === 0) {
          const dmg = p.law ? p.dmg : this.atkOf(by) * p.dmg;
          this.hurt(o, dmg, by, { direct: p.law ? 0 : 1, weapon: p.weapon, kind: p.kind });
        } else {
          this.hurt(o, p.dmg, by, { kind: 'shot' });
          if (o.weapon.thorns && by) this.hurt(by, this.atkOf(o) * o.weapon.thorns, o, { kind: 'thorn' });
        }
        const v = hyp(p.vx, p.vy) || 1;
        o.vx += (p.vx / v) * (p.push || 30) / o.mass; o.vy += (p.vy / v) * (p.push || 30) / o.mass;
        if (p.stun && !o.boss) o.stunT = Math.max(o.stunT, p.stun);
        if (p.back) continue;
        if (p.hops > 0) { p.hops--; continue; }
        if (p.pierce > 0) { p.pierce--; continue; }
        p.gone = 1; return;
      }
    }
    reflect(o, p) {
      const w = o.weapon;
      this.ev('block', { x: p.x, y: p.y, id: o.id });
      p.gone = 1;
      const f = this.near(o, 1);
      if (f) this.shoot(o, Math.atan2(f.y - o.y, f.x - o.x), { speed: 460, dmg: p.dmg * 1.6 * w.reflect, size: 6, law: 1 });
      if (w.frost && o.frostCd <= 0) {
        o.frostCd = 1.6; this.ev('blast', { x: o.x, y: o.y, r: 120, kind: 'frost' });
        this.alive(1).forEach((e) => { if (hyp(e.x - o.x, e.y - o.y) < 120 + e.r) e.freezeT = Math.max(e.freezeT, e.boss ? 0.3 : 0.9); });
      }
    }
    burst(p, by) {
      if (!by) return;
      this.ev('blast', { x: p.x, y: p.y, r: p.boom, kind: p.bless ? 'bless' : p.cloud ? 'poison' : 'magic' });
      for (const o of this.units.slice()) {
        if (o.dead || hyp(o.x - p.x, o.y - p.y) > p.boom + o.r) continue;
        if (o.team === 1) { this.hurt(o, this.atkOf(by) * p.dmg, by, { direct: 1, weapon: 1, kind: 'orb' }); this.push(o, p.x, p.y, 120); }
        else if (p.bless) this.heal(o, this.atkOf(by) * p.bless, by);
      }
      if (p.cloud) this.zones.push({ kind: 'cloud', x: p.x, y: p.y, r: 72, t: 3, dps: p.cloud, by: by.id, tick: 0 });
    }

    // ───────── 매 틱 ─────────
    step(dt) {
      if (this.over) return;
      this.t += dt;
      this.energy = Math.min(B.energyMax, this.energy + this.energyRate * dt);
      if (!this.bell && this.t > B.frenzyAt) { this.bell = true; this.ev('ring'); } // 종이 울리면 아무도 도망가지 않는다
      this.stepWorld(dt);
      for (const u of this.units) if (!u.dead) this.stepStatus(u, dt);
      for (const u of this.units) if (!u.dead) this.move(u, dt);
      this.collide();
      for (const u of this.units.slice()) { if (u.dead) continue; if (u.team === 0) this.useWeapon(u, dt); else this.enemyAct(u, dt); }
      this.stepShots(dt);
      this.stepZones(dt);
      this.stepCoins(dt);
      for (const l of this.laws) { l.cd -= dt; if (l.cause === 'time') { l.c += dt; if (l.c >= l.n) { l.c = 0; l.fired++; this.queue.push([l, null]); } } }
      const q = this.queue; this.queue = [];
      for (const [l, by] of q) this.fire(l, by);
      if (!this.alive(0).length) this.over = 'lose';
      else if (!this.alive(1).length) this.over = 'win';
      if (this.over) this.ev('over', { result: this.over });
    }
    stepStatus(u, dt) {
      u.stunT -= dt; u.freezeT -= dt; u.slowT -= dt; u.flungT -= dt; u.giantT -= dt;
      const big = u.giantT > 0 ? 1.45 : 1;
      u.r += (u.r0 * big - u.r) * Math.min(1, dt * 10); u.mass = u.mass0 * (big > 1 ? 2.2 : 1);
      if (u.burnT > 0) {
        u.burnT -= dt; u.burnTick = (u.burnTick || 0) + dt;
        if (u.burnTick >= 0.5) { u.burnTick = 0; this.hurt(u, u.burnD * 0.5, this.get(u.burnBy), { kind: 'burn' }); }
      } else u.burnD = 0;
      if (u.team !== 0) return;
      u.hasteT -= dt; u.flickT -= dt; u.powerT -= dt; u.rageT -= dt;
      if (u.trait === 'star') { const n = this.near(u, 1, 170); if (n) u.stat.trait += dt; if (this.t > u.sayT + 4) this.say(u); }
      if (u.trait === 'sleepy') {
        u.sleepT -= dt;
        if (u.sleepT <= 0) { if (u.sleep) this.wake(u, 1); else { u.sleep = 1; u.sleepT = 4; u.stat.trait++; this.say(u, 0); } }
      }
      if (this.has(u, 'magnet')) {
        for (const e of this.units) if (!e.dead && e.team === 1) { const d = hyp(u.x - e.x, u.y - e.y); if (d < 190 && d > 1) { e.vx += (u.x - e.x) / d * 170 * dt / Math.sqrt(e.mass); e.vy += (u.y - e.y) / d * 170 * dt / Math.sqrt(e.mass); } }
        for (const c of this.coins) { const d = hyp(u.x - c.x, u.y - c.y); if (d < 260 && d > 1) { c.x += (u.x - c.x) / d * 160 * dt; c.y += (u.y - c.y) / d * 160 * dt; } }
      }
    }
    stepWorld(dt) {
      const w = this.world;
      this.spawnT -= dt;
      if (w === 'tilt' && this.spawnT <= 0) { this.spawnT = 4; this.tiltDir = (this.tiltDir + 1) % 4; this.ev('tilt', { dir: this.tiltDir }); }
      if (w === 'gold' && this.spawnT <= 0) { this.spawnT = 1.6; this.dropCoins(60 + this.rand() * (B.W - 120), 60 + this.rand() * (B.H - 120), 1); }
      if (w === 'shrink') { const k = Math.min(1, this.t / 26) * 0.2; this.box = { x0: B.W * k, y0: B.H * k, x1: B.W * (1 - k), y1: B.H * (1 - k) }; }
      if (w === 'bombs' && this.spawnT <= 0) {
        this.spawnT = 4;
        const a = this.rand() * TAU;
        this.bombs.push({ x: B.W / 2 + Math.cos(a) * 170, y: B.H / 2 + Math.sin(a) * 200, vx: -Math.cos(a) * 170, vy: -Math.sin(a) * 170, r: 18, t: 3.2 });
      }
      for (const b of this.bombs) {
        b.t -= dt; b.x += b.vx * dt; b.y += b.vy * dt; const k = Math.exp(-0.5 * dt); b.vx *= k; b.vy *= k;
        if (b.x < b.r || b.x > B.W - b.r) { b.vx *= -1; b.x = clamp(b.x, b.r, B.W - b.r); }
        if (b.y < b.r || b.y > B.H - b.r) { b.vy *= -1; b.y = clamp(b.y, b.r, B.H - b.r); }
        for (const u of this.units) {
          if (u.dead) continue;
          const dx = b.x - u.x, dy = b.y - u.y, d = hyp(dx, dy) || 1;
          if (d < b.r + u.r) { const v = Math.max(200, hyp(u.vx, u.vy) * 1.3); b.vx = dx / d * v; b.vy = dy / d * v; b.x = u.x + dx / d * (b.r + u.r); b.y = u.y + dy / d * (b.r + u.r); }
        }
        if (b.t <= 0) { b.gone = 1; this.zones.push({ kind: 'boom', x: b.x, y: b.y, r: 115, t: 0, dmg: 17 * (1 + (this.stage - 1) * 0.22), both: 1 }); }
      }
      this.bombs = this.bombs.filter((b) => !b.gone);
    }
    stepZones(dt) {
      for (const z of this.zones) {
        z.t -= dt;
        if (z.kind === 'cloud') {
          z.tick += dt;
          if (z.tick >= 0.4) {
            z.tick = 0; const by = this.get(z.by);
            for (const o of this.units.slice()) if (!o.dead && o.team === 1 && hyp(o.x - z.x, o.y - z.y) < z.r + o.r) this.hurt(o, this.atkOf(by) * z.dps * 0.4, by, { kind: 'poison' });
          }
          continue;
        }
        if (z.t > 0) continue;
        if (z.kind === 'boom') {
          this.ev('blast', { x: z.x, y: z.y, r: z.r, kind: 'bomb' });
          for (const o of this.units.slice()) if (!o.dead && hyp(o.x - z.x, o.y - z.y) < z.r + o.r) { if (!(o.team === 0 && o.flungT > 0)) this.hurt(o, z.dmg * (o.team ? 1.4 : 1), null, { kind: 'bomb' }); this.push(o, z.x, z.y, 420); }
        } else this.blast(z.x, z.y, z.r, z.dmg, this.get(z.by), 'meteor');
      }
      this.zones = this.zones.filter((z) => z.t > 0);
    }
    stepCoins() {
      for (const c of this.coins) for (const u of this.units) {
        if (u.dead || u.team !== 0 || hyp(u.x - c.x, u.y - c.y) > u.r + 12) continue;
        c.gone = 1; this.coinsGot++; this.ev('coin', { x: c.x, y: c.y });
        if (u.trait === 'greedy') { u.greed++; u.stat.trait++; this.say(u); }
        this.count('coin', u);
        break;
      }
      this.coins = this.coins.filter((c) => !c.gone);
    }

    enemyAct(u, dt) {
      const h = this.get(u.foe);
      if (h) u.face = Math.atan2(h.y - u.y, h.x - u.x);
      if (u.stunT > 0 || u.freezeT > 0) return;
      const E = G.ENEMIES[u.kind];
      u.cd -= dt; u.chargeT -= dt;
      if (u.ai === 'shoot' && u.cd <= 0 && h) { u.cd = E.cd; this.shoot(u, u.face, { speed: 230, dmg: u.atk, size: 6 }); this.ev('shoot', { id: u.id, kind: 'enemy' }); }
      if (E.heal && u.cd <= 0) {
        u.cd = 3; const f = this.alive(1).filter((o) => o.hp < o.maxHp * 0.95).sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0];
        if (f) { this.heal(f, 14 * (1 + this.stage * 0.18), null); this.ev('link', { x: u.x, y: u.y, x2: f.x, y2: f.y }); }
      }
      if (u.ai === 'king') this.kingAct(u, h, dt);
      if (u.ai === 'whim') this.whimAct(u, h, dt);
    }
    kingAct(u, h, dt) {
      if (u.tele > 0) {
        u.tele -= dt;
        if (u.tele <= 0) { u.chargeT = 1.0; u.vx = Math.cos(u.teleA) * 640; u.vy = Math.sin(u.teleA) * 640; this.ev('charge', { id: u.id }); }
      } else if (u.cd <= 0 && h) { u.cd = 4.6; u.tele = 0.8; u.teleA = u.face; }
      const step = Math.floor((1 - u.hp / u.maxHp) * 4);
      if (step > u.phase) { u.phase = step; for (let i = 0; i < 3; i++) { const s = this.addEnemy('slime', u.x + (i - 1) * 40, u.y + u.r, 0.7); s.vy = 220; s.vx = (i - 1) * 160; } this.ev('spawn', { x: u.x, y: u.y }); }
    }
    whimAct(u, h, dt) {
      u.whimT -= dt;
      if (u.whimT <= 0) { // 규칙을 제멋대로 바꾼다
        u.whimT = 8;
        const all = ['ice', 'tilt', 'pins', 'bombs', 'drain', 'gold', 'fast', 'glass'].filter((k) => k !== this.world);
        this.setWorld(all[Math.floor(this.rand() * all.length)]);
        this.ev('whim', { world: this.world });
      }
      if (u.cd <= 0) {
        u.cd = 2.7; u.phase++;
        const n = 10 + (u.hp < u.maxHp / 2 ? 5 : 0);
        for (let i = 0; i < n; i++) this.shoot(u, (i / n) * TAU + u.phase * 0.35, { speed: 190, dmg: u.atk * 0.75, size: 8 });
        this.ev('shoot', { id: u.id, kind: 'enemy' });
        if (u.phase % 4 === 0) { const s = this.addEnemy(['bat', 'imp', 'bomber'][Math.floor(this.rand() * 3)], u.x, u.y + u.r + 20, 0.7); s.vy = 200; }
      }
    }
  }

  G.createBattle = (cfg) => new Battle(cfg);
})(globalThis.GUSEUL = globalThis.GUSEUL || {});
