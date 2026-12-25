# People and crowd: state and decisions

`scenes/humans/population.tscn` holds everybody in the valley: 3600 people as rows of
numbers, of whom the nearest twelve are shown with a skeleton and the rest by three
instanced figures. Sources and licences: `docs/credits/humans.md`.

## How it works

| Part | Where | What |
|---|---|---|
| Records | `crowd_state.gd` | 20 floats per person: from, to, start, seconds, two clips with their phases, how dark it is where they are. Written only when somebody decides something; the shader works out place and pose in between, so a person who walks costs nothing until the stretch ends. |
| Places | `crowd_place.gd` | Ways, spots, doors and the way out of one settlement; street corners to meet at. |
| Afternoon | `crowd_daily.gd` | Strolls, errands, talks in a ring with one speaker at a time, work, time indoors (55 %). |
| Benches | `crowd_benches.gd` | Two seats each: walk to the front, turn round, sit down; up and a step forward before anything else. |
| Stalls | `crowd_stalls.gd` | Those who sell stand behind their counter, others come to look and buy; people line up in front of a carousel, a match, an old wall. |
| Storm | `crowd_storm.gd` | Looking up, pointing, going in when the wind rises, flinching, the ring of the curious, stepping back. |
| Fear | `crowd_fear.gd` | Seven tempers, fear per person and in the air, running along the ways away from the nearest machine, doors, cowering. |
| Together | `crowd_together.gd` | Somebody trips, a helpful one stops and pulls them up; small groups crouch in the sheds and barns the map calls shelters. |
| Leaving | `crowd_leaving.gd` | Each settlement gives itself up some time after the first machine; its people walk to the evacuation site and round any machine in their way, and wait there together as long as somebody looks on. |
| Ways round things | `crowd_guides.gd` | Eight `NavigationAgent3D` for people who leave the pavement within 40 m of the player: fleeing, to a door, a shelter, somebody who fell, or home through the garden. |
| Drawing | `crowd_renderer.gd`, `shaders/humans/crowd*.gdshader*` | Sorts ten times a second into near (24 m), middle (60 m) and far (210 m) figures and shadows: one draw call each. |
| Near people | `crowd_avatars.gd`, `civ_avatar.gd`, `civ_look.gd` | A pool of skeletons with AnimationTree, blinking, glances, a look at the player, hands that open and close. |
| Single figures | `civ_wardrobe.gd`, `civ_figure.gd`, `civ_pose.gd` | Somebody to pose from outside (`PersonFigure`): the player as the camera behind sees them, drivers. Two movements blend over the whole body, a third moves only the arms; feet on uneven ground, led hands, a turned chest, a look. About 0.04 ms per picture; a still one costs nothing. |
| At home | `crowd_rooms.gd` | When a house is set up for the player, whoever is indoors there sits, stands or looks out of a window in its rooms; neighbours from farther away fill it up to the number that belongs to this house (0 to 3), three houses in ten are empty. They turn to whoever comes in, duck when it gets loud, and people who flee through the door are inside. For everything else they stay "inside a house". |
| Capture | `crowd_dissolve.gd` | Sixteen slots of figures that turn into motes, one light. |
| Saving | `crowd_memory.gd` | Who is gone, the people near the player, counts and clocks: a few kilobytes. |

The people themselves come from `tools/humans/build_people.py` (`models`, `clips`,
`export`) and then `tools/humans/build_resources.gd`. The raw sources are not in the
repository; without them the finished files in `models/`, `textures/` and
`animations/humans/` stay as they are.

The movements only single figures need (crouching, sprinting, jumping, swimming, climbing into a
car, the wheel, throwing, calling, drinking) are made apart: `build_people.py moves` writes
`tools/humans/_cache/moves.bin`, `tools/humans/build_moves.gd` turns it into
`animations/humans/moves.res` without touching the people. Two are captured (standing, sprinting),
the others are composed from keys in `tools/humans/people/moves.py` with the feet and hands led.

## Decisions

- A figure exists only dressed. The function that reads the base mesh returns garments,
  head, neck and hands and nothing else; skin pictures are cut down to face, ears, neck
  and hands before anything else sees them. Adults from 20 to 75 only.
- Pictures hold light and shade around one half; colours come from a row per person
  (top, second colour, trousers, shoes, skin, hair, hat, accent). 18 outfits and
  20 heads give far more people than that. Nobody wears the colour of their own skin
  (`CrowdLooks.is_like_skin`): brown trousers looked like bare legs from a few metres away.
- Cloth and hair have little gloss (`SPECULAR` 0.15 to 0.2). At the engine's usual value a low sun behind
  somebody drew them round with white wire.
- Decisions are filed by time in a ring of slots of 0.05 s. Ten are taken per step, up to 26 when
  somebody has to wait; the graphics setting changes how many are detailed, never how many exist.
- The three crowd figures share one mesh per level. Where a point lies on each outfit
  and head stands in one small float picture, read with `texelFetch`.
- Clip phases follow the metres walked, so feet do not slide (checked in a test).
- Nobody stops for a talk on asphalt or in a wall. Doors are walked through while somebody looks on;
  farther away people simply go in.
- Where no camera is within 330 m, people on the road decide only every 26 m, and only
  where the road runs straight: who cuts a corner ends up in a house.
- A search on the walking map looks at every polygon of it (19,000 round Fennick: about
  1 ms), so an agent asks only when a ray at knee height finds something in the straight
  way, and at most one agent per picture. Without an answer (cell not loaded) people go
  straight, as they do everywhere else. No avoidance simulation.
- Who left the road because of a machine comes back to it at the nearest point ahead.
  Going back to where they left it kept half the village from ever getting away.

## Looking at people

    tools/humans/look.sh [--stage] --shots=/abs/shots.json --out=/abs/dir

`find` picks a scene by itself (`chat`, `walk`, `sit`, `flee`, `leave`, `up`, `help`,
`busy`, ...), `lineup` puts chosen outfits and heads in a row (`way` turns it, for instance against the light), `levels` draws one moment
with each level of detail, `share` prints what the people add to the picture. `tests/unit/test_humans_valley.gd`
prints how many people are out in the village at each stage of the story.

## Measured (24 December, 3600 people, MEDIUM, shadows included)

| | Fennick, afternoon | Invasion, people running | Limit |
|---|---|---|---|
| Draws | 18 and 44 | 34 and 43 | 90 |
| Triangles | 30 k and 70 k | 59 k and 60 k | 90 k |
| People within 120 m, in sight | 180, 59 and 143, 30 | 90, 20 and 102, 30 | |

Two views each. The whole game's work for a phone's picture (95 of 100 stay below) went from
2.3 to 2.5 ms in the afternoon and from 3.4 to 3.7 ms in the invasion when the valley grew from
2400 to 3600 people (taking turns with the older state on the same day, for the machine it is measured on is
not always equally fast); the budget is 4 ms.
In the first minute of the invasion no decision was late.
The crowd alone took 0.28 ms in the afternoon and 0.47 to 0.89 ms in a panic with 2400 people and
was not measured by itself since; nor were LOW and HIGH.

## Next

- Walkers near the camera step aside for each other (`CrowdDaily.past_others`). Several who join
  the same talk at once, and people running away, still pass through each other now and then.
- Rubber boots fade into the trousers on the simpler figures (colour per point only).
- Both hands point when somebody points.
- The pavement network brushes the corner of a house in Fennick between (-34, 680) and
  (-38, 667); that is in the tables of the world.
