extends TestCase
## The first guess for a phone's graphics, and the automatic resolution.

var _made: Array[FrameGovernor] = []


func after_each() -> void:
	for governor in _made:
		governor.free()
	_made.clear()


func test_chips_get_a_fitting_preset() -> void:
	var expected: Dictionary[String, DeviceProfile.Tier] = {
		"Adreno (TM) 610": DeviceProfile.Tier.LOW, "Adreno (TM) 619": DeviceProfile.Tier.LOW,
		"Adreno (TM) 642L": DeviceProfile.Tier.MEDIUM, "Adreno (TM) 660": DeviceProfile.Tier.MEDIUM,
		"Adreno (TM) 710": DeviceProfile.Tier.MEDIUM, "Adreno (TM) 810": DeviceProfile.Tier.MEDIUM,
		"Adreno (TM) 740": DeviceProfile.Tier.HIGH, "Adreno (TM) 830": DeviceProfile.Tier.HIGH,
		"Mali-G57 MC2": DeviceProfile.Tier.LOW, "Mali-G52": DeviceProfile.Tier.LOW,
		"Mali-G78": DeviceProfile.Tier.MEDIUM, "Mali-G615 MC6": DeviceProfile.Tier.MEDIUM,
		"Mali-G715": DeviceProfile.Tier.HIGH, "Immortalis-G720 MC12": DeviceProfile.Tier.HIGH,
		"Samsung Xclipse 920": DeviceProfile.Tier.HIGH, "Samsung Xclipse 530": DeviceProfile.Tier.MEDIUM,
		"PowerVR Rogue GE8320": DeviceProfile.Tier.LOW, "PowerVR D-Series DXT-48-1536 MC1": DeviceProfile.Tier.HIGH,
		"Apple A11 GPU": DeviceProfile.Tier.LOW, "Apple A13 GPU": DeviceProfile.Tier.MEDIUM, "Apple A17 Pro GPU": DeviceProfile.Tier.HIGH,
		"Something nobody has heard of": DeviceProfile.Tier.MEDIUM, "": DeviceProfile.Tier.MEDIUM,
	}
	for adapter: String in expected:
		check_eq(DeviceProfile.choose(adapter, 8.0, true), expected[adapter], adapter)


func test_little_memory_lowers_the_preset() -> void:
	check_eq(DeviceProfile.choose("Adreno (TM) 740", 3.7, true), DeviceProfile.Tier.MEDIUM, "fast chip, 4 GB")
	check_eq(DeviceProfile.choose("Adreno (TM) 660", 3.7, true), DeviceProfile.Tier.LOW, "middle chip, 4 GB")
	check_eq(DeviceProfile.choose("Adreno (TM) 740", 2.8, true), DeviceProfile.Tier.LOW, "3 GB")
	check_eq(DeviceProfile.choose("Mali-G57", 3.7, true), DeviceProfile.Tier.LOW, "there is nothing below the lowest")
	check_eq(DeviceProfile.choose("Adreno (TM) 740", 0.0, true), DeviceProfile.Tier.HIGH, "unknown memory changes nothing")
	check_eq(DeviceProfile.choose("Apple M4", 16.0, true), DeviceProfile.Tier.HIGH, "no phone starts on the highest")


## Feeds a pretended phone: frame time follows the number of pixels.
func _play(governor: FrameGovernor, seconds: float, full_ms: float, target_ms: float, reports_gpu := true, cpu_ms := 5.0) -> void:
	var played := 0.0
	while played < seconds:
		var gpu := full_ms * governor.share * governor.share
		var goal := 1000.0 / governor.settled_fps if governor.settled_fps > 0 else target_ms
		var frame := maxf(maxf(gpu, cpu_ms), goal) / 1000.0
		governor.observe(frame, gpu if reports_gpu else 0.0, cpu_ms, goal)
		played += frame


func _governor() -> FrameGovernor:
	var governor := FrameGovernor.new()
	_made.append(governor)
	return governor


func test_a_fast_phone_is_left_alone() -> void:
	var governor := _governor()
	_play(governor, 120.0, 14.0, 33.3)
	check_near(governor.share, 1.0, 0.001, "full resolution")
	check_eq(governor.settled_fps, 0, "chosen frame rate")


