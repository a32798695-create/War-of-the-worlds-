# Machine team: working notes

Branch: `worktree-agent-a6b5032cc1c11c294` (based on 64a8efa).

## Design decisions
- Model generated in `tools/tripod/` (bpy/mathutils + numpy): `harrow_spec.py` dimensions, `meshkit.py`
  primitives, `harrow_leg.py`, `harrow_body.py`, `harrow_bell.py`, `build_harrow.py` -> `models/tripod/harrow.glb`.
  Build: `tools/common/heavy.sh /opt/art/bin/python tools/tripod/build_harrow.py` (`--fast` = few AO rays).
- Flat skeleton: 78 bones without parents, rest basis = yaw only (legs) or identity (body). Pose = global.
  One leg mesh is used by three skins. Nodes `Leg{0..2}_L{0..3}`, `Body_L{0..3}`; HarrowModel picks LOD per part.
- One material (`harrow_hull.gdshader`), texture arrays (`make_textures.py`). Vertex data: COLOR = AO, wear, soot,
  soil; CUSTOM0 = layer, glow group, rest xy; CUSTOM1 = rest z, seed. Glow 0-7 slits, 8 core, 9 rings, 10/11 lamps.
- Motion: compact `HarrowPose` simulated in physics ticks, blended per rendered frame, solved by `HarrowRig`.
  The emergence produces the same pose from progress, so handover is seamless.

## State
- [x] model v1, textures v1, hull shader v1
- [ ] rig, locomotion, effects, weapon, AI, emergence, sound, tests
