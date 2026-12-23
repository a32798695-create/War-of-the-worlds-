class_name HarrowBreath
extends RefCounted
## What the machine gives off: red smoke from its seven stacks, steam from its
## joints, and the uneven fire behind its slits. The long trail of smoke is one
## ribbon (MachinePlume); close by, puffs give its root some body.

const STACKS := 7
const _CAPS: Array[StringName] = [&"cap_0", &"cap_1", &"cap_2", &"cap_3", &"cap_4", &"cap_5", &"cap_6"]

## 0 calm .. 1 furious.
var agitation := 0.0
## 0 cold .. 1 working. The emergence lights the slits one by one through this.
var slits := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
## Emitter core and resonator rings, 0..1, set by the weapon.
var core := 0.0
var rings := 0.0
## 0..1 share of the full smoke. The emergence turns it up as the crown appears.
var smoke := 1.0
## No hiss with the steam.
var silent := false
## The trail behind the crown.
var plume: MachinePlume

var _config: HarrowConfig
var _rng := RandomNumberGenerator.new()
var _due := 0.0
var _vent_due := 4.0
var _clock := 0.0
var _show := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])


func _init(config: HarrowConfig, seed_value: int) -> void:
	_config = config
	_rng.seed = seed_value * 17 + 3
	_clock = _rng.randf() * 100.0


## age draws smoke that left the stacks that many seconds ago.
func advance(dt: float, rig: HarrowRig, fx: MachineFx, ground: float, tier: Harrow.Tier, age := 0.0) -> void:
	_clock += dt
	if plume and age == 0.0:
		plume.advance(_mouth(rig), smoke, agitation, fx.clock, fx.wind, dt)
	if smoke <= 0.0 or tier != Harrow.Tier.NEAR:
		return
	var rate := lerpf(_config.smoke_rate.x, _config.smoke_rate.y, agitation) * smoke
	_due -= dt * rate
	while _due <= 0.0:
		# Spread what a slow frame has to make up for, or the plume breaks into dots.
		var late := minf(-_due / rate, dt)
		_due += _rng.randf_range(0.6, 1.4)
		var stack := _rng.randi() % STACKS
		var at := rig.bone_transform(_CAPS[stack])
		var push := at.basis.y * _rng.randf_range(2.4, 4.0) * (1.0 + agitation)
		fx.puff(fx.crown_smoke, at.origin, push, ground, lerpf(0.8, 1.25, agitation) * _rng.randf_range(0.75, 1.15), age + late)
	_vent_due -= dt * (1.0 + agitation)
	if _vent_due <= 0.0:
		_vent_due = _rng.randf_range(2.5, 8.0)
		var leg := _rng.randi() % HarrowRig.LEGS
		var way := (rig.hip[leg] - rig.pivot) * Vector3(1.0, 0.0, 1.0)
		fx.vent(rig.hip[leg] + Vector3.DOWN, (way.normalized() + Vector3.DOWN * 0.4).normalized(), 1.0)
		if not silent:
			Sfx.play_3d(&"machine_vent", rig.hip[leg])


## Somewhere in the middle of the seven stacks.
static func _mouth(rig: HarrowRig) -> Vector3:
	return (rig.bone_transform(_CAPS[0]).origin + rig.bone_transform(_CAPS[2]).origin + rig.bone_transform(_CAPS[4]).origin) / 3.0


## Write the fire into the material: every slit burns on its own.
func light(model: HarrowModel, lamps: HarrowLamps) -> void:
	for i in 8:
		var t := _clock * 0.9 + i * 2.17
		var flicker := 0.86 + 0.10 * sin(t) + 0.06 * sin(t * 3.7 + i) + 0.04 * sin(t * 9.1)
		_show[i] = slits[i] * flicker * (1.0 + 0.55 * agitation)
	model.set_slits(_show)
	model.set_heat(Vector4(core, rings, lamps.power[0], lamps.power[1]))
