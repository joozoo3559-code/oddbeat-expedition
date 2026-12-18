extends RefCounted
## phase1_data.json 로더 — 모든 숫자를 정수로 정규화한다.
## 규칙 코드는 이 데이터만 읽는다. 문자열 수식 실행은 없다.

const DATA_PATH := "res://data/phase1_data.json"


static func load_data(path: String = DATA_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("[DataLoader] 데이터 파일이 없습니다: %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[DataLoader] 데이터 파일을 열 수 없습니다: %s" % path)
		return {}
	var text := f.get_as_text()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[DataLoader] JSON 파싱 실패: %s" % path)
		return {}
	return ints_only(parsed)


## JSON 숫자는 float로 들어오므로 정수값이면 int로 바꾼다(틱·피해·확률 모두 정수 계약).
static func ints_only(v):
	match typeof(v):
		TYPE_FLOAT:
			if is_equal_approx(v, round(v)):
				return int(round(v))
			return v
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v.keys():
				out[k] = ints_only(v[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for x in v:
				arr.append(ints_only(x))
			return arr
	return v


static func index_by_id(rows: Array) -> Dictionary:
	var out: Dictionary = {}
	for row in rows:
		if typeof(row) == TYPE_DICTIONARY and row.has("id"):
			out[str(row["id"])] = row
	return out


static func tag_label(data: Dictionary, tag: String) -> String:
	var tags: Dictionary = data.get("tags", {})
	if tags.has(tag):
		return str(tags[tag].get("label", tag))
	return tag


static func slot_name(data: Dictionary, slot: String) -> String:
	var names: Dictionary = data.get("labels", {}).get("slot_names", {})
	return str(names.get(slot, slot))


static func rank_label(data: Dictionary, rank: int) -> String:
	var labels: Dictionary = data.get("labels", {})
	if rank <= 0:
		return str(labels.get("rank_zero", "단련 0"))
	return "%s%d" % [str(labels.get("rank_prefix", "단련 +")), rank]
