class_name WeatherProvider
extends Node3D
## Contract for sky, weather and light.

## Called once by the session after the node enters the tree. May await. Report
## progress with Events.loading_progress (the session scales it). Others reach
## this node through Game only when it has finished.
func prepare() -> void:
	pass


## &"clear", &"fair", &"overcast", &"storm", &"rain", &"fog", &"unnatural"
func set_weather(_state: StringName, _blend_seconds := 20.0) -> void:
	pass


func get_weather() -> StringName:
	return &"clear"


## Horizontal wind in m/s.
func get_wind() -> Vector3:
	return Vector3(2, 0, 1)


## 0 calm .. 1 gale.
func get_wind_strength() -> float:
	return 0.2


func get_rain() -> float:
	return 0.0


## 0 = full daylight .. 1 = night-dark, including storm gloom.
func get_darkness() -> float:
	return 0.0


## Mains electricity: 1 = on, flickers while the storm grows, 0 = cut.
func get_power() -> float:
	return 1.0


## Hours, 0..24.
func get_time_of_day() -> float:
	return 14.0


func set_time_of_day(_hours: float) -> void:
	pass


## Draw a bolt to position with flash, impact glow and delayed thunder.
func strike_lightning(_position: Vector3, _intensity := 1.0) -> void:
	pass


## Centre the storm vortex and yellow cloud glow over a point.
func set_storm_center(_position: Vector3) -> void:
	pass


func set_focus(_node: Node3D) -> void:
	pass


## What has to survive when the phone closes the game. Override both to add more.
func save_state() -> Dictionary:
	return {"hour": get_time_of_day(), "weather": get_weather()}


func load_state(state: Dictionary) -> void:
	if state.has("hour"):
		set_time_of_day(state.hour)
		set_weather(state.weather, 0.0)
