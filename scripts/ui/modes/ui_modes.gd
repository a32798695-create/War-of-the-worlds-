class_name UiModes
extends UiScreen
## Which side to play: two large cards, each a living picture of its side. The one chosen last time
## stands larger and lit, with what one can do there; the other waits beside it in the dusk. Touch it
## or step onto it and the light goes over.

signal resumed
signal begun(chapter: StringName)
signal chapters_asked
## True: the page hides everything behind it, so that need not be drawn.
signal covering(on: bool)

const GAP := 26.0
## Share of the page for the chosen card, and how much lower the other one is.
const CHOSEN := 0.575
const LOWER := 0.93
const SECONDS := 0.42

var views := UiModeViews.new()

var _cards: Array[UiModeCard] = []
var _table := Control.new()
## 0: the first side is chosen .. 1: the second.
var _side := 0.0
var _shift: Tween
var _lean := Vector2.ZERO


func _ready() -> void:
	add_child(views)
	var ink := ColorRect.new()
	ink.color = UiStyle.color(&"ink")
	ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ink)
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	frame.add_child(page)
	page.add_child(UiHeader.make("Choose your side", cancel))
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table.resized.connect(_arrange)
	page.add_child(_table)
	_cards = [
		UiModeCard.make("HUMAN", "On foot or at the wheel. Hide, help, get out.", Vector2(0.24, 0.95)),
		UiModeCard.make("TRIPOD", "Fifty metres tall. The valley hears you come.", Vector2(0.95, 2.9)),
	]
	for i in _cards.size():
		var card := _cards[i]
		card.picked.connect(choose.bind(i))
		card.went_on.connect(_go_on)
		card.chapters_asked.connect(chapters_asked.emit)
		_table.add_child(card)
	page.add_child(UiHints.make([[&"ui_accept", "Go on"], [&"ui_left", "Human"], [&"ui_right", "Tripod"], [&"ui_cancel", "Back"]]))


## Take a side. It is remembered from now on.
func choose(side: int) -> void:
	if side == Game.mode:
		return
	Game.choose_mode(side as Game.Mode)
	Sfx.play_ui([&"mode_human", &"mode_tripod"][side])
	_show_side(UiStyle.seconds(&"slow"))
	_take_focus_to(_cards[side].go)


func get_card(side: int) -> UiModeCard:
	return _cards[side]


func _opened() -> void:
	for i in _cards.size():
		_cards[i].setup(views.get_picture(i), UiHome.saved_moment(SavedSession.read(i)) if Game.has_saved_session(i) else "")
	_show_side(0.0)
	_come(true)
	Sfx.play_ui(&"mode_open")


func _closed() -> void:
	_come(false)


func cover(hidden: bool) -> void:
	if is_covered != hidden:
		_come(not hidden)
	super(hidden)


func _first_focus() -> Control:
	return _cards[Game.mode].go


func _come(here: bool) -> void:
	if here:
		_arrange()
		views.wake()
	else:
		views.rest()
	covering.emit(here)


func _go_on() -> void:
	if Game.has_saved_session():
		resumed.emit()
	else:
		begun.emit(UiChapters.of(Game.mode)[0].id)


func _show_side(seconds: float) -> void:
	for i in _cards.size():
		_cards[i].set_chosen(i == Game.mode)
	if _shift:
		_shift.kill()
	if seconds <= 0.0:
		_side = float(Game.mode)
		_arrange()
		return
	_shift = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_shift.tween_method(func(value: float) -> void:
		_side = value
		_arrange(), _side, float(Game.mode), seconds)


func _take_focus_to(control: Control) -> void:
	if is_open and not is_covered:
		control.grab_focus()


func _arrange() -> void:
	if _cards.is_empty() or _table.size.x < 10.0:
		return
	var width := _table.size.x - GAP
	var full := Vector2(width * CHOSEN, _table.size.y)
	views.fit(full)
	views.middle = (1.0 - CHOSEN) / CHOSEN
	var x := 0.0
	for i in _cards.size():
		var card := _cards[i]
		var share := 1.0 - absf(_side - i)
		card.full = full
		card.share = share
		card.size = Vector2(width * lerpf(1.0 - CHOSEN, CHOSEN, share), full.y * lerpf(LOWER, 1.0, share))
		card.position = Vector2(x, (full.y - card.size.y) * 0.5)
		x += card.size.x + GAP
	views.covered = _cards[0].get_covered()


func _process(delta: float) -> void:
	super(delta)
	if not is_open or is_covered:
		return
	var goal := 1.0 if views.is_showing() else 0.0
	for card in _cards:
		if card.shown != goal:
			card.shown = move_toward(card.shown, goal, delta / 0.45)
	var pointer := Vector2.ZERO
	if not UiDevice.is_pad() and not UiDevice.is_touch():
		pointer = ((get_viewport().get_mouse_position() / get_viewport_rect().size) * 2.0 - Vector2.ONE).clampf(-1.0, 1.0)
	_lean = _lean.lerp(pointer, 1.0 - exp(-delta * 2.0))
	views.lean = _lean
