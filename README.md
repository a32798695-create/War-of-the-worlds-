# Hollow Ground

An original first-person invasion game for phones, made with Godot 4.8.

Something has been asleep under the Corrow Valley for a very long time. One autumn
afternoon the sky goes black, lightning strikes the same patch of ground 26 times,
and three minutes later the ground opens. You cannot fight what climbs out. Explore,
watch, warn people, hide, and get out.

Story, machine, places, sounds and pictures are original work. Nothing is taken from
a film, series or other game.

> **In development.** What works today, what is missing and what has never been tried
> is at the end of this page.

## Play on an Android phone

1. Copy `HollowGround.apk` to the phone and open it.
2. Android asks whether this source may install apps. Allow it, then install.
3. Hold the phone sideways. A pair of headphones is worth it.

You need Android 7 or newer and a phone with Vulkan 1.1, which means most phones since
about 2019. 4 GB of memory or more is recommended. The game picks its picture quality
from the phone's graphics chip at the first start and lowers the resolution by itself
when the phone gets warm. If it still stutters, set **Settings, Graphics, Quality** to Low.

### Tell us how it ran

Nobody has measured this game on your phone model yet. After playing, open
**Settings, Test report** and tap **Copy**: it holds the phone model, the pictures per
second in every part of the story, the memory used and any errors, and nothing else.
The game never sends it anywhere. If the game ever dies, the report appears by itself at the
next start.

## Play on an iPhone or iPad

Apple only lets Xcode on a Mac put an app on an iPhone, signed with your own developer
account. The project prepares everything up to that point:

```
TEAM_ID=ABCDE12345 tools/common/package_ios.sh
```

Open `build/ios/HollowGround.xcodeproj` on the Mac, choose your team under *Signing &
Capabilities*, connect the iPhone and press *Run*. An iPhone XS or newer is needed.

## Controls

| Touch | |
|---|---|
| Thumb on one side | Walk. Push past the ring to run, and you keep running. Tap to stop. |
| Thumb on the other side | Look around, anywhere on that half |
| Buttons | Jump, crouch, use, field glasses, map, pause |
| Field glasses | Tap to raise them, hold for a quick look, pull two fingers apart to come closer |
| Only when useful | Lamp in the dark, flare, shout to people in danger, drink when out of breath |

Size, strength, look speed and left-handed play are under **Settings, Touch**. A
gamepad or keyboard works too and hides the touch controls while you use it.

The story takes about a quarter of an hour, from the first gauge to the road out of the
valley. In **Free Roam** nothing happens until you let it begin from the pause menu.

The game saves itself. When a call comes in or the phone closes the app, choose
**Continue** in the menu and you stand where you stood, at the same second.

## Build it yourself

You need [Godot 4.8 stable](https://godotengine.org/) (the standard version) with its
export templates. On Linux, `godot` must be on the path.

```
tools/common/import.sh                 # once, and after adding files
godot --path .                         # play on this computer
godot --path . -- --chapter=storm      # start later: lightning, wait, emergence, invasion
tools/common/package_android.sh        # makes build/phone/HollowGround.apk and checks it
```

The package script signs with a test key unless you name your own
(`GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER`, `_PASSWORD`). A phone only accepts an
update that is signed with the same key as the first install, so keep one key.

## Check it

| Command | Does |
|---|---|
| `tools/common/check.sh` | Loads every script, shader, scene and resource |
| `tools/common/test.sh [filter]` | Automatic tests |
| `tools/common/playthrough.sh` | A computer player plays the story to the end and reports where it got stuck |
| `tools/common/soak.sh` | Runs the whole event and checks its clock: 26 strikes, 180 s, 120 s |
| `tools/common/perf.sh` | Time and memory per picture, against what a phone can take |
| `PHONE=1 tools/common/shot.sh ...` | Pictures in a phone's screen shape, with their cost |
| `tools/phone_chip/run.sh tools/common/shot.sh ...` | The same pictures as a phone's graphics chip would draw them, with its short numbers and limits |
| `tools/common/listen.sh --chapter=storm --phase=3 --out=/file.wav` | Records what the player hears and prints how loud it is, also on a phone's speaker |
| `tools/common/storyboard.sh /folder` | A picture every few seconds of a story that plays itself |
| `tools/common/memory.sh` | What fills the graphics memory, largest first |
| `tools/common/test_export.sh` | Plays the exported game, the way a phone gets it |

How the game is put together, who owns which files and what a phone can take is in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Sources and licences

Models, textures, sounds and music were made for this game by the scripts in `tools/`.
Faces and garments start from free MakeHuman data, and the way people move from a free
motion capture library. Everything that comes from elsewhere, and under which licence, is
listed in [docs/credits](docs/credits).

## State of things

- **Never tried on a real phone.** The package is built, signed and checked, and the
  pictures and measurements come from the same renderer on a computer. How fast it runs
  and how it feels on a phone is still unknown.
- **Working:** the whole story from the first gauge to the way out. The valley with its
  villages, towns, industry, farms, roads, lakes and forests, an autumn fair, a castle ruin, an
  airfield; 3600 people who go about their day, take fright, hide and flee; wind, rain, fog,
  day and night, and the storm with its 26 strikes; the machine that climbs out of the ground
  for two minutes, walks on three legs, searches, hunts and burns, and houses that fall in
  when they have burnt through; touch controls, menus, saving.
- **Nobody has listened to the sounds yet.** They were made and checked by numbers.
- **Known weaknesses:** only people close by step aside for each other and have real faces.
  Bark and hedge leaves are blurred up close. Halls, towers and churches burn but never fall.
  Beyond the edge of the valley there is nothing.
  Nobody has played it through by hand on a touch screen: the story is walked by a computer
  player after every change.
