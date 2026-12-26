// 자동 플레이어. 테스트와 밸런스 측정이 함께 쓴다.
require('../js/data.js'); require('../js/sim.js'); require('../js/run.js');
const G = globalThis.GUSEUL, B = G.BAL, DT = 1 / 60;

function fight(run, skill) { // skill 0 = 안 튕김, 1 = 가까운 적에게 대충 튕김
  const s = G.battleOf(run); let wait = 0.8, rng = { rng: run.seed + run.stage };
  while (!s.over && s.t < 180) {
    s.events.length = 0; s.step(DT); wait -= DT;
    if (skill && wait <= 0 && s.energy >= 1) {
      wait = 1.0; const hs = s.alive(0); const h = hs[Math.floor(G.nextRand(rng) * hs.length)];
      const f = h && s.near(h, 1);
      if (f) { const a = Math.atan2(f.y - h.y, f.x - h.x) + (G.nextRand(rng) - 0.5) * 0.5, k = h.trait === 'rebel' ? -1 : 1; s.fling(h.id, Math.cos(a) * k, Math.sin(a) * k, 0.9); }
    }
  }
  return s;
}
function play(seed, style, skill, grade) { // style: solo | party | mix
  const run = G.newRun(seed, grade || 1), log = [], r = { rng: seed ^ 0x55aa };
  const ri = (n) => Math.floor(G.nextRand(r) * n);
  G.chooseStart(run, ri(3));
  for (let guard = 0; guard < 80; guard++) {
    if (run.phase === 'battle') { const s = fight(run, skill), st = run.stage; G.endBattle(run, s); log.push({ stage: st, res: s.over, t: s.t, world: run.door.world, s }); }
    else if (run.phase === 'reward') {
      while (run.picks > 0) {
        const open = run.offers.map((o, i) => i).filter((i) => !run.offers[i].taken); if (!open.length) break;
        const i = open[ri(open.length)];
        G.applyOffer(run, i, ri(run.party.length));
      }
      G.leaveReward(run);
    } else if (run.phase === 'door') {
      let i = ri(run.doors.length);
      const ally = run.doors.findIndex((d) => d.reward === 'ally');
      if (style === 'solo' && run.doors[i].reward === 'ally') i = (i + 1) % run.doors.length;
      if (style === 'party' && ally >= 0) i = ally;
      G.chooseDoor(run, i);
    } else break;
  }
  return { run, log };
}
module.exports = { G, B, DT, fight, play };
