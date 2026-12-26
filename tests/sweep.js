// 밸런스 측정: node tests/sweep.js [판수] [BAL 덮어쓰기 JSON]
// 여섯 가지 플레이 방식을 프로세스로 나눠 동시에 돌린다.
const { fork } = require('child_process');
const MODES = [['solo', 1], ['party', 1], ['mix', 1], ['solo', 0], ['party', 0], ['mix', 0]];
if (process.env.SWEEP_MODE) {
  const { G, play } = require('./bot.js');
  Object.assign(G.BAL, JSON.parse(process.argv[3] || '{}'));
  const N = +process.argv[2], [style, skill] = MODES[+process.env.SWEEP_MODE - 1];
  let win = 0, stage = 0, bt = 0, bn = 0, long = 0; const lose = {};
  for (let i = 0; i < N; i++) {
    const { run, log } = play(1000 + i * 37, style, skill);
    if (run.phase === 'clear') win++; stage += run.stage;
    for (const l of log) { bt += l.t; bn++; if (l.t > 60) long++; if (l.res !== 'win') lose[l.stage] = (lose[l.stage] || 0) + 1; }
  }
  process.send(`${style.padEnd(6)}${skill ? '튕김' : '구경'}  완주 ${(win / N * 100).toFixed(0).padStart(3)}%  평균 ${(stage / N).toFixed(1)}번째  전투 ${(bt / bn).toFixed(1)}초  한판 ${(bt / N / 60).toFixed(1)}분  60초초과 ${long}  패배 ${JSON.stringify(lose)}`);
} else {
  const out = [], pool = require('os').cpus().length; let next = 0, done = 0;
  const go = () => {
    if (next >= MODES.length) return;
    const i = next++, c = fork(__filename, [process.argv[2] || '60', process.argv[3] || '{}'], { env: { ...process.env, SWEEP_MODE: i + 1 } });
    c.on('message', (m) => { out[i] = m; });
    c.on('exit', () => { if (++done === MODES.length) console.log(out.join('\n')); else go(); });
  };
  for (let i = 0; i < pool; i++) go();
}
