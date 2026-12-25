class_name MachineLines
extends RefCounted
## Every goal and line of the machine's own story in one place. In braces: {town}, {works} and the
## keys of actions, which stay empty under fingers.

## Goals by name: [title, detail].
const GOALS: Dictionary[StringName, Array] = {
	&"walk": ["Walk", "Push the stick forward{machine_forward}. The farther you push it, the faster the legs go."],
	&"call": ["Sound the horn", "Others lie under other hills. Call them{machine_horn}."],
	&"town": ["Empty the streets of {town}", "Choose the warning{machine_signal} and they leave by themselves. Walk, and they run. The ray gathers them into its light."],
	&"works": ["Go to {works}", "Down the valley to the east. Long strides{machine_stride} save time while the breath lasts."],
	&"light": ["Set the works alight", "Turn the ray{machine_fire} on what stands there. The others will see it from every hill."],
	&"others": ["Wait for the others", "They have seen the fire. The gathering signal{machine_horn} brings them sooner."],
	&"note": ["Sound the long note", "Choose it{machine_signal}, sound it{machine_horn}, and let the valley hold its breath."],
	&"free": ["Walk wherever you like", "Two others walk on the hills. They answer when you call."],
}

const RISING := "The ground opens. Look round while it carries you up."
const WAKE := "You have lain under this green since before it was green."
const FIRST_STEPS := "The houses are smaller than you remember."
const NO_ONE := "Nobody answers. Only the hills give it back."
## Captions of the answers, one for each that answers.
const ANSWERS: Array[String] = ["[a horn answers, far in the north]", "[another, beyond the southern fields]", "[a third, very deep, in the east]"]
const ANSWERED := "Three answer. They will look for a light."
const HALF_GONE := "Half of the streets are empty."
const TOWN_DONE := "It is quiet now. Somewhere a kettle is still boiling."
const TOWN_LEFT := "They will tell each other. The streets empty behind you."
const WADING := "The river does not reach your knees."
const NEAR_WORKS := "Iron and oil in the wind. You know that smell."
const LIT := "It burns. That can be seen from every hill."
const FIRST_HERE := "The first one stands beside you. It does not say anything."
const ALL_HERE := "You all stand as you stood before there were fields."
const LAST := "Four notes, and then the wind again."


## Put names and keys into a line.
static func fill(text: String, town: String, works: String) -> String:
	var values := {"town": town, "works": works}
	for action: StringName in [&"machine_forward", &"machine_horn", &"machine_signal", &"machine_stride", &"machine_fire"]:
		var key := UiDevice.name_of(action)
		values[action] = "" if key.is_empty() else " [%s]" % key
	return text.format(values)
