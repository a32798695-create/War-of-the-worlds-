extends TestCase
## The ribbon of red smoke behind the crown.

const PLUME := preload("res://effects/tripod/machine_plume.tscn")
const STEP := 1.0 / 30.0


## The crown nods and sways while the machine walks through nearly still air. A ribbon
## whose line bends sharply folds over itself and shows shards.
func test_the_trail_runs_evenly_behind_a_swaying_crown() -> void:
	var plume := PLUME.instantiate() as MachinePlume
	add_child(plume)
	var wind := Vector3(2.4, 0.0, -1.0)
	var clock := 100.0
	var furthest := 0.0
	var folded := 0.0
	for k in 60 * 30:
		clock += STEP
		var t := k * STEP
		var course := Vector3(t * 4.5, 60.0, 0.0)
		var crown := course + Vector3(sin(t * 2.3), 0.8 * sin(t * 4.6), 1.6 * sin(t * 2.3 + 0.6))
		plume.advance(crown, 1.0, 0.0, clock, wind, STEP)
		if k < 25 * 30 or k % 15 != 0:
			continue
		var line := plume.get_line(clock)
		furthest = maxf(furthest, line[1].distance_to(crown))
		# Two neighbouring sections must not meet within the half width of the ribbon.
		var last := line.size() - 1
		for i in range(1, last):
			var here := line[mini(i + 3, last)] - line[maxi(i - 3, 0)]
			var there := line[mini(i + 4, last)] - line[maxi(i - 2, 0)]
			var wide := lerpf(MachinePlume.NARROW, MachinePlume.BROAD, pow(float(i) / last, 0.72))
			folded = maxf(folded, here.angle_to(there) * wide / line[i].distance_to(line[i + 1]))
	check(folded < 0.6, "neighbouring sections close in by %.2f of their distance at most" % folded)
	check(furthest < 7.0, "the trail begins %.1f m from the crown at most" % furthest)
	plume.queue_free()
