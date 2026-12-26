// 게임 데이터: 숫자와 문구는 전부 여기에 모아 둔다.
(function (G) {
  'use strict';

  // 받침에 맞는 조사: josa('마늘', '을', '를')
  G.josa = function (w, a, b) {
    const c = w.charCodeAt(w.length - 1) - 0xac00, f = c >= 0 && c < 11172 ? c % 28 : 0;
    return w + (f && !(a === '으로' && f === 8) ? a : b);
  };

  G.BAL = {
    W: 540, H: 640, SLOTS: 4, STAGES: 10, LIVES: 3,
    energyMax: 3, energyStart: 2, energyRegen: 0.2,   // 초당 튕기기 기운
    flingMin: 560, flingMax: 1080, flingTime: 1.1, flingBody: 1.8,
    solo: { atk: 0.2, hp: 0.4, energy: 0.2, size: 0.05 }, // 빈자리 하나당
    sameTrait: 0.2, mixEnergy: 0.35,                       // 끼리끼리 / 오합지졸
    hapCd: 2.5, frenzyAt: 35, frenzy: 0.08, joinHp: 0.13, joinAtk: 0.11, critMul: 2,
    enemyHp: 2.2, enemyAtk: 1.22, hpPerStage: 0.44, atkPerStage: 0.16, gradeHp: 0.22, gradeAtk: 0.14,
    weaponLv: 0.18, rerollCost: 4, extraPickCost: 14,
  };

  G.JOBS = {
    warrior: { name: '전사', hp: 150, atk: 12, speed: 125, r: 27, mass: 1.7, fav: 'hammer', color: '#e5533d', hap: '보호막', hapDesc: '부딪친 동료에게 보호막을 줘요' },
    archer: { name: '궁수', hp: 96, atk: 12, speed: 145, r: 22, mass: 0.95, fav: 'bow', color: '#5cb84a', hap: '손놀림', hapDesc: '부딪친 동료의 무기가 3초 동안 빨라져요' },
    mage: { name: '마법사', hp: 88, atk: 14, speed: 118, r: 22, mass: 0.95, fav: 'staff', color: '#7a5be0', hap: '화약', hapDesc: '부딪친 동료의 다음 공격이 폭발해요' },
    rogue: { name: '도적', hp: 100, atk: 12, speed: 185, r: 21, mass: 0.85, fav: 'sword', color: '#8197b0', hap: '급소', hapDesc: '부딪친 동료의 다음 3번이 치명타예요' },
    priest: { name: '사제', hp: 112, atk: 11, speed: 125, r: 24, mass: 1.1, fav: 'shield', color: '#f0c33c', hap: '회복', hapDesc: '부딪친 동료의 체력을 채워줘요' },
  };

  // 무기는 누구나 든다. 기본값 위에 직업별 조합이 덮어쓴다.
  G.WEAPONS = {
    sword: { name: '검', base: { kind: 'orbit', dmg: 1.0, blades: 1, len: 36, gap: 2, spin: 4.4, hitCd: 0.45 } },
    bow: { name: '활', base: { kind: 'shot', dmg: 0.9, cd: 1.05, speed: 470, count: 1, spread: 0.16, size: 4 } },
    staff: { name: '지팡이', base: { kind: 'orb', dmg: 1.25, cd: 2.0, speed: 240, boom: 64, size: 9 } },
    hammer: { name: '망치', base: { kind: 'slam', dmg: 1.3, radius: 74, cd: 0.8, push: 260 } },
    shield: { name: '방패', base: { kind: 'guard', arc: 1.15, ram: 1.9, block: 0.55, reflect: 1 } },
  };

  G.COMBOS = {
    warrior: {
      hammer: { name: '지진꾼', std: 1, good: '내리칠 때 25% 더 아파요', mod: { dmg: 1.62 } },
      sword: { name: '통째로 대검', good: '칼이 두 배로 길고 묵직해요', bad: '느릿느릿 돌아요', mod: { len: 66, spin: 2.7, dmg: 1.4 } },
      bow: { name: '통나무 활', good: '통나무를 쏴서 적을 밀어내요', bad: '쏘는 데 오래 걸려요', mod: { cd: 2.2, dmg: 2.1, size: 10, speed: 380, push: 280, pierce: 2 } },
      staff: { name: '지팡이로 때리기', good: '부딪친 자리가 크게 터지고 불이 붙어요', bad: '마법을 멀리 못 쏴요', mod: { kind: 'slam', radius: 96, dmg: 1.1, cd: 1.0, push: 160, burn: 1 } },
      shield: { name: '불도저', good: '박치기가 엄청나게 아파요', bad: '몸이 느려져요', mod: { ram: 3.1, move: 0.85 } },
    },
    archer: {
      bow: { name: '명사수', std: 1, good: '30% 더 빨리 쏴요', mod: { cd: 0.8 } },
      sword: { name: '부메랑 검', good: '검을 던지면 돌아오며 또 베요', bad: '손을 떠난 동안은 빈손이에요', mod: { kind: 'throw', dmg: 0.95, cd: 1.5, speed: 430, back: 1, size: 13 } },
      staff: { name: '저격 마법', good: '벽 끝까지 전부 꿰뚫어요', bad: '폭발하지 않아요', mod: { kind: 'shot', dmg: 1.75, cd: 1.9, speed: 780, count: 1, spread: 0, size: 6, pierce: 9, ray: 1 } },
      hammer: { name: '투척 망치', good: '맞은 적이 잠깐 기절해요', bad: '던지는 데 오래 걸려요', mod: { kind: 'throw', dmg: 1.5, cd: 2.0, speed: 380, stun: 0.9, size: 14 } },
      shield: { name: '원반 방패', good: '적 사이를 네 번 튕겨 다녀요', bad: '나를 막아주지 못해요', mod: { kind: 'throw', dmg: 0.72, cd: 1.7, speed: 460, hops: 4, size: 13 } },
    },
    mage: {
      staff: { name: '대마법사', std: 1, good: '폭발이 훨씬 넓어요', mod: { boom: 88 } },
      sword: { name: '염동검', good: '칼 세 자루가 멀리서 맴돌아요', bad: '한 번 한 번은 약해요', mod: { blades: 3, gap: 26, len: 28, spin: 3.2, dmg: 0.62 } },
      bow: { name: '유도 화살', good: '화살이 적을 따라가요', bad: '조금 약해요', mod: { homing: 5, dmg: 0.78, speed: 330 } },
      hammer: { name: '운석 망치', good: '때린 자리에 운석이 떨어져요', bad: '망치질 자체는 약해요', mod: { dmg: 0.5, meteor: 1.7, cd: 1.1 } },
      shield: { name: '마력 거울', good: '막은 총알을 세 배로 돌려주고 주변을 얼려요', bad: '박치기를 잘 못 막아요', mod: { block: 0.3, reflect: 3, frost: 1, ram: 1.4 } },
    },
    rogue: {
      sword: { name: '쌍칼잡이', std: 1, good: '짧은 칼 두 자루가 아주 빨라요', mod: { blades: 2, len: 30, spin: 6.8, dmg: 0.8, crit: 0.1 } },
      bow: { name: '세 발 속사', good: '한 번에 세 발을 쏴요', bad: '한 발 한 발은 약해요', mod: { count: 3, spread: 0.24, dmg: 0.42 } },
      staff: { name: '독안개', good: '터진 자리에 독안개가 남아요', bad: '폭발은 약해요', mod: { dmg: 0.4, boom: 50, cloud: 0.85 } },
      hammer: { name: '뒤통수 치기', good: '두 번에 한 번 세 배로 아파요', bad: '범위가 좁아요', mod: { radius: 46, dmg: 0.85, crit: 0.45, critMul: 3 } },
      shield: { name: '가시 방패', good: '나를 건드린 적이 다쳐요', bad: '잘 막지는 못해요', mod: { block: 0.25, thorns: 1.1, ram: 1.7 } },
    },
    priest: {
      shield: { name: '수호자', std: 1, good: '가까운 우리 편이 25% 덜 다쳐요', mod: { aura: 135, block: 0.6 } },
      sword: { name: '생명의 검', good: '벨 때마다 가장 아픈 동료가 회복해요', bad: '덜 아파요', mod: { dmg: 0.85, mend: 0.4 } },
      bow: { name: '치유 화살', good: '다친 동료에게 회복 화살을 쏴요', bad: '그동안 적은 못 쏴요', mod: { dmg: 0.8, healShot: 1.0 } },
      staff: { name: '축복 폭발', good: '폭발이 우리 편은 회복시켜요', bad: '적에게는 조금 약해요', mod: { dmg: 1.0, bless: 0.7, boom: 72 } },
      hammer: { name: '종치기', good: '내리칠 때마다 모두 회복해요', bad: '덜 아파요', mod: { dmg: 0.8, bell: 0.025 } },
    },
  };

  G.weaponOf = function (job, weapon) {
    const c = G.COMBOS[job][weapon];
    return Object.assign({ id: weapon, name: c.name, std: !!c.std }, G.WEAPONS[weapon].base, c.mod);
  };

  // 성향: 반드시 지켜지는 행동 규칙
  G.TRAITS = {
    coward: { name: '겁쟁이', rule: '체력이 절반 아래면 도망가요. 도망칠 땐 빠르고 반만 다쳐요.', tip: '적을 끌고 다니는 미끼로 좋아요', say: ['무서워!', '살려줘!', '엄마야!'], report: 'N번 도망갔어요' },
    greedy: { name: '욕심쟁이', rule: '동전이 보이면 싸우다 말고 주우러 가요. 하나 주울 때마다 이번 전투 공격력 +8%.', tip: '동전이 많을수록 무서워져요', say: ['내 돈!', '반짝반짝!', '저건 내 거!'], report: '동전을 N개나 챙겼어요' },
    hothead: { name: '욱쟁이', rule: '우리 편이 맞으면 때린 적에게 돌진해요. 욱할 때마다 공격력 +12%(5번까지). 대신 10% 더 다쳐요.', tip: '맞을 일이 많은 싸움에서 강해요', say: ['야!!', '너 이리 와!', '못 참아!'], report: 'N번 욱했어요' },
    showoff: { name: '허세꾼', rule: '무조건 가장 튼튼한 적에게 덤벼요. 그 적에게는 40% 더 아파요.', tip: '대장 잡는 데 최고예요', say: ['제일 센 놈 나와!', '훗.', '별거 아니네'], report: '제일 센 적을 N번 때렸어요' },
    sleepy: { name: '잠꾸러기', rule: '4초 자고 9초 싸워요. 깬 직후 4초 동안 공격력이 2.2배. 맞거나 튕기면 바로 깨요.', tip: '자는 동안 튕겨서 깨우세요', say: ['쿨…', '5분만…', '누가 깨웠어!'], report: 'N번 잠들었어요' },
    loyal: { name: '의리파', rule: '가장 아픈 동료 곁을 지키며 피해를 40% 대신 맞아요. 혼자면 공격력 +30%.', tip: '약한 동료의 보디가드예요', say: ['내가 있잖아!', '뒤로 와!', '같이 가!'], report: '동료 대신 N번 맞아줬어요' },
    prank: { name: '장난꾸러기', rule: '적을 쫓지 않고 벽에 튕기며 놀아요. 벽에 4번 튕기면 다음 한 방이 3.5배.', tip: '좁은 곳, 얼음판에서 폭주해요', say: ['히히!', '메롱!', '간다아!'], report: '큰 장난을 N번 쳤어요' },
    neat: { name: '깔끔이', rule: '동료와 붙어 있기 싫어해요. 근처에 동료가 없으면 공격력 +45%.', tip: '혼자 다니는 원정에 딱이에요', say: ['저리 가!', '먼지 묻어!', '거리 유지!'], report: '저리 가라고 N번 말했어요' },
    rebel: { name: '청개구리', rule: '튕기면 반대로 날아가요. 대신 1.4배 세게 날고 1.6배 아파요.', tip: '적과 같은 쪽으로 당기세요', say: ['싫은데?', '반대로 갈 거야!', '흥!'], report: '말을 N번 안 들었어요' },
    star: { name: '관종', rule: '적이 모두 나를 먼저 노려요. 가까운 적 하나당 공격력 +12%(5마리까지).', tip: '튼튼한 직업이면 최고의 방패예요', say: ['나 좀 봐!', '여기야 여기!', '관심 감사!'], report: 'N초 동안 관심을 받았어요' },
  };

  // 소질: 타고난 능력
  G.TALENTS = {
    ironhead: { name: '무쇠 이마', desc: '박치기가 2.2배 아파요' },
    rubber: { name: '고무 몸', desc: '벽에 튕길 때마다 체력이 1.5% 차고 빨라져요' },
    echo: { name: '메아리', desc: '네 번째 공격마다 두 번 맞아요' },
    late: { name: '대기만성', desc: '전투에서 이길 때마다 공격력 +7%' },
    ember: { name: '불씨', desc: '맞은 적이 2초 동안 불타요' },
    frost: { name: '서리 손', desc: '맞은 적이 느려져요' },
    thunder: { name: '천둥 발', desc: '벽에 3번 튕기면 가까운 적에게 번개가 쳐요' },
    phoenix: { name: '불사조', desc: '전투마다 한 번, 쓰러져도 체력 40%로 일어나요' },
    vamp: { name: '흡혈', desc: '준 피해의 12%만큼 회복해요' },
    bomb: { name: '시한폭탄', desc: '쓰러지면 크게 터져요' },
    flick: { name: '튕김 체질', desc: '튕긴 뒤 4초 동안 공격력이 1.7배예요' },
    magnet: { name: '자석', desc: '가까운 적과 동전을 끌어당겨요' },
    lucky: { name: '행운아', desc: '22% 확률로 두 배 아파요' },
  };

  // 운동장 규칙: 전투마다 하나. 우리 편과 적 모두에게 똑같이 적용된다.
  G.WORLDS = {
    calm: { name: '맑은 날', desc: '아무 일도 없어요', bonus: 0 },
    ice: { name: '얼음판', desc: '모두 미끄러지고, 튕기면 더 빨라져요', bonus: 2 },
    tilt: { name: '기울어진 운동장', desc: '4초마다 기우는 방향이 바뀌어요', bonus: 3 },
    pins: { name: '말뚝밭', desc: '말뚝에 부딪히면 세게 튕겨요', bonus: 2 },
    bombs: { name: '폭탄 돌리기', desc: '4초마다 폭탄이 굴러와요. 누구든 휘말리면 다쳐요', bonus: 5 },
    drain: { name: '배수구', desc: '가운데로 모두 빨려 들어가요', bonus: 3 },
    gold: { name: '동전 비', desc: '하늘에서 동전이 떨어져요', bonus: 0 },
    shrink: { name: '좁아지는 운동장', desc: '벽이 점점 안쪽으로 다가와요', bonus: 3 },
    glass: { name: '유리 구슬', desc: '모두가 1.6배 아파요', bonus: 5 },
    fast: { name: '빨리 감기', desc: '모두 35% 빨라져요', bonus: 3 },
  };

  // 내 법칙 = 원인 × 결과. 9 × 10가지가 랜덤으로 짝지어진다.
  G.CAUSES = {
    wall: { name: '벽에 튕기기', unit: '번', n: 14 },
    hit: { name: '무기로 맞히기', unit: '번', n: 13 },
    slam: { name: '박치기', unit: '번', n: 9 },
    hap: { name: '동료와 합', unit: '번', n: 3, party: 1 },
    fling: { name: '튕기기', unit: '번', n: 2 },
    coin: { name: '동전 줍기', unit: '개', n: 4 },
    kill: { name: '적 쓰러뜨리기', unit: '마리', n: 3 },
    hurt: { name: '우리 편이 맞기', unit: '번', n: 9 },
    time: { name: '시간', unit: '초', n: 7 },
  };
  G.EFFECTS = {
    bolt: { name: '번개', desc: '적 셋에게 번개가 쳐요', w: 1 },
    meteor: { name: '운석', desc: '적 머리 위로 운석이 떨어져요', w: 1.1 },
    shield: { name: '보호막', desc: '모두 보호막을 얻어요', w: 1.1 },
    heal: { name: '회복', desc: '모두 체력을 회복해요', w: 1.2 },
    freeze: { name: '얼음', desc: '모든 적이 잠깐 얼어요', w: 1.3 },
    coins: { name: '동전', desc: '동전 세 개가 쏟아져요', w: 0.9 },
    dash: { name: '돌격', desc: '모두 가까운 적에게 날아가요', w: 1.1 },
    giant: { name: '거대화', desc: '한 명이 4초 동안 커지고 세져요', w: 1.1 },
    arrows: { name: '화살비', desc: '사방으로 화살을 쏴요', w: 1 },
    energy: { name: '기운', desc: '튕기기 기운이 하나 차요', w: 1.2 },
  };

  G.ENEMIES = {
    slime: { name: '말랑이', hp: 36, atk: 7, speed: 82, r: 20, mass: 1, cost: 2, from: 1, ai: 'chase', color: '#8fd14f' },
    bat: { name: '쌩쌩이', hp: 22, atk: 5, speed: 200, r: 15, mass: 0.6, cost: 2, from: 1, ai: 'zigzag', color: '#b06ad8' },
    imp: { name: '새총이', hp: 28, atk: 7, speed: 74, r: 18, mass: 0.9, cost: 3, from: 2, ai: 'shoot', cd: 2.1, color: '#ff8b3d' },
    rock: { name: '돌돌이', hp: 95, atk: 10, speed: 55, r: 30, mass: 3.2, cost: 5, from: 3, ai: 'chase', color: '#98a2ac' },
    bomber: { name: '펑벌레', hp: 24, atk: 5, speed: 118, r: 17, mass: 0.8, cost: 3, from: 3, ai: 'chase', boom: 2.4, color: '#40434f' },
    jelly: { name: '둘로젤리', hp: 52, atk: 7, speed: 78, r: 25, mass: 1.3, cost: 4, from: 4, ai: 'chase', split: 1, color: '#4fc3e8' },
    shroom: { name: '약버섯', hp: 46, atk: 5, speed: 60, r: 21, mass: 1.1, cost: 4, from: 5, ai: 'away', heal: 1, color: '#ef6f8f' },
    king: { name: '젤리 대장', hp: 470, atk: 10, speed: 70, r: 54, mass: 6, boss: 1, ai: 'king', color: '#35a7d6' },
    whim: { name: '변덕대왕', hp: 1250, atk: 10, speed: 78, r: 58, mass: 7, boss: 1, ai: 'whim', color: '#d9468f' },
  };

  G.REWARDS = {
    ally: { name: '동료', desc: '새 동료를 데려와요' },
    weapon: { name: '무기', desc: '더 좋은 무기를 얻어요' },
    train: { name: '단련', desc: '한 명을 더 강하게 키워요' },
    law: { name: '법칙', desc: '나만의 법칙을 더해요' },
    boss: { name: '대장 보물', desc: '세 개 중 두 개를 골라요' },
  };
  G.TRAININGS = {
    hp: { name: '체력 단련', desc: '최대 체력 +35%' },
    atk: { name: '힘 단련', desc: '공격력 +28%' },
    talent: { name: '새 소질', desc: '소질을 하나 더 배워요' },
    trait: { name: '성격 바꾸기', desc: '성향이 바뀌고 공격력 +15%' },
  };

  G.NAMES = ['콩이', '두부', '보리', '감자', '호두', '땅콩', '만두', '참깨', '모찌', '단추', '자두', '밤톨', '도토리', '순대', '마늘', '쑥떡', '붕어', '꽈배기', '시루', '달고나', '번개', '우엉', '깍두기', '곶감', '라면', '팥쥐', '뭉치', '오복', '찹쌀', '짱구돌'];
})(globalThis.GUSEUL = globalThis.GUSEUL || {});
