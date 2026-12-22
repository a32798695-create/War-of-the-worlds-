class_name AudioScene
extends RefCounted
## What the ears need to know about this moment, gathered a few times a second.
## Kept apart from the mixer so the mix can be tested without any sound.

var in_session := false
var eye := Vector3.ZERO
var wind := 0.2
var gust := 0.0
var rain := 0.0
## 0 day .. 1 night, by the clock alone.
var night := 0.0
## 0..1 how much the storm has taken over, and the held breath of the wait.
var gloom := 0.0
var hush := 0.0
var sheltered := 0.0
## 0..1 closeness to woods and to open water, streets and works.
var trees := 0.3
var town := 0.0
var works := 0.0
## Metres above the ground.
var height := 0.0
var panic := 0.0
var threat := 0.0
var event_phase := EmergenceEvent.Phase.PENDING
var event_progress := 0.0
var strikes := 0

## Share of trees and of streets in the sound of each biome.
const TREES: Dictionary[int, float] = {
	WorldProvider.Biome.MEADOW: 0.35, WorldProvider.Biome.FOREST: 1.0, WorldProvider.Biome.FARMLAND: 0.25,
	WorldProvider.Biome.TOWN: 0.22, WorldProvider.Biome.INDUSTRIAL: 0.08, WorldProvider.Biome.HILLS: 0.45,
	WorldProvider.Biome.MOUNTAIN: 0.15, WorldProvider.Biome.WETLAND: 0.4, WorldProvider.Biome.RIVERSIDE: 0.55,
	WorldProvider.Biome.PLAINS: 0.15,
}


func gather(delta: float) -> void:
	in_session = Game.is_in_session()
	eye = Game.get_focus_position()
	var weather := Game.weather
	wind = weather.get_wind_strength()
	rain = weather.get_rain()
	var hours := weather.get_time_of_day()
	night = 1.0 - smoothstep(5.8, 7.2, hours) * (1.0 - smoothstep(18.2, 19.6, hours))
	if weather is WeatherAtmosphere:
		var atmosphere := weather as WeatherAtmosphere
		gust = atmosphere.wind.gust
		gloom = atmosphere.storm.gloom
		hush = atmosphere.storm.hush
	var world := Game.world
	height = maxf(eye.y - world.get_height(eye.x, eye.z), 0.0)
	var biome := world.get_biome(eye.x, eye.z)
	var ease := 1.0 - exp(-delta * 0.8)
	trees = lerpf(trees, TREES.get(biome, 0.3), ease)
	town = lerpf(town, 1.0 if biome == WorldProvider.Biome.TOWN else 0.0, ease)
	works = lerpf(works, 1.0 if biome == WorldProvider.Biome.INDUSTRIAL else 0.0, ease)
	sheltered = move_toward(sheltered, 1.0 if in_session and world.is_sheltered(eye) else 0.0, delta * 2.2)
	panic = lerpf(panic, Game.population.get_panic_at(eye, 160.0), 1.0 - exp(-delta * 1.2))
	var danger := Game.machines.get_threat_at(eye)
	threat = lerpf(threat, danger, 1.0 - exp(-delta * (2.5 if danger > threat else 0.45)))
	var event := Emergence.primary
	event_phase = event.phase if event else EmergenceEvent.Phase.PENDING
	event_progress = event.get_phase_progress() if event else 0.0
	strikes = event.strikes_done if event else 0
