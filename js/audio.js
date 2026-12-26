// 효과음. 파일 없이 WebAudio로 만든다.
(function (G) {
  'use strict';
  let ctx = null, out = null; const last = {};
  const A = (G.audio = { muted: false });
  A.wake = function () {
    try {
      if (!ctx) { ctx = new (window.AudioContext || window.webkitAudioContext)(); out = ctx.createGain(); out.gain.value = 0.3; const k = ctx.createDynamicsCompressor(); out.connect(k); k.connect(ctx.destination); }
      if (ctx.state === 'suspended') ctx.resume().catch(() => {});
    } catch (e) { ctx = null; }
  };
  function tone(f, f2, d, type, v, at) {
    const t = ctx.currentTime + (at || 0), o = ctx.createOscillator(), g = ctx.createGain();
    o.type = type; o.frequency.setValueAtTime(f, t); o.frequency.exponentialRampToValueAtTime(Math.max(20, f2), t + d);
    g.gain.setValueAtTime(v, t); g.gain.exponentialRampToValueAtTime(0.001, t + d); o.connect(g); g.connect(out); o.start(t); o.stop(t + d + 0.02);
  }
  function noise(d, v, freq) {
    const n = Math.floor(ctx.sampleRate * d), b = ctx.createBuffer(1, n, ctx.sampleRate), a = b.getChannelData(0);
    for (let i = 0; i < n; i++) a[i] = (Math.random() * 2 - 1) * (1 - i / n);
    const s = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain(); s.buffer = b; f.type = 'lowpass'; f.frequency.value = freq; g.gain.value = v; s.connect(f); f.connect(g); g.connect(out); s.start();
  }
  const S = {
    tick: (v) => { const p = 1500 + Math.random() * 900; tone(p, p * 0.7, 0.05, 'sine', 0.35 * v); tone(p * 2.7, p * 2, 0.025, 'triangle', 0.18 * v); }, // 유리구슬 '딱'
    hit: () => tone(320, 120, 0.08, 'square', 0.16), crit: () => { tone(700, 160, 0.14, 'square', 0.22); noise(0.08, 0.3, 3000); },
    fling: () => { tone(220, 900, 0.16, 'triangle', 0.5); noise(0.1, 0.25, 1800); }, aim: () => tone(420, 500, 0.05, 'sine', 0.2), no: () => tone(200, 140, 0.14, 'square', 0.15),
    coin: () => { tone(1200, 1200, 0.06, 'sine', 0.22); tone(1800, 1800, 0.12, 'sine', 0.22, 0.05); }, boom: () => { noise(0.35, 0.8, 900); tone(140, 40, 0.3, 'sine', 0.7); },
    bolt: () => { noise(0.14, 0.5, 6000); tone(1600, 200, 0.12, 'sawtooth', 0.16); }, hap: () => { [660, 880, 1320].forEach((f, i) => tone(f, f, 0.14, 'triangle', 0.24, i * 0.05)); },
    law: () => { tone(520, 1040, 0.18, 'triangle', 0.3); }, ko: () => tone(500, 60, 0.35, 'sawtooth', 0.24), pop: () => tone(300, 700, 0.09, 'sine', 0.35),
    win: () => [523, 659, 784, 1047].forEach((f, i) => tone(f, f, 0.24, 'triangle', 0.34, i * 0.1)), lose: () => [392, 330, 262].forEach((f, i) => tone(f, f * 0.97, 0.32, 'triangle', 0.34, i * 0.18)), ui: () => tone(700, 900, 0.05, 'sine', 0.22),
  };
  A.play = function (id, v) {
    if (A.muted || !ctx || ctx.state !== 'running') return;
    const n = ctx.currentTime; if (n - (last[id] || -1) < 0.045) return; last[id] = n;
    try { S[id](v === undefined ? 1 : v); } catch (e) { /* 소리는 없어도 된다 */ }
  };
})(globalThis.GUSEUL = globalThis.GUSEUL || {});
