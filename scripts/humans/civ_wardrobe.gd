class_name CivWardrobe
extends RefCounted
## Dresses single figures: the player, and whoever sits at the wheel of a passing car. They wear what the crowd
## wears, with materials and a table of colours of their own.

const MOVES := "res://animations/humans/moves.res"
## Render layers: people, and the player's own body, which the lamp in its hand neither lights nor throws a shadow of.
const LAYER_PEOPLE := 2
const LAYER_PLAYER := 32
## Persons to play. The coat has to stand out from behind, in grey light and in the storm.
const PLAYERS: Array[Dictionary] = [
	{"head": "callum", "body": "raincoat", "top": "#a87a2a", "under": "#6d7076", "legs": "#2f3d52", "shoes": "#2b3329", "hair": "#3d2a1c"},
	{"head": "ellie", "body": "raincoat", "top": "#9c4a34", "under": "#8a8f94", "legs": "#2b3546", "shoes": "#262b2e", "hair": "#6e4527"},
	{"head": "desmond", "body": "field_jacket", "top": "#8a6a3a", "under": "#50565c", "legs": "#33404f", "shoes": "#3a2a1e", "hair": "#1a1512"},
	{"head": "priya", "body": "raincoat", "top": "#3f7f86", "under": "#c0b8a8", "legs": "#2c3340", "shoes": "#222a30", "hair": "#1a1512"},
	{"head": "ravi", "body": "wax_jacket", "top": "#5e6a3c", "under": "#a08a5e", "legs": "#5c4a34", "shoes": "#30402c", "hair": "#1f1713"},
	{"head": "aisha", "body": "raincoat", "top": "#b08a3a", "under": "#4a4f58", "legs": "#33425a", "shoes": "#2a3336", "hair": "#1a1512"},
]
## So many different people sit in cars.
const DRIVERS := 40

var cast: CivCast
var looks := CrowdLooks.new()
var skin: Skin
var clips: Dictionary[StringName, CivClip] = {}
var body_material: ShaderMaterial
var head_material: ShaderMaterial
var hair_material: ShaderMaterial

var _dressed: Dictionary[int, bool] = {}


func _init(people: CivCast, body: ShaderMaterial, head: ShaderMaterial, hair: ShaderMaterial) -> void:
	cast = people
	skin = cast.make_skin()
	looks.prepare(PLAYERS.size() + DRIVERS)
	# The materials need the picture of the colours, though nobody is dressed yet.
	looks.commit()
	body_material = _own(body)
	head_material = _own(head)
	hair_material = _own(hair)
	for i in cast.clip_names.size():
		var table := cast.clip_table[i]
		clips[StringName(cast.clip_names[i])] = CivClip.new(cast.library, cast.clip_names[i], table.z, table.w, cast.clip_hands[i], cast.clip_loops[i])
	var moves := load(MOVES) as CivMoves
	for i in moves.clip_names.size():
		var table := moves.clip_table[i]
		clips[StringName(moves.clip_names[i])] = CivClip.new(moves.library, moves.clip_names[i], table.x, table.y, moves.clip_hands[i], moves.clip_loops[i])


## who: 0 and more anybody, always the same for the same number; below 0 the player, -1 the first of PLAYERS.
func make(who: int) -> CivFigure:
	var row := clampi(-1 - who, 0, PLAYERS.size() - 1) if who < 0 else PLAYERS.size() + who % DRIVERS
	if not _dressed.has(row):
		_dressed[row] = true
		_dress(row, who < 0)
	var figure := CivFigure.new()
	figure.name = "Player" if who < 0 else "Person%d" % who
	figure.setup(self, row, LAYER_PLAYER if who < 0 else LAYER_PEOPLE)
	return figure


func _own(material: ShaderMaterial) -> ShaderMaterial:
	var out := material.duplicate() as ShaderMaterial
	out.set_shader_parameter(&"people_palette", looks.palette)
	return out


func _dress(row: int, plays: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + row * 131
	if plays:
		var who := PLAYERS[row]
		looks.dress(cast, row, cast.body_names.find(who.body), cast.head_names.find(who.head), rng)
		looks.paint(row, {CrowdLooks.TOP: Color(who.top as String), CrowdLooks.UNDER: Color(who.under as String), CrowdLooks.LEGS: Color(who.legs as String),
			CrowdLooks.SHOES: Color(who.shoes as String), CrowdLooks.HAIR: Color(who.hair as String)})
	else:
		var sex := 1 + (rng.randi() & 1)
		var bodies := cast.fits(sex, cast.body_fits)
		var heads := cast.fits(sex, cast.head_fits)
		var outfit := bodies[rng.randi() % bodies.size()]
		var head := heads[rng.randi() % heads.size()]
		while cast.head_work[head] != "":
			head = heads[rng.randi() % heads.size()]
		looks.dress(cast, row, outfit, head, rng)
	looks.commit()
