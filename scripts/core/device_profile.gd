class_name DeviceProfile
extends RefCounted
## Picks the starting graphics preset for the phone the game runs on, from the
## name of its graphics chip and its memory. It is only a first guess: the player
## can change it, and FrameGovernor keeps the picture smooth either way.

enum Tier { LOW, MEDIUM, HIGH, ULTRA }

const UNKNOWN := Tier.MEDIUM
## Below this much memory a preset is taken back one step, below the second to the
## lowest. Phones sold with 4 GB report about 3.7.
const TIGHT_MEMORY_GB := 5.0
const LITTLE_MEMORY_GB := 3.2


static func recommend() -> Tier:
	if DisplayServer.get_name() == "headless":
		return UNKNOWN
	var memory := float(OS.get_memory_info().get("physical", 0)) / 1e9
	return choose(RenderingServer.get_video_adapter_name(), memory, OS.has_feature("mobile"))


static func choose(adapter: String, memory_gb: float, on_phone: bool) -> Tier:
	var tier := by_chip(adapter)
	if not on_phone:
		return tier
	# The highest preset is for tablets on a charger. Nobody gets it unasked.
	tier = mini(tier, Tier.HIGH) as Tier
	if memory_gb > 0.0 and memory_gb < LITTLE_MEMORY_GB:
		return Tier.LOW
	if memory_gb > 0.0 and memory_gb < TIGHT_MEMORY_GB:
		return maxi(tier - 1, Tier.LOW) as Tier
	return tier


static func by_chip(adapter: String) -> Tier:
	var chip := adapter.to_lower()
	if chip.contains("adreno"):
		var model := _number_after(chip, "adreno")
		if chip.contains("x1") or model >= 825 or (model >= 730 and model < 800):
			return Tier.HIGH
		return Tier.MEDIUM if model >= 640 else Tier.LOW
	if chip.contains("immortalis"):
		return Tier.HIGH
	if chip.contains("mali"):
		var model := _number_after(chip, "mali-g")
		if model >= 700:
			return Tier.HIGH
		if model >= 600 or model in [76, 77, 78]:
			return Tier.MEDIUM
		return Tier.LOW
	if chip.contains("xclipse"):
		return Tier.HIGH if _number_after(chip, "xclipse") >= 900 else Tier.MEDIUM
	if chip.contains("powervr") or chip.contains("img "):
		return Tier.HIGH if chip.contains("dxt") else Tier.LOW
	if chip.contains("apple"):
		if chip.contains("apple m"):
			return Tier.ULTRA
		var model := _number_after(chip, "apple a")
		if model >= 14:
			return Tier.HIGH
		return Tier.MEDIUM if model >= 12 or model == 0 else Tier.LOW
	if chip.contains("geforce") or chip.contains("radeon rx") or chip.contains("intel arc") or chip.contains("intel(r) arc"):
		return Tier.ULTRA
	return UNKNOWN


## First whole number that follows `word`, or 0.
static func _number_after(text: String, word: String) -> int:
	var digits := ""
	for i in range(text.find(word) + word.length(), text.length()):
		if text[i].is_valid_int():
			digits += text[i]
		elif not digits.is_empty():
			break
	return digits.to_int()
