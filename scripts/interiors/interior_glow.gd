class_name InteriorGlow
extends OmniLight3D
## The lamp nearest to the player, for people only: rooms and furniture carry their lamplight with them, but whoever
## stands in a lit room at night has to be lit as well.

const PEOPLE := 2 | 32 | 512       ## Layers of the crowd, of the player's figure and of the player's hands.
const STRENGTH := 0.95             ## Of a ceiling lamp, as the picture shows it.
const REACH := 6.5
const FOLLOWS := 6.0

## How brightly it burns where the player is, 0 to 1.
var strength := 0.0


func _init() -> void:
	name = "Glow"
	light_cull_mask = PEOPLE
	light_color = Color(1.0, 0.82, 0.62)
	light_specular = 0.25
	light_energy = 0.0
	omni_range = REACH
	omni_attenuation = 0.6
	shadow_enabled = false
	visible = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## `at` is a place in the frame of the house, `exposure` what the camera multiplies every light by.
func follow(delta: float, house: InteriorHouse, at: Vector3, exposure: float) -> void:
	var room := house.plan.room_at(at) if house else -1
	var best := 0.0
	var place := position
	if room >= 0:
		for lamp: Dictionary in house.plan.data["lamps"]:
			var there := int(lamp["room"])
			var group := int(lamp["group"]) - 1   # 1 hangs from the ceiling, 2 stands about
			if there != room and not house.are_open(room, there):
				continue
			var on := house.lights.now(there, group)
			var away := InteriorPlan.vector(lamp["at"])
			var value := on * minf(float(lamp["power"]), 1.0) / (1.0 + 0.12 * away.distance_squared_to(at))
			if value > best:
				best = value
				place = house.to_global(away)
	if best > 0.0 and strength < 0.01:
		position = place
	var share := 1.0 - exp(-FOLLOWS * delta)
	position = position.lerp(place, share)
	strength = lerpf(strength, best, share)
	visible = strength > 0.004
	light_energy = STRENGTH * strength / maxf(exposure, 0.0001)
