# Asphalt Redline

A 3D racing game made with Godot 4.7.1 and GDScript. The owner is a beginner
on Fedora KDE Plasma, so explain things simply and give exact steps.

## Goals
- Done: one drivable car, a realistic road circuit, lap timer, speedometer,
  engine and crash sounds, slippery grass, a pause menu, three opponents, a race
  with countdown, places, laps, results and a map, a main menu, and the first
  test area.
- Done: twenty-six cars, fourteen tracks and five camera views.
- Done: settings, controls, a championship, medals and cars to unlock.
- Done: spectators, scenery on every track, believable crashes, and customizing cars.
- Done: day and night, with street lamps and headlights.
- Done: a version for everyone, for Linux, Windows and Android.
- Done: realistic tyres, suspension, engine and gears with natural drifts, traffic, and realistic roads, paint and evening light.
- Done: a website for the game, in `docs/`.
- Later, only when asked: more tracks and cars.

## Rules
- Build only what was asked for. Suggest extras; don't add them.
- GDScript only, with static types. Tabs for indentation.
- Put tunable values in `@export` variables with a `##` comment, so they show
  up in the Inspector with a tooltip.
- Read input through Input Map actions, never through hard-coded keys. Players can
  change them: add new driving actions to `Controls.NAMES`, and get the name of a key
  for messages from `Controls.get_hint()`.
- Keep scenes small and reusable, and keep code simple and readable.
- Never change global Git settings. Models, textures and audio go through LFS.
- Commit `.uid` and `.import` files. Never commit `.godot/`.
- Before committing, run the project from the terminal and fix errors and warnings.
- Add every downloaded asset to `CREDITS.md` with its source, author and license.
- The car model is CC BY-NC-SA 4.0, so the game must stay non-commercial.

## Layout
- `scenes/`: `main_menu` (the game starts here), `main` (the race), `circuit`
  (track and ground, shared by the menu and the race), `test_area` (grid floor with ramps and
  cones), `daylight`, `hud`, `pause_menu`, `results_screen`,
  `settings_screen`, `controls_screen` (both opened from the main and pause menus),
  `car`, `opponent` (inherits `car`), `cone`, `ramp`
- `scenes/tracks/`: one scene per big circuit: its model, route, start line and speed
- `scripts/`: one script per behaviour
- `resources/cars/`: one file per car (`CarSpec`): model, speed, grip, size, camera
  places. `car_list.gd` lists them for the menu, with the ranges for the menu's bars
- `resources/tracks/`: each track's route (Curve3D), used by its scene and the menu's map
- `resources/ui_theme.tres`: how every button looks. `MainButton` is the red one
- `assets/logo/`: the logo (menu and start-up screen) and the window icon. It is made for
  dark backgrounds
- `materials/car/`: car paint, glass, metal and so on. The model uses these files
  through its import settings, so edit them here
- `materials/track/`: road, curbs, barriers (`barrier_paint`) and grass
- `shaders/`: road (`road` for the home circuit, `track_road` for the others, both with
  `asphalt.gdshaderinc`), tyre rubber, car paint, car lamps, curbs, grass, sky and test grid
- `tools/`: Blender scripts that make models
- `docs/`: the website (GitHub Pages): `index.html`, `style.css`, `site.js`, the lists in `data.js`, `glass.js`, and
  pictures in `img/`. Godot skips it (`.gdignore`)
- `assets/`: downloaded models, sky and textures (keep their license files)

## Conventions
- The springs, tyres and engine are realistic, but steering, corners and drifts are
  arcade-like, as in Asphalt 8 (the owner asked for both). `Car` is a RigidBody3D with four `CarWheel` nodes, and calls these in
  each physics step: `Powertrain` (engine, clutch, gears, drive split, differential),
  `DriverAssists` (steering, counter-steer, traction control, spin help) and `CarDynamics`
  (springs, roll bars, tyres, brakes with ABS, air). Tune them in the Inspector of
  `car.tscn`. `CarDynamics` does 3 smaller steps in each physics step.
