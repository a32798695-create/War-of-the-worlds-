class_name StoryLines
extends RefCounted
## Every line and goal of the story in one place.
##
## A cue is [when, kind, text]. When counts strikes during the lightning,
## seconds after the machine stands, and progress 0..1 in every other stage.
## Kinds: &"clear", &"broken", &"lost" are radio lines by reception; &"note" and
## &"alert" are the player's own observations. In braces: {town}, {exit},
## {shout} and other actions.

const STAGES: Dictionary[int, Array] = {
	EmergenceEvent.Phase.PENDING: [
		[0.0, &"clear", "Renn: Survey desk to field. You should have {town} in front of you by now."],
		[0.0, &"clear", "Renn: Four gauges, all set last week. Read each one and we can both go home."],
	],
	EmergenceEvent.Phase.DARK_CLOUDS: [
		[0.10, &"clear", "Renn: The weather office has nothing on its map. No front, no rain. So what is that above you?"],
		[0.42, &"note", "The birds have gone."],
		[0.55, &"broken", "Renn: The barometer here has dropped off its scale. Keep away from trees and masts."],
		[0.90, &"broken", "Renn: You are breaking up. If you hear this, get people off the green."],
	],
	EmergenceEvent.Phase.YELLOW_CLOUDS: [
		[0.18, &"note", "There is a light inside the cloud. It is the wrong colour."],
		[0.45, &"broken", "Renn: Yellow? Say again, did you say yellow?"],
	],
	EmergenceEvent.Phase.LIGHTNING: [
		[2, &"note", "The same place. It hit the same place."],
		[7, &"broken", "Renn: That is seven, and every one on the same line. Lightning does not do that."],
		[13, &"broken", "Renn: Thirteen. I am counting them from here."],
		[20, &"broken", "Renn: Twenty. There is something under it. It is answering."],
	],
	EmergenceEvent.Phase.WAIT: [
		[0.02, &"lost", "[The radio goes dead]"],
		[0.16, &"note", "Twenty-six. Then nothing."],
		[0.55, &"note", "The wind is dropping. No birds, no engines."],
		[0.88, &"note", "The ground is holding its breath."],
	],
	EmergenceEvent.Phase.EMERGENCE: [
		[0.0, &"alert", "The green is opening."],
		[0.62, &"note", "It is taller than the church."],
	],
	EmergenceEvent.Phase.COMPLETE: [
		[7.0, &"broken", "Renn: Anyone on this channel. The {exit} is open. Buses past the last houses. Go there."],
		[48.0, &"broken", "Renn: Stay off the ridges. They see a standing figure from very far away."],
		[120.0, &"clear", "Renn: They turn towards light and noise. A flare will hold them for a little while."],
		[260.0, &"clear", "Renn: Eleven buses gone. I am staying until the last one."],
		[520.0, &"broken", "Renn: Still here. Still counting. Come when you can."],
	],
}

## Said after each gauge, in this order.
const READINGS: Array[String] = [
	"Renn: Got it. Small, but very regular. Nothing natural keeps time like that.",
	"Renn: Same beat as the first, to the second. Are you standing next to a pump?",
	"Renn: This one is stronger. Whatever it is, it is closer to the green than to you.",
	"Renn: I have drawn the four lines. They cross under the green, forty metres down.",
]
const LATE_READING := "Renn: That needle should not be able to move so far."
const ANOTHER_SITE := "Renn: Another cloud, the same colour, miles from the first. It is not only {town}."
const WARNED_SOME := "Renn: People keep arriving who say a stranger shouted at them. Do not stop."
const WARNED_MANY := "Renn: We had to open a second lane because of you."
const NEARLY_OUT := "Renn: There is a lamp on the road below us. If that is you, keep walking."

## Goals by name: [title, detail with people, detail in an empty valley].
const GOALS: Dictionary[StringName, Array] = {
	&"readings": ["Read the tremor gauges", "%d of %d read. They blink, and the compass shows the nearest.", ""],
	&"green": ["Look at the green", "All the lines cross under the green in the middle of {town}.", ""],
	&"warn": ["Warn the town", "Something is building over the green. Press {shout} near people. Those who hear you start to leave.", ""],
	&"clear": ["Get clear of the green", "The cloud turns around one point, and that point is the green.", ""],
	&"away": ["Keep away from the green", "It strikes the same spot every time. Get people moving away from it.", "It strikes the same spot every time. Do not be there for the next one."],
	&"quiet": ["Use the quiet", "Get people out, find a roof, take what the supply boxes hold.", "Find a roof, and take what the supply boxes hold."],
	&"run": ["Get away from the green", "The ground is opening. Put distance and something solid between you and it.", ""],
	&"leave": ["Reach the {exit}", "County buses leave from there. Stay out of the lamps. You can still warn people on the way.", "County buses leave from there. Stay out of the lamps, and out of sight."],
	&"walk": ["Walk wherever you like", "Nothing will happen until you ask for it in the pause menu.", ""],
}
