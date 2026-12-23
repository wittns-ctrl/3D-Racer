# Racing Game

A 3D racing game made with Godot 4.7.1 and GDScript. The owner is a beginner
on Fedora KDE Plasma, so explain things simply and give exact steps.

## Goals
- Version 1: one fun, drivable car in a flat test area with ramps and cones.
- Later, only when asked: tracks, laps, opponents, sound, menus, real models.

## Rules
- Build only what was asked for. Suggest extras; don't add them.
- GDScript only, with static types. Tabs for indentation.
- Put tunable values in `@export` variables with a `##` comment, so they show
  up in the Inspector with a tooltip.
- Read input through Input Map actions, never through hard-coded keys.
- Keep scenes small and reusable, and keep code simple and readable.
- Never change global Git settings. Models, textures and audio go through LFS.
- Commit `.uid` and `.import` files. Never commit `.godot/`.
- Before committing, run the project from the terminal and fix errors and warnings.
- Add every downloaded asset to `CREDITS.md` with its source, author and license.
- The car model is CC BY-NC-SA 4.0, so the game must stay non-commercial.

## Layout
- `scenes/`: `main` (road circuit), `test_area` (grid floor with ramps and
  cones), `daylight`, `car`, `cone`, `ramp`
- `scripts/`: one script per behaviour
- `materials/car/`: car paint, glass, metal and so on. The model uses these files
  through its import settings, so edit them here
- `materials/track/`: road, curbs, barriers and grass
- `shaders/`: road, curbs, grass, sky and test grid
- `assets/`: downloaded models, sky and textures (keep their license files)

## Conventions
- The car's front is **+Z** (VehicleBody3D drives towards +Z), so left is +X.
- Units: metres, kilograms, seconds. Speeds in the Inspector are km/h.
- Physics engine: Jolt, with physics interpolation on. Move things in
  `_physics_process`, and call `reset_physics_interpolation()` after a teleport.
- Wheel settings are set every physics frame by `car.gd` from the car's
  Inspector values, so change grip on the Car node, not on the wheels.
- `car_model.gd` moves the visible wheels to match the physics wheels. It is
  only for looks; collision shapes and handling live in `car.tscn` and `car.gd`.
- `scenes/daylight.tscn` holds the sky, sun and tonemapping. Every map should use
  it. The Sun is aligned with the sun in the HDRI, so if you turn one, turn both.
- `scripts/track.gd` builds the whole circuit from the Track node's path, in the
  editor and in the game. Never save its generated children into the scene.
- The road surface is at height 0, and the grass is drawn 3 cm lower.
- PNGs made with ImageMagick can carry a gAMA tag that makes Godot change their
  values. Remove it from normal and roughness maps.
- `scripts/graphics_quality.gd` (on the Daylight scene) sets Low, Medium and High.
  The owner's laptop has Intel Iris Xe graphics: SSAO, glow, MSAA and SSR each
  cost far more than grass or shadows. Measure with GPU time, not only FPS.
- F1, F2, F3: graphics quality. F4: FPS counter.

## Commands
- Play: `godot --path .`
- Play the old test area: `godot --path . scenes/test_area.tscn`
- Open the editor: `godot -e --path .`
- Import and check for errors: `godot --headless --path . --import`
- Short run without a window: `godot --headless --path . --quit-after 300`
