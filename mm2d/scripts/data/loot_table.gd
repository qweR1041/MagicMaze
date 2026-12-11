class_name LootTable
extends Resource
## 掉落表（框架层）：加权抽取，支持数量区间与稀有度。
## 条目格式（Array[Dictionary]）：
##   { "item_id": StringName, "weight": int, "min": int, "max": int, "rarity": int }
## rarity: 1 普通 / 2 少见 / 3 稀有 / 4 传说（用于宝箱外观与提示，不影响逻辑）

@export var entries: Array = []


func is_empty() -> bool:
	return entries.is_empty()


## 抽一条，返回 {"item_id": StringName, "count": int, "rarity": int}
func roll_one(rng: RandomNumberGenerator) -> Dictionary:
	if entries.is_empty():
		return {}
	var total := 0
	for entry in entries:
		total += int(entry.get("weight", 1))
	if total <= 0:
		return {}
	var pick := rng.randi_range(1, total)
	var acc := 0
	for entry in entries:
		acc += int(entry.get("weight", 1))
		if pick <= acc:
			return _materialize(entry, rng)
	return _materialize(entries[0], rng)


## 抽 count 条（可能有重复物品）
func roll_many(rng: RandomNumberGenerator, count: int) -> Array:
	var out := []
	for i in count:
		var entry := roll_one(rng)
		if not entry.is_empty():
			out.append(entry)
	return out


## 抽一条里出现过的最高稀有度（宝箱外观用）
func peak_rarity(results: Array) -> int:
	var best := 1
	for r in results:
		best = maxi(best, int(r.get("rarity", 1)))
	return best


func _materialize(entry: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var lo := int(entry.get("min", 1))
	var hi := int(entry.get("max", 1))
	return {
		"item_id": StringName(entry.get("item_id", &"")),
		"count": rng.randi_range(mini(lo, hi), maxi(lo, hi)),
		"rarity": int(entry.get("rarity", 1)),
	}
