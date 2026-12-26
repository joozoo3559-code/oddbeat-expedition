// 그림. 전부 캔버스 도형으로 그린다. 얼굴 = 성향, 모자 = 직업, 손 = 무기.
(function (G) {
  'use strict';
  const B = G.BAL, TAU = Math.PI * 2, INK = '#1b2036', D = (G.draw = {});
  const reduce = typeof matchMedia !== 'undefined' && matchMedia('(prefers-reduced-motion: reduce)').matches;

  D.sky = function (stage) {
    if (stage <= 4) return { court: '#3f83e6', deep: '#2f6bc6', line: '#f3f9ff', track: '#d8523b', trackDeep: '#b53d2a', name: '오후' };
    if (stage <= 7) return { court: '#8a63cf', deep: '#7149b3', line: '#fff0f3', track: '#d64a72', trackDeep: '#ae3158', name: '노을' };
    return { court: '#33489c', deep: '#25367d', line: '#dbe5ff', track: '#8a3560', trackDeep: '#692248', name: '밤' };
  };

  const shade = (hex, k) => { // k<0 어둡게, k>0 밝게
    const n = parseInt(hex.slice(1), 16), f = (c) => Math.round(k < 0 ? c * (1 + k) : c + (255 - c) * k);
    return `rgb(${f(n >> 16)},${f((n >> 8) & 255)},${f(n & 255)})`;
  };
  const circle = (c, x, y, r) => { c.beginPath(); c.arc(x, y, Math.max(0, r), 0, TAU); };
  const line = (c, ...p) => { c.beginPath(); c.moveTo(p[0], p[1]); for (let i = 2; i < p.length; i += 2) c.lineTo(p[i], p[i + 1]); };

  function ball(c, r, color, rim) {
    circle(c, 0, 0, r); c.fillStyle = color; c.fill();
    c.save(); c.clip();
    circle(c, r * 0.34, r * 0.4, r * 1.05); c.globalCompositeOperation = 'destination-over'; c.globalCompositeOperation = 'source-over';
    c.fillStyle = shade(color, -0.26); c.beginPath(); c.rect(-r, -r, 2 * r, 2 * r); c.arc(-r * 0.22, -r * 0.26, r * 1.06, 0, TAU, true); c.fill();
    c.fillStyle = shade(color, 0.2); c.beginPath(); c.ellipse(r * 0.3, r * 0.72, r * 0.42, r * 0.13, -0.45, 0, TAU); c.fill();
    c.restore();
    circle(c, 0, 0, r); c.lineWidth = Math.max(1.5, r * 0.1); c.strokeStyle = rim; c.stroke();
    c.fillStyle = 'rgba(255,255,255,.75)'; c.beginPath(); c.ellipse(-r * 0.45, -r * 0.55, r * 0.2, r * 0.11, -0.7, 0, TAU); c.fill();
  }

  // ── 성향별 얼굴 (r=1 좌표) ──
  function face(c, trait, s) {
    const ink = INK, look = s.look || 0, blink = s.blink;
    c.lineCap = c.lineJoin = 'round'; c.strokeStyle = ink; c.lineWidth = 0.1;
    const eye = (x, y, w, h, px, py) => {
      if (blink) { line(c, x - w, y, x + w, y); c.stroke(); return; }
      c.fillStyle = '#fff'; c.beginPath(); c.ellipse(x, y, w, h, 0, 0, TAU); c.fill(); c.lineWidth = 0.06; c.stroke();
      c.fillStyle = ink; circle(c, x + (px === undefined ? look * w * 0.4 : px), y + (py || 0), Math.min(w, h) * 0.52); c.fill();
      c.lineWidth = 0.1;
    };
    const dots = (y) => { c.fillStyle = ink; for (const x of [-0.3, 0.3]) { c.beginPath(); c.ellipse(x + look * 0.06, y, 0.1, blink ? 0.02 : 0.14, 0, 0, TAU); c.fill(); } };
    const mouth = (x, y, r, a, b, ac) => { c.beginPath(); c.arc(x, y, r, a, b, ac); c.stroke(); };
    if (s.sleep) {
      for (const x of [-0.32, 0.32]) mouth(x, -0.05, 0.15, 0.2, Math.PI - 0.2);
      circle(c, 0.05, 0.38, 0.1); c.fillStyle = ink; c.fill(); return;
    }
    if (s.flung) { // 튕겨질 때는 누구나 이 얼굴
      for (const k of [-1, 1]) { line(c, k * 0.46, -0.24, k * 0.2, -0.08, k * 0.46, 0.08); c.stroke(); }
      c.fillStyle = '#8d1f2f'; c.beginPath(); c.ellipse(0, 0.4, 0.22, 0.26, 0, 0, TAU); c.fill(); c.stroke(); return;
    }
    switch (trait) {
      case 'coward':
        eye(-0.31, -0.06, 0.25, 0.3); eye(0.31, -0.06, 0.25, 0.3);
        line(c, -0.56, -0.42, -0.26, -0.55); c.stroke(); line(c, 0.56, -0.42, 0.26, -0.55); c.stroke();
        line(c, -0.26, 0.46, -0.13, 0.38, 0, 0.47, 0.13, 0.38, 0.26, 0.46); c.stroke();
        c.fillStyle = '#a5ecff'; c.beginPath(); c.moveTo(0.74, -0.42); c.quadraticCurveTo(0.94, -0.08, 0.74, -0.06); c.quadraticCurveTo(0.56, -0.08, 0.74, -0.42); c.fill(); break;
      case 'greedy':
        for (const x of [-0.31, 0.31]) { circle(c, x, -0.06, 0.24); c.fillStyle = '#ffd23f'; c.fill(); c.lineWidth = 0.07; c.stroke(); if (blink) { line(c, x - 0.16, -0.06, x + 0.16, -0.06); } else line(c, x, -0.18, x, 0.06); c.lineWidth = 0.09; c.stroke(); }
        c.fillStyle = '#fff'; c.beginPath(); c.moveTo(-0.36, 0.3); c.lineTo(0.36, 0.3); c.quadraticCurveTo(0.24, 0.64, 0, 0.64); c.quadraticCurveTo(-0.24, 0.64, -0.36, 0.3); c.fill(); c.stroke(); line(c, 0, 0.32, 0, 0.62); c.lineWidth = 0.05; c.stroke(); break;
      case 'hothead':
        eye(-0.3, 0, 0.2, 0.19); eye(0.3, 0, 0.2, 0.19);
        c.lineWidth = 0.16; line(c, -0.58, -0.4, -0.12, -0.16); c.stroke(); line(c, 0.58, -0.4, 0.12, -0.16); c.stroke(); c.lineWidth = 0.08;
        c.fillStyle = '#fff'; c.beginPath(); c.rect(-0.3, 0.34, 0.6, 0.24); c.fill(); c.stroke(); line(c, -0.1, 0.34, -0.1, 0.58); c.stroke(); line(c, 0.1, 0.34, 0.1, 0.58); c.stroke(); break;
      case 'showoff':
        c.fillStyle = ink; c.beginPath(); c.moveTo(-0.72, -0.26); c.lineTo(0.72, -0.26); c.lineTo(0.6, 0.12); c.quadraticCurveTo(0.34, 0.24, 0.1, 0.02); c.lineTo(-0.1, 0.02); c.quadraticCurveTo(-0.34, 0.24, -0.6, 0.12); c.closePath(); c.fill();
        c.strokeStyle = '#9fd4ff'; c.lineWidth = 0.07; line(c, -0.5, -0.13, -0.3, -0.13); c.stroke(); line(c, 0.22, -0.13, 0.42, -0.13); c.stroke();
        c.strokeStyle = ink; c.lineWidth = 0.1; c.beginPath(); c.moveTo(-0.12, 0.46); c.quadraticCurveTo(0.2, 0.56, 0.36, 0.32); c.stroke(); break;
      case 'sleepy':
        for (const x of [-0.31, 0.31]) { eye(x, 0, 0.21, 0.2, 0, 0.06); c.fillStyle = s.lid || '#0003'; c.save(); c.beginPath(); c.rect(x - 0.3, -0.3, 0.6, 0.29); c.clip(); circle(c, x, 0, 0.23); c.fill(); c.restore(); line(c, x - 0.22, -0.02, x + 0.22, -0.02); c.stroke(); }
        line(c, -0.14, 0.44, 0.16, 0.44); c.stroke(); break;
      case 'loyal':
        dots(-0.04); c.lineWidth = 0.13; line(c, -0.46, -0.36, -0.16, -0.28); c.stroke(); line(c, 0.46, -0.36, 0.16, -0.28); c.stroke(); c.lineWidth = 0.1;
        c.save(); c.translate(0, 0.14); c.rotate(-0.15); c.fillStyle = '#ffe3c2'; c.beginPath(); c.rect(-0.2, -0.07, 0.4, 0.14); c.fill(); c.lineWidth = 0.05; c.stroke(); c.restore(); c.lineWidth = 0.1;
        mouth(0, 0.26, 0.26, 0.35, Math.PI - 0.35); break;
      case 'prank':
        eye(-0.3, -0.08, 0.22, 0.25); line(c, 0.16, -0.18, 0.4, -0.06, 0.16, 0.06); c.stroke();
        c.fillStyle = '#ff7d95'; c.beginPath(); c.moveTo(0.02, 0.36); c.lineTo(0.02, 0.6); c.arc(0.14, 0.6, 0.12, Math.PI, 0, true); c.lineTo(0.26, 0.36); c.fill(); c.lineWidth = 0.06; c.stroke(); c.lineWidth = 0.1;
        c.beginPath(); c.moveTo(-0.34, 0.26); c.quadraticCurveTo(0, 0.5, 0.36, 0.26); c.stroke(); break;
      case 'neat':
        for (const x of [-0.32, 0.32]) mouth(x, 0.04, 0.17, Math.PI + 0.25, -0.25);
        c.fillStyle = '#fff'; c.beginPath(); c.moveTo(-0.44, 0.2); c.lineTo(0.44, 0.2); c.lineTo(0.36, 0.62); c.quadraticCurveTo(0, 0.78, -0.36, 0.62); c.closePath(); c.fill(); c.lineWidth = 0.06; c.stroke();
        line(c, -0.26, 0.36, 0.26, 0.36); c.stroke(); line(c, -0.24, 0.5, 0.24, 0.5); c.stroke(); break;
      case 'rebel':
        eye(-0.3, -0.05, 0.21, 0.2, -0.1); eye(0.3, -0.05, 0.21, 0.2, -0.1);
        c.lineWidth = 0.12; line(c, -0.52, -0.3, -0.1, -0.3); c.stroke(); line(c, 0.52, -0.42, 0.14, -0.3); c.stroke(); c.lineWidth = 0.1;
        mouth(0.02, 0.62, 0.24, Math.PI + 0.45, -0.45); break;
      default: // star
        for (const x of [-0.31, 0.31]) { c.fillStyle = '#ffe14d'; c.beginPath(); for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + i * Math.PI / 5, q = i % 2 ? 0.12 : 0.28; c.lineTo(x + Math.cos(a) * q, -0.08 + Math.sin(a) * q * (blink ? 0.3 : 1)); } c.closePath(); c.fill(); c.lineWidth = 0.06; c.stroke(); }
        c.fillStyle = '#8d1f2f'; c.beginPath(); c.moveTo(-0.34, 0.24); c.quadraticCurveTo(0, 0.32, 0.34, 0.24); c.quadraticCurveTo(0.26, 0.66, 0, 0.66); c.quadraticCurveTo(-0.26, 0.66, -0.34, 0.24); c.fill(); c.lineWidth = 0.08; c.stroke();
    }
  }

  function hat(c, job) {
    c.lineWidth = 0.08; c.strokeStyle = INK; c.lineJoin = 'round';
    if (job === 'warrior') {
      c.fillStyle = '#c9d3de'; c.beginPath(); c.moveTo(-0.86, -0.5); c.quadraticCurveTo(-0.7, -1.3, 0, -1.3); c.quadraticCurveTo(0.7, -1.3, 0.86, -0.5); c.quadraticCurveTo(0, -0.78, -0.86, -0.5); c.fill(); c.stroke();
      c.fillStyle = '#ffd23f'; c.beginPath(); c.moveTo(-0.1, -1.28); c.quadraticCurveTo(-0.5, -1.75, 0.35, -1.62); c.quadraticCurveTo(0.1, -1.5, 0.12, -1.28); c.fill(); c.stroke();
    } else if (job === 'archer') {
      c.fillStyle = '#2f7d39'; c.beginPath(); c.moveTo(-0.95, -0.52); c.quadraticCurveTo(0, -0.86, 0.9, -0.5); c.lineTo(0.35, -1.12); c.quadraticCurveTo(-0.25, -1.42, -0.95, -0.52); c.fill(); c.stroke();
      c.strokeStyle = '#e5533d'; c.lineWidth = 0.13; c.beginPath(); c.moveTo(0.1, -1.02); c.quadraticCurveTo(0.5, -1.45, 0.95, -1.4); c.stroke();
    } else if (job === 'mage') {
      c.fillStyle = '#4a2fa8'; c.beginPath(); c.moveTo(-0.66, -0.72); c.quadraticCurveTo(-0.1, -1.35, 0.28, -1.9); c.quadraticCurveTo(0.3, -1.2, 0.68, -0.7); c.fill(); c.stroke();
      c.beginPath(); c.ellipse(0, -0.68, 0.98, 0.2, 0, 0, TAU); c.fill(); c.stroke();
      c.fillStyle = '#ffe14d'; circle(c, 0.08, -1.12, 0.12); c.fill();
    } else if (job === 'rogue') {
      c.fillStyle = '#20293a'; c.beginPath(); c.moveTo(-0.92, -0.38); c.quadraticCurveTo(-0.7, -1.12, 0, -1.12); c.quadraticCurveTo(0.7, -1.12, 0.92, -0.38); c.quadraticCurveTo(0, -0.66, -0.92, -0.38); c.fill(); c.stroke();
      c.fillStyle = '#e5533d'; c.beginPath(); c.moveTo(0.84, -0.62); c.lineTo(1.4, -0.92); c.lineTo(1.2, -0.56); c.lineTo(1.42, -0.3); c.closePath(); c.fill(); c.stroke();
    } else {
      c.strokeStyle = INK; c.lineWidth = 0.24; c.beginPath(); c.ellipse(0, -1.25, 0.52, 0.16, 0, 0, TAU); c.stroke();
      c.strokeStyle = '#fff3a6'; c.lineWidth = 0.13; c.stroke();
    }
  }

  // 무기: 오른쪽(+x)을 향한다. L = 길이
  D.weapon = function (c, id, L) {
    c.save(); c.scale(L, L); c.lineWidth = 0.07; c.strokeStyle = INK; c.lineJoin = c.lineCap = 'round';
    if (id === 'sword') {
      c.fillStyle = '#eef4fa'; c.beginPath(); c.moveTo(0.24, -0.11); c.lineTo(0.85, -0.11); c.lineTo(1.02, 0); c.lineTo(0.85, 0.11); c.lineTo(0.24, 0.11); c.closePath(); c.fill(); c.stroke();
      c.fillStyle = '#ffd23f'; c.beginPath(); c.rect(0.15, -0.23, 0.1, 0.46); c.fill(); c.stroke(); c.fillStyle = '#7b4a2a'; c.beginPath(); c.rect(-0.06, -0.07, 0.21, 0.14); c.fill(); c.stroke();
    } else if (id === 'bow') {
      c.lineWidth = 0.2; c.beginPath(); c.arc(0.05, 0, 0.5, -1.2, 1.2); c.stroke(); c.strokeStyle = '#c98343'; c.lineWidth = 0.11; c.stroke();
      c.strokeStyle = '#fff'; c.lineWidth = 0.04; line(c, 0.23, -0.47, 0.1, 0, 0.23, 0.47); c.stroke();
      c.strokeStyle = INK; c.lineWidth = 0.06; line(c, 0.1, 0, 0.8, 0); c.stroke(); line(c, 0.66, -0.12, 0.82, 0, 0.66, 0.12); c.stroke();
    } else if (id === 'staff') {
      c.lineWidth = 0.2; line(c, -0.1, 0, 0.7, 0); c.stroke(); c.strokeStyle = '#a9713f'; c.lineWidth = 0.1; c.stroke();
      c.strokeStyle = INK; c.lineWidth = 0.07; circle(c, 0.84, 0, 0.2); c.fillStyle = '#7ff0e4'; c.fill(); c.stroke(); c.fillStyle = '#fff'; circle(c, 0.78, -0.07, 0.05); c.fill();
    } else if (id === 'hammer') {
      c.lineWidth = 0.2; line(c, -0.1, 0, 0.62, 0); c.stroke(); c.strokeStyle = '#a9713f'; c.lineWidth = 0.1; c.stroke();
      c.strokeStyle = INK; c.lineWidth = 0.07; c.fillStyle = '#9aa6b5'; c.beginPath(); c.rect(0.58, -0.36, 0.34, 0.72); c.fill(); c.stroke(); c.fillStyle = '#c9d3de'; c.beginPath(); c.rect(0.58, -0.36, 0.34, 0.16); c.fill(); c.stroke();
    } else {
      c.fillStyle = '#e8b23a'; c.beginPath(); c.moveTo(0.3, -0.5); c.quadraticCurveTo(0.72, -0.42, 0.72, 0); c.quadraticCurveTo(0.72, 0.42, 0.3, 0.5); c.quadraticCurveTo(0.46, 0, 0.3, -0.5); c.fill(); c.stroke();
      c.fillStyle = '#fff'; circle(c, 0.56, 0, 0.09); c.fill(); c.stroke();
    }
    c.restore();
  };

  D.hero = function (c, h, r, s) {
    const J = G.JOBS[h.job];
    c.save();
    ball(c, r, s.hot ? '#ff4b2e' : J.color, '#fff');
    c.scale(r, r); face(c, h.trait, Object.assign({ lid: J.color }, s)); hat(c, h.job);
    c.restore();
  };

  D.enemy = function (c, kind, r, s) {
    const E = G.ENEMIES[kind], col = s.frozen ? '#a9e6ff' : E.color;
    c.save();
    if (kind === 'bat') { c.fillStyle = shade(col, -0.35); c.strokeStyle = INK; c.lineWidth = 2; const f = Math.sin(s.t * 16) * 0.25; for (const k of [-1, 1]) { c.beginPath(); c.moveTo(k * r * 0.7, -r * 0.2); c.lineTo(k * r * 1.75, -r * (0.75 + f)); c.lineTo(k * r * 1.5, 0); c.lineTo(k * r * 1.75, r * 0.3); c.lineTo(k * r * 0.7, r * 0.4); c.closePath(); c.fill(); c.stroke(); } }
    if (kind === 'king' || kind === 'jelly' || kind === 'slime') { const q = 1 + Math.sin(s.t * 5 + r) * 0.035; c.scale(q, 2 - q); }
    ball(c, r, col, INK);
    c.scale(r, r); c.lineCap = c.lineJoin = 'round'; c.strokeStyle = INK; c.fillStyle = INK; c.lineWidth = 0.1;
    const eyes = (y, w) => { for (const x of [-0.3, 0.3]) { c.fillStyle = '#fff'; circle(c, x, y, w); c.fill(); c.lineWidth = 0.05; c.stroke(); c.fillStyle = INK; circle(c, x + (s.look || 0) * w * 0.4, y + w * 0.2, w * 0.5); c.fill(); } c.lineWidth = 0.1; };
    const angry = (y) => { c.lineWidth = 0.12; line(c, -0.54, y - 0.14, -0.14, y + 0.04); c.stroke(); line(c, 0.54, y - 0.14, 0.14, y + 0.04); c.stroke(); c.lineWidth = 0.1; };
    if (kind === 'imp') { eyes(-0.02, 0.19); angry(-0.24); line(c, -0.2, 0.44, 0.2, 0.44); c.stroke(); c.fillStyle = '#e5533d'; for (const k of [-1, 1]) { c.beginPath(); c.moveTo(k * 0.35, -0.86); c.lineTo(k * 0.75, -1.35); c.lineTo(k * 0.75, -0.62); c.closePath(); c.fill(); c.stroke(); } }
    else if (kind === 'rock') { eyes(-0.05, 0.16); c.lineWidth = 0.17; line(c, -0.6, -0.28, 0.6, -0.28); c.stroke(); c.lineWidth = 0.08; line(c, 0.5, 0.3, 0.3, 0.5, 0.42, 0.7); c.stroke(); line(c, -0.24, 0.38, 0.16, 0.38); c.stroke(); }
    else if (kind === 'bomber') { eyes(0, 0.2); angry(-0.22); c.strokeStyle = '#c98343'; c.lineWidth = 0.16; c.beginPath(); c.moveTo(0.2, -0.95); c.quadraticCurveTo(0.35, -1.5, 0.8, -1.35); c.stroke(); c.fillStyle = Math.sin(s.t * 20) > 0 ? '#ffd23f' : '#ff6a3d'; circle(c, 0.85, -1.35, 0.2); c.fill(); }
    else if (kind === 'shroom') { c.fillStyle = '#fff'; for (const [x, y, q] of [[-0.45, -0.55, 0.17], [0.1, -0.72, 0.2], [0.58, -0.38, 0.14]]) { circle(c, x, y, q); c.fill(); } eyes(0.08, 0.15); c.strokeStyle = '#fff'; c.lineWidth = 0.13; line(c, 0, 0.4, 0, 0.72); c.stroke(); line(c, -0.16, 0.56, 0.16, 0.56); c.stroke(); }
    else if (kind === 'king') { eyes(-0.04, 0.2); angry(-0.28); c.fillStyle = '#8d1f2f'; c.beginPath(); c.ellipse(0, 0.42, 0.34, s.tele ? 0.26 : 0.13, 0, 0, TAU); c.fill(); c.stroke(); c.fillStyle = '#ffd23f'; c.beginPath(); c.moveTo(-0.5, -0.8); c.lineTo(-0.58, -1.35); c.lineTo(-0.25, -1.05); c.lineTo(0, -1.45); c.lineTo(0.25, -1.05); c.lineTo(0.58, -1.35); c.lineTo(0.5, -0.8); c.closePath(); c.fill(); c.lineWidth = 0.06; c.stroke(); }
    else if (kind === 'whim') {
      const k = Math.floor(s.t / 1.6) % 2; eyes(-0.05, 0.21); c.lineWidth = 0.12;
      if (k) angry(-0.3); else { line(c, -0.54, -0.3, -0.16, -0.42); c.stroke(); line(c, 0.54, -0.3, 0.16, -0.42); c.stroke(); }
      c.beginPath(); c.arc(0, k ? 0.62 : 0.26, 0.28, k ? Math.PI + 0.3 : 0.3, k ? -0.3 : Math.PI - 0.3); c.stroke();
      const cs = ['#ffd23f', '#5cb84a', '#3f83e6']; for (let i = 0; i < 3; i++) { const x = (i - 1) * 0.55; c.fillStyle = cs[i]; c.beginPath(); c.moveTo(x * 0.7 - 0.24, -0.86); c.quadraticCurveTo(x * 1.2, -1.6, x * 2 + 0.05, -1.35); c.quadraticCurveTo(x * 1.1 + 0.3, -1.2, x * 0.7 + 0.24, -0.86); c.closePath(); c.fill(); c.lineWidth = 0.05; c.stroke(); circle(c, x * 2 + 0.05, -1.35, 0.11); c.fillStyle = '#fff'; c.fill(); c.stroke(); }
    } else { eyes(-0.05, kind === 'bat' ? 0.25 : 0.18); c.beginPath(); c.arc(0, 0.25, 0.2, 0.3, Math.PI - 0.3); c.stroke(); if (kind === 'jelly') { c.fillStyle = 'rgba(255,255,255,.45)'; circle(c, 0.5, 0.45, 0.13); c.fill(); circle(c, -0.55, 0.5, 0.09); c.fill(); } }
    c.restore();
  };

  // ── 운동장 바닥 ──
  D.ground = function (c, stage, world) {
    const S = D.sky(stage), W = B.W, H = B.H;
    c.fillStyle = S.court; c.fillRect(0, 0, W, H);
    const box = { rng: 7 + stage }; const rnd = () => G.nextRand(box);
    c.fillStyle = S.deep; for (let i = 0; i < 260; i++) { c.globalAlpha = 0.15 + rnd() * 0.25; c.fillRect(rnd() * W, rnd() * H, 2 + rnd() * 3, 2); }
    c.globalAlpha = 0.8; c.strokeStyle = S.line; c.lineWidth = 5;
    c.strokeRect(22, 22, W - 44, H - 44); line(c, 22, H / 2, W - 22, H / 2); c.stroke(); circle(c, W / 2, H / 2, 80); c.stroke();
    c.strokeRect(W / 2 - 95, 22, 190, 96); c.strokeRect(W / 2 - 95, H - 118, 190, 96);
    c.lineWidth = 3; c.globalAlpha = 0.5; c.font = '26px Jua, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillStyle = S.line;
    for (let i = 0; i < 4; i++) { c.strokeRect(44, 352 + i * 40, 40, 40); c.fillText(i + 1, 64, 373 + i * 40); } // 사방치기
    c.globalAlpha = 1;
    if (world === 'ice') { c.fillStyle = 'rgba(214,243,255,.55)'; c.fillRect(0, 0, W, H); c.strokeStyle = 'rgba(255,255,255,.9)'; c.lineWidth = 3; for (let i = 0; i < 16; i++) { const x = rnd() * W, y = rnd() * H, q = 30 + rnd() * 70; line(c, x, y, x + q, y - q * 0.6); c.stroke(); } }
    if (world === 'drain') { for (let i = 5; i > 0; i--) { c.fillStyle = `rgba(16,20,48,${0.12 + (5 - i) * 0.06})`; circle(c, W / 2, H / 2, i * 34); c.fill(); } }
    if (world === 'glass') { c.fillStyle = 'rgba(255,60,90,.2)'; c.fillRect(0, 0, W, H); }
    if (world === 'gold') { c.fillStyle = 'rgba(255,210,63,.18)'; c.fillRect(0, 0, W, H); }
  };
  const gcache = {};
  function groundImg(stage, world) {
    const k = D.sky(stage).name + world;
    if (!gcache[k]) { const e = document.createElement('canvas'); e.width = B.W; e.height = B.H; D.ground(e.getContext('2d'), stage, world); gcache[k] = e; }
    return gcache[k];
  }
  D.resetCache = () => { for (const k in gcache) delete gcache[k]; };
  D.coin = function (c, x, y, r, t) {
    const w = Math.abs(Math.cos(t * 3 + x)) * 0.75 + 0.25;
    c.fillStyle = '#ffd23f'; c.strokeStyle = INK; c.lineWidth = 2; c.beginPath(); c.ellipse(x, y, r * w, r, 0, 0, TAU); c.fill(); c.stroke();
    c.fillStyle = '#fff3a6'; c.beginPath(); c.ellipse(x - r * w * 0.2, y - r * 0.2, r * w * 0.3, r * 0.4, 0, 0, TAU); c.fill();
  };
  D.pin = function (c, p, k) {
    c.fillStyle = 'rgba(10,15,40,.25)'; circle(c, p.x + 4, p.y + 7, p.r); c.fill();
    c.fillStyle = k ? '#fff' : '#ff8b3d'; circle(c, p.x, p.y, p.r * (k ? 1.12 : 1)); c.fill(); c.lineWidth = 4; c.strokeStyle = INK; c.stroke();
    c.strokeStyle = '#fff'; c.lineWidth = 5; circle(c, p.x, p.y, p.r * 0.55); c.stroke();
  };

  // ── 전투 장면 전체 ──
  D.scene = function (c, sim, fx, o) {
    const t = o.t, ex = o.lead || 0, bx = sim.box, W = B.W, H = B.H;
    c.save();
    if (fx.shake > 0 && !reduce) c.translate((Math.random() - 0.5) * fx.shake, (Math.random() - 0.5) * fx.shake);
    c.drawImage(groundImg(sim.stage, sim.world), 0, 0);
    if (sim.world === 'tilt') {
      c.save(); c.translate(W / 2, H / 2); c.rotate(sim.tiltDir * Math.PI / 2); c.strokeStyle = 'rgba(255,255,255,.4)'; c.lineWidth = 16; c.lineCap = c.lineJoin = 'round';
      const m = (t * 60) % 90; for (let i = -2; i < 3; i++) { line(c, i * 90 + m - 24, -44, i * 90 + m + 20, 0, i * 90 + m - 24, 44); c.stroke(); } c.restore();
    }
    if (sim.world === 'drain') { c.save(); c.translate(W / 2, H / 2); c.rotate(-t * 1.6); c.strokeStyle = 'rgba(255,255,255,.35)'; c.lineWidth = 5; c.lineCap = 'round'; for (let i = 0; i < 4; i++) { c.rotate(TAU / 4); c.beginPath(); for (let q = 0; q < 12; q++) c.lineTo(Math.cos(q * 0.2) * (30 + q * 12), Math.sin(q * 0.2) * (30 + q * 12)); c.stroke(); } c.restore(); }
    for (const z of sim.zones) {
      if (z.kind === 'cloud') { c.fillStyle = `rgba(120,215,70,${0.32 * Math.min(1, z.t)})`; for (let i = 0; i < 5; i++) { const a = i * 1.26 + t * 0.4; circle(c, z.x + Math.cos(a) * z.r * 0.42, z.y + Math.sin(a) * z.r * 0.42, z.r * 0.56); c.fill(); } }
      else { const red = z.kind === 'boom'; c.strokeStyle = red ? '#ff4b2e' : '#ffd23f'; c.lineWidth = 4; circle(c, z.x, z.y, z.r); c.stroke(); c.globalAlpha = 0.25; c.fillStyle = c.strokeStyle; circle(c, z.x, z.y, z.r * (1 - Math.max(0, z.t) / 0.7)); c.fill(); c.globalAlpha = 1;
        if (!red) { const k = z.t / 0.7, x = z.x + k * 200, y = z.y - k * 460; c.fillStyle = '#ff8b3d'; circle(c, x + 12, y - 26, 16); c.fill(); c.fillStyle = '#8a4b3a'; circle(c, x, y, 24); c.fill(); c.lineWidth = 3; c.strokeStyle = INK; c.stroke(); } }
    }
    for (const p of sim.pins) D.pin(c, p, sim.t - p.t < 0.12);
    for (const k of sim.coins) D.coin(c, k.x, k.y, 10, t);
    // 그림자
    c.fillStyle = 'rgba(12,16,46,.28)';
    for (const u of sim.units) if (!u.dead) { c.beginPath(); c.ellipse(u.x + u.vx * ex + 5, u.y + u.vy * ex + u.r * 0.35 + 6, u.r, u.r * 0.86, 0, 0, TAU); c.fill(); }
    for (const u of sim.units) if (!u.dead && u.team === 0 && u.weapon.aura) { c.strokeStyle = 'rgba(255,243,166,.55)'; c.lineWidth = 3; c.setLineDash([10, 10]); c.lineDashOffset = -t * 20; circle(c, u.x, u.y, u.weapon.aura); c.stroke(); c.setLineDash([]); }
    for (const u of sim.units) if (!u.dead && u.trait === 'loyal' && u.wardId) { const w = sim.get(u.wardId); if (w && !w.dead) { c.strokeStyle = 'rgba(255,255,255,.4)'; c.lineWidth = 3; c.setLineDash([4, 9]); line(c, u.x, u.y, w.x, w.y); c.stroke(); c.setLineDash([]); } }
    for (const b of sim.bombs) { c.save(); c.translate(b.x, b.y); const hot = b.t < 1 && Math.sin(t * 30) > 0; ball(c, b.r, hot ? '#ff4b2e' : '#2b2f3f', '#fff'); c.fillStyle = '#fff'; c.font = '20px Jua, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillText(Math.max(1, Math.ceil(b.t)), 0, 1); c.restore(); }
    for (const u of sim.units) {
      if (u.dead) continue;
      const x = u.x + u.vx * ex, y = u.y + u.vy * ex, v = Math.hypot(u.vx, u.vy);
      if (u.team === 0 && u.flungT > 0 && v > 260) { c.save(); const n = 5; for (let i = n; i > 0; i--) { c.globalAlpha = 0.09 * (n - i + 1); c.fillStyle = '#fff'; circle(c, x - u.vx * 0.014 * i, y - u.vy * 0.014 * i, u.r * (1 - i * 0.09)); c.fill(); } c.restore(); }
      c.save(); c.translate(x, y);
      if (u.team === 0) drawHero(c, u, t); else {
        if (u.tele > 0) { c.save(); c.rotate(u.teleA); c.fillStyle = 'rgba(255,75,46,.4)'; c.fillRect(0, -u.r * 0.8, 700, u.r * 1.6); c.restore(); }
        D.enemy(c, u.kind, u.r, { t: t + u.id, look: Math.cos(u.face), frozen: u.freezeT > 0, tele: u.tele > 0 });
        if (u.burnT > 0) flame(c, u.r, t);
        if (u.stunT > 0) stars(c, u.r, t);
      }
      c.restore();
      if (u.team === 1 && u.hp < u.maxHp || u.team === 0) bar(c, u, x, y);
    }
    for (const p of sim.shots) drawShot(c, p);
    drawFx(c, fx);
    if (bx.x0 > 0) { c.fillStyle = 'rgba(16,20,48,.72)'; c.beginPath(); c.rect(0, 0, W, H); c.rect(bx.x1, bx.y0, bx.x0 - bx.x1, bx.y1 - bx.y0); c.fill('evenodd'); c.strokeStyle = '#ffd23f'; c.lineWidth = 5; c.strokeRect(bx.x0, bx.y0, bx.x1 - bx.x0, bx.y1 - bx.y0); }
    if (o.aim) drawAim(c, sim, o.aim);
    c.restore();
  };

  function drawHero(c, u, t) {
    const w = u.weapon, held = w.kind !== 'orbit';
    if (u.powerT > 0 || u.prank || u.flickT > 0 || u.giantT > 0 || u.boomNext || u.critN > 0) { c.strokeStyle = u.boomNext ? '#ff8b3d' : u.critN > 0 ? '#ff4b7d' : '#ffe14d'; c.lineWidth = 4; c.setLineDash([9, 7]); c.lineDashOffset = -t * 60; circle(c, 0, 0, u.r + 6); c.stroke(); c.setLineDash([]); }
    if (!held && !u.sleep) for (let b = 0; b < w.blades; b++) { c.save(); c.rotate(u.spin + (b / w.blades) * TAU); c.translate(u.r + w.gap, 0); D.weapon(c, 'sword', w.len * (u.r / 24)); c.restore(); }
    if (held && !u.out) { c.save(); c.rotate(u.face); c.translate(u.r * 0.72, 0); if (w.kind === 'slam') c.rotate(u.atkCd > w.cd - 0.18 ? 0.9 : -0.35); D.weapon(c, w.id, 30 * (u.r / 23)); c.restore(); }
    D.hero(c, u, u.r, { sleep: u.sleep, flung: u.flungT > 0.25, look: Math.cos(u.face), blink: (t * 0.7 + u.id * 0.37) % 3 < 0.1, hot: u.trait === 'hothead' && u.rageT > 0 });
    if (u.shield > 0) { c.strokeStyle = 'rgba(160,235,255,.95)'; c.fillStyle = 'rgba(160,235,255,.18)'; c.lineWidth = 3; circle(c, 0, 0, u.r + 4); c.fill(); c.stroke(); }
    if (u.sleep) { c.fillStyle = '#fff'; c.strokeStyle = INK; c.lineWidth = 4; c.font = '20px Jua, sans-serif'; const k = (t * 0.8) % 1; c.globalAlpha = 1 - k; c.strokeText('Z', u.r * 0.7 + k * 10, -u.r - k * 22); c.fillText('Z', u.r * 0.7 + k * 10, -u.r - k * 22); c.globalAlpha = 1; }
  }
  function flame(c, r, t) { c.fillStyle = '#ff8b3d'; for (let i = 0; i < 3; i++) { const x = (i - 1) * r * 0.6, h = r * (0.5 + 0.2 * Math.sin(t * 18 + i * 2)); c.beginPath(); c.moveTo(x - r * 0.2, -r * 0.6); c.quadraticCurveTo(x, -r * 0.7 - h * 1.4, x + r * 0.2, -r * 0.6); c.fill(); } }
  function stars(c, r, t) { c.fillStyle = '#ffe14d'; for (let i = 0; i < 3; i++) { const a = t * 6 + i * 2.1; circle(c, Math.cos(a) * r, -r - 4 + Math.sin(a) * 5, 4); c.fill(); } }
  function bar(c, u, x, y) {
    const w = u.boss ? 120 : Math.max(38, u.r * 1.9), h = u.boss ? 10 : 7, yy = y + u.r + 9;
    c.fillStyle = INK; c.beginPath(); c.roundRect(x - w / 2 - 2, yy - 2, w + 4, h + 4, 5); c.fill();
    const k = Math.max(0, u.hp / u.maxHp); if (k <= 0) return;
    c.fillStyle = u.team ? '#ff6a5a' : k > 0.5 ? '#7be495' : k > 0.25 ? '#ffd23f' : '#ff6a5a'; c.beginPath(); c.roundRect(x - w / 2, yy, w * k, h, 3); c.fill();
    if (u.shield > 0) { c.fillStyle = '#a0ebff'; c.fillRect(x - w / 2, yy, Math.min(w, w * u.shield / u.maxHp), 3); }
  }
  function drawShot(c, p) {
    c.save(); c.translate(p.x, p.y);
    if (p.healing) { c.fillStyle = '#7be495'; c.strokeStyle = INK; c.lineWidth = 2; circle(c, 0, 0, 8); c.fill(); c.stroke(); c.strokeStyle = '#fff'; c.lineWidth = 3; line(c, -4, 0, 4, 0); c.stroke(); line(c, 0, -4, 0, 4); c.stroke(); }
    else if (p.team === 1) { c.fillStyle = '#ff4b2e'; c.strokeStyle = '#fff'; c.lineWidth = 2.5; circle(c, 0, 0, p.size + 1); c.fill(); c.stroke(); }
    else if (p.kind === 'throw') { c.rotate(p.spin); c.translate(p.wid === 'shield' ? -14 : -15, 0); D.weapon(c, p.wid, 30); }
    else if (p.kind === 'orb') { c.fillStyle = 'rgba(127,240,228,.4)'; circle(c, 0, 0, 15); c.fill(); c.fillStyle = '#7ff0e4'; circle(c, 0, 0, 9); c.fill(); c.lineWidth = 2; c.strokeStyle = INK; c.stroke(); }
    else {
      c.rotate(Math.atan2(p.vy, p.vx)); const L = p.ray ? 60 : p.size > 8 ? 34 : 20;
      c.lineCap = 'round'; c.strokeStyle = INK; c.lineWidth = p.size > 8 ? 17 : 7; line(c, -L, 0, 0, 0); c.stroke(); c.strokeStyle = p.ray ? '#7ff0e4' : p.size > 8 ? '#b9783f' : '#fff'; c.lineWidth = p.size > 8 ? 12 : 3.5; c.stroke();
    }
    c.restore();
  }

  function drawFx(c, fx) {
    for (const f of fx.list) {
      const k = f.t / f.d; c.save(); c.globalAlpha = Math.max(0, 1 - k);
      if (f.type === 'ring') { c.strokeStyle = f.color; c.lineWidth = f.w * (1 - k) + 1; circle(c, f.x, f.y, f.r * (0.35 + 0.65 * Math.sqrt(k))); c.stroke(); if (f.fill) { c.globalAlpha *= 0.35; c.fillStyle = f.color; c.fill(); } }
      else if (f.type === 'bit') { c.fillStyle = f.color; circle(c, f.x + f.vx * f.t, f.y + f.vy * f.t + 200 * f.t * f.t, f.r * (1 - k)); c.fill(); }
      else if (f.type === 'bolt') { c.lineJoin = 'round'; for (const [w, col] of [[9, '#fff'], [4, '#ffe14d']]) { c.strokeStyle = col; c.lineWidth = w; c.beginPath(); f.p.forEach(([x, y]) => c.lineTo(x, y)); c.stroke(); } }
      else if (f.type === 'line') { c.strokeStyle = f.color; c.lineWidth = 4; line(c, f.x, f.y, f.x2, f.y2); c.stroke(); }
      c.restore();
    }
    c.textAlign = 'center'; c.textBaseline = 'middle'; c.lineJoin = 'round';
    for (const f of fx.list) {
      if (f.type !== 'num') continue;
      const k = f.t / f.d, s = f.size * (k < 0.12 ? 0.6 + k * 5 : 1.15 - Math.min(0.15, k * 0.3));
      c.globalAlpha = k > 0.6 ? 1 - (k - 0.6) / 0.4 : 1; c.font = `${s}px Jua, sans-serif`; c.lineWidth = Math.max(4, s * 0.22); c.strokeStyle = INK; c.fillStyle = f.color;
      const y = f.y - 34 * Math.sqrt(k); c.strokeText(f.text, f.x, y); c.fillText(f.text, f.x, y);
    }
    c.globalAlpha = 1;
    for (const b of fx.bubbles) {
      c.font = '19px Jua, sans-serif'; const w = c.measureText(b.text).width + 20, x = Math.max(w / 2 + 6, Math.min(B.W - w / 2 - 6, b.x)), y = Math.max(24, b.y - 50);
      c.fillStyle = '#fff'; c.strokeStyle = INK; c.lineWidth = 3; c.beginPath(); c.roundRect(x - w / 2, y - 17, w, 32, 12); c.fill(); c.stroke();
      c.beginPath(); c.moveTo(b.x - 6, y + 13.5); c.lineTo(b.x, y + 24); c.lineTo(b.x + 7, y + 13.5); c.fill(); c.stroke();
      c.fillStyle = INK; c.fillText(b.text, x, y);
    }
  }

  function drawAim(c, sim, a) {
    const u = sim.get(a.id); if (!u || u.dead) return;
    c.fillStyle = 'rgba(12,16,46,.35)'; c.fillRect(0, 0, B.W, B.H);
    c.save(); c.translate(u.x, u.y); D.hero(c, u, u.r * 1.08, { flung: false, look: 0 }); c.restore();
    if (a.len < 14) return;
    const k = a.power, col = k > 0.75 ? '#ff6a3d' : k > 0.4 ? '#ffd23f' : '#fff', sgn = u.trait === 'rebel' ? -1 : 1;
    c.strokeStyle = 'rgba(255,255,255,.85)'; c.lineWidth = 6; c.lineCap = 'round'; line(c, u.x, u.y, u.x - a.dx * Math.min(a.len, 120), u.y - a.dy * Math.min(a.len, 120)); c.stroke();
    circle(c, u.x - a.dx * Math.min(a.len, 120), u.y - a.dy * Math.min(a.len, 120), 9); c.fillStyle = '#fff'; c.fill();
    let x = u.x, y = u.y, dx = a.dx * sgn, dy = a.dy * sgn, left = 240 + k * 420, n = 0; const bx = sim.box;
    c.fillStyle = col;
    while (left > 0) { x += dx * 20; y += dy * 20; left -= 20; if (x < bx.x0 + u.r || x > bx.x1 - u.r) { dx *= -1; x += dx * 20; } if (y < bx.y0 + u.r || y > bx.y1 - u.r) { dy *= -1; y += dy * 20; } n++; if (n * 20 < u.r + 10) continue; circle(c, x, y, Math.max(3, 9 - n * 0.2)); c.fill(); }
    if (sgn < 0) { c.font = '22px Jua, sans-serif'; c.textAlign = 'center'; c.lineWidth = 5; c.strokeStyle = INK; c.strokeText('청개구리는 반대로!', u.x, u.y - u.r - 34); c.fillStyle = '#ffe14d'; c.fillText('청개구리는 반대로!', u.x, u.y - u.r - 34); }
  }

  // ── DOM 카드용 정지 그림 ──
  const pc = {};
  function img(key, w, h, fn) {
    if (!pc[key]) { const e = document.createElement('canvas'); e.width = w * 2; e.height = h * 2; const c = e.getContext('2d'); c.scale(2, 2); fn(c); pc[key] = e.toDataURL(); }
    return pc[key];
  }
  D.portrait = (h) => img(`h${h.job}${h.trait}${h.weapon}`, 120, 120, (c) => {
    c.translate(50, 72); c.fillStyle = 'rgba(12,16,46,.18)'; c.beginPath(); c.ellipse(0, 38, 32, 7, 0, 0, TAU); c.fill();
    c.save(); c.translate(27, 14); c.rotate(-0.65); D.weapon(c, h.weapon, 38); c.restore(); D.hero(c, h, 35, { look: 0.3 });
  });
  D.bust = (h) => img(`b${h.job}${h.trait}`, 64, 64, (c) => { c.translate(32, 39); D.hero(c, h, 20, { look: 0.2 }); });
  D.weaponImg = (id) => img(`w${id}`, 100, 100, (c) => { c.translate(24, 76); c.rotate(-Math.PI / 4); D.weapon(c, id, 76); });
  D.enemyImg = (k) => img(`e${k}`, 56, 56, (c) => { c.translate(28, 32); D.enemy(c, k, 16, { t: 1, look: 0 }); });
  D.mini = (world, enemies, stage) => img(`m${world}${enemies.join()}${stage}`, 320, 150, (c) => {
    c.save(); c.scale(320 / B.W, 320 / B.W); c.translate(0, -215);
    c.drawImage(groundImg(stage, world), 0, 0);
    c.restore();
    c.save(); c.translate(0, 0);
    if (world === 'pins') for (const [x, y] of [[60, 100], [160, 60], [262, 104]]) D.pin(c, { x, y, r: 13 }, 0);
    if (world === 'tilt') { c.strokeStyle = 'rgba(255,255,255,.6)'; c.lineWidth = 9; c.lineCap = c.lineJoin = 'round'; for (const x of [90, 160, 230]) { line(c, x - 12, 50, x + 12, 76, x - 12, 102); c.stroke(); } }
    if (world === 'drain') { for (let i = 4; i > 0; i--) { c.fillStyle = `rgba(16,20,48,${0.14 + (4 - i) * 0.1})`; c.beginPath(); c.ellipse(160, 84, i * 24, i * 13, 0, 0, TAU); c.fill(); } }
    if (world === 'bombs') for (const x of [40, 282]) { c.save(); c.translate(x, 112); ball(c, 13, '#2b2f3f', '#fff'); c.fillStyle = '#fff'; c.font = '14px Jua, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillText('3', 0, 1); c.restore(); }
    if (world === 'gold') for (let i = 0; i < 9; i++) D.coin(c, 24 + i * 34, 28 + ((i * 47) % 100), 8, i);
    if (world === 'shrink') { c.fillStyle = 'rgba(16,20,48,.72)'; c.beginPath(); c.rect(0, 0, 320, 150); c.rect(280, 22, -240, 106); c.fill('evenodd'); c.strokeStyle = '#ffd23f'; c.lineWidth = 3; c.strokeRect(40, 22, 240, 106); }
    if (world === 'fast') { c.strokeStyle = 'rgba(255,255,255,.65)'; c.lineWidth = 4; c.lineCap = 'round'; for (let i = 0; i < 7; i++) { line(c, 14 + ((i * 71) % 220), 18 + i * 19, 74 + ((i * 71) % 220), 18 + i * 19); c.stroke(); } }
    const n = enemies.length, boss = n && G.ENEMIES[enemies[0]].boss;
    enemies.slice(0, 13).forEach((k, i) => {
      const row = i % 2, x = boss ? (i ? 50 + (i - 1) * 220 : 160) : 160 + (i - (n - 1) / 2) * Math.min(38, 270 / n), y = boss && !i ? 86 : 70 + row * 34;
      const r = boss && !i ? 34 : Math.max(9, G.ENEMIES[k].r * 0.62);
      c.fillStyle = 'rgba(12,16,46,.28)'; c.beginPath(); c.ellipse(x + 2, y + r * 0.7, r, r * 0.6, 0, 0, TAU); c.fill();
      c.save(); c.translate(x, y); D.enemy(c, k, r, { t: i, look: 0 }); c.restore();
    });
    c.restore();
  });

  // 작은 아이콘(SVG)
  const P = {
    bolt: '<path d="M13 2 4 14h6l-1 8 10-13h-6z"/>', meteor: '<circle cx="9" cy="15" r="6"/><path d="M12 8l6-6M16 11l6-6" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"/>',
    shield: '<path d="M12 2l8 3v6c0 6-4 9-8 11-4-2-8-5-8-11V5z"/>', heal: '<path d="M9 3h6v6h6v6h-6v6H9v-6H3V9h6z"/>',
    freeze: '<path d="M12 2v20M3.5 7l17 10M20.5 7l-17 10" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round"/>', coins: '<circle cx="9" cy="9" r="6.5"/><circle cx="16" cy="16" r="5.5" opacity=".6"/>',
    dash: '<path d="M4 5l8 7-8 7zM12 5l8 7-8 7z"/>', giant: '<circle cx="12" cy="13" r="8.5"/><path d="M12 1l4 4H8z"/>',
    arrows: '<path d="M12 1l3 5h-2v4h4V8l5 4-5 4v-2h-4v4h2l-3 5-3-5h2v-4H7v2l-5-4 5-4v2h4V6H9z"/>', energy: '<circle cx="12" cy="12" r="9"/><path d="M12 7v10M7 12h10" stroke="#fff" stroke-width="2.6" stroke-linecap="round"/>',
    ally: '<circle cx="12" cy="13" r="9"/><circle cx="9" cy="12" r="1.6" fill="#fff"/><circle cx="15" cy="12" r="1.6" fill="#fff"/>', weapon: '<path d="M21 2v5L10 18l-4-4L17 3zM5 15l5 5-2 2-2-2-3 2-1-1 2-3-1-1z"/>',
    train: '<path d="M2 9h3V6h4v5h6V6h4v3h3v6h-3v3h-4v-5H9v5H5v-3H2z"/>', law: '<path d="M5 2h11l4 4v16H5zM8 9v2h8V9zm0 5v2h8v-2z" fill-rule="evenodd"/>', boss: '<path d="M2 7l5 4 5-8 5 8 5-4-2 13H4z"/>',
    hp: '<path d="M12 21C5 15 2 12 2 8a5 5 0 0110-2 5 5 0 0110 2c0 4-3 7-10 13z"/>', atk: '<path d="M21 2v5L10 18l-4-4L17 3zM5 15l5 5-2 2-2-2-3 2-1-1 2-3-1-1z"/>', talent: '<path d="M12 1l3.2 7 7.8.8-5.8 5.200 1.700 7.600L12 17.700 5.100 21.600l1.700-7.600L1 8.800 8.800 8z"/>', trait: '<path d="M4 9a8 8 0 0114-3l3-3v8h-8l3-3A5 5 0 007 10zM20 15a8 8 0 01-14 3l-3 3v-8h8l-3 3a5 5 0 009-2z"/>',
    pause: '<path d="M5 3h5v18H5zM14 3h5v18h-5z"/>', play: '<path d="M6 3l15 9-15 9z"/>', sound: '<path d="M3 9v6h4l6 5V4L7 9z"/><path d="M16 8a5 5 0 010 8M18.500 5a9 9 0 010 14" fill="none" stroke="currentColor" stroke-width="2.200" stroke-linecap="round"/>', mute: '<path d="M3 9v6h4l6 5V4L7 9z"/><path d="M16 9l6 6M22 9l-6 6" stroke="currentColor" stroke-width="2.400" stroke-linecap="round"/>',
  };
  D.icon = (id, cls) => `<svg class="ic ${cls || ''}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${P[id] || ''}</svg>`;
  D.fxColor = { bolt: '#d99a00', meteor: '#e0562a', shield: '#2b8fc4', heal: '#2f9e55', freeze: '#3a9fd0', coins: '#c98a00', dash: '#d8523b', giant: '#8a4fd0', arrows: '#4d5a78', energy: '#e08a00' };
  D.reduce = reduce;
})(globalThis.GUSEUL = globalThis.GUSEUL || {});
