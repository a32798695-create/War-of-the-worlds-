class_name WeatherStorm
extends RefCounted
## Turns an emergence into sky: every value here is a function of the event's
## phase and progress, never of a private timer, so skipping and fast-forward
## always land on the right sky.
##
## After the invasion has begun later emergences borrow the vortex: it closes
## over the first site and opens again above the next one.

## Share of the sky taken by black cloud.
var cover := 0.0
## How far the clouds have organised into a turning vortex.
var core := 0.0
## How far the middle of the vortex hangs down.
var lowering := 0.0
## Sulphur light and cloud inside the vortex.
var yellow := 0.0
## Fire light from the opened ground on the cloud base.
var ember := 0.0
## Blend towards the storm look, and towards the lasting dusk of the invasion.
var gloom := 0.0
var aftermath := 0.0
## Turning speed in radians per second, and the angle so far.
var spin_speed := 0.0
var spin := 0.0
var wind := 0.0
var rain := 0.0
var leaves := 0.0
var dust := 0.0
## Ring of driven dust standing around the site while the machine rises.
var dust_wall := 0.0
## 0 noise and motion .. 1 the held breath just before the ground opens.
var hush := 0.0
## How far the last daylight has drained away while the ground opens.
var blackness := 0.0

var center := Vector3.ZERO
## Direction the storm arrives from (unit xz).
var from := Vector2(-0.93, -0.36)
## Seconds since the first machine stood up.
var invasion_time := 0.0

## The values that make up a sky, for gliding between two staged moments.
const VALUES: Array[StringName] = [
	&"cover", &"core", &"lowering", &"yellow", &"ember", &"gloom", &"aftermath", &"spin_speed",
	&"wind", &"rain", &"leaves", &"dust", &"dust_wall", &"hush", &"blackness"]

var _remote: EmergenceEvent
var _moving_to := Vector3.INF
var _staged: WeatherStorm
var _glide := 0.0


## Read the running events and set every value. Returns true when the values
## jumped (chapter skip) and pictures must be redrawn at once.
func update(delta: float) -> bool:
	var before := cover + yellow + ember + aftermath
	var primary := Emergence.primary
	if _staged:
		var share := 1.0 - exp(-delta / maxf(_glide, 0.001))
		for name: StringName in VALUES:
			set(name, lerpf(get(name), _staged.get(name), share))
		center = _staged.center
	elif primary == null or primary.phase == EmergenceEvent.Phase.PENDING or primary.phase == EmergenceEvent.Phase.CANCELLED:
		_clear()
	else:
		_follow(primary.phase, primary.get_phase_progress(), primary.strikes_done, primary.position(), delta)
	spin = fposmod(spin + spin_speed * delta, TAU)
	return absf(cover + yellow + ember + aftermath - before) > 0.25


## Hold the sky of one moment of an emergence without any event, for the menu.
## Values glide there within about `seconds`. Change what stage() returns to
## depart from the story's own sky.
func stage(phase: int, progress: float, position: Vector3, seconds := 0.0) -> WeatherStorm:
	_staged = WeatherStorm.new()
	_staged._follow(phase, progress, int(EmergenceProfile.STRIKE_COUNT * progress), position, 0.0)
	_glide = seconds
	return _staged


func is_active() -> bool:
	return cover > 0.001


## The vortex wanders to a later emergence once the first one has closed.
func follow_remote(event: EmergenceEvent) -> void:
	_remote = event
	_moving_to = event.position()


func set_center(position: Vector3) -> void:
	center = position


func _clear() -> void:
	cover = 0.0
	core = 0.0
	lowering = 0.0
	yellow = 0.0
	ember = 0.0
	gloom = 0.0
	aftermath = 0.0
	spin_speed = 0.0
	wind = 0.0
	rain = 0.0
	leaves = 0.0
	dust = 0.0
	dust_wall = 0.0
	hush = 0.0
	blackness = 0.0
	invasion_time = 0.0
	_remote = null
	_moving_to = Vector3.INF


