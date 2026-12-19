extends RefCounted
## Phase 2 결정론적 난수 — xorshift32 + uniform(m) (PHASE2-CORE-RULES-SPEC §6.2)
## 모든 연산은 int64 정수 + 32비트 마스크. float 사용 금지.

const MASK32: int = 0xffffffff

var state: int = 1
var count: int = 0  # 소비 횟수(next_u32 호출 수, 거절 추첨 포함) — 리플레이 검증용


## seed 0 은 1로 치환한다. 스트림 초기 state = (seed XOR salt) & 0xffffffff, 0이면 1.
func _init(seed_value: int = 1, salt: int = 0) -> void:
	var s: int = seed_value & MASK32
	if s == 0:
		s = 1
	var st: int = (s ^ salt) & MASK32
	if st == 0:
		st = 1
	state = st
	count = 0


func next_u32() -> int:
	var x: int = state & MASK32
	x = (x ^ (x << 13)) & MASK32
	x = (x ^ (x >> 17)) & MASK32
	x = (x ^ (x << 5)) & MASK32
	state = x
	count += 1
	return x


## 0..m-1 균등. 출력 공간이 1..4294967295 이므로 y = next-1 을 쓰고 limit 이상이면 다시 뽑는다.
@warning_ignore("integer_division")
func uniform(m: int) -> int:
	assert(m >= 1)
	var limit: int = (4294967295 / m) * m
	var y: int = next_u32() - 1
	while y >= limit:
		y = next_u32() - 1
	return y % m
