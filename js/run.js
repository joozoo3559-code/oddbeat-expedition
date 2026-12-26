// 한 판(원정)의 진행: 캐릭터 뽑기, 갈림길, 보상. 상태는 전부 평범한 JSON.
(function (G) {
  'use strict';
  const B = G.BAL, keys = Object.keys;
  const int = (run, n) => Math.floor(G.nextRand(run) * n);
  const pick = (run, a) => a[int(run, a.length)];
  const shuffle = (run, a) => { a = a.slice(); for (let i = a.length - 1; i > 0; i--) { const j = int(run, i + 1); [a[i], a[j]] = [a[j], a[i]]; } return a; };

  G.newRun = function (seed, grade) {
    const run = { v: 1, seed, rng: seed | 0, grade: grade || 1, stage: 1, lives: B.LIVES, coins: 0, party: [], laws: [], phase: 'start', offers: [], doors: [], door: null, picks: 1, rerolls: 0, used: [], combos: [] };
    const jobs = shuffle(run, keys(G.JOBS)), traits = shuffle(run, keys(G.TRAITS));
    run.offers = [0, 1, 2].map((i) => ({ type: 'ally', hero: G.makeHero(run, { job: jobs[i], trait: traits[i] }) }));
    return run;
  };

  G.makeHero = function (run, o) {
    o = o || {};
    const free = G.NAMES.filter((n) => !run.used.includes(n));
    const name = pick(run, free.length ? free : G.NAMES);
    run.used.push(name);
    const lv = run.stage - 1, job = o.job || pick(run, keys(G.JOBS));
    return {
      name, job, trait: o.trait || pick(run, keys(G.TRAITS)), talents: [pick(run, keys(G.TALENTS))], weapon: pick(run, keys(G.WEAPONS)),
      weaponLv: Math.floor(lv / 3), hpMul: 1 + lv * B.joinHp, atkMul: 1 + lv * B.joinAtk, lateWins: 0,
    };
  };

  G.makeLaw = function (run) {
    for (let k = 0; k < 40; k++) {
      const cause = pick(run, keys(G.CAUSES)), effect = pick(run, keys(G.EFFECTS));
      if (cause === 'hap' && run.party.length < 2) continue;
      if (cause === 'coin' && effect === 'coins') continue;
      if (cause === 'fling' && effect === 'energy') continue;
      if (run.laws.concat(run.offers.map((o) => o.law).filter(Boolean)).some((l) => l.cause === cause && l.effect === effect)) continue;
      const n = Math.max(2, Math.round(G.CAUSES[cause].n * G.EFFECTS[effect].w * (0.8 + G.nextRand(run) * 0.4)));
      return { cause, effect, n };
    }
    return { cause: 'time', effect: 'bolt', n: 7 };
  };
  G.lawText = (l) => `${G.CAUSES[l.cause].name} ${l.n}${G.CAUSES[l.cause].unit}마다`;

  function makeOffer(run, type) {
    if (type === 'ally') return { type, hero: G.makeHero(run) };
    if (type === 'weapon') return { type, weapon: pick(run, keys(G.WEAPONS)), lv: Math.floor((run.stage + 1) / 2) + int(run, 2) };
    if (type === 'law') return { type, law: G.makeLaw(run) };
    const kind = pick(run, keys(G.TRAININGS));
    const o = { type: 'train', kind };
    if (kind === 'talent') o.talent = pick(run, keys(G.TALENTS));
    if (kind === 'trait') o.trait = pick(run, keys(G.TRAITS));
    return o;
  }
  const same = (a, b) => a.type === b.type && (a.type === 'weapon' ? a.weapon === b.weapon : a.type === 'train' ? a.kind === b.kind : false);

  G.rollOffers = function (run) {
    const type = run.door.reward;
    run.offers = [];
    const types = type === 'boss' ? ['law', 'weapon', 'train'] : [type, type, type];
    for (const t of types) {
      let o = makeOffer(run, t);
      for (let k = 0; k < 20 && run.offers.some((p) => same(p, o)); k++) o = makeOffer(run, t);
      run.offers.push(o);
    }
  };

  G.makeEnemies = function (run, stage) {
    if (stage === 5) return ['king', 'slime', 'slime'];
    if (stage === 10) return ['whim'];
    let budget = 5 + stage * 2.1;
    const pool = keys(G.ENEMIES).filter((k) => !G.ENEMIES[k].boss && G.ENEMIES[k].from <= stage);
    const kinds = shuffle(run, pool).slice(0, 3);
    if (stage === 1) return ['slime', 'slime', 'bat'];
    const list = [];
    while (budget >= 2 && list.length < 13) {
      const can = kinds.filter((k) => G.ENEMIES[k].cost <= budget && (k !== 'shroom' || list.filter((x) => x === k).length < 2));
      if (!can.length) { if (budget >= 3 && list.length < 11) { list.push('slime'); budget -= 2; continue; } break; }
      const k = pick(run, can); list.push(k); budget -= G.ENEMIES[k].cost;
    }
    return list;
  };

  G.rollDoors = function (run) {
    const s = run.stage;
    if (s === 5 || s === 10) {
      run.doors = [{ world: s === 5 ? pick(run, ['calm', 'ice', 'pins', 'gold']) : 'calm', reward: 'boss', enemies: G.makeEnemies(run, s), boss: 1 }];
      return;
    }
    const worlds = shuffle(run, keys(G.WORLDS)).slice(0, 3);
    let rewards = shuffle(run, ['ally', 'weapon', 'train', 'law']);
    if (run.party.length >= B.SLOTS) rewards = rewards.filter((r) => r !== 'ally');
    else if (s <= 3 && rewards[3] === 'ally') rewards = ['ally'].concat(rewards.slice(0, 3)); // 초반엔 영입 기회 보장
    run.doors = [0, 1, 2].map((i) => ({ world: worlds[i], reward: rewards[i], enemies: G.makeEnemies(run, s) }));
  };

  G.noteCombos = (run) => run.party.forEach((h) => { const k = h.job + '-' + h.weapon; if (!run.combos.includes(k)) run.combos.push(k); });

  G.chooseStart = function (run, i) {
    run.party = [run.offers[i].hero]; G.noteCombos(run);
    run.door = { world: 'calm', reward: 'law', enemies: G.makeEnemies(run, 1) };
    run.offers = []; run.phase = 'battle';
  };
  G.chooseDoor = function (run, i) { run.door = run.doors[i]; run.phase = 'battle'; };

  G.battleOf = function (run) {
    return G.createBattle({
      seed: (run.seed + run.stage * 7919 + run.lives * 104729) | 0, stage: run.stage, grade: run.grade, party: run.party, laws: run.laws,
      world: run.door.world, enemies: run.door.enemies,
    });
  };

  G.endBattle = function (run, sim) {
    run.coins += sim.coinsGot;
    if (sim.over === 'win') {
      run.coins += G.WORLDS[run.door.world].bonus;
      run.party.forEach((h) => { if (h.talents.includes('late')) h.lateWins++; });
      if (run.stage >= B.STAGES) { run.phase = 'clear'; return; }
      run.picks = run.door.reward === 'boss' ? 2 : 1; run.rerolls = 0; run.bought = 0;
      G.rollOffers(run); run.phase = 'reward';
    } else {
      run.lives--;
      if (run.lives <= 0) { run.phase = 'dead'; return; }
      G.rollDoors(run); if (run.stage === 1) run.doors = [run.door]; run.phase = 'door';
    }
  };

  // 보상 적용. slot = 대상(동료 자리), 동료 영입에서 자리가 꽉 찼을 때는 내보낼 자리.
  G.applyOffer = function (run, i, slot) {
    const o = run.offers[i];
    if (!o || o.taken) return false;
    const h = run.party[slot === undefined ? 0 : slot];
    if (o.type === 'ally') { if (run.party.length < B.SLOTS) run.party.push(o.hero); else run.party[slot || 0] = o.hero; }
    else if (o.type === 'law') run.laws.push(o.law);
    else if (o.type === 'weapon') { h.weapon = o.weapon; h.weaponLv = Math.max(o.lv, h.weaponLv); }
    else if (o.kind === 'hp') h.hpMul *= 1.35;
    else if (o.kind === 'atk') h.atkMul *= 1.28;
    else if (o.kind === 'talent') { if (h.talents.includes(o.talent)) h.atkMul *= 1.2; else h.talents.push(o.talent); }
    else if (o.kind === 'trait') { h.trait = o.trait; h.atkMul *= 1.15; }
    o.taken = 1; G.noteCombos(run);
    if (--run.picks <= 0 || run.offers.every((x) => x.taken)) { run.picks = 0; }
    return true;
  };
  G.rerollCost = (run) => B.rerollCost + run.rerolls * 3;
  G.reroll = function (run) {
    const c = G.rerollCost(run);
    if (run.coins < c || run.picks <= 0) return false;
    run.coins -= c; run.rerolls++; G.rollOffers(run); return true;
  };
  G.buyPick = function (run) {
    if (run.coins < B.extraPickCost || run.bought || run.offers.every((x) => x.taken)) return false;
    run.coins -= B.extraPickCost; run.bought = 1; run.picks++; return true;
  };
  G.leaveReward = function (run) { run.stage++; run.offers = []; G.rollDoors(run); run.phase = 'door'; };
  G.swapWeapons = function (run, a, b) {
    const x = run.party[a], y = run.party[b];
    [x.weapon, y.weapon] = [y.weapon, x.weapon]; [x.weaponLv, y.weaponLv] = [y.weaponLv, x.weaponLv];
    G.noteCombos(run);
  };
  G.hashSeed = (s) => { let h = 2166136261; for (const c of String(s)) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return h | 0; };
})(globalThis.GUSEUL = globalThis.GUSEUL || {});