- The brake key brakes in any direction (also after a spin). The car only reverses when it
  stands still: on a new press at once, or after holding on for `Car.REVERSE_DELAY`.
  `CarDynamics.abs_slip` sets how well the car steers while braking.
- The brakes are like in Formula 1 (the owner's wish): `CarDynamics.get_brake_help()` makes them stronger
  the faster the car goes. 100 to 0 km/h takes about 15 m, 200 to 0 about 50 m. Rivals and the driving
  line use it too (`RacingLine.get_speeds`). More brakes at the rear in corners would start a slide.
- The brake key only brakes, also while steering (the owner's wish). The drift key
  (`handbrake`, Space) works like in Asphalt 8 (`EasyDrift`): tap it while steering above
  50 km/h, and the drift keeps its speed until you straighten, tap again or brake. Without
  steering, or when slow, it is a real handbrake. It is off for the rivals (`enabled` in
  `opponent.tscn`). `handling.is_drifting` notices every slide, for sounds and smoke.
- Steering is like in Asphalt 8 too: quick (`DriverAssists.turn_in_time`), and
  `CarDynamics.corner_help` lets every car corner tighter than real tyres can. Rivals use a
  part of that (`GameSettings.RIVAL_CORNERS`), and so does the braking line (`corner_trust`).
- `CarDynamics` only pushes with impulses. Never set a moving car's `linear_velocity` in the
  game. Tests that do must also set every wheel's `spin_speed`, or the car skids.
- The nitrous (`Powertrain.has_nitrous`) is off: the owner had nitro removed. It has no
  gauge on the screen and no row on the controls page.
- Track models are made of flat pieces with hard edges. `CarDynamics.tyre_softness` and
  `biggest_step` smooth them, so that every road feels like the home circuit.
- `Track.get_surface()` tells what a wheel stands on: asphalt, puddle, kerb, dirt (grass and
  gravel) or air. Puddles are worked out in `puddles.gd`, a copy of the shader's `water()`:
  change both together.
- `track_import.gd` finds kerbs, gravel and solid rails in the decor (`BARRIERS`) by material name. After changing it, delete the
  tracks' `.md5` files in `.godot/imported` and touch the `.gltf` files, or nothing happens.
- The car's front is **+Z** (VehicleBody3D drives towards +Z), so left is +X.
- Units: metres, kilograms, seconds. Speeds in the Inspector are km/h.
- Physics engine: Jolt, with physics interpolation on. Move things in
  `_physics_process`, and call `reset_physics_interpolation()` after a teleport.
- Grip is `front_grip` and `rear_grip` on the Car (from its `CarSpec`) times
  `CarDynamics.grip_scale`.
- `car.tscn` is the LaFerrari. Other cars change it when they load, from their
  `CarSpec`. New models need nodes named Body, WheelFL, WheelFR, WheelRL, WheelRR
  and optionally CaliperFL and so on, with the front towards +Z, the ground at
  height 0, and the middle of the wheelbase at the origin.
- Every car has its own speed and engine (the owner's wish): `top_speed`, `engine_power` and the Engine group of its
  `CarSpec` (redline, gears, `torque` = where in its revs it is strong). Electric cars have one gear and no clutch.
  Below about 100 km/h grip limits the start, so more `engine_power` than about 4800 changes little.
  After changing a car, run `tools/measure_cars.gd`: it gives the `sprint_time` for the `CarSpec` (the menu's
  Acceleration bar) and the pace for `CarList.ALL`. LaFerrari is the reference for the medal times: leave it as it is.
- Rivals drive their own cars at their own speed, with the brakes and grip of the player's car. `GameSettings.pick_rivals()` takes
  cars of about the same pace, and `MOST_SPEED_DIFFERENCE` and `MOST_SPRINT_DIFFERENCE` keep them close enough
  to the player's car for a fair race.
- `follow_camera.gd` has five views, changed with the `change_camera` action (C).
- `cockpit.gd` (added by the camera, on only in the driver's view) brings the live gauges
  (`gauges.gd`, five styles), a soft light and, for some cars, a whole
  interior. Each car's settings are in the Cockpit group of its `CarSpec`.
- Interiors are made by `tools/build_cockpits.py`. Change the script, not the .glb files, and
  run it with `blender -b --python tools/build_cockpits.py -- gallardo` (or other names). The
  Audi, Skyline, Cutlass, Gallardo and Cybertruck always show theirs
  (`is_interior_always_shown`). The Skyline's wheel is on the right (`cockpit_view.x` below 0).
- The Kia's model may not be shared: Git ignores `assets/cars/kia_k4/`. `CarList` and `TrackList`
  leave out every car and track whose files are missing (`NOT_ON_GITHUB` names the models Git
  ignores). Their `names`, `paths` and so on hold only what this copy has.
- `driver.gd` is the driver you see in that view: gloved hands on the wheel, arms, body and
  legs. It bends the arms itself, and finds the rim by looking at the wheel's model. In tight
  turns the hands let the wheel slide through. The model is made by `tools/build_driver.py`: a real hand
  (`tools/driver_hand.json`, from MakeHuman, CC0) that `driver_grip.py` bends around the rim, with a glove whose
  leather, seams and stitches are drawn into pictures. Its `WRIST` has to be the same in `driver.gd`. The
  pictures next to the model come out of the `.glb` at import: change the script, not them.
- `steering_wheel_cutter.gd` cuts the steering wheel out of the other models at import. A new
  car needs its wheel's place there. After changing it, delete the cars' `.md5` files in
  `.godot/imported` and touch the `.gltf` files. `CarModel.steering_ratio` sets how far it turns.
- Names of parts in a model may not end in `col`: Godot makes those solid, and the car then stands on them
  and can't drive (the RX-7's `Calip_Col`). Name each mesh like its node.
- A car that is only looked at (the menu) must have `freeze` on, or it sinks into the road.
- `car_model.gd` moves the visible wheels to match the physics wheels. It is
  only for looks; collision shapes and handling live in `car.tscn` and `car.gd`.
- Restart works by calling `restart()` on everything in the `restartable` group.
  Give anything that moves or keeps score a `restart()` and add it to the group.
- `scenes/daylight.tscn` holds the sky, sun and tonemapping. Every map should use
  it. The Sun is aligned with the sun in the HDRI, so if you turn one, turn both.
- `scripts/track.gd` builds the whole circuit from the Track node's path, in the
  editor and in the game. Never save its generated children into the scene.
- `track.gd` builds the home circuit. The others are `ModelTrack` scenes: a model
  and a route (Curve3D along the middle of the road, with heights). `track_list.gd`
  lists them, and `race_scene.gd` swaps in the chosen one and fills the grid.
- Track models have parts named Road_, Ground_, Solid_, Decal_ and Decor_.
  `track_import.gd` gives the first three collision, and puts Road parts in the
  `road_surface` group, which is how wheels know road from grass there.
- Tracks can raise the top speed (`speed_boost`) and make rivals more careful
  (`rival_corner_grip`, `rival_braking`). Rivals also slow down for hilltops.
- A car that jumps more than 150 m along the lap took a shortcut: `race.gd` puts it
  back after 2 seconds. Tests that move cars must switch off Race first.
- On the home circuit, the road surface is at height 0, and the grass is drawn 3 cm lower.
- PNGs made with ImageMagick can carry a gAMA tag that makes Godot change their
  values. Remove it from normal and roughness maps.
- `Track.is_on_road()` tells road from grass on the home circuit.
  A car with no Track set has full grip everywhere, as in the test area.
- Every car has its own six engine loops in `assets/audio/engines/<car>/`, made by `tools/build_engine_sounds.py` from
  how the real engine is built (cylinders, firing order, pipes, turbo). Change the script, not the files:
  `python3 -I tools/build_engine_sounds.py supra`, then import. Run it too after changing `idle_rpm` or `redline_rpm`. The shares of the
  redline in it and in `engine_sound.gd` must be the same. A new car needs an entry there. The Kia uses the owner's
  real recording (`assets/audio/engine_*.wav`). `balance()` keeps one tone from drowning the others.
- `opponent_car.gd` extends `car.gd` and only replaces `_read_controls()`, so
  opponents have the same physics as the player. They follow `RacingLine`, which
  `Track` works out from its path. Set each one's `pace` in `main.tscn`. The
  opponents lap in 29.2, 30.3 and 30.9 s on Medium without traffic, against LaFerrari (33.5 on Easy, 27.1 on Hard). The owner's best lap of 26.79 s is
  from the older arcade driving.
- R (`reset_to_road()`) puts the player back on the nearest free part of the road, facing
  forwards. On maps without a track it only turns the car upright.
- In a race the HUD's big clock is the race time since GO. The lap time is below it.
- Godot's own `ui_accept` and `ui_cancel` have no gamepad buttons, so the Input Map adds
  A and B to them for the menus.
- Low and Medium limit the 3D view to 720 lines, so fullscreen stays fast.
- The menu has six pages: home, car, customize, track, race and championship. `main_menu.gd` shows one at a time.
- Time gaps come from `Race.get_gap()`, which compares when two cars passed the same place.
- `tire_effects.gd` (on every car) measures how much the tyres slide, and draws smoke and
  marks. `tire_sound.gd` and `vibration.gd` use its numbers. None of it affects handling.
  Slip 1 is the most grip, and `slide_start` keeps normal corners quiet. A sudden turn
  hardly slides, so `DriverAssists.flick` adds the squeal.
  The owner wants squeal only in drifts, sudden turns and spins, not in normal corners.
- `CarTelemetry` (in `main.tscn`) turns the player's car into numbers from 0 to 1: revs, load,
  speed, turbo, slip, surface, tunnel. `RaceAudio` uses them to turn the music down in loud
  moments, to add tunnel echo, and to play the extra layers (turbo, blow-off, grass,
  kerb). Those have empty slots in the Inspector: the owner has no sounds for them yet.
- Audio buses (`default_bus_layout.tres`): Engine, Effects and Rivals -> World -> Master, and
  Music -> Master. A limiter on Master stops clipping. The settings change Master and Music.
- Settings: `GameSettings.SETTINGS` lists every one with its range, and `PAGES` in `settings_screen.gd` shows
  them on four pages. A new one needs both, and a variable in `GameSettings`. `apply()` changes sound,
  screen and stick; everything else reads the settings itself. ABS, traction and stability control
  are only for the player's car (`Car._follow_settings`), never for the rivals. Write speeds with
  `TextFormat.speed()` and `speed_unit()`, because players can choose mph.
- `MenuSounds` is an autoload that gives every button a sound.
- `Progress` counts stars: medals (from the saved best laps and `TrackList.medal_times`),
  first wins and the championship. `CarList.stars_needed` says how many unlock each car (fewer in the
  public version, which has fewer tracks).
  Rivals may drive locked cars.
- `Championship` holds and saves the championship: one race on every track. `results_screen.gd` records each
  race and leads to the next one.
- Motegi, Snow Pass, Highway Loop and Motor City are made by `tools/build_tracks.py` from the
  downloaded models (one name and folder at a time). Change the script, not the models. After
  changing a route, run it and `tools/place_people.gd` again. For the two made-up laps, the
  script also writes the route.
- Motor City's model comes from a commercial game: Git ignores `assets/tracks/motor_city/`. Its download is
  gone, so change the built model with `python3 -I tools/build_tracks.py motor_city_again x`. That runs
  only `clear_city`, which takes everything off the street and builds the red and white barriers. The model
  from before that is in `build/backup/` (not in Git either).
- Yas Marina, Fuji, the Circuit of the Americas (`cota`) and Monza are made by `tools/build_circuits.py` from the
  downloaded models: `python3 -I tools/build_circuits.py monza <folder>`. It finds the route by itself
  (`trace_circuits.py`), from rough points in the `Plan` of each track. The first word of a material's new name
  says what it is: `ROAD_`, `PAVE_`, `KERB_`, `GRAVEL_`, `GRASS_`, `FENCE_`, `SEAT_` (people sit there), `ROOF_`.
  Holes in the model's road go in `holes` of its `Plan`, and materials that mix road with other
  things in `mixed`. After it: `build_barriers.py`, import, `place_people.gd`. The models are in the zips in the owner's
  Downloads folder. They look like tracks from commercial games, so Git ignores them, and also the Ferrari FXX K,
  the Leaf Nismo, and six of the seven cars added after them (only the Supra may be shared).
- Saved stars and best laps go by the place in `CarList.ALL` and `TrackList.ALL`: add new ones at the end.
- Every track has one red and white barrier on each side, with nothing in front of it (the owner's
  wish). `TrackBarrier` builds it when a track loads, from a line of points: the home circuit makes its
  own (`barrier_gap`), Motor City has it in its model, and the other tracks have a `BarrierPlan` in
  `resources/tracks/barriers/`. `python3 -I tools/build_barriers.py spa` (or other names) makes those: it
  finds the last place where a car can stand (15 m at most), and lists the small things in the way, which
  `track_import.gd` leaves out. Run it after changing a route or a model, then import the track again
  (delete its `.md5`) and run `tools/place_people.gd`. The gravel of Spa has real holes in
  it: the barrier has to stay in front of them.
- Water: `water.gdshader`, with `sea`, `harbour` and `pond` in `materials/scenery/`, put on by
  `Scenery.BETTER`. Its waves only bend the light. `tools/draw_water.py` draws them, and the barriers' paint.
  Motor City's harbour is flat and just above its ground plane (`CITY_WATER`, `motor_city_water` in `build_tracks.py`).
- `ModelTrack._get_line_room` keeps the racing line away from barriers that are close to the road.
- Materials whose names start with `PAVE_` drive like a road but keep their own look
  (`ModelTrack.PAVEMENTS`). `Scenery.BETTER` swaps in the game's own materials by name, like the
  snow (`snow_ground.gdshader`: rock where the land is steep).
- A new track also needs medal times. Tests can run faster than real time with
  `--headless --fixed-fps 60`.
- Side offsets on the track are positive to the right.
- Every car is in the `cars` group.
  `race.gd` holds them (`held`) until GO, ranks them by metres driven, and sets
  `has_finished` on the player's car, which then brakes by itself.
- `GameSettings` holds the race choices, graphics, volume and fullscreen, and
  saves them in `user://settings.cfg`. `Controls` saves the keys in `user://controls.cfg`. Difficulty
  changes only how the rivals drive, never their cars: the `RIVAL_` tables there.
- Maps without a Race node
  leave `race` empty on the Hud, which hides the countdown, place and map.
- Sounds on opponents have `positional` on (see `car_sound.gd`).
- `Music.play(Music.MENU)` changes the music (`music.gd`, autoload `MusicPlayer`). The menu,
  `results_screen.gd` (race, win, results) call it. The Music slider sets the `Music` bus.
  Each `.ogg` loops from the `loop_offset` in its import settings; the win piece doesn't loop.
- The saves stay in the folder with the game's old name (`custom_user_dir_name` in
  `project.godot`). Don't remove that, or players lose their stars and best laps.
- `crash_sound.gd` reacts to sudden speed changes while the car's body touches
  something. Hard hits use a downloaded
  recording; light hits and scrapes were generated for this project.
- The best lap of each track is saved in `user://best_lap.cfg`. Run tests that drive laps with
  `XDG_DATA_HOME` set to a temporary folder, so they don't overwrite it.
- `scripts/graphics_quality.gd` (on the Daylight scene) sets Low, Medium and High.
  The owner's laptop has Intel Iris Xe graphics: SSAO, glow, MSAA and SSR each
  cost far more than grass or shadows. Measure with GPU time, not only FPS.
- C: camera view. L: headlights. B: look behind (hold). F1, F2, F3: graphics quality. F4: FPS counter (hidden at first).

- `traffic.gd` keeps a few ordinary cars (`TrafficCar`, group `traffic`) on the road ahead of
  the player and uses them again. They glide as frozen bodies, and only become real just
  before a hit. Get their speed with `Traffic.get_velocity()`. Off in the championship, and
  a choice on the race page (`GameSettings.traffic`).
- Never move a frozen body far in one step: the physics sweeps it there and it throws cars
  away at 500 m/s. Unfreeze it, move it, call `force_update_transform()`, freeze it again.
- Cars are also on physics layer 2, for the traffic's look ahead, and on render layer 2.
- The wheels you see follow the real road (`CarWheel.find_seen_lift`), because the soft tyres of
  the physics feel bumps later. A car's wheel radius in its `CarSpec` must match its model, or
  the wheels hover or sink. `car_shadow.gdshader` skips upright surfaces: a black tyre bottom
  looks sunk into the road.
- The dark patch under a car is `car_shadow.gdshader`, not a Decal: a Decal can't hide what
  the road reflects. Sun shadows are soft-edged (a sun with a size) only on High, because
  with fewer samples they show a grid of dots.
- `car_look.gd` improves the materials of every car model when it loads: paint, tyres, discs
  and lamps. It finds them by material name, so add the names of a new car's lamps there. Paint
  has to be called `paint` and window glass `glass`.
- `passing_sound.gd` plays the whoosh when two cars pass each other.
- Tar and rubber are only for looks. Puddles have less grip. `wetness` is on each big track's node, and in
  `materials/track/road.tres` for the home circuit.
- `road_reflections.gd` places the reflection probes. A tiny helper camera makes them take their
  pictures one after another, from the start line on. While the graphics chip is still preparing its
  programs (the first start on a computer), a picture can be broken and turns everything round the probe
  black. So the helper looks at two test balls, and nobody sees a probe before its picture is good. Test
  it with `MESA_SHADER_CACHE_DISABLE=true` and an empty `XDG_DATA_HOME`. A broken
  picture can be black or bright green. The helper camera has its own
  empty `Environment`, because with the real sky each frame takes 100 ms.
- The player's car is on `CarLook.INSIDE_LAYER` in the driver's view, so the lamps of the cars behind
  don't light the inside. New parts of the cockpit need that layer too.
- The light is golden hour: the tints are in the sky material and the Sun in `daylight.tscn`.
- Medium stays around 10 ms of GPU time on the owner's laptop (up to 12.5 ms at the home start line). High doesn't reach 60 FPS there.

- `crash_forces.gd` (`CrashForces`, one per car) keeps ordinary crashes on the ground: below 85 km/h
  of sudden speed change cars push and spin, and only above 150 km/h they may fly. The car's
  collision body has upright sides for the same reason: a wedge climbs under other cars.
- `car_damage.gd` (`CarDamage`, one per car, also in the traffic) dents, scratches and breaks the
  part of the car that was hit. It is only for looks. The dents are in a small picture that
  `car_damage.gdshaderinc` reads. A damaged car wears bending copies of its materials
  (`car_part.gdshaderinc`, and `CAN_BEND` in the paint and lamp shaders), which cost more to
  draw: never give them to whole cars. A new material feature has to be added to
  `_copy_material` too. A restart repairs the car; R doesn't.
- Surroundings of the big tracks: `scenery.gd` gives trees, grass, fences and land better
  materials when a track loads, by material name. `track_grass.gd` plants grass blades there.
- Surroundings of the home circuit: `home_scenery.gd` (in `circuit.tscn`) builds stands, pits,
  houses, pavement, hedges, boards and trees along the route. The models come from
  `tools/build_scenery.py`, their textures from `tools/draw_scenery_textures.py`, and the
  materials are in `materials/scenery/` (found by name, so keep `resource_name` in them).
- `people.gd` draws spectators and walkers in groups (MultiMesh), animated in `people.gdshader`
  with the poses of `people_poses.gd`. The models come from `tools/build_people.py`. They
  only stand behind something solid. A big track's places are in `resources/tracks/people/`,
  made by `tools/place_people.gd`: run it again after changing a track, and add the material
  names of its stands and banks there. The home circuit makes its own places.
- Customization: `CarStyle` holds the choices for one car (paint, finish, stripes, rims, brakes,
  windows, tyres) and saves them in `user://garage.cfg`. `CarStyler` puts them on the model.
  The names of a car's rim and caliper materials are in the Style group of its `CarSpec`: a
  new car needs them. Racing cars with a painted picture (`CarLook.LIVERIES`) also need
  `paint_key`, the main colour of that picture. Only the player's car has a style.
- Tyres change grip a little (`CarStyle.TYRE_GRIP`). Rivals always drive on road tyres.
- `StartLights` (home circuit) go out at GO.
- `DrivingLine` draws the dashes on the road: green, yellow = lift off, red = brake. It uses the
  speeds of `RacingLine.get_speeds()`, like the rivals. Off, Corners or Full in the settings.
- `PlaceTags` (in the Hud) draws the signs 1st, 2nd and so on above the other cars.
- `GameSettings.opponents` is 0 to 7 (single races). `main.tscn` has all seven rivals, and
  `race_scene.gd` takes away the ones that aren't wanted, before the scene is on screen.
  Don't add cars later: `Race` counts them when it is ready. The championship always has 3.
- The version for everyone (`export_presets.cfg`, feature `public`) leaves out what may not be
  shared: Ferrari 296, Mustang GT3, Kia, FXX K, Leaf Nismo, Viper, RX-7, DB12, P1, Huracan, GT-R GT1, Monaco, Nürburgring, Suzuka, Silverstone, Spa, Motor
  City, Yas Marina, Fuji, Circuit of the Americas and Monza. It has its own save folder. `tools/build_release.sh` builds it and stops if one of those
  files got in. Add new files that may not be shared to both, in every preset (also the car's engine sounds).
- The Ubuntu package (.deb) is made by `tools/build_deb.sh` from the finished Linux version (`build_release.sh`
  runs it). Its menu entry is in `tools/linux/`. Test it in a real Ubuntu: `podman run ubuntu:24.04`.
- The Android version is signed with the key in `~/.local/share/godot/keystores/` (not in Git, and
  never to be shared or lost: updates need the same key). For each new Android version, raise
  `version/code` in `export_presets.cfg`. Google's emulator can't show Vulkan pictures on the
  owner's laptop: a test copy has to use `RenderingServer.force_draw(false)` and save pictures.
- Speed: `SmoothHelper` (in `daylight.tscn`) watches the frames in a race. When it stays slow, it adds
  steps of savings (0 to 4, saved in the settings) on top of Low and Medium, never on High.
  `graphics_quality.gd` `_save_time()` says what each step leaves out. Phones start with 2. F4 shows
  FPS, savings, GPU time and the name of the graphics chip: ask players with a slow game for a photo.
- `FarCar` (rivals and traffic) shows a simple model beyond 22 to 70 m, and uses it for the shadow. It
  looks broken from close by: never show it nearer than 20 m. The player's car and the menu's car
  (`Car.is_on_show`) never have one. `CarLook.keep_detail` keeps Godot from simplifying near cars.
  The menu uses at most one step of savings, and each race tries one step less than 3 or 4.
  `tools/build_far_cars.gd` makes the simple models (`resources/cars/far/`): run it for a new or changed
  car. Those of cars that may not be shared are ignored by Git and left out of the release.
- `simple_ground` (global shader value) leaves out fine detail of the road, snow and grass on Low.
  Puddles must stay the same, because of `puddles.gd`.
- When making things faster, check that the driving stays the same: with `--fixed-fps 60` and a fixed
  `seed()`, a race gives the same distances to the millimetre each time.
- `credits_screen.gd` shows the authors in the game. Keep it the same as `CREDITS.md`.
- The website only shows what the public version has: take its pictures from that version. Its files must
  stay out of LFS (end of `.gitattributes`), or the pictures don't show. The download buttons find the
  newest GitHub release by the end of the file names (`_windows.zip`, `_linux.zip`, `_ubuntu.deb`, `_android.apk`), so
  keep those. After a release, also update the links, sizes and version in `index.html`: they are the
  fallback. New cars and tracks go in `data.js`, and so do the changing pictures at the top (`HERO`). Every
  change of a `.css` or `.js` file needs a new number behind `?v=` in `index.html`, or visitors see old copies.
- The website is on Vercel: https://asphalt-redline.vercel.app (project `asphalt-redline`). It follows
  Git: each push to `main` puts `docs/` online, and `vercel.json` tells Vercel to show only that folder (without
  it, the address gives a 404). So push new download links only after their release is public. GitHub Pages shows
  a second copy after each push.
- Glass on the website: the class `glass`. `glass.js` bends the picture at its edges, which only Chrome,
  Edge and other Chromium browsers can show. Firefox and Safari show frosted glass.
- Phones: `Phone.is_on` (try it with `godot --rendering-method mobile --path . -- --phone`).
  `TouchControls` (in the Hud) presses the ordinary actions; Auto accelerate starts switched
  on there. `GameSettings.phone_steering` (only shown on phones): arrows, tilt, wheel or tap. Tilt needs
  the two `input_devices/sensors` settings in `project.godot`. To the right is a positive x of the gravity.
  Test it on a computer with `Input.set_gravity()`. Phones use the Mobile renderer: no SSAO or SSR, at most 8 spot lights on
  one mesh (so the home road is in pieces), and no `blend_mul`.
- Day and night: `GameSettings.night` (race page; the championship is always by day).
  `DayAndNight` (in `daylight.tscn`) changes sky, sun (it becomes the moon) and fog, sets the
  global shader value `night`, and calls `set_night()` on everything in the group `night`.
- `StreetLamps` draws the lamp posts and gives each one a light at night. The posts are solid.
  The home circuit always has them. On the big tracks `ModelTrack` finds places by itself at
  night: behind the barrier, else on the grass, in towns against the wall, and on the ceiling in
  tunnels. `night_lamp_strength` is lower on tracks with a pale road.
- `Headlights` (one per car, also in the traffic): beams and the glow at the lamps. L switches the
  player's (action `headlights`). They go on by themselves at night. A new car needs `headlight`
  in its `CarSpec`: the middle of its left lamp. None of the night lights cast shadows, to stay fast.
- A high `spot_angle_attenuation` makes the edge of a light soft, a low one makes it hard.
- Shader values per object need their own `instance_index`: lamps use 0, 1 and 6, dents 2 to 5.
- The sky is lifted (`horizon_lift` in `daylight.tscn`) on every map, to hide the photo's town.

## Commands
- Play: `godot --path .`
- Skip the menu: `godot --path . scenes/main.tscn`
- Play the old test area: `godot --path . scenes/test_area.tscn`
- Open the editor: `godot -e --path .`
- Import and check for errors: `godot --headless --path . --import`
- Build the version for everyone: `tools/build_release.sh` (or with `Android`)
- Look at the website: `python3 -m http.server 8000 -d docs`, then open http://localhost:8000
- Put the website online: push to `main`, only when the owner asks
- Short run without a window: `godot --headless --path . --quit-after 300`
