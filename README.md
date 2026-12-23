# PWE-Manager – Forsaken World in Godot

A fan project that brings the MMORPG *Forsaken World* (Angelica engine) to **Godot 4.7**:
an editor plugin that reads the original game data, plus a playable client/server game built on top of it.

> **No game assets are included.** You need your own copy of the original game client;
> all data is read from it at import time or at runtime.

## Patch Notes

*Click a date to expand.*

<details>
<summary><b>2026-12-23</b> – entering the world and changing worlds in less than half the time</summary>

**Faster entering**
- A world change now takes about 1.5 seconds instead of 3.5 to 3.9. The world appears as soon as everything near your character is
  ready; distant characters and terrain follow within about a second. Time until the world is visible, measured from the human
  starting area to Port Kalaires on a Ryzen AI Max+ 395:
  - World change, Vulkan: 3.4 s → 1.4–1.6 s
  - World change, OpenGL limited to 4 threads like an old laptop: 3.9 s → 1.5–1.6 s
  - First entering after a few seconds at the character selection, Vulkan: 2.6 s → 1.6–1.7 s
  - First entering after a few seconds at the character selection, OpenGL with 4 threads: 4.5 s → 3.6–3.7 s
- The windows of the interface are built once and then copied, and the character selection prepares them in the background.
- Items, quests, skills and descriptions are read once and kept for the next world.
- Less work while playing: editor markers are removed from the running game and hidden cooldown clocks stand still. In Port Kalaires
  that is 11,744 nodes instead of 15,881, and 72 scripts running every frame instead of 190.

</details>

<details>
<summary><b>2026-12-16</b> – big performance update (Port Kalaires from about 140–190 to 440–520 FPS), GFX-Player with effect editing, faster loading with OpenGL, slow PCs keep their connection while loading, a patcher like the original with graphics settings before the game starts, no more freeze at the shadow slider with OpenGL, the patcher prepares the graphics so the first start runs at full speed, stutter log, effects with sounds, camera shake, every effect of the game in the native runtime, calmer heat shimmer like the original, priest and mage skill fixes, no more freeze at a world change with Vulkan</summary>

**Big performance update**
- The game runs about three times as fast in the city of Port Kalaires, and more than 700 FPS are possible in quieter places.
  Measured on a Ryzen AI Max+ 395 (Radeon 8060S graphics) with Vulkan and without V-sync, before (2026-12-14) and now at the
  same spot in four directions, with the same settings (view distance 6, shadow level 2) and the same benchmark:
  - Frames per second: 141–193 → 443–524
  - Nodes in the scene: 27,229 → 15,881
  - Nodes with a script: 8,258 → 1,136
  - Nodes running a script in every frame: 870 → 190
- Where it comes from: effects no longer consist of nodes with scripts but run in a native runtime written in Rust, with
  their particles on the graphics card; characters are animated on the graphics card; drawing has its own thread. What is
  left of the nodes is mostly the user interface, the landscape and the characters.
- The details are in the sections below, mainly under **Performance**.

**Patcher**
- The export now puts a patcher next to the game (`PWE-Patcher.x86_64`), built like the original Forsaken World
  patcher: a borderless window in the original's free form with its original images, read from your game files. START
  launches the game and closes the patcher.
- OPTIONS opens the original "System" window: windowed mode, reflections, V-sync, resolution, view distance, shadows and
  an extra OpenGL box placed in a free row of the original layout. "Optimize" suggests settings for your PC (few cores,
  little memory or a failed Vulkan start: OpenGL, short view distance, no shadows). The graphics choice is made before the
  game starts, so it no longer has to recompile every shader of the world in the middle of the game. The other sliders of
  the original are greyed out for now, and the web and update buttons are disabled until patching follows.