func test_a_slow_phone_gets_a_smaller_picture() -> void:
	for reports in [true, false]:
		var governor := _governor()
		_play(governor, 60.0, 52.0, 33.3, reports)
		check(governor.share < 0.92, "picture shrinks (reports gpu time: %s, share %.2f)" % [reports, governor.share])
		check(52.0 * governor.share * governor.share <= 33.3 * 1.25, "and then it is fast enough")
		check(governor.share >= FrameGovernor.FLOOR, "never below the floor")


func test_the_picture_grows_back_when_the_phone_cools() -> void:
	var governor := _governor()
	_play(governor, 60.0, 60.0, 33.3)
	var warm := governor.share
	_play(governor, 240.0, 15.0, 33.3)
	check(governor.share > warm, "grows from %.2f to %.2f" % [warm, governor.share])
	check_near(governor.share, 1.0, 0.001, "all the way")


func test_it_does_not_swing_back_and_forth() -> void:
	var governor := _governor()
	_play(governor, 60.0, 45.0, 33.3)
	var changes := 0
	var last := governor.share
	for i in 300:
		_play(governor, 1.0, 45.0, 33.3)
		if not is_equal_approx(governor.share, last):
			changes += 1
			last = governor.share
	check(changes <= 6, "%d changes in five minutes" % changes)


func test_hopeless_sixty_settles_for_a_steady_thirty() -> void:
	var governor := _governor()
	_play(governor, 90.0, 60.0, 16.7)
	check_eq(governor.settled_fps, 30, "steady 30")


func test_a_busy_processor_does_not_cost_sharpness() -> void:
	var governor := _governor()
	_play(governor, 60.0, 9.0, 33.3, true, 48.0)
	check_near(governor.share, 1.0, 0.001, "fewer pixels would not help")


func test_returning_to_the_game_is_no_reason() -> void:
	var governor := _governor()
	for i in 50:
		_play(governor, 0.5, 10.0, 33.3)
		governor.observe(4.0, 10.0, 5.0, 33.3)
	check_near(governor.share, 1.0, 0.001, "long gaps are ignored")


func test_budget_verdict() -> void:
	check_eq(PhoneBudget.verdict(1, 400, 0.5, 400.0), "within budget", "inside")
	check(PhoneBudget.verdict(1, 1000, 0.5, 400.0).begins_with("OVER: draws 2.0x"), "too many draws")


func test_the_lowest_preset_saves_the_finest_level() -> void:
	for path in PictureDiet.LARGE:
		check(ResourceLoader.exists(path), path + " exists")
	for kind: Array in [[2048, 1024, Image.FORMAT_BPTC_RGBA], [576, 576, Image.FORMAT_DXT1], [512, 512, Image.FORMAT_ASTC_4x4], [256, 256, Image.FORMAT_RGBA8]]:
		var bytes := PackedByteArray()
		bytes.resize(Image.create_empty(kind[0], kind[1], true, kind[2]).get_data_size())
		var whole := Image.create_from_data(kind[0], kind[1], true, kind[2], bytes)
		var small := PictureDiet.without_finest(whole)
		check(small != null and not small.is_empty(), "%s has a smaller self" % [kind])
		check_eq(small.get_size(), Vector2i(kind[0] / 2, kind[1] / 2), "half the size")
		check_eq(small.get_mipmap_count(), whole.get_mipmap_count() - 1, "one level less")
	check(PictureDiet.without_finest(Image.create_empty(512, 512, false, Image.FORMAT_RGBA8)) == null, "a picture without levels stays as it is")


## Four unrelated things in one texel: plain block compression shows there as squares.
func test_relief_pictures_are_packed_finely() -> void:
	for path: String in ["humans/outfits_detail", "humans/heads_detail", "humans/hair", "world/structure_normal", "world/bark_normal",
			"world/foliage_normal", "world/tree_far_normal", "tripod/harrow_layers_detail"]:
		var file := "res://textures/%s.%s.import" % [path, "png" if path.begins_with("tripod") else "webp"]
		var settings := ConfigFile.new()
		check_eq(settings.load(file), OK, "import settings of " + path)
		check(bool(settings.get_value("params", "compress/high_quality", false)), path + " uses the finer compression")
		check_eq(settings.get_value("params", "compress/high_quality_mode", 0), 1, path + " has the finest grid on phones")
