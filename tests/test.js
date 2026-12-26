// 규칙 테스트: node tests/test.js
const assert = require('assert');
const { G, B, DT, fight, play } = require('./bot.js');
const keys = Object.keys; let n = 0;
const test = (name, fn) => { fn(); n++; console.log('통과', name); };
const hero = (o) => Object.assign({ name: '콩이', job: 'warrior', trait: 'showoff', talents: [], weapon: 'sword', weaponLv: 0, hpMul: 1, atkMul: 1, lateWins: 0 }, o);
const battle = (party, o) => G.createBattle(Object.assign({ seed: 5, stage: 1, grade: 1, party, laws: [], world: 'calm', enemies: ['slime', 'slime'] }, o));
const run = (s, sec, fn) => { for (let i = 0; i < sec * 60 && !s.over; i++) { s.step(DT); if (fn) fn(s); s.events.length = 0; } return s; };
const h0 = (s) => s.units[0];
const foes = (s) => s.units.filter((u) => u.team === 1);
const finite = (s) => s.units.every((u) => [u.x, u.y, u.vx, u.vy, u.hp].every(Number.isFinite));

test('같은 씨앗과 같은 튕기기면 결과가 똑같다', () => {
  const go = () => { const r = G.newRun(123, 1); G.chooseStart(r, 0); const s = fight(r, 1); return JSON.stringify([s.over, s.t, s.units.map((u) => [u.x, u.y, u.hp])]); };
  assert.strictEqual(go(), go());
});
test('직업 5 × 무기 5 조합이 모두 무기로 피해를 준다', () => {
  for (const job of keys(G.JOBS)) for (const weapon of keys(G.WEAPONS)) {
    const s = battle([hero({ job, weapon, hpMul: 50 })], { enemies: ['rock', 'imp', 'slime'] }); foes(s).forEach((u) => { u.hp = u.maxHp = 1e5; });
    const kinds = new Set(); run(s, 14, (q) => q.events.forEach((e) => { if (e.type === 'dmg' && e.team === 1) kinds.add(e.kind); }));
    const want = { orbit: 'cut', shot: 'shot', orb: 'orb', slam: 'slam', throw: 'throw', guard: 'body' }[G.weaponOf(job, weapon).kind];
    assert(kinds.has(want), `${job}+${weapon}: ${[...kinds]}`); assert(finite(s));
  }
});
test('운동장 규칙과 소질 전부에서 구슬이 밖으로 나가거나 숫자가 깨지지 않는다', () => {
  const check = (s) => { assert(finite(s)); for (const u of s.units) if (!u.dead) assert(u.x > -1 && u.x < B.W + 1 && u.y > -1 && u.y < B.H + 1, u.name); };
  for (const world of keys(G.WORLDS)) run(battle([hero({ hpMul: 9 }), hero({ job: 'mage', weapon: 'bow', trait: 'prank', hpMul: 9 })], { world, stage: 6, enemies: ['jelly', 'bomber', 'shroom', 'bat', 'rock'] }), 25, check);
  for (const t of keys(G.TALENTS)) run(battle([hero({ talents: [t] })], { stage: 4 }), 15, check);
});
test('겁쟁이는 체력이 절반 아래일 때만 도망간다', () => {
  const s = battle([hero({ trait: 'coward' })]); s.step(DT); assert(!h0(s).fleeing); h0(s).hp = h0(s).maxHp * 0.4; s.step(DT); assert(h0(s).fleeing);
});
test('종이 울리면 서로 도망만 다니던 전투도 끝난다', () => {
  const s = battle([hero({ trait: 'coward', job: 'priest', weapon: 'shield' })], { stage: 9, grade: 3, enemies: ['shroom', 'shroom'] }); h0(s).hp = h0(s).maxHp * 0.45;
  run(s, 110); assert(s.over, '안 끝남');
});
test('욕심쟁이는 적보다 동전을 먼저 쫓는다', () => {
  const s = battle([hero({ trait: 'greedy' })]); s.coins.push({ x: 60, y: h0(s).y, t: 0 }); run(s, 3); assert(h0(s).greed >= 1);
});
test('청개구리는 반대로, 나머지는 겨눈 쪽으로 날아간다', () => {
  for (const t of keys(G.TRAITS)) { const s = battle([hero({ trait: t })]); assert(s.fling(h0(s).id, 1, 0, 0.5)); assert.strictEqual(h0(s).vx < 0, t === 'rebel', t); }
});
test('잠꾸러기는 자다가 튕기면 깬다', () => { const s = battle([hero({ trait: 'sleepy' })]); assert(h0(s).sleep); s.fling(h0(s).id, 0, -1, 1); assert(!h0(s).sleep && h0(s).powerT > 0); });
test('장난꾸러기는 벽에 4번 튕기면 큰 한 방을 얻는다', () => { const s = battle([hero({ trait: 'prank' })]); for (let i = 0; i < 4; i++) s.onWall(h0(s), 200); assert(h0(s).prank); });
test('관종이 있으면 적이 모두 관종을 노린다', () => {
  const s = battle([hero({}), hero({ trait: 'star' })], { enemies: ['slime', 'bat', 'rock'] }); s.step(DT); const id = s.units.find((u) => u.trait === 'star').id; foes(s).forEach((e) => assert.strictEqual(e.foe, id));
});
test('의리파는 동료의 피해를 나눠 맞는다', () => {
  const s = battle([hero({}), hero({ trait: 'loyal' })]), [a, l] = s.units; a.hp *= 0.5; s.step(DT); const x = a.hp, y = l.hp; s.hurt(a, 10, null, {}); assert(Math.abs(x - a.hp - 6) < 1e-6 && Math.abs(y - l.hp - 4) < 1e-6);
});
test('욱쟁이는 우리 편이 맞으면 욱하고, 깔끔이는 혼자일 때 강하고, 허세꾼은 제일 센 적을 노린다', () => {
  let s = battle([hero({ trait: 'hothead' })]); s.hurt(h0(s), 1, foes(s)[0], {}); assert.strictEqual(h0(s).rage, 1);
  s = battle([hero({ trait: 'neat' })]); assert(Math.abs(s.atkOf(h0(s)) / h0(s).atk - 1.45) < 1e-6);
  s = battle([hero({})], { enemies: ['slime', 'rock', 'bat'] }); s.step(DT); assert.strictEqual(s.get(h0(s).foe).kind, 'rock');
});
test('법칙은 정한 횟수를 정확히 채워야 터지고, 원인 × 결과 90가지가 모두 안전하다', () => {
  const s = battle([hero({})], { laws: [{ cause: 'wall', effect: 'shield', n: 3 }] });
  s.count('wall'); s.count('wall'); assert.strictEqual(s.laws[0].fired, 0); s.count('wall'); assert.strictEqual(s.laws[0].fired, 1); s.step(DT); assert(h0(s).shield > 0);
  for (const cause of keys(G.CAUSES)) for (const effect of keys(G.EFFECTS)) { const q = run(battle([hero({ hpMul: 9 }), hero({ job: 'rogue', hpMul: 9 })], { laws: [{ cause, effect, n: 2 }], enemies: ['jelly', 'slime', 'bat'] }), 6); assert(finite(q) && q.shots.length <= 220 && q.coins.length <= 40, cause + effect); }
});
test('빈자리가 많을수록 강하고, 기운이 없으면 못 튕긴다', () => {
  assert(h0(battle([hero({})])).maxHp > h0(battle([hero({}), hero({ trait: 'neat' })])).maxHp);
  const s = battle([hero({})]); s.energy = 0.5; assert.strictEqual(s.fling(h0(s).id, 1, 0, 1), false);
});
test('저장했다 불러와도 이어지는 내용이 같다', () => {
  const a = G.newRun(9, 1); G.chooseStart(a, 1); const b = JSON.parse(JSON.stringify(a)); for (const r of [a, b]) { G.endBattle(r, { over: 'win', coinsGot: 9 }); G.applyOffer(r, 0, 0); G.leaveReward(r); } assert.deepStrictEqual(a, b);
});
test('아무렇게나 골라도 40판 모두 끝까지 진행된다', () => {
  for (let i = 0; i < 40; i++) { const { run: r, log } = play(500 + i, ['solo', 'party', 'mix'][i % 3], i % 2, 1 + (i % 6)); assert(['clear', 'dead'].includes(r.phase), r.phase); log.forEach((l) => { assert(l.s.over, '안 끝난 전투'); assert(finite(l.s)); }); assert(r.party.length <= B.SLOTS); }
});
test('조사가 받침에 맞게 붙는다', () => { assert.strictEqual(G.josa('마늘', '을', '를'), '마늘을'); assert.strictEqual(G.josa('두부', '은', '는'), '두부는'); assert.strictEqual(G.josa('의리파', '으로', '로'), '의리파로'); });
console.log(`\n${n}개 모두 통과`);