- The middle of the patcher, a web page in the original, shows these patch notes.
- The game now takes its window size and fullscreen mode from these settings.
- With OpenGL the patcher now prepares the graphics before the first start, so the game runs at full speed right away
  instead of only from the second start on. OpenGL compiles every shader the first time it is drawn, in the middle of
  the game (frames of 1 to 24 s and about 18 instead of 25–30 FPS on the old test laptop's first start); every compiled
  shader is kept in Godot's shader cache for the next start. The patcher starts the game in a small window hidden
  behind it, which draws every shader of the world, the characters and the effects once in every light and shadow
  situation the game knows (sun with and without shadows, with and without a point light nearby) and so fills the cache.
  The original's progress bars show how far it is; START becomes available once the shadow setting you chose is done,
  the other shadow setting continues until you press START. This happens once per version and graphics driver (on a
  fast PC with empty caches about 5 minutes until START and 8 minutes in total, about 1,500 shaders). Afterwards a test
  session in Port Kalaires and Ritterlager compiled not a single shader any more. Vulkan compiles in the background and
  does not need this.

**Shadows with OpenGL**
- Moving the shadow slider with OpenGL no longer freezes the game. OpenGL builds the kind of shadow into every compiled
  material, so each change used to recompile the whole world on the spot (6 s on a fast PC with an empty shader cache,
  over a minute on an old laptop). With OpenGL all shadow levels now use the same kind of shadow – two shadow zones with
  softer, smoothed edges – and only the distance and the shadow map size change. "Off" keeps the sun's shadows on but
  lets nothing cast one, so nothing has to be compiled. Only the first time shadows are switched on after starting
  without them does the game compile them once, with a note in the chat first. Vulkan is unchanged.

**Effects**
- Effects with sounds, camera shake, a fixed direction, facing the camera or fading out with distance, effects with
  particles emitted along a curve, effects with parts bound to another part, lightning effects (the curved blade arcs of
  many skills and the straight bolts) and effects with 3D models (wings, mounts, weapons, the shovel) now run in the
  fast native effect runtime too instead of as scene nodes: 1,441 instead of 660 of the 1,730 skill effects and 12,794
  instead of 7,605 of the other effects. The models themselves are still drawn by the same model code as before, so
  they look the same. The runtime plays their sounds like the original (a random file from the effect's list, its volume
  and pitch range, repeats, the position taken from the effect, silent beyond the maximum distance) and returns the
  camera exactly to its place when a shake ends or the effect is stopped.
- The frost of *Eispfeil* now shows its ice spikes around the target's feet, not only the mist. They, and 20 other
  effect models in older file versions, could not be read before and were missing.
- The exported client now really uses the native effect runtime. Without the original game data next to it, it could not
  load the effect textures and quietly played every effect through the old node scenes. It now loads the converted
  textures and models, and the EXPORT step *GFX-Pakete* converts the ones that were still missing. Old effect scenes that
  lack a model that can be read now are rebuilt by the next EXPORT.
- Saving the settings in the patcher no longer drops the separate render thread for the next game start (that start ran
  at about half the frame rate).
- Effects with a very small scale no longer stop the effect update of a whole frame.
- 103 more effects run natively: empty effect files, and container effects whose sub-effect is missing in the game data
  (they show nothing there, like before). Among them are the hand effects while casting the mage's blizzard.
- The pixel shaders of the effects (dissolve, dissolve with edge colour, burn, flow) now run natively on decals, particles,
  rings, ribbons, grids and lightning: 923 more effects. Lightning and grids now dissolve over their element time like
  the original; the old node effects kept them at their first moment.
- Effect models with pixel shaders (dissolve, flow, highlight, fur, stream light) now run natively too: 362 more effects.
  No effect stays a node effect because of a pixel shader anymore.
- Effects that follow a path (CurveMove) on their keypoints now run natively: containers, models, lights, rings, grids and
  bound elements, 322 more effects. They move on the smooth curve like the original.
- Decals and particle emitters that follow a path now run natively too: 479 more effects. Like the original they move on
  the smooth curve and, where the effect asks for it, turn along it; the old node effects moved them in straight lines
  between the path points (a sword slash now sweeps its full arc). Only lightning with a path after its first keypoint
  is still a node effect (23 effects).
- Trails (ribbons) that follow a path now move like the original too: each new piece of the trail sits on the smooth
  curve and turns with it where the effect asks for it, instead of the straight lines between the path points
  (759 paths in 133 effects, e.g. the glow of a giant's sword).
- Heat shimmer (warp) on trails now runs natively too, and lightning marked as warp draws natively like the original:
  283 more effects. A shimmering trail distorts only the piece that is currently shown, like the original; the old node
  effects covered the whole area the trail had ever crossed and could hide a second trail beneath it.
- Heat shimmer (warp) now works exactly like the original engine and is much calmer. Particles and flat effects that
  face the screen distort by a share of their own size on screen; before they used the full strength, up to 20 times too
  much (e.g. all speed buffs such as the mage's and the werewolf's, the mage's meditation). Flat 3D effects and grids use
  half strength as in the original. Shimmer no longer gets an extra layer of fog (the grey veil over the waterfalls at
  night), and it distorts in the correct direction on the mirrored screen. Rings and lightning ignore the warp flag like
  the original and draw normally.
- The heat-haze texture `normalmap\气连续03.dds` was not missing after all: it stores only 5 of its 10 mipmap levels,
  which Godot refuses. Such textures now load (top level plus new mipmaps), so the falling water around the fountain
  tower next to the werewolf teleporter shimmers correctly and runs natively.
- Effect parts bound to another part of the same effect now follow it as in the original, e.g. the sparks around a
  casting hand that trail behind a swirling ribbon, or ribbons that follow a particle emitter. They used to stay in a
  clump where the effect started.
- Flat effects with a custom anchor point that lie on the ground or point along their path now sit where the original
  puts them. Only effects that turn towards the camera are flipped for the mirrored screen. The priest's Angel's Harmony
  now draws its star on the ground again instead of a scrambled pattern.
- Trails inside an effect part that starts later (e.g. the rune ring of the priest's Blessing of Life) begin where the
  part starts, like the original. Before, a straight spoke ran from the effect's centre to the ring for a moment, which
  looked like a kink when seen from above.
- Attack files (`.att`) from version 18 on store extra flight settings after the flight mode. These were not read, so
  every value after them was shifted, and the werewolf priest's basic attack had no projectile and no hit effect. It now
  flies in its arc and hits with a swirl. Flight modes "on the target" show their effect on the target for its whole
  flight time, e.g. the thunder cloud of the mage's Nature's Wrath.
- **Every effect of the game data now runs in the native effect runtime**: all 1,730 skill effects and all 15,694
  others (717 were left). Effects whose texture is missing in the game data (132, among them slashes of the
  assassin's ambush) used to stay node effects as well; they now draw that part in its plain colour like the original.
- Trails, rings and models that an effect attaches to each of its particles now appear at the particles like the
  original: trails behind sparks, a ring around each spark, shards of ice, flies around a carcass. The old node effects
  drew trails not at all and rings and models only once, at their own place.
- Animated models inside effects now play the whole action like the original: every step of the action with its repeats,
  the effects fixed to the model and all effects the action starts, including lightning between two points of the model.
  The giants' stone wings unfold with their 48 effects; before, only the bare animation was shown.
- Cone-shaped effects, grids that face the screen, lightning trails, particles that start on the surface of a model,
  particles with simple physics (falling, bouncing on the effect's ground) and models that turn along their movement
  run natively too.
- Spotlights now shine as cones from the lamp to the ground like the original, e.g. in the dances of the characters and on
  the stage of the main city. They used to be drawn as a large glowing ball (147 rings with a negative height).
- Trails (ribbons) now look like in the original engine. They use all colour steps and keyframes of the effect instead of
  only the first ones, are brightest at their head and fade evenly towards their tail. Trails that never showed before
  are visible now: about 930 endless ones, e.g. the tails behind the stars of a stunned target and the ribbons around the
  priest's healing cast, and others whose colour starts dark, e.g. the priest's light from heaven.

**Performance**
- Fixed a strong FPS drop in the exported client: a single effect took most of each frame. The glow of the Nightmare
  Essence monsters next to the first teleporter in Port Kalaires attaches a small effect made of five wavy grids to every
  one of its particles, about 50 per monster, and the processor calculated every corner of them in every frame. The grids of
  all effects are now calculated by the graphics card, in the same draw calls as the particles; the picture stays the same.
  At that place, with view distance 5 and shadow 2: 7.3 → 1.4 ms per frame (137 → 712 FPS without VSync).
- Trails, also those behind each particle of an effect, are now calculated by the graphics card too. They were the most
  expensive kind of effect left on the processor, e.g. the priest's light from heaven 1.1 → 0.014 ms and the bard's water
  songs about 0.65 → 0.2 ms per frame and effect.
- The client needs much less memory. In Port Kalaires with Vulkan 1.8 GB instead of 4.2 GB, with OpenGL on four threads
  1.5 GB instead of 1.9 GB, at the same frame rate and loading time:
  - The effects of all player skills are still kept ready from the start, but only their textures, models and sounds. The old
    node scenes, which nothing used any more, took 1.3 GB. Keeping them ready now takes about 3 s instead of 8.5 s.
  - The effect packs (90 MB) are read piece by piece when an effect is first used instead of staying in memory as a whole.
  - Memory that is only needed while loading is given back to the system before the loading screen closes.
  - Ambient sounds are no longer held twice.
- Rings, domes and lightning effects (blade arcs, bolts) are now calculated by the graphics card, like particles, grids
  and trails. Lightning was the most expensive kind of effect left on the processor: the jagged path was computed anew in
  every frame although it only changes about ten times per second. The most expensive effect now takes 0.04 instead of
  1.1 ms per frame.
- Lightning between two bones of a model (18 models, e.g. the dragons, totems and the god of war) now runs natively as
  well. Since figures are animated by the graphics card, one end of each bolt had stayed at the resting pose of the model,
  so the black dragon in Eclipse Hollow threw long bolts into the landscape. Both ends follow the bones again.
- Effects that attach a whole small effect to every one of their particles (2,107 effects, e.g. the Nightmare Essence
  monsters, magic shields, sand pits) now draw the flat surfaces, grids and rings of these copies on the graphics card. The
  processor only works out where each copy is; one table entry per element serves all copies of all monsters. At the first
  teleporter in Port Kalaires the effect update takes 0.19 instead of 0.55 ms per frame (546 → 682 FPS without VSync, OpenGL
  on four threads). Particles, trails, lightning and models inside such copies work as before.
- 3D models inside effects (wings, glowing armour, weapons, stones, shields; 1,383 effects) are now animated and drawn on the
  graphics card, all copies of the same effect together. Twenty figures with the level 4 lycan armour effect take 1.1 instead
  of 29.5 ms per frame with Vulkan and 0.45 instead of 42 ms with OpenGL, with 27 instead of 1,256 draw calls. The look is
  unchanged. 32 effects that attach a complete game model (torches, some wings) still use nodes. The patcher prepares the
  graphics once more.
- Walking through crowded places stutters much less. On a walk through Port Kalaires the frame time graph (F11) now shows
  about 100 instead of 190 red spikes per minute with Vulkan, and the longest frame takes 25 instead of 65 ms. OpenGL gains
  less (116 instead of 135 spikes). New NPCs and monsters appear with their name at once and get their model a few frames later, built
  in small steps like the original's loading thread; their animations and quests are read in the background. Map tiles are
  attached in smaller pieces, adjusted to the frame rate.
- Clicking on the area map or the minimap no longer causes a spike (5 instead of 14 to 18 ms), nor does drinking a health or
  mana potion (3 to 5.5 instead of 5 to 11 ms). Opening the area map for the first time takes 10 instead of 40 ms.
- Models, weapons and maps no longer contain the old effect nodes, only a small placeholder that the native effect runtime
  plays. Changing to the werewolf starting area takes 3.7 instead of 4.8 seconds with Vulkan and 3.6 instead of 4.5 with
  OpenGL, the client needs about 320 MB less memory with Vulkan (60 MB less with OpenGL), the longest frame on the walk
  through Port Kalaires takes 14 instead of 25 ms with Vulkan, and the exported data is 1.2 GB smaller. The look is unchanged.
- Effects of models and maps now play in the open scene in the Godot editor. Opening a map in the editor no longer reports
  script errors.
- If the native effect runtime is missing or cannot be loaded, the game says so when you enter the world and runs without
  effects. The runtime is currently built for Linux only.
- Editor: the **GFX-Player** dock on the right now opens a `.gfx` directly (double click in *ECM-GFX-MAP*, search over all
  17,424 effects, recent and favourites) and plays it in its own preview with the same native runtime as the game, without
  creating a scene. Play, pause, stop, single steps forwards and backwards (`,` and `.`), speed, loop, sounds, background
  and a moving mode for trails. Below it the whole file folds out: header, every GFXELEMENTID with its values, CtrlTypes,
  keypoints and pixel shaders, with readable (German) names next to the original keys; any element can be hidden or shown
  alone, also inside sub-effects. An effect can be put into the open scene as a single node that follows the player, and
  the dock can become its own window.
- Editor: effects can be **edited in the GFX-Player** dock, with the preview (and the open scene) following every change.
  Click a value to change it: numbers, angles in degrees, colours, choices, or a file picker with search and picture. Add,
  copy, move and delete elements (21 kinds), CtrlTypes, keypoints and pixel shaders. Undo and redo, a comparison with the
  original, a list of all changes that can be taken back one by one, *Speichern unter ...* for new effects and a reset to
  the original. The game data is never touched: changes are saved to `res://GFX_Edit` and reach the game with the next
  **EXPORT**.
- Fixed a Vulkan error message ("uninitialized RID") when an effect manager with 3D models was freed.
- Fixed flickering effect animations: sprite sheets with 3 or 6 columns could show a wrong frame, because the graphics card
  divides floating point numbers inexactly. Affected 69 particle layers of the skill effects, with Vulkan and OpenGL.
- The old node-based effects are gone, in the game and in the editor: 80 scripts of the `GFX` folder were reduced to 6. The menu
  entry *GFX Ausführen* and the import of a single `.gfx` as a scene no longer exist; the button in *ECM-GFX-MAP* now opens an
  effect in the **GFX-Player**, which can also put it into the open scene. Maps that were imported before 2026-12-23 have to be
  converted again (**EXPORT** or *ECM-GFX-MAP*); the game says so instead of loading forever.
- Smoother walking with OpenGL: map tiles and NPC models now load in background threads there too, as they already did with
  Vulkan. Loading used to block the game for every new tile and every new kind of NPC. On the same walk through Port Kalaires,
  limited to four CPU threads like a small laptop, the red spikes in the F11 graph dropped from about 32 to 9 – 17 per
  minute. (Threaded loading used to freeze the OpenGL client; the cause was a deadlock in Godot 4.7, which the tile loader
  now avoids.)
- Fixed a 75 ms hitch with OpenGL when the first larger effect model or the first lamp came into view. The graphics driver only
  finishes a shader when it is drawn for the first time; the loading screen now looks around once, with and without a light, so
  this happens there. It costs about one second when you first enter the world.
- Needs a new **EXPORT** (the effect packs have a new version, and all models and maps are converted again).

**Settings**
- A new slider below V-sync limits the frame rate to 60, 120 or 144 FPS or turns the limit off. It takes effect at once
  and also works without V-sync, which keeps the device cooler.
- The detailed resource monitor (F11) now contains a graph of the frame times of the last 20 seconds. Spikes are red; the
  line above names the slowest 1 %, how many spikes there were and what the largest one spent its time on.

**Skills**
- Skills with several strikes take effect once per strike, like the original. Nature's Wrath now hits twice, half a
  second apart, out of its thunder cloud (mana and cooldown only once). Talents that count strikes count along.
- The damage numbers of Nature's Wrath appear together with its lightning strikes (health bar and death included), also
  after a stutter.
- Skill effects that start with the cast no longer play a second time when the hit arrives late, e.g. the book of the
  priest's Blessing of Life and the lightning of Nature's Wrath.
- Auras recast their skill on every tick. The priest's Angel's Harmony now heals every 2 s for its 10 s and drains its
  mana per tick.
- The check whether there is enough free memory for keeping all skill effects in video memory now uses the memory Linux
  can really hand out. Godot's own value counted only completely unused memory plus swap.

**Stability**
- The blue beam portal (map s2) no longer stops all effects around it: one of its rings has a negative radius in the game
  data, which made the native effect runtime abort every frame. All 17,424 effects of the game data were played once
  after the fix, none aborts.
- Fixed a rare freeze with Vulkan, mostly right after a world change: the picture stood still and the log filled the disk
  with several GB of `self_list.h` errors per minute. The cause is a bug in Godot itself (godotengine/godot#125309, fixed
  only from Godot 4.9 on): deleting a material while another thread creates one can corrupt an internal list, and Godot
  then loops forever. The game no longer lets the two happen together: map tiles load in the background only while no tile
  and no world is being freed, and a world change first waits for the tiles still loading (usually well below half a second).
- Quitting while map tiles are loading can no longer hang.
- A new stress test (`game/tests/tile_stress.gd`) changes worlds more than once a second while extra threads load tiles.
  Without the protection it freezes within seconds, with it 1,117 world changes ran without a freeze.

**Diagnosis**
- Every frame longer than 250 ms in the world is now written to the log with what happened in it (drawing, scripts,
  physics, new map tiles, new character types, new effects, settings changes, position). The laptop diagnosis script
  sums them up, so stutters can be traced instead of guessed.
- With OpenGL, the stutter log also says when a shader was compiled in that frame, and leaving the world reports how many
  shaders were compiled during the session (0 after the patcher's preparation). The laptop diagnosis shows the
  preparation's stamp and the size of the shader caches.

**Loading**
- With OpenGL, effects are now pre-drawn behind the loading screen in small portions spread over many frames (about
  150 ms per frame, at most 2 s before the world appears) instead of all in one frame. What is needed first comes first:
  map effects near your character, then your own and the other newly loaded attack effects, then distant map effects.
  A fast PC warms the rest frame by frame after the loading screen; a slow one compiles it the first time it is shown –
  a short stutter on the first cast is better than a loading screen that never ends. A world change to Port Kalaires with
  OpenGL now takes 13.5 s instead of 36 s (Vulkan: 6 s). An old test laptop used to spend about 8 minutes in this step
  and then lost the connection.
- Native effects with their own light are no longer pre-drawn: with OpenGL, one point light makes every material of the
  world around it compile its lit variant (3.7 s in Port Kalaires for a single candle flame) – a cost of the map, not of
  the effect, and it comes with the first light in the world anyway.
- The log line for the pre-draw now shows how many effects were warmed, the time per effect, the most expensive frame and
  what was left for later.

**Network**
- While loading (from picking a character or changing worlds until the loading screen is gone), the server and the
  client wait up to 300 s for each other instead of 30 s (new server setting `net_timeout_load`). A slow PC that cannot
  answer while it loads is no longer thrown out. Afterwards the short time limit applies again.
- The restart test checks both: a client that stays silent for 8 s in the loading screen stays connected, and once it has
  loaded, a silent connection is dropped again after the short time limit.

</details>

<details>
<summary><b>2026-12-07</b> – all skill effects of every class kept in video memory, automatic OpenGL on old graphics, native Rust effect runtime for almost every effect type (decals, particles on the GPU, lights, rings, containers, copies on particles, ribbons, grids), render thread, animations like the original, figure animation on the GPU, loading diagnosis for old laptops</summary>

**Performance**
- Every skill effect of every class, race and gender (about 1,700 effects: casting, projectile, hit and status effects)
  is now loaded once when the game starts, in the background while you log in and pick a character, and stays in video
  memory until you quit – across every loading screen and world change. A werewolf no longer stutters the first time a
  bard casts next to him: loading one of these effects on first use used to take 40–290 ms. They take about 300 MB of video
  memory (limit 1.9 GB, so 2 GB cards keep some room) and about 1.3 GB of RAM. The first loading screen waits until they are
  all there. This needs the Vulkan renderer and converted effects (**EXPORT** tab).
- A new editor tool (`tools/player_data/skill_gfx.gd`) writes the list of these effects for the game and a readable list
  per class and skill.
- A new effect test bench (`game/tests/fx_bench.gd`) casts skills like in the game – a mage at the wild boars and a warrior
  next to him – and measures every frame: the longest frame, stutters, shader pipelines compiled on the spot and effects
  loaded late. It showed where the first-cast stutter really comes from: shaders and pipelines compiled the first time an
  effect is drawn (up to 0.45 s with Vulkan, 1–10 s with OpenGL), not loading.

**Older PCs**
- The game no longer gets stuck on a black window on graphics chips without proper Vulkan support. On an old laptop
  (Intel HD 4400 + GeForce 820M) the login was built behind a black window: Vulkan could not show a single frame, and
  Godot's own switch to OpenGL never kicked in because Vulkan itself had started. The client now switches to OpenGL and
  restarts by itself in two cases: on software renderers and 4th-generation Intel graphics (Haswell, Ivy Bridge, Bay
  Trail) right at start, and on any PC where Vulkan fails to show frames during the first 30 seconds. The reason is saved
  in `renderer_fallback.txt` in the game's user folder.
- The chosen graphics API is remembered for the next start (`renderer_override.cfg`), so OpenGL starts right away instead
  of trying Vulkan first and restarting.
- The skill-effect store stays off on PCs with less than 6 GB of RAM or less than 3 GB free (it needs about 1.3 GB).

**Native runtime**
- The plugin now has a native part written in Rust with [godot-rust/gdext](https://github.com/godot-rust/gdext)
  (`addons/PWE-Manager/Runtime/`). It will carry the new effect runtime, which is meant to play effects as fast as the
  original C++ client. It loads in the editor, in the tests and in exported clients.
- First effect type through the whole chain: decals (flat, camera-facing and crossed quads). The original `.gfx` text
  is compiled into a compact binary file, and the runtime computes corners, texture frames and colours on the CPU each
  frame, like the original's vertex buffer – no nodes and no shader per element.
- Compiled effects are stored as packs: one file holds many effects with a shared list of texture paths and an index
  to find an effect by its path. All 441 effects that already run natively fit into 510 KB, open in 0.06 ms and are
  read in 1.5 µs each. A pack from an older format is refused with a clear message instead of being rebuilt at runtime.
- The **EXPORT** dock compiles all 17,424 effects of the game data in a new step **GFX-Pakete** (11 s): one pack for
  the skill effects and one for all others, stored in the client's data pack. Effects that cannot run natively yet stay
  node scenes for now; a report lists each of them with its reasons and counts which effect type would unlock the most
  effects next. The step is skipped when neither the compiler, the skill list nor `res://GFX_Edit/` changed. The
  exported client's smoke test checks that both packs load.
- New native effect manager: one per world, it plays effects from the packs without creating nodes – each running effect
  is a handle with its own time, speed, alpha and binding (a fixed place, a node or a bone), drawn through the
  RenderingServer from a pool of meshes prepared in advance. In the game, action effects (on the hook, with the model's
  bone scale), projectiles and hit effects that are already native now use it; all others stay node scenes. It draws the
  same pixels as the native player. 300 copies start in 3.4 ms instead of 120 ms as node scenes.
- Status effects, level-up, shape change, soul orbs and their swirl, the target ring, the click marker, quest glitter
  and water waves go through the effect manager too, as soon as their effect is native; until then they stay node
  scenes. An effect bound to a figure hides together with it and ends with it.
- Decals lying on the ground (MatchSurface) now run natively: 16 more effects, including all six target rings.
- Map effects and effects attached to models and weapons (CoGfx) that are native are swapped for a light placeholder
  when a map tile, a monster model or a weapon is loaded; the placeholder plays the effect through the effect manager
  and keeps its place, day/night and distance switching. In Port Kalaires that is 64 of 550 map effects so far (mostly
  lamp glows); more follow with each new native effect type. Model effects now record their effect path, so imports
  from before this change are rebuilt by the client until the **EXPORT** dock runs again.
- Same picture as the node effects: 14 decal effects (one of them a target ring on the ground) at 6 points in time each
  differ by at most 0.4 of 255 on average, under Vulkan and OpenGL.
- Native effects are drawn in batches like the original's render slots: one dynamic mesh per material (texture, blend
  mode, draw rank), shared by all effects, filled with every visible quad each frame. 300 copies of a 6-decal skill
  effect now start in 0.2 ms and take 0.3 ms per frame in 6 draw calls, instead of 120 ms and 8.3 ms (Vulkan) or 6.4 ms
  (OpenGL) as node scenes.
- Particles run natively: point, box, ellipsoid and cylinder emitters bound to their effect, with all affectors,
  camera-facing, 3D and direction-facing quads and texture animation, computed per slot from the same random hash as
  the node shaders. Natively playable effects grow from 441 to 1,690; seven particle effects match the node version
  within 0.34 of 255 under Vulkan and OpenGL. Unbound particles (which stay behind in the world) follow next.
- Node particles no longer lose the particle of a reused pool slot on some graphics cards (a rounding error when
  dividing in the shader).
- The four fixed shader variants of native effects are drawn once behind the loading screen, so the first spell
  compiles no new pipeline (Vulkan) and no longer stalls for about 80 ms (OpenGL).
- The detailed resource monitor (**F11**) shows two more lines. The first is a node census: nodes in the tree, nodes with
  a script, how many of those run every frame, and nodes added or removed per second. The second lists the script files
  with the most ticking nodes. The frame-time line now splits the main thread into physics, process (scripts), drawing
  and rest, each averaged per frame.
- New frame-rate bench `game/tests/fps_bench.gd`: the real client at one spot, by default the busiest view of Port
  Kalaires. It runs with its own test server, without V-Sync, and looks in four directions. Per view it reports the same
  split and draw calls, plus how many nodes entering the world added and two tables of script files (most ticking, most
  nodes). It works on a copy of the player's settings and never writes to their own file.
- The bench can also price each part of the world. `--gruppen` turns terrain, buildings, objects, node effects, NPCs,
  shadows, water and the interface off one at a time and reports what each one costs. `--sicht_stufen` /
  `--schatten_stufen` measure a table of sight and shadow levels, and `--map=s9` picks an open area instead of the city.
  In Port Kalaires the NPCs turned out to be the biggest cost (209 figures, about 3.4 ms per frame). Godot's separate
  render thread doubles the frame rate under Vulkan, but under OpenGL it crashes the game whenever the game starts
  another process.
- The exported client now draws on its own render thread under Vulkan. In Port Kalaires the frame rate roughly doubles,
  from 156 to 311 FPS at sight 6 and shadow 2. It starts with the second launch, after one launch has actually run on
  Vulkan. A PC without Vulkan, where Godot falls back to OpenGL on the first launch, never gets it. OpenGL always runs
  without it, because with it Godot 4.7 crashes as soon as the game starts another process. To turn it off, set
  `render_thread=false` in `settings.cfg`, or start once with `--render-thread safe`. The F11 monitor marks the drawing
  time with "(Render-Thread)".
- NPC and monster animations now follow the original engine, checked against its client source. There is no distance
  LOD any more, so far-away figures no longer stutter. Like the original, a figure animates every frame while it is on
  screen and pauses while it is off screen; a native on-screen check per figure switches its animation player, so no
  script runs per frame for it. Map models keep running all the time, each starting up to one second apart.
- Figures without a standing animation (`站立`) no longer loop their idle animation forever. The "Adler-Berserker", whose
  model has the typo `战立`, now stands still like in the original. In total 404 of the 2,314 NPC models had no standing
  animation. Idle moves now come every 15 s for monsters and every 25 s for NPCs, as in the original, instead of every
  8–20 s.
- Every action now plays as often as its `.ecm` says: endless ones loop, the others play their count and then hold the
  last frame. Before, the import made every action loop. Hit reactions pick `受伤1`–`3` at random, and only monsters pick
  between their two normal attacks. New test `game/tests/anim_test.gd` (15 checks). Models get the loop counts on the
  next import or export; until then the client reads them from the `.ecm` when the game data is there.
- Like the original, NPCs and other players only cast shadows within 30 m of the camera. NPCs that just stand switch
  off their per-frame script and wake up for their next idle move or when something happens to them.
- Cost in Port Kalaires (sight 6, shadow 2, without the render thread): animating every visible figure every frame costs
  about 1.5 ms per frame more than the old distance LOD (Vulkan 6.2 → 7.8 ms, OpenGL on 4 threads 9.3 → 10.8 ms). The
  bench can now price the parts of the NPCs (`--gruppen=npc_namen,npc_schatten,npc_anim,npc_takt,npc_modelle`): drawing
  the models and Godot's animation player (15–20 µs per visible model) are the big parts.
- NPC, monster and animated map-model animations now run on the GPU. For each model type the client bakes its actions
  once into a small bone texture, and a vertex shader skins the meshes itself. A figure no longer costs any CPU time per
  frame, and Godot's own skinning pass is gone too. The baked poses are Godot's own, so the figures look the same: on a
  baked frame only about 1 % of the edge pixels differ. Two rows per key frame keep fast swings close; in between, the
  shader blends the matrices. Effects attached to bones, such as glowing eyes or buff effects, follow the baked bones.
  Every visible figure still animates every frame, with no distance LOD.
- One background thread bakes the usual NPC actions (stand, walk, idle, fight, hit, death) as soon as a model type
  appears. Standing comes first. Until then a new figure shows the first frame of its standing animation, usually for 1–3
  frames. Before this, the first idle moves of many NPCs at once caused hitches of up to 69 ms. Several threads were no
  help: Godot's GDScript runs transform math on one shared, locked memory pool, so eight threads were each 30–100× slower
  than one. Map models used to run their animation player all the time, even off screen; now they cost nothing per frame
  either. Other players and your own figure still use Godot's animation player.
- Result in Port Kalaires (sight 6, shadow 4, mean of 4 views): Vulkan 10.3 → 7.3 ms per frame (97 → 137 FPS), OpenGL on 4
  threads 13.8 → 9.9 ms (72 → 101 FPS); the longest frame stays at 16–20 ms. The bone textures of the 142 model types use
  52 MB of video memory. Baking takes 0.4 s on the main thread and 1.7–1.9 s in the background, and is done before the
  world has loaded. The F11 monitor shows the GPU figures, the bench compares with `--gpu_anim=aus`, and
  `anim_test.gd` now runs every NPC check on both paths (31 checks with a window, including an image comparison).
- Map effects now run almost entirely in the native runtime: in Port Kalaires 531 of 550 instead of 184. The runtime learned
  heat haze (`Warp`, e.g. campfires, fountains, street lamps), lights (`130`, e.g. the candle flames) and rings (`140`, e.g.
  the tower lights and smoke). Lights become RenderingServer lights, without nodes, and match the node lights exactly in
  colour, brightness and position. The window lights' camera shake never fires, as in the original engine (end time 0),
  so it no longer keeps them as nodes. Entering Port Kalaires attaches about 6,000 fewer nodes.
- Native effects outside the view are no longer computed. For each effect the manager learns how far its quads reach;
  effects whose sphere lies outside the camera are skipped, and every 0.5 s they are computed once anyway. Particles
  depend only on the clock, so nothing changes on screen. Of about 400 running effects in Port Kalaires, only 20–73 are
  computed per frame. Without this step, moving the map effects to the CPU made frames slower, because the node effects
  had computed their particles on the GPU.
- Result in Port Kalaires (sight 6, shadow 4, mean of 4 views): Vulkan 7.3 → 6.95 ms, OpenGL on 4 threads 9.9 → 9.5 ms.
  The rest of the node-effect cost, 1–4 ms per view, comes from effects on NPCs and mounts (unbound particles,
  containers). The bench now lists every remaining node effect with the reason it is not native yet, and the F11 monitor
  shows the native effects, how many were computed and the lights that are on.
- Unbound particles (`IsBind 0`) now run in the native runtime too. Each effect that has them keeps a short history of
  where it was in the world (up to 64 samples over the particles' lifetime), and every particle starts from where the
  effect was when it was emitted. So they stay behind in the world when a figure walks or a projectile flies, as in the
  original engine. This also fixes effects on NPC models: before, only skill effects had this history, so the trails of
  e.g. the vampire mounts moved along with the NPC.
- 4,717 of the 17,424 effects in the game data now run fully native (before 2,983), 281 of the 1,730 skill effects (before
  166). Every map effect of map s9 runs native, and Port Kalaires keeps 51 instead of 135 node effects.
  Frame times stay about the same (Vulkan 7.2 ms, OpenGL on 4 threads 9.4 ms): the native runtime computes these particles
  on the CPU, while the node effects did it on the GPU. Moving the particles into a shader is the next big step.
- Native particles now run on the GPU. Every particle element's values sit once in a data texture, and per frame the CPU
  only writes one row per visible emitter (time, position, current emitter state, plus the position history of unbound
  particles). One MultiMesh per material draws all particles of all visible emitters, and a vertex shader computes every
  particle exactly like the CPU code, which stays as the reference and as the editor player's path. The CPU cost no longer
  depends on the number of particles: 100 campfires cost the manager 0.09 ms instead of 2.1 ms. Effects that stand still
  send no position history.
- Result in Port Kalaires (sight 6, shadow 4, mean of 4 views): Vulkan 7.2 → 6.1 ms per frame, OpenGL on 4 threads
  9.4 → 8.7 ms. Since the GPU figure animation (W5) that is 7.3 → 6.1 ms and 9.9 → 8.7 ms. On screen the GPU particles
  match the CPU particles within 0.34/255 on average (0.75 for heat-haze particles). The manager can still compute them on
  the CPU (`gpu_particles = false`).
- Effect containers (`200`, an effect that plays another effect file) now run in the native runtime. Each container starts
  a child instance of its sub-effect; every frame the parent sets its position, time and alpha from the container's
  keypoints, like the node effects (loop flag, play speed, repeat pauses, up to four levels deep, no cycles). The export
  keeps an effect only if all its sub-effects are native too. 5,143 of the 17,424 effects now run fully native (before
  4,717), 343 of the 1,730 skill effects (before 281). On screen the containers match the node effects within 0.19/255 on
  average. Port Kalaires does not get faster: the effects on its NPCs are held back by other element types, mostly
  particles that carry copies of a sub-effect (`DummyEle`).
- Particles that carry copies of a sub-effect (`DummyEle` with a container) now run native too. Every particle slot gets a
  child instance of the sub-effect, shown while its particle lives, with the particle's position, rotation or flight
  direction, size, age and alpha, like the node effects. Copies outside the view are skipped together once their reach
  is learned. Unbound particles inside a copy now stay behind in the world, as in the original engine. 5,340 effects now
  run fully native, 376 of the skill effects. In Port Kalaires the largest remaining NPC effect and the butterflies run
  native (43 instead of 50 node effects): Vulkan 6.3 → 6.1 ms, OpenGL on 4 threads 8.9 → 8.4 ms per frame.
- Ribbons (`110`, the trails behind blades, spells and wings) now run native. The native runtime computes them on the CPU
  exactly like the node shader: 98 cross sections over the element's active time, each placed from keypoint 0 and its
  controllers (including path controllers), the last `SegLife` milliseconds shown with soft ends and the texture moving
  along. Each segment is drawn as three strips with the same triangle diagonal as the node mesh, otherwise the texture
  warps differently on twisted segments. Ribbons with `Bind 0` stay behind in the world when the effect moves, now also on
  NPC models. Heat-haze ribbons stay node effects for now. 6,923 effects now run fully native, 589 of the skill effects.
  Port Kalaires keeps 38 instead of 43 node effects: Vulkan 6.1 → 5.8 ms, OpenGL on 4 threads unchanged at 8.3 ms.
- Fixed: every figure without GPU animation logged an error when an effect looked up its bones (about 40 per world test).
- Grid decals (`210`, freely deformed meshes with a colour per point, e.g. weapon glows, flowing water, heat haze) now run
  native: every point is placed from the keypoint state like the node shader (or turned to the camera with `RotFromView`),
  coloured (point × keypoint) and textured with frames or scrolling tiles; grid animations (up to 5 keys) are decoded at
  export. On screen they match the node effects within 0–1.3/255. 8,265 effects now run fully native, 660 of the skill
  effects. Port Kalaires keeps 35 instead of 38 node effects (Vulkan 5.7 ms, OpenGL on 4 threads 8.3 ms per frame).
- The game data lacks the heat-haze texture `normalmap\气连续03.dds` (304 elements); effects using it stay node effects.
- Laptop diagnosis: the client now prints every loading step when entering the world (duration, time since start,
  memory), and `Docs/Laptop-Ladediagnose.sh` records memory, swap, disk reads, CPU and thread states while you play.
- GFX player dock: **Nativ daneben** shows every effect a second time through the native runtime, right next to it and
  in sync, and names the effects it cannot play yet (so far only decals).
- One lossless model of every `.gfx` file for the editor and the compiler: all lines and blocks in their original order,
  plus the textures, sounds, models and sub-effects it uses. Checked on all 17,424 effects of the game data: every line
  comes back unchanged, and the node builder reads exactly the same values. Groundwork for the GFX workbench.
- Edited effects can be saved again: **Als .gfx speichern (GFX_Edit)** on an effect's root node writes the effect,
  including everything changed in the inspector, as a `.gfx` file to `res://GFX_Edit/` under the same path as in the game
  data. That copy replaces the original everywhere – in the editor, in the native compiler and in the client export –
  while the game's `.pck` files stay untouched.
- `Runtime/bauen.sh` builds it in the official Rust container (podman) on Debian 11, so the library needs at most
  glibc 2.31 and also runs on older Linux systems such as Linux Mint 20/21. The built library is included; podman is
  only needed to change it.

</details>

<details>
<summary><b>2026-12-05</b> – area names on entering and in every language, original loading screens, game cursors and click arrow, original name font, billboard decals, combat rules without weapon, basic actions on the quick bars, no walking while attacking, skills back to back, swimming and diving, stealthed assassins keep their daggers in hand, full-width top and EXP bars, interface scaling, more quick bars, quest bag, quest rewards for the own class, chat channels, faces, class bars, skill-book skills in the skill window, potions for main-quest and skill-book skills, monsters stay on the ground, fewer corpse knock-backs, health and mana potions</summary>

**Interface**
- Entering an area shows its name at the top of the screen for five seconds, like the original (also when entering the
  world), in the frame of the selected interface style.
- Area names appear in the game's language, on the banner, in the minimap tooltip and on the area map. The game data has
  only German names; the French ones come from a French copy of the game, the English ones from the English game texts
  (own translations where those have no match). Nine names of the Winterhöhen map that the data had left in Chinese
  (Knight Encampment, Tusk Plain, …) now have names in all three languages.
- Loading screens work like the original: the picture of the destination area starts as a sketch and fills with colour
  as loading progresses, entering the game shows the blue bar, a world change the compass with red markers, and a
  random tip fits the character's level (a new character gets its own first tip). Progress bars in all windows now show
  their end marker where the original has one.
- The game's own mouse cursors: a talk cursor over NPCs, an attack cursor over monsters, a gathering cursor over gathering
  spots, the normal one elsewhere, animated where the original is. Holding a mouse button over the world hides the
  cursor; while the right button turns the camera it stays where it was pressed.
- Clicking the ground shows the original bobbing arrow at the destination until the character arrives.
- Names above NPCs and characters use the original font at a fixed screen size with a thin shadow instead of large bold
  text with a thick outline; text shadows in windows (chat and others) are as thin as in the original.

- The top bar and the EXP bar run across the whole screen like in the original. The EXP bar sits at the bottom edge with
  its 20 ticks and a marker at the next EXP section; hovering it shows the current EXP and the EXP needed for the next
  level. Chat, quick bar and minimap sit right on top of it.
- The interface now grows with the window (the original scale, the smaller of width / 1024 and height / 768) instead of
  staying at 1024 × 768 size on large screens. The new *UI* tab of the settings adds an interface size slider (50–150 %)
  and the original *Equipment comparison* check box: hovering equipment in the bag shows the equipped piece of the same
  slot in a second box beside the tooltip.
- Windows only catch clicks on their frame or their controls, as in the original. The empty area of the menu buttons at
  the top right no longer blocks the upper slots of the right quick bar, and its small cross moves the bar again.
- The arrows of the bottom and right quick bar open two more quick bars each (above and to the left), as in the original;
  the lock keeps skills in the bars (no dragging out, no dropping onto a used slot).
- Hovering a link (NPC, monster or item in the quest tracker and quest windows) shows the hand cursor.
- An open area map follows the character into the next area, e.g. from a town or hall into the land outside, as long as
  it shows the character's own area.
- Quest items go into their own quest bag (the *Quest* tab of the inventory, 20 slots) instead of filling the bag.
- The chat sorts every message into its channel like the original: each tab shows only its channels (*Normal* local chat,
  whispers and quest messages, *System* quest and system messages, …), and the upper chat window shows world chat and
  system messages. Messages can be sent to *Normal*, *PN* (whisper, also with `/Name text`) and *World*; both chat windows
  can be resized with the grip at their top right corner, and keep their size.
- The character head at the top left and the target frame show faces again: the own character and selected players as a
  3D head like the original, monsters and NPCs with their portrait.
- Class bars appear with the character's states as in the original: the warrior's stance (level 1–3) below the head, the
  assassin's orbs, the marksman's bullets with the reload button, and the bard's melodies and notes.
- The basic actions (normal attack, cancel casting, pick up, …) can be dragged from the *Basics* tab of the skill window
  onto the quick bars and used from there with their key.
- Switching between the *Basics* and class tabs of the skill window keeps the window where it is instead of moving it to
  the screen centre; the round "+" buttons for learning the next skill level are round again instead of oval.

<img width="720" alt="Full-width top and EXP bars, chat with its channels and the world chat window above it" src="screenshots/interface-chat.jpg" />
<img width="560" alt="Faces in the head frame and in the target frame" src="screenshots/faces.jpg" />

**Quests**
- Quest rewards only include items for the character's own class, race, gender and level, as in the original: a priest
  no longer gets the trousers of every other class from a main quest. Quests with several reward groups to choose from
  give only the first one until a choice window exists, and reward items with a chance are rolled like in the original.

**Skills**
- Skills that only skill books teach (the books EXP scrolls turn into, e.g. *Schattenbruch* or *Aura des Schattens* for
  assassins) now appear greyed out in the class tab of the skill window (K), marked *Buch*; their tooltip names the
  character level of the first book.
- Two new free potions in the "Gratis EXP" tab of Shylia's Market: the *Trank der Überlieferung* teaches every skill the
  character's race and class normally get from the main quests (race skills, the vampire's *Vampire* form, *Basic Soul
  Catching*, …; the faith choice at level 60 stays a choice), and the *Trank des Wissens* unseals every class skill of the
  skill books from EXP scrolls at its highest book level, whatever the character's level.

<img width="480" alt="Skill window: book skills greyed out and marked Buch" src="screenshots/book-skills.jpg" />

**Potions**
- Health and mana potions work like in the original: right-clicking a potion in the bag restores part of its amount at once
  and the rest in three more steps every 3 seconds (with the regeneration icon in the effect bar), then that kind of potion
  cools down for 10 seconds. The *Erhalten* tab of Shylia's Market now offers a free health and a free mana potion matching
  the character's level, 100 at a time and as often as wanted. Potions with a reserve (*Lebensquell*, *Lebensnektar*, …) do
  not work yet. *Lebenskraft* and *Kräftig* in that tab only look like potions; they are tokens without an effect.

<img width="600" alt="Shylia's Market, Erhalten tab: free health and mana potions" src="screenshots/free-potions.jpg" />

**Swimming**
- Characters swim and dive like in the original: as soon as the water is deeper than the character's wading depth (1.3 m
  for humans, per race and gender), they swim at 3 m/s with the original swimming and treading-water animations. W/S
  follow the camera's tilt once it exceeds 25° (so the default view swims straight; up to 45°), Space rises, X sinks;
  near the surface Space jumps out of the water, and in shallow water the character walks ashore again. Characters lean
  into the direction they dive or surface, and dying in the water plays the original water death.
- Other players are seen swimming, the original ripples appear on the water surface around swimmers and waders (still and
  moving). With the camera under water the original's fixed underwater fog (1–50 m, teal) applies and the water surface
  shows from below as a teal ceiling, as the original draws it. Seen from above, the ground under the water now fades with
  the same fixed underwater fog (murky teal instead of the blue of the map data), as in the original. Water levels come from the imported water meshes, so maps
  imported earlier work without a new import.

**Combat**
- Without a weapon in hand only the skills the original allows with empty hands can be used (mostly blessings and support
  spells); the others are greyed out on the quick bars and in the skill window and show the original message. The normal
  attack always works.
- Attacking and walking no longer happen at the same time: monsters finish their attack (2 seconds) before they follow a
  target that moved away, and no longer glide on to their old destination while already striking; the own character
  stands still until its attack animation has ended.
- Holding a movement key ends a normal attack at once, and while a skill is being cast (except instant skills) the movement
  keys and ground clicks do nothing, as in the original, where moving does not cancel casting by default. Effects of an
  action that walking cuts short fade out in place.
- Monsters no longer sink into the ground while chasing a character. The server now knows the terrain heights and walkable
  floors of all 20 maps instead of only the four starting maps; elsewhere (e.g. around Port Kalaires with its Rattenwolf
  camp) a chase used to break off with an error and the monster ran on at its spawn height, under rising ground. Monsters
  that stop are now also put onto the ground like walking ones.
- Corpses are no longer knocked back on every kill: only when the killing blow comes from the front (the attacker in front
  of the monster), not from skills that strike around the target from above (e.g. *Eisfurie*) or from damage over time,
  and then only about one time in three. Knock-back skill effects stop at walls like the corpse knock-back.
- Skills can be used back to back: a skill pressed while another one is being cast starts right after it, with no normal
  attack in between. As in the original, casting a skill ends a running normal attack, and a normal attack winds up for
  0.7 seconds before its first strike, so a skill pressed in that time comes first.

**Effects**
- Lingering skill effects (e.g. the afterglow of *Kehlenschnitt*) stay where they are while they fade out instead of turning
  with the character, as in the original; the ripples around a character in the water keep their orientation.
- Billboard decals (two crossed planes, used in 167 effects such as the click arrow) were missing entirely and now show.

**Stealth**
- Stealthed assassins keep their daggers in their hands. They used to put them away six seconds after casting
  *Pirschender Schatten*, when the short combat state after a skill ran out, although they still stood and sneaked in
  their combat stance.

</details>

<details>
<summary><b>2026-12-02</b> – moving sun and moon, stable shadows, nights for every map, manual time of day, sky with sun, moon phases and stars, lens flare, stealth with its veil and werewolf form, Potion of Completion, skill effects in place, dissolving, flowing and shining effects, glowing boar eyes, monster death and combat stance, target rings, soul orbs and corpse knock-back, original damage numbers and name display</summary>

**Light**
- The sun and moon move with the time of day: sunrise at 3:30, highest at noon, sunset at 21:00 game time, then the moon
  takes the same path. Terrain and buildings no longer show the baked sun shadows from the map's fixed light direction;
  their baked sunlight is replaced by the moving sun with real-time shadows, while ambient light and baked lamps stay.
  Terrain now casts shadows too (mountains, cliffs).
- Shadows no longer flicker or pop in and out while turning the camera: the mirrored view is now done by flipping the
  finished 3D image instead of a mirrored camera, which broke Godot's sun shadows. Names, floating numbers, quest icons,
  mouse picking and 3D sound follow the flipped view as before. Characters and monsters cast clearly visible shadows.
- Maps whose data has no night (e.g. the human and elf starting areas) get a generated night with darker, bluish light and
  fog; all nights are a bit darker.
- Day and night now follow the minimap clock over a full 24-hour day. The original runs a 4-hour game day while its
  minimap shows the real server clock, so light and clock never matched (at 18:20 it was 14:00 in the game); a manual
  time of day now looks exactly like the same clock time.
- Manual time of day: in the SERVER dock, tick "manuell" and move the slider (0:00 – 23:45); the running server switches
  everyone in the world at once. Unticked, day and night follow the server clock. The same value is the server setting
  `tageszeit` (`HH:MM`).
- Needs a new **EXPORT** (terrain normals for the moving sun).

**Sky**
- Every area shows the original game's sky images again (cloud dome with drifting clouds; day and night images blend
  during dusk and dawn), rebuilt from the game data exactly like the original sky sphere.
- Sun with a red-orange glow at sunrise and sunset, at night the moon and twinkling stars. The moon phase follows the real
  lunar calendar; in the SERVER dock it can be set by hand like the time of day ("Mond: manuell", server setting
  `mondphase` = day of the lunar cycle 0 – 29). The half moon is drawn as a rounded crescent, and the dark part shimmers
  faintly in earthshine in front of the sky. Stars no longer shine through the moon.
- The Sleeping Jungle has its own swamp sky (an unused sky from the game data) with matching misty fog.
- Lens flare like the original: looking into the sun shows its rings and discs across the screen, and the moon gets a
  soft glow at night. Terrain and visible buildings block it, and it fades in and out smoothly. The sun flare checkbox
  in the settings works (on by default, as in the original).
- In OpenGL, trees and buildings were red at night; their night colours now show correctly in both renderers.
- Needs a new **EXPORT** (sky images for the standalone game, night colours of buildings).

**Items**
- New *Potion of Completion* (Trank der Vollendung): free and unlimited in the "Gratis EXP" tab of Shylia's Market;
  right-click in the bag drinks it (2 s) and raises the character to the maximum level 80.

**Effects** (compared with recordings of the original game)
- Skill effects now appear where the original places them: offset and rotation from the model file are applied, e.g.
  the two sweeping arcs of the assassin's *Ermorden* (Assassinate) now swing at chest height around the character and
  the target instead of lying flat on the ground. This affects most skills of all classes.
- Effects keep their own base size from the effect file (about one in five effects has one, e.g. the ice ball or the
  thrown dagger), which skill, flight and hit effects used to replace.
- Effects on scaled bones sit in the right place: the wild boar's eyes glow again (the glow used to lie on the ground
  under its chin).
- The ring under the selected target is the original effect instead of a plain coloured ring: every monster and NPC
  uses its own ring variant and size from the game data (the wild boar gets a white-gold glowing rune circle), characters
  get the basic ring.
- Effect surfaces that the original lays onto the ground (traps, frost and light circles, the target rings; 266 effect
  files) now lie flat; they used to stand upright with their lower half sunk into the ground.
- Skill effects fade out at the end of their action like in the original (usually over one second) instead of
  disappearing at once, e.g. the arc of *Stich der Qual*.
- Skill and hit effects play only once like in the original: each part runs as often as its effect file says, then the
  effect is gone. Before, an effect that lived longer than its own length started over, so the end of *Stich der Qual*
  repeated several times while fading out; now the arc dissolves into its misty trail like in the original videos.
- Effect colours closer to the original: model layers of effects are drawn in the original layer order (the white glow of
  the *Stich der Qual* arc lay under its teal and black layers), transparent ones get alpha testing and the original's
  fixed effect light, "super light" layers (one/one blending) add their full colour regardless of alpha, and alpha-blended
  layers lost an old 30 % damping that the original never had. The *Stich der Qual* arc is now a bright band instead of a
  dark teal one with a black seam; *Ermorden* still looks thinner and whiter than in the original.
- Effects end like in the original: an effect (or the sub-effect of a container) whose transparency reaches 95 % is no
  longer drawn at all, including its "super light" layers, and fading out at the end of an action now also reaches
  container effects. Animated texture sequences count from the start of their own part. Before, the ring of *Ermorden*
  stayed on screen for 1.6 s instead of 0.2 s, and the ink arc of *Kehlenschnitt* flashed up again just before it ended.
- Effects dissolve like in the original: effect parts with a dissolve shader (about 2,700 in the game data) are eaten
  away by a noise pattern over time instead of staying whole until they fade. The Lykan's *Kehlenschnitt* (Throat Slit)
  no longer leaves two dark blue streaks standing behind its arc.
- The other effect shaders of the original work too: *flowing* parts (about 300, e.g. weapon glows and assassin hit
  effects) run a second pattern through their texture, and effect models get their *shine* layers (about 280: wings,
  fashion, pets, the ghost image of a Lykan assassin skill) from a sphere map of the surface, the way the original's model
  shaders do it. These models also write depth like the original.
- The exported client now contains the target rings (they were missing from the export).
- Needs a new **EXPORT** for the standalone game (effects stored with the monster models, ground effects, target rings,
  effect shaders).

<img width="590" alt="Lykan Kehlenschnitt before and after: no more dark blue streaks behind the arc" src="screenshots/kehlenschnitt-dissolve.jpg" />
<img width="470" alt="Effect models with shine, fur and flow shaders before and after" src="screenshots/effect-shaders.jpg" />

**Stealth and transformation**
- *Pirschender Schatten* (Stalking Shadow) now hides you like in the original: your own character fades to half
  transparent over two seconds (in Vulkan and OpenGL), other players see nothing at all, and assassins sneak with their own
  movement and combat stance. As the original's tooltip says, stealth only works against players: monsters still see you.
- While stealthed, a blue veil of mist lies at your feet and you move 30 % slower (the original's hidden "stealth slow"
  state with its effect). Attacking or using a skill ends the stealth, and so does being hit; the damage bonus for your
  next attack and the veil end with your first hit instead of lasting 30 seconds. The extra critical chance comes from a
  talent, as in the original (talents are not implemented yet).
- The half-transparent character no longer flickers: all its parts now write their depth before their colour, so their
  drawing order no longer matters.

<img width="640" alt="Stalking Shadow: casting, blue veil at the feet, half-transparent character" src="screenshots/stealth-veil.jpg" />
- The Lykan *Werwolf-Verwandlung* turns your character into the werewolf from the game data for 15 seconds, with the
  original transformation effect, its own movements and skill effects, 15 % shorter cast times and slows removed.

**Combat display**
- Floating numbers use the original images from the game data: white italic digits for your normal attacks, yellow for
  your skills, red with a minus for damage you take, "KritTreffer" in front of bigger critical hits, "Verfehlt" and
  "Immun", green heals and a turquoise "EXP" above your head. They jump out, drift aside and fade like in the original.
  Only hits that involve your own character show a number.
- Monster names appear only on the selected monster and the one under the mouse cursor, with a red health bar under the
  selected target; NPC and player names show up to 25 m, as with the original's default settings.

**Monsters**
- Killed monsters play their whole death animation again (the wild boar rears up and collapses), lie for a moment and
  then fade out instead of vanishing; since the frame-rate work of 2026-11-30 the animation stood still in its first
  frame.
- In combat, monsters stand in their combat stance between attacks (the boar lowers its head) and return to their normal
  stance a few seconds after the fight.
- A killed monster that drops something and is not a boss is knocked back up to 10 m from its killer, as in the
  original: the corpse slides away in about half a second and stops at obstacles.
- Soul energy flies to the character as green orbs (the wild boar drops 1 – 5 in about 44 % of kills, plus a yellow orb
  for the soul coins): the orbs rise from the corpse, hover for a moment and curve towards the character with a green
  trail, where a green swirl lights up. Everyone nearby sees them. The energy itself (anima bar) is not implemented yet.
- Server and client must both be updated (protocol 27). The soul drops come from `Server/npc_templates.json`; re-create
  it with `tools/server_data/npc_templates.gd` (an older file has no soul drops, so no orbs fall).

</details>

<details>
<summary><b>2026-12-01</b> – faster particle effects and lights, less memory, detailed resource monitor, names, water, character eyes and skin, day and night, real shadows</summary>

**Frame rate**
- Effects that show a small sub-effect at every particle (e.g. the mage's *Finsterer Schutz* with about 1,400 copies)
  now place those copies on the graphics card instead of in a script every frame: the shield costs about 0.5 ms per
  frame instead of 7.3 ms (Port Kalaires: 200 instead of 84 FPS with the shield on). The picture stays the same.
- Lights of map effects (lanterns) that are far away or out of view update less often: Port Kalaires spends 0.15 ms
  per frame on its 131 flickering lights instead of 0.9 ms. NPCs stop re-posing their model once they face their
  direction, and map objects check their view distance spread over several frames instead of all at once.
- **F11** shows a detailed resource monitor below the character panel: frame time (average and longest of the last
  second), scripts, physics, render CPU/GPU, draw calls, triangles, nodes, texture and buffer memory, how many effects
  and animations update per frame. It also works when the short monitor is off.

**Memory** (Port Kalaires, highest view distance)
- Building and model textures are stored compressed with mipmaps; terrain texture arrays no longer keep a copy in
  RAM. Building meshes are stored compressed as well. Graphics memory 727 → 641 MB.
- Terrain collision uses height fields instead of triangle meshes: 2.5 → 1.45 million collision triangles, about
  65 MB less RAM. Walking, NPC ground height and auto-pathing behave the same (checked against the old meshes, at most
  3 mm apart).

**Light, day and night**
- Characters, NPCs, monsters and map models are lit like the original's fixed-function lighting: texture × (glow +
  ambient + sun) computed in the same colour values as the original, so the lit side is no longer too dark and NPCs no
  longer look pale. NPCs and monsters get the original's 0.22 extra glow. The sun wraps softly around to the shadow
  side instead of cutting off sharply. Vulkan and OpenGL give the same values.
- Day and night follow the server clock like the original: one game day lasts four real hours, with dawn from 3:00 to
  7:00 and dusk from 18:00 to 21:00 game time. Terrain and buildings blend from their day to their night lighting, as do
  sun, ambient light, fog and sky; effects, sounds and music switch to night past the halfway point. Each area of a map
  now uses its own light, with the original's transition time.
- The vampire area (Morgental), the werewolf forest (Dunkelmond-Wald) and the Düsterwald stay at night with a brighter
  moonlight.
- Real shadows of the sun: buildings, characters, NPCs and map models cast them onto characters, terrain and buildings.
  The "Shadow" slider in the settings now works (off, 40, 80, 160 or 320 m). Baked building shadows and real ones don't
  stack, so only characters' shadows and characters standing in a building's shadow are new.
- Hovering the area name above the minimap shows realm, region and server, ping and server time like the original.
- Needs a new **EXPORT** for the night lighting of terrain and buildings; older exports stay at day lighting.

**Fixes**
- NPC and player names and quest icons are hidden behind buildings, terrain and trees like in the original instead of
  showing through walls.
- Water refracts the ground through the area's underwater fog and reflects the area's sky, so it turns dark at night
  instead of glowing turquoise (e.g. in the werewolf forest).
- Player characters have eyes again. The eyeballs sit in a part of the face texture whose alpha is 0; like the
  original's body shader, that alpha now only masks the skin colour instead of cutting the eyes out.
- Player skin and hair no longer look pale: a material's glow now scales the texture like the original's lighting
  (plus its 0.22 extra glow for characters) instead of adding the whole texture on top.

</details>

<details>
<summary><b>2026-11-30</b> – world map and teleporters, map streaming, fog, settings and music, multi-core export</summary>

**World map & travel**
- The 3D world is no longer mirrored: the camera renders like the original's left-handed Direct3D view, so maps,
  characters (weapon in the right hand) and texture lettering face the right way; the minimap shows east on the right
  like the original, and A/D and right-drag turning are adjusted.
- **M** opens the area map like the original: zone image, marks, monsters with levels, your own cursor;
  a click starts auto-pathing.
- World view with the regions of the original world map: white outline on hover, a click opens that world's zone map.
- Teleport stone NPCs: teleport window on the world map as it was before the Stormlegion destroyed the regions,
  dotted routes, fee and level checks.
- Changing worlds without logging in again; auto-pathing plans walking and teleports across worlds
  and says why no route exists (level, money, map not converted).

**Settings & sound**
- Settings window from the system menu: music and effects on/off, volume sliders for music, effects and ambience,
  Vulkan / OpenGL (restarts the client on request).
- Login music, area music and day/night ambient sounds like the original.
- Resource monitor (on/off under "Graphics" in the settings window): VRAM, RAM, CPU and GPU load and FPS in the top-left
  corner.
- The V-Sync checkbox in the settings window works (on by default); switch it off to go beyond the screen's refresh rate.

**Fog & view distance**
- Distance fog like the original: each area of a map (e.g. caves) has its own fog start, end and colour for day and night,
  with a smooth transition when you walk into another area.
- The view distance slider in the settings window works (5 levels like the original): buildings, effects and models
  fade out at the original distances, the fog adapts.
- Six more view distance levels for stronger PCs: the last one loads the map within 2 km around you – the size of
  Port Kalaires – with the fog moved back accordingly; every slider step now counts (before, only the first few percent
  of the slider did anything).
- World changes free the previous map: memory no longer grows with every teleport (test: 5.2 GB instead of 6.0 GB after
  s9 → s31 → Port Kalaires and back), and a world change no longer hangs for 30 s when a monster walks out of sight
  during loading.
- Additive effects (glows, light beams, sparks) fade out in the distance fog like in the original instead of showing
  bright fog-coloured squares around them.

**Map streaming**
- Maps are split into 256 m tiles during conversion; like the original, the client only loads the tiles around your
  character and frees the ones far away.
- Faster world changes (Port Kalaires 8–10 s instead of 16 s, s31 7–10 s instead of 12 s), and memory stays at about
  4.5 GB over seven world changes (before: up to 5.2 GB).
- Under Vulkan the tiles load in background threads and appear piece by piece while you walk; after a teleport within
  the same map your character waits until the ground at the target is there.
- Still open: short hitches when a large tile appears.

**Shaders**
- All effects (particles, decals, trails, rings, lightning, grids) now share one shader per effect type and render
  variant instead of one per effect, pixel-identical to before: a full conversion produces 95 shaders instead of
  about 40,000. Every distinct shader cost the graphics driver about 5 MB.
- World changes are more than twice as fast (Port Kalaires 4.7 s instead of 10.2 s, s31 4.1 s instead of 10.3 s), and
  the client starts at 1.6 GB and stays at about 2.4 GB over many world changes (before: 2.2 GB and 4.5 GB).

**Frame rate**
- Port Kalaires at the highest view distance runs about twice as fast (test, Vulkan without VSync: 106 instead of 45 FPS;
  view distance 4: about 190 FPS).
- Endless map and model effects run on the shader clock instead of being updated by a script every frame (before:
  650 effects wrote their time into 2,100 materials each frame).
- NPC and model animations update less often the farther away they are, and rarely while off screen.
- Occlusion culling from view distance 5 on: what lies behind buildings or hills is not drawn at all. The occluders are
  built per map tile during conversion from solid building walls and a coarse terrain grid (Port Kalaires at view
  distance 10, densest view: 12.0 → 5.9 ms per frame, draw calls 5,469 → 2,378).
- Buildings are merged per 64 m block and texture during conversion (fewer draw calls); the picture stays the same,
  and no building disappears earlier than before at the edge of the view distance. Port Kalaires at the highest view
  distance: about 200 FPS in the densest view (at the start of the day: 45 FPS).
- Note: with V-Sync on, a 60 Hz screen shows at most 60 FPS (and 30 FPS as soon as a frame takes a little longer than
  16.7 ms).

**Skills & effects**
- Damage shields; the mage's *Finsterer Schutz* costs 20 % of max mana, has a 10 s cooldown and absorbs damage.
- Effects with hundreds of particles no longer drag the frame rate down.
- Projectiles leave with the cast animation; no more hitch when status effects like the ice arrow's frost start.
- Transparency under Vulkan now matches the original (and OpenGL).

**Models & interface**
- Monster sizes from the original model files (some monsters were far too big or small).
- Dialogs can be moved with the mouse; "Create account" no longer covers the login box.
- The loading screen fills the window; the character list shows the right class icons.

**Export & editor**
- The export runs on several cores; core count and free memory are detected automatically, with a memory buffer
  for other programs (test project with 7 maps: 1 min 38 s instead of ~45 min).
- The final export step needs ~1.5 GB of memory instead of over 12 GB. The converted data ships as a second file
  `PWE-Client.daten.pck`, which belongs next to the program.
- Importing a large map in the editor runs in its own process (map s1: 3.4 GB instead of 12.5 GB editor memory).
- The editor camera moves smoothly over large maps.
- Fixed: region outlines on the world map were missing in the exported client; cleanup takes seconds instead of minutes.

**Tests**
- Walk test with a frame-time limit; picture comparison Vulkan / OpenGL.

</details>

<details>
<summary><b>2026-11-23</b> – standalone Linux client, smooth first skill cast</summary>

**Export**
- New **EXPORT** dock in the editor with client and server export buttons per platform;
  *Client Export for Linux* works, the other platforms and the server export follow later.
- The export converts all game data to Godot resources up front: maps, characters and their skins, weapons,
  NPC and monster models, effects, item / NPC / quest tables, Lua data, dialogs, texts and fonts
  (German, English, French), sounds and music.
- Every step runs in its own Godot process with a memory limit; an interrupted export resumes where it stopped.
- The exported client runs **without the original game files**: it only reads its own converted data,
  including a listing of all original file paths.
- New smoke test for the exported binary (account, login, world, map, character and NPC models)
  that also checks that no original file is read.

**Skills**
- The effects and sounds of your own skills (and their buff effects) are loaded while entering the world:
  no more stutter on the first cast.
- Fixed: a skill animation kept repeating until the next animation started.

</details>

<details>
<summary><b>2026-11-22</b> – effects like the original, faster loading</summary>

**Effects**
- Distortion (warp) layers work like the original and no longer cover the effect
  (e.g. the mage's fireball and the campfire are no longer pink).
- Effect parts are drawn in the original order; particle sizes follow the effect's scale
  (oversized lightning on NPCs fixed).
- Ambush and similar skills leave their trail in the world instead of sticking to the character.
- Level-up effect and sound, sparkle on quest items and gathering points, gathering animations
  (ground gathering plays only the loop, like the original).
- Dragon boss in s31: its lightning now has the original size (top: before, bottom: now).
- Warrior skill *Blitzschläger* (German client name): one lightning bolt along the sword instead of
  four parallel lines (top row: before, lower rows: now).
- Models from older map imports rebuild their effects in the client, no re-import needed.

<img width="360" alt="Dragon lightning before and after" src="screenshots/dragon-lightning.png" />
<img width="480" alt="Blitzschläger sword lightning before and after" src="screenshots/lightning-blade.png" />

**Performance**
- Shared effect shaders: loading the town map s31 with Vulkan went from 15.4 s to 5.5 s.
- Building collision is precomputed at import (2–3 s → 30 ms per map).
- Imported scenes are stored in binary form; character models are cached
  (building a character: 460 ms → under 100 ms).

**World**
- Auto-pathing steps around thin walls the navigation map does not know
  (e.g. the booth at the revival point in s9).

</details>

<details>
<summary><b>2026-11-21</b> – quest fixes, werewolf chain, login timeout</summary>

**Quests**
- Abandoning quests like the original: right-click menu on a quest, items handed out by the quest are taken back.
- Quest NPC locations come from the server's spawn data.
- Werewolf quest chain: the grave quest needs the blood effect first; quests that complete instantly finish
  as soon as the objective is reached; the "!" turns grey when a quest cannot be accepted yet.
- Location-bound quest items (e.g. seeds) only work at the right place and show the direction
  ("The region lies to the north").
- Skills can summon monsters (e.g. when sowing), taken from the original skill data.

**Network**
- Werewolf priest / assassin: no more disconnect on the first login (longer connection timeout while loading).

</details>

<details>
<summary><b>2026-11-16</b> – skills, quests, items, character window, cave collision</summary>


**Skills**
- Crowd control: stun, root, silence, disarm and immunities; the client locks input and greys out icons.
- Every starting skill of every class works (charge, heals, blessings, town portal).
- Passive skills and toggle skills / auras.
- Skill learning: class skills are learned automatically up to level 20, after that in the skill window for coins.
- Race skills are granted through the original hidden quests (from level 10); Prayer and the race blessings
  use the values from the client texts.
- Combined animations play their effects and sounds (e.g. the priest's heal).

**Quests**
- Monster and gathering objectives are links: a click starts auto-pathing to the nearest spawn;
  finished quests show a "Return to NPC" link.
- Quest EXP is scaled with the original level factor; quest minimum levels come from the server data.
- New quest rules: linked quests, buff requirements, "finish another quest n times", required items.
- Level-up rewards (trial essences), the level-up reward window and usable EXP cocktails.
- Quest log scrolls.

**Items & currency**
- Right-click to use or equip items; items can be destroyed (destroy button or drag out of the bag)
  with the original confirmation dialogs.
- Gathering points that need a tool take it from the bag automatically (e.g. the torch quest).
- Item tooltips run the game's own description scripts: original layout, icons, sell value.
- Soul coins (bound currency) from quests and monsters; skill learning spends them first.

**Character window**
- Two pages like the original (attributes / mastery and resistance) with the base values per level and active buffs.
- The 3D preview in the character window was removed (not in the original).

**World & collision**
- Building and cave collision is read from the building files like the original:
  no more falling through floors in the dwarf city or the Kindred area.
- The character climbs steps up to 0.8 m.
- The server places gathering points and monsters on cave floors instead of the terrain below.
- Auto-pathing walks around obstacles that the navigation map does not know.
- Town points per race; portal and revival use the nearest one.

**Tests**
- New test suites for all race/class combinations, quests, items and collision.

</details>

## Future Plans

**Next fixes**
- Floating NPC and gathering points on the ground in s31.
- Werewolf: Moon Mist.
- Smoother map streaming (no hitches when large tiles appear), distant terrain outline like the original.
- Buffs and blessings should not run out while offline.
- Quest markers (main quests first); a choice window for quests with several reward groups.
- Models: player eyes, missing textures, helmets.
- Effects: charge effect.
- Name plates hidden behind buildings; water shader in s31.
- Potions with a reserve (*Lebensquell*, *Lebensnektar*, …).
- Group, guild and legion chat once groups and guilds exist.
- Performance: server export for Linux, keep more of the frequently used data in memory.

**Skills**
- Monster skills, more skill effects (shields, cleanses, speed …), talents (e.g. the extra critical chance of stealth).

**Later**
- Terrain generator with paintable roads in the original look; connected maps with dynamic chunk loading.
- Skill editor: class → race → skill / buff / debuff / blessing, adjust values and texts.
- Monster inspection item: shows drops and drop chances (quest items included) from up to 50 m.
- Lighting: one-sided NPC lighting, baked map shadows.

## PWE-Manager (Godot editor plugin)

- **Reads the original client directly**: opens the game's `.pck` archives through a virtual file system,
  with no unpacking needed (including Chinese GBK-encoded file names and texts).
- **Models & animations**: characters, NPCs, monsters and equipment become Godot scenes with
  skeletons, animations, attachment points and animation events.
- **Visual effects**: the game's particle effect files are rebuilt as Godot nodes and shaders,
  with a preview player.
- **Maps**: terrain, buildings, water, lighting, ambient sounds and monster spawns are imported into one scene,
  along with the navigation data for pathfinding.
- **User interface**: the game's dialog layouts are rebuilt as Godot UI (textures, fonts, both UI skins).
- **Game data readers**: item and NPC database, quests, skills and status effects, plus a small
  interpreter for the client's compiled Lua scripts.
- **Data check**: compares client and server data (versions, quests, maps, spawns).
- **Native runtime** (`Runtime/`, Rust with godot-rust/gdext, MPL-2.0): fast effect runtime for exported clients –
  compiles `.gfx` text into a binary format and plays every effect of the game data natively, particles entirely on
  the GPU; the EXPORT dock builds the effect packs for the client.

## The game (client + server, written in GDScript)

- **Own server**: encrypted networking, SQLite database, accounts with salted password hashing,
  and a server control panel inside the editor.
- **Login & character creation** in the original look, covering all races and classes, appearance options
  and a 3D preview.
- **Open world**: explore the starting map with other players, NPCs and roaming monsters;
  minimap, chat, and target selection by click or Tab.
- **Original HUD**: character and target frames, hotbars, skill window, inventory, character sheet,
  quest log and quest tracker, with two switchable UI skins.
- **Quests** from the original quest data: NPC dialogues, kill and collect objectives, rewards,
  and auto-pathing to quest NPCs and locations.
- **Inventory & equipment**: equipped weapons and armor appear on the character; gathering; item tooltips.
- **Combat**: auto-attack with the original damage formula, hits, crits and misses, monster AI
  (aggro, chase, return home), death and revival, experience and level-ups.
- **Skills**: cast bar, mana costs, cooldowns and range checks; values come from the original skill
  formulas; skill animations and effects.
- **Status effects**: buffs and debuffs (damage and healing over time, stat changes, stacking rules),
  shown as icons with timers and tooltips plus visual effects on the character.
- **Languages**: German, English and French.

## Getting started

1. Install **Godot 4.7** and the SQLite GDExtension
   [sqlite3.gd](https://github.com/Yeicor/sqlite3.gd) into `addons/sqlite3.gd/`.
2. Copy your original *Forsaken World* client into `Stock-PWE-Client/` (the `.pck` files stay packed),
   and your server files into `Stock-PWE-Server/` (both folders are ignored by Godot and git;
   see *Folder structure* at the end).
3. Open the project. The **PWE-Manager** docks appear in the editor: import a map (e.g. the starting map `s9`)
   with the ECM-GFX-MAP dock.
4. The game server needs data tables (`addons/PWE-Manager/Server/*.json`) that are generated from your own
   client and server files with the scripts in `addons/PWE-Manager/tools/server_data/`
   (usage is described at the top of each script).
5. Start the server from the SERVER dock, then run the project to log in and play.
6. Optional: *Client Export for Linux* in the EXPORT dock builds a standalone client in `Export/Client-Linux/`
   that no longer needs the original files. It contains data converted from your own copy of the game,
   so do not redistribute it.

## Testing

An automated test suite (bots, UI-driven world tests, class, quest, item and collision tests,
server restart/reconnect tests and a load test with 25 bots) runs headless and with the Vulkan and OpenGL renderers.

## Status

Work in progress, see *Patch Notes* and *Future Plans* at the top.

## Screenshots

**GFX-Player** (new in the 2026-12-16 patch notes): plays, shows and edits the original effects right in the Godot editor.

<img width="1000" alt="GFX-Player in its own window: a fireball hit on the left, the values of its particle layer on the right" src="screenshots/gfx-player-fireball.jpg" />

<img width="1000" alt="GFX-Player with a magic circle made of 47 elements, each can be hidden or shown alone" src="screenshots/gfx-player-magic-circle.jpg" />

<img width="1400" alt="GFX-Player as a dock on the right side of the Godot editor" src="screenshots/gfx-player-dock.jpg" />

**Editor**

<img width="1400" height="600" alt="GFX editor" src="https://github.com/user-attachments/assets/e9de8fd2-4dd6-4667-a52b-757088faa872" />

<img width="1000" height="1200" alt="GFX element properties" src="https://github.com/user-attachments/assets/e21b6dcd-f057-4037-92ab-7afc9e71dd1e" />

<img width="1920" height="1040" alt="Editor overview" src="https://github.com/user-attachments/assets/219eba5d-c5c7-43c4-b38d-44e000333331" />

## Folder structure

Where your own game files go (folders only). Both `Stock-` folders are ignored by Godot and git.
`Deu/`, `Eng/` and `Franz/` hold the unpacked language files of the German, English and French client.

```text
<Godot project>/
├── addons/
│   ├── PWE-Manager/              this plugin
│   └── sqlite3.gd/               SQLite GDExtension
├── game/
├── Stock-PWE-Client/             original client, unchanged
│   ├── data/
│   ├── font/
│   ├── maps/
│   │   └── s9/  s31/  …          one folder per map
│   ├── music/
│   ├── resources/                the .pck files, kept packed
│   ├── Deu/                      German
│   │   ├── data/                 elements.data, path.data, tasks.data
│   │   ├── interfaces/
│   │   ├── script/
│   │   │   ├── config/
│   │   │   ├── interfaces/
│   │   │   ├── item/
│   │   │   ├── itemdes/
│   │   │   ├── itemdesc/
│   │   │   ├── skill/
│   │   │   └── skillstr/
│   │   └── surfaces/
│   │       └── icon/  iconset/  login/  window/  …   all UI image folders
│   ├── Eng/                      English (no data/ folder yet)
│   │   ├── interfaces/
│   │   ├── script/               same subfolders as Deu
│   │   └── surfaces/             same subfolders as Deu
│   └── Franz/                    French
│       ├── data/
│       ├── interfaces/
│       ├── script/               same subfolders as Deu
│       └── surfaces/             same subfolders as Deu
└── Stock-PWE-Server/             original server files, unchanged
    └── server-fw/
        └── gamed/
            └── config/           elements.data, aipolicy.data
                └── a01/  s9/  …  one folder per map
                    ├── airmap/
                    ├── map/
                    └── movemap/
```

## Disclaimer

Non-commercial fan project. Not affiliated with or endorsed by Perfect World or its subsidiaries.
*Forsaken World* and all related names are trademarks of their respective owners.
