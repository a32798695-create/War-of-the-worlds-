class_name MachineBursts
extends RefCounted
## What happens once and suddenly while a machine comes out of the ground: strikes of
## lightning, jolts, falling slabs, a foot that breaks through. Each gives its earth,
## dust, shaking and sound. What pours without end is in MachineStreams.
##
## age says how many seconds ago it happened: after a jump in time the pieces of the
## last seconds are thrown again so that they hang in the air where they belong.

var ground: MachineGround
var fx: MachineFx

var _home: MachineEmergence
var _rng: RandomNumberGenerator
## Colour of the soil at the site.
var _tone: Color


func _init(emergence: MachineEmergence, tone: Color, rng: RandomNumberGenerator) -> void:
	_home = emergence
	ground = emergence.ground
	fx = emergence.fx
	_tone = tone
	_rng = rng


## Lightning hits the site; grown runs from 0 to 1 over all the strikes.
func strike(at: Vector3, grown: float) -> void:
	var world := Game.world
	# The scorch grows in small stamps: a wide one costs the terrain many pixels.
	var a := _rng.randf() * TAU
	var r := 22.0 * grown * sqrt(_rng.randf())
	for spot: Vector3 in [at, at + Vector3(cos(a), 0.0, sin(a)) * r]:
		world.apply_impact(Vector3(spot.x, world.get_height(spot.x, spot.z), spot.z), 5.0 + 4.0 * grown, 0.8, &"strike")
	var share := fx.share()
	var base := Vector3(at.x, ground.site.y, at.z)
	for k in int(ceilf(26.0 * share)):
		var out := _around()
		fx.chunk(base + out * _rng.randf_range(0.2, 3.0), out * _rng.randf_range(2.0, 10.0) + Vector3.UP * _rng.randf_range(6.0, 17.0), 0.08 + 0.5 * pow(_rng.randf(), 3.0), _tone * 0.6, base.y, _rng.randf_range(4.0, 8.0))
	for k in int(ceilf(8.0 * share)):
		var out := _around()
		fx.puff(fx.burnt, base + out * _rng.randf_range(0.5, 4.0) + Vector3.UP * 0.6, out * 5.0 + Vector3.UP * _rng.randf_range(2.0, 7.0), base.y, 0.8 + 0.5 * grown, 0.0, 1.0, 0.5 * _rng.randf())
	for k in int(26.0 * share):
		var out := _around()
		fx.spark(base + Vector3.UP * 0.3, out * _rng.randf_range(3.0, 14.0) + Vector3.UP * _rng.randf_range(3.0, 15.0), 0.045, Color(1.0, 0.42, 0.12) * _rng.randf_range(0.4, 1.3), _rng.randf_range(0.4, 1.5), MachineFx.GRAVITY, 0.6, 0.03)
	sound(&"ground_crack", base, lerpf(-6.0, 0.0, grown), 0.0)


## Clods jump on the shaking ground.
func hop(count: int, force: float, age: float) -> void:
	for k in int(ceilf(count * fx.share())):
		var at := _spot(3.0, 26.0)
		fx.chunk(at + Vector3.UP * 0.1, Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.5 + Vector3.UP * _rng.randf_range(1.2, 3.0) * force, _rng.randf_range(0.06, 0.20) * force, _tone * 0.5, at.y, _rng.randf_range(3.0, 5.0), 0.35, age)


## The body strikes the lid from below: turf jumps, dust is pressed out of the cracks.
func blow(force: float, age: float) -> void:
	hop(int(46.0 * force), 1.0 + 1.2 * force, age)
	for k in int(ceilf(9.0 * force * fx.share())):
		var at := _spot(4.0, 21.0)
		fx.puff(fx.pit_dust, at, _around() * 1.2 + Vector3.UP * _rng.randf_range(3.0, 8.0) * force, at.y - 0.5, _rng.randf_range(0.5, 0.9), age, 0.9)
	strain(0.6 * force, age)
	sound(&"ground_rumble_hit", ground.site, 3.0 * force, age, 0.8)
	sound(&"machine_knock", ground.site + Vector3.DOWN * 4.0, 4.0 * force, age, 0.75)
	sound(&"ground_crack", ground.site, 1.0, age, 0.7)