func _follow(phase: int, p: float, strikes: int, position: Vector3, delta: float) -> void:
	aftermath = 0.0
	ember = 0.0
	dust_wall = 0.0
	hush = 0.0
	rain = 0.0
	blackness = 0.0
	match phase:
		EmergenceEvent.Phase.DARK_CLOUDS:
			center = position
			cover = smoothstep(0.0, 0.92, p)
			core = 0.65 * smoothstep(0.40, 1.0, p)
			lowering = 0.35 * smoothstep(0.55, 1.0, p)
			yellow = 0.0
			gloom = smoothstep(0.05, 0.95, p)
			spin_speed = 0.018 * smoothstep(0.35, 1.0, p)
			wind = lerpf(0.0, 1.0, smoothstep(0.0, 0.85, p))
			leaves = smoothstep(0.18, 0.8, p)
			dust = 0.85 * smoothstep(0.3, 1.0, p)
		EmergenceEvent.Phase.YELLOW_CLOUDS:
			center = position
			cover = 1.0
			core = lerpf(0.65, 1.0, smoothstep(0.0, 0.7, p))
			lowering = lerpf(0.35, 0.85, smoothstep(0.1, 1.0, p))
			yellow = smoothstep(0.02, 0.62, p)
			gloom = 1.0
			spin_speed = lerpf(0.018, 0.028, p)
			wind = lerpf(1.0, 1.08, p)
			leaves = 1.0
			dust = lerpf(0.85, 0.7, p)
		EmergenceEvent.Phase.LIGHTNING:
			# Strikes, not seconds, drive the build-up.
			var s := float(strikes) / EmergenceProfile.STRIKE_COUNT
			center = position
			cover = 1.0
			core = 1.0
			lowering = lerpf(0.85, 1.0, p)
			yellow = lerpf(1.0, 1.25, s)
			gloom = 1.0
			spin_speed = lerpf(0.028, 0.048, p)
			wind = lerpf(1.08, 1.32, s)
			leaves = lerpf(1.0, 0.8, p)
			dust = lerpf(0.7, 0.95, s)
			rain = 0.10 * smoothstep(0.5, 1.0, p)
		EmergenceEvent.Phase.WAIT:
			center = position
			cover = 1.0
			core = 1.0
			lowering = lerpf(1.0, 0.8, p)
			yellow = lerpf(1.25, 0.34, smoothstep(0.0, 0.42, p)) * lerpf(1.0, 0.62, smoothstep(0.7, 1.0, p))
			gloom = 1.0
			spin_speed = lerpf(0.048, 0.007, smoothstep(0.0, 0.85, p))
			hush = smoothstep(0.52, 0.93, p)
			blackness = 0.45 * smoothstep(0.25, 1.0, p)
			wind = lerpf(1.32, 0.62, smoothstep(0.0, 0.3, p)) * lerpf(1.0, 0.13, hush)
			leaves = lerpf(0.8, 0.1, smoothstep(0.1, 0.75, p))
			dust = lerpf(0.8, 0.1, smoothstep(0.0, 0.5, p))
			# The cloud lets go after the last strike, then even the rain stops.
			rain = lerpf(0.1, 0.5, smoothstep(0.02, 0.10, p)) * (1.0 - smoothstep(0.36, 0.62, p))
		EmergenceEvent.Phase.EMERGENCE:
			center = position
			cover = 1.0
			core = lerpf(1.0, 0.8, p)
			lowering = lerpf(0.8, 0.5, p)
			yellow = lerpf(0.21, 0.08, p)
			ember = smoothstep(0.02, 0.22, p) * lerpf(1.0, 0.75, smoothstep(0.7, 1.0, p))
			gloom = 1.0
			spin_speed = lerpf(0.010, 0.030, smoothstep(0.0, 0.4, p))
			wind = lerpf(0.10, 0.95, smoothstep(0.03, 0.4, p))
			leaves = lerpf(0.1, 0.6, smoothstep(0.05, 0.4, p))
			dust = smoothstep(0.03, 0.35, p)
			dust_wall = smoothstep(0.05, 0.4, p) * (1.0 - 0.4 * smoothstep(0.8, 1.0, p))
			blackness = lerpf(0.45, 1.0, smoothstep(0.0, 0.12, p)) * lerpf(1.0, 0.8, smoothstep(0.7, 1.0, p))
			invasion_time = 0.0
		EmergenceEvent.Phase.COMPLETE:
			invasion_time += delta
			_aftermath()


func _aftermath() -> void:
	var t := invasion_time
	aftermath = smoothstep(0.0, 75.0, t)
	gloom = 1.0
	# The lid breaks up a little and drifts, but never leaves.
	cover = lerpf(1.0, 0.86, smoothstep(10.0, 160.0, t)) + 0.04 * sin(t * 0.011)
	wind = lerpf(0.95, 0.34 + 0.12 * sin(t * 0.017), smoothstep(0.0, 90.0, t))
	leaves = lerpf(0.6, 0.18, smoothstep(0.0, 90.0, t))
	dust = lerpf(1.0, 0.16, smoothstep(0.0, 110.0, t))
	dust_wall = 0.6 * (1.0 - smoothstep(0.0, 50.0, t))
	ember = lerpf(0.75, 0.30, smoothstep(0.0, 140.0, t))
	yellow = 0.08 * (1.0 - smoothstep(0.0, 120.0, t))
	core = lerpf(0.8, 0.12, smoothstep(5.0, 130.0, t))
	lowering = lerpf(0.5, 0.0, smoothstep(5.0, 130.0, t))
	spin_speed = lerpf(0.030, 0.006, smoothstep(0.0, 100.0, t))
	blackness = 0.8 * (1.0 - smoothstep(0.0, 70.0, t))
	if _remote:
		_over_remote(_remote)


## A smaller vortex above a later site, faded in only while it is on its way.
func _over_remote(event: EmergenceEvent) -> void:
	var p := event.get_phase_progress()
	var grown := 0.0
	var lit := 0.0
	var fire := 0.0
	match event.phase:
		EmergenceEvent.Phase.LIGHTNING:
			grown = smoothstep(0.0, 0.4, p)
			lit = smoothstep(0.05, 0.4, p)
		EmergenceEvent.Phase.WAIT:
			grown = 1.0
			lit = lerpf(1.0, 0.25, smoothstep(0.0, 0.5, p))
		EmergenceEvent.Phase.EMERGENCE:
			grown = 1.0 - 0.6 * smoothstep(0.6, 1.0, p)
			lit = 0.25 * (1.0 - p)
			fire = smoothstep(0.02, 0.25, p) * (1.0 - 0.7 * smoothstep(0.7, 1.0, p))
		EmergenceEvent.Phase.COMPLETE, EmergenceEvent.Phase.CANCELLED:
			_remote = null
			return
		_:
			return
	# Change place only while there is nothing to see in the old one.
	if _moving_to != Vector3.INF:
		if core > 0.2 and grown > 0.1:
			return
		center = _moving_to
		_moving_to = Vector3.INF
	core = maxf(core * (1.0 - grown), 0.85 * grown)
	lowering = 0.8 * grown
	yellow = lit
	ember = fire
	spin_speed = lerpf(0.006, 0.030, grown)
