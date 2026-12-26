// 직업×무기, 성향, 소질별 세기 비교: node tests/power.js. 혼자 싸울 때 걸린 시간과 남은 체력으로 점수를 낸다.
const { G, DT } = require('./bot.js'); const K = Object.keys;
function score(o, party) {
  let sum = 0; const N = 14;
  for (let i = 0; i < N; i++) {
    const box = { rng: i * 991 }, r = (a) => a[Math.floor(G.nextRand(box) * a.length)];
    const mk = (f) => Object.assign({ name: 'a', job: r(K(G.JOBS)), trait: r(K(G.TRAITS)), talents: [r(K(G.TALENTS))], weapon: r(K(G.WEAPONS)), weaponLv: 0, hpMul: 1.4, atkMul: 1.35, lateWins: 2 }, f);
    const team = [mk(o)]; if (i % 2) team.push(mk({}));
    const s = G.createBattle({ seed: i, stage: 5, grade: 1, party: team, laws: [], world: 'calm', enemies: ['slime', 'imp', 'rock', 'bat', 'bomber', 'slime'] }); let w = 1;
    while (!s.over && s.t < 60) { s.step(DT); s.events.length = 0; if ((w -= DT) < 0 && s.energy >= 1) { w = 2; const h = r(s.alive(0)), f = h && s.near(h, 1); if (f) { const k = h.trait === 'rebel' ? -1 : 1; s.fling(h.id, (f.x - h.x) * k, (f.y - h.y) * k, 0.8); } } }
    const e = s.units.filter((u) => u.team), hp = s.units.filter((u) => !u.team);
    sum += s.over === 'win' ? 1 + hp.reduce((a, u) => a + u.hp / u.maxHp, 0) / hp.length : 1 - e.reduce((a, u) => a + u.hp, 0) / e.reduce((a, u) => a + u.maxHp, 0);
  }
  return sum / N;
}
const show = (t, rows) => console.log(t + '\n  ' + rows.map(([k, v]) => [k, score(v)]).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k} ${v.toFixed(2)}`).join('  '));
show('조합', K(G.JOBS).flatMap((job) => K(G.WEAPONS).map((weapon) => [G.COMBOS[job][weapon].name, { job, weapon }])));
show('성향', K(G.TRAITS).map((t) => [G.TRAITS[t].name, { trait: t }]));
show('소질', K(G.TALENTS).map((t) => [G.TALENTS[t].name, { talents: [t] }]));