## The ground carries what the body does down there to everybody around.
func strain(force: float, age: float) -> void:
	if age < 0.5:
		Events.camera_shake.emit(ground.site, force, 230.0, 2.0)


## A slab breaks away: dust from its edges, crumbs after it, a thud from below.
func fall(i: int, age: float) -> void:
	var at := ground.global_transform * Vector3(_home.beats.falls[i + 1], 0.0, _home.beats.falls[i + 2])
	for k in int(ceilf(3.0 * fx.share())):
		var out := _around()
		fx.puff(fx.pit_dust, at + out * 1.6, out * 1.5 + Vector3.UP * _rng.randf_range(1.0, 4.0), at.y - 14.0, _rng.randf_range(0.7, 1.2), age)
	for k in int(8.0 * fx.share()):
		var out := _around()
		fx.chunk(at + out * _rng.randf_range(0.5, 2.6), out * 1.5 + Vector3.UP * _rng.randf_range(0.0, 3.0), _rng.randf_range(0.12, 0.6), _tone, at.y - 40.0, 3.5, 0.2, age)
	if age < 0.5:
		Events.camera_shake.emit(at, 0.25, 120.0, 0.7)
	sound(&"ground_crack" if i % 3 == 0 else &"ground_collapse", at, _rng.randf_range(-5.0, 0.0), age, _rng.randf_range(0.85, 1.1))


## A foot comes through the surface.
func burst(leg: int, age: float) -> void:
	var spot := _home.rise.bites[leg].origin
	spot.y -= _home.machine.rig.ankle_height
	for k in int(64.0 * fx.share()):
		var out := _around()
		fx.chunk(spot + out * _rng.randf_range(0.2, 2.6), out * _rng.randf_range(0.8, 7.0) + Vector3.UP * _rng.randf_range(8.0, 23.0), 0.2 + 1.7 * pow(_rng.randf(), 3.0), _tone, spot.y, _rng.randf_range(7.0, 12.0), 0.2, age)
	for k in int(ceilf(10.0 * fx.share())):
		var out := _around()
		fx.puff(fx.dust, spot + out * _rng.randf_range(0.5, 2.5), out * _rng.randf_range(3.0, 7.0) + Vector3.UP * _rng.randf_range(2.0, 6.0), spot.y - 0.3, _rng.randf_range(1.1, 1.9), age)
	# The fountain: a narrow jet of earth and steam, far above the roofs.
	for k in int(ceilf(12.0 * fx.share())):
		fx.puff(fx.pit_dust, spot + _around() * 0.8, _around() * _rng.randf_range(0.0, 1.6) + Vector3.UP * lerpf(8.0, 30.0, k / (12.0 * fx.share())), spot.y - 0.3, _rng.randf_range(0.45, 0.8), age, 0.95)
	if age < 0.5:
		Events.camera_shake.emit(spot, 1.0, 240.0, 1.5)
		Events.ground_impact.emit(spot, 7.0, 1.0)
	sound(&"ground_collapse", spot, 4.0, age, 0.8)
	sound(&"debris_fall", spot, 2.0, age)


## Earth breaks off the body and falls back.
func shed(count: int, age: float) -> void:
	var low := ground.site.y - 30.0
	for k in int(count * fx.share()):
		var out := _around()
		var at := _home.pose.yoke.origin + out * _rng.randf_range(4.0, 12.0) + Vector3.UP * _rng.randf_range(-3.0, 3.0)
		fx.chunk(at, out * _rng.randf_range(0.0, 2.0), 0.1 + 0.8 * pow(_rng.randf(), 3.0), _tone, low if out.length() * 12.0 < 20.0 else ground.site.y, 6.0, 0.2, age)


# --- Helpers ----------------------------------------------------------------------------------------
func _around() -> Vector3:
	var a := _rng.randf() * TAU
	return Vector3(cos(a), 0.0, sin(a))


## A point on the ground between two distances from the centre.
func _spot(near: float, far: float) -> Vector3:
	return ground.spot(_around() * lerpf(near, far, sqrt(_rng.randf())))


## A sound that belongs to something seen; after a jump in time it is not made up for.
func sound(id: StringName, at: Vector3, volume: float, age: float, pitch := 1.0) -> void:
	if age < 0.5:
		Sfx.play_3d(id, at, volume, pitch)
