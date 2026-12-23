# People and crowd: state and decisions

`scenes/humans/population.tscn` holds everybody in the valley: 2400 people as rows of
numbers, of whom the nearest twelve are shown with a skeleton and the rest by three
instanced figures. Sources and licences: `docs/credits/humans.md`.

## How it works

| Part | Where | What |
|---|---|---|
| Records | `crowd_state.gd` | 20 floats per person: from, to, start, seconds, two clips with their phases. Written only when somebody decides something; the shader works out place and pose in between, so a person who walks costs nothing until the stretch ends. |
| Places | `crowd_place.gd` | Ways, spots, doors and the way out of one settlement; street corners to meet at. |
| Afternoon | `crowd_daily.gd` | Strolls, errands, benches, talks in a ring with one speaker at a time, work, time indoors (55 %). |
| Storm | `crowd_storm.gd` | Looking up, pointing, going in when the wind rises, flinching, the ring of the curious, stepping back. |
| Fear | `crowd_fear.gd` | Seven tempers, fear per person and in the air, running along the ways away from the nearest machine, doors, cowering. |
| Leaving | `crowd_leaving.gd` | Each settlement gives itself up some time after the first machine; its people walk to the evacuation site and round any machine in their way. |
| Drawing | `crowd_renderer.gd`, `shaders/humans/crowd*.gdshader*` | Sorts ten times a second into near (24 m), middle (60 m) and far (210 m) figures and shadows: one draw call each. |
| Near people | `crowd_avatars.gd`, `civ_avatar.gd`, `civ_look.gd` | A pool of skeletons with AnimationTree, blinking, glances, a look at the player, hands that open and close. |
| Capture | `crowd_dissolve.gd` | Sixteen slots of figures that turn into motes, one light. |
| Saving | `crowd_memory.gd` | Who is gone, the people near the player, counts and clocks: a few kilobytes. |

The people themselves come from `tools/humans/build_people.py` (`models`, `clips`,
`export`) and then `tools/humans/build_resources.gd`. The raw sources are not in the
repository; without them the finished files in `models/`, `textures/` and
`animations/humans/` stay as they are.

## Decisions

- A figure exists only dressed. The function that reads the base mesh returns garments,
  head, neck and hands and nothing else; skin pictures are cut down to face, ears, neck
  and hands before anything else sees them. Adults from 20 to 75 only.
- Pictures hold light and shade around one half; colours come from a row per person
  (top, second colour, trousers, shoes, skin, hair, hat, accent). 18 outfits and
  20 heads give far more people than that.
- Decisions are filed by time in a ring of slots of 0.05 s, at most 26 are taken per
  step; the graphics setting changes how many are detailed, never how many exist.
- The three crowd figures share one mesh per level. Where a point lies on each outfit
  and head stands in one small float picture, read with `texelFetch`.
- Clip phases follow the metres walked, so feet do not slide (checked in a test).

## Looking at people

    tools/humans/look.sh [--stage] --shots=/abs/shots.json --out=/abs/dir

`find` picks a scene by itself (`chat`, `walk`, `sit`, `flee`, `leave`, `busy`, ...),
`lineup` puts chosen outfits and heads in a row. `tests/unit/test_humans_valley.gd`
prints how many people are out in the village at each stage of the story.

## Next

- Stumbling and being helped up; shelters as places to hide.
- Steering between walkers who meet head on.
- Brows a little stronger, brown eyes less red.
