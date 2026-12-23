# Mech Boss Prototype (Godot 4.6)

A first playable prototype of a 3D action boss fight for PC. You pilot a giant
bio-mech in a city at dusk and fight one boss. The mood is inspired by classic
mecha anime. The arena and effects are original. The player mech, rifle and boss use
third-party models supplied by the project owner (see Credits).

## How to run

1. Install **Godot 4.6** (standard build, not .NET): https://godotengine.org/download
2. Open Godot, click **Import**, pick this folder's `project.godot`.
3. Press **F5** (Run Project).

The mouse is captured while playing. Press **Esc** to open the settings, which
pauses the fight and frees the mouse. Press **Esc** again to go back.

## Controls

| Action | Key |
| --- | --- |
| Move | W A S D |
| Look / aim | Mouse |
| Attack with current weapon (fist combo / rifle, hold to fire) | Left mouse |
| Switch weapon: fists ↔ rifle | Right mouse |
| Jump | Space |
| Sprint (hold while moving) | Shift |
| Block (hold) | E |
| Reload (only if unlimited ammo is turned off) | R |
| Plug in / eject power cable | F (near a pylon) |
| Berserk (when the rage meter is full) | Q |
| Restart after win / loss | Enter |
| Settings (music / SFX volume), pauses the fight | Esc |

All of these can be rebound in **Project > Project Settings > Input Map**.

## How the fight works

- **Barrier**: the boss starts behind a barrier that absorbs all damage. It has
  no visible bubble; watch the A.T. FIELD bar at the top of the screen.
  Break it (200 points) and the boss is stunned for 2.5 s. The barrier comes back
  after 8 s.
- **Core**: while the barrier is down, hits on the red core deal **3x** damage.
- **Boss attacks** (it attacks faster below 50% health):
  - *Slam*: a red ring appears on the ground, then a shockwave. If it hits you,
    it also **cuts your power cable**. Sprint out of the ring or perfect-block it.
  - *Beam*: a red aim line follows you, then locks and fires. Buildings block
    it, so use them as cover, or sprint sideways after it locks.
- **Power cable**: you start plugged into a pylon (the lamp turns green). While
  plugged in, the battery recharges. If you eject the cable, walk more than 45 m
  from the pylon, or the slam cuts it, a **5-minute internal battery countdown**
  starts. At zero you lose. Walk to any pylon and press **F** to plug back in.
- **Rage meter** (red bar): fills when you deal damage (+1 per 10) or take
  damage (+1 per 2). When it is full, press **Q**: the Eva screams for 2 s
  (it can't act but can't be hurt), then goes berserk for 10 s: +50% damage,
  +50% movement and attack speed, a red glow, and the battery stops draining.
  Q does nothing (the panel shakes) while the meter is not full.
- **Weapons**: right mouse switches between fists (left-click
  combo: punch, punch, heavy finisher) and the rifle (hold left mouse to fire).
- **Block and AT Field**: hold **E** to raise an orange AT Field in front of
  the Eva; blocked hits from the front do 20% damage. Press E just before a
  hit lands (within 0.2 s) for a **perfect block**: no damage, +15 rage, and
  Sachiel staggers for 1.2 s if it was a punch or stomp (beams are
  just cancelled). Pressing E again within 0.4 s does not reopen the window.
- **Hit feel**: punches freeze the action for a split second (longer on
  the finisher) and shake the camera; Sachiel leans back from each hit. A
  finisher during Sachiel's wind-up interrupts the attack while its barrier
  is down.
- **Switched off**: the barrier's orange bubble and the homing orbs. To bring one
  back, select the Boss node and tick **Health > Barrier Visible** or
  **Attacks > Volley Enabled** in the Inspector.
- **Attack tells**: Sachiel glows orange-red before every attack. Punch:
  hands glow for 0.35 s first (0.9 s warning). Stomp: the red ring flashes
  faster and an orange disc grows to its edge exactly when it hits (1.1 s).
  Beam: a thin red aim line and a growing orb at its mouth; the line turns
  white and flickers when the aim locks (last 0.42 s of 1.4 s). Enraged,
  all warnings are 1.35x shorter.
- **Rifle**: unlimited ammo for now (Player > Rifle > Infinite Ammo; turn it off for 8-round magazines, 32 in reserve, R to reload).
- **Destructible city**: every building can be knocked down by your melee and
  rifle and by the boss's slam, beam and orbs. Buildings darken and shake as they
  take damage, then collapse into rubble you can walk through. Taller buildings
  take more hits (health = 60 + 2 per metre of height, so 84 to 180). The boss is
  much stronger against buildings (slam 150, beam 200, orb 40), so hiding behind
  one from the beam only works once or twice. Smashing buildings does **not**
  fill the rage meter.

Every number above is an exported variable. Select the Player or Boss node and
change it in the Inspector, no code needed.

## Project layout

```
project.godot
scenes/
  main.tscn               the level: sky, sun, pylons, arena, player, boss, HUD
  player/player.tscn      player mech
  boss/boss.tscn          boss
  arena/power_pylon.tscn  power socket
scripts/
  main.gd                 connects everything, win/lose/restart
  player/player.gd        movement, camera, combat, power, rage, berserk
  boss/boss.gd            AI, attacks, barrier, core
  boss/boss_projectile.gd homing orb
  arena/arena.gd          generates ground, walls and buildings at runtime
  arena/building.gd       destructible building (health, cracking, rubble)
  arena/power_pylon.gd
  ui/hud.gd               HUD (built in code)
  ui/settings_menu.gd     Esc menu: music and SFX volume
  common/hurtbox.gd       damage zones (body, core)
  common/audio_settings.gd  bus volumes, saved to user://settings.cfg
  common/anim_helper.gd   plays animations on imported models if present
assets/models/            put your FBX files here
tools/
  setup_input_map.gd      regenerates the input map in project.godot
  smoke_test.gd           headless test of the core rules
  settings_test.gd        headless test of the settings menu
```

## Swapping in your FBX models

The player and boss scenes keep the visuals separate from the gameplay nodes:

```
Player (CharacterBody3D)       <- gameplay script, do not delete
  CollisionShape3D             <- resize to fit your model
  Model                        <- put your model in here
    Placeholder                <- delete this when your model is in
  MeleeHitbox, Muzzle, CableAttach, CameraPivot, ...  <- gameplay helpers
```

Steps (same for the boss):

1. Copy the `.fbx` (and its textures) into `assets/models/`. Godot imports it automatically.
2. Open `scenes/player/player.tscn`.
3. Drag the imported `.fbx` from the FileSystem dock onto the **Model** node.
4. Delete **Model/Placeholder**.
5. Scale and rotate the new model so that it stands on the origin, is about
   10 m tall (boss about 20 m), and **faces -Z**: its face should point the
   opposite way to the blue Z arrow of the gizmo. Adjust only the model node,
   not the Player root.
6. Resize **CollisionShape3D** to fit, and move **MeleeHitbox**, **Muzzle** and
   **CableAttach** to sensible spots (fist reach, rifle tip, back).
7. If the model has animations, select the Player node and edit
   **Animation Names** in the Inspector so each game name (idle, walk, run, jump, scream,
   block, attack_light, attack_heavy, fire, hit, death) maps to the clip name
   in your file. For the boss: idle, walk, slam, beam, volley, stunned, death.
   Missing clips are simply skipped.

For the boss, also move **CoreHurtbox** onto the model's weak spot and resize
**Barrier** to surround the model.

## Testing

```
godot --headless --path . --script res://tools/smoke_test.gd
```

It loads the level and checks the barrier, core multiplier, melee, rifle,
block and perfect block, sprint, battery drain, berserk and boss attacks, then prints PASS/FAIL.

## Known limits and risks

- **FBX import**: Godot 4.3+ imports FBX natively (ufbx). Some files come in at
  the wrong scale (often 100x) or rotated. Fix it on the Model node or in the
  Import dock (Root Scale). Embedded textures sometimes fail to link; if a model
  looks white, reassign the textures in the material.
- **Animations from other tools** (Mixamo etc.) may use different bone names per
  file. Animations only play on the skeleton they were imported with.
- **Placeholder visuals and no audio**. Hit reactions are minimal (no hit-stop,
  no camera shake yet).
- **Performance**: each collapse spawns 6 physics chunks that freeze after 4 s.
  If the game slows down on your PC, lower `RUBBLE_CHUNKS` in `building.gd`.
- Pylons and the outer arena walls cannot be destroyed.
- The city layout is generated from a seed at runtime, so buildings do not show
  in the editor. Change `seed_value` on the Arena node for a new layout.
- The hit animation is overridden by idle/run on the next frame. This will be
  fixed when real animations exist and an AnimationTree is added.

## Credits

Player mech model: This work is based on "Evangelion - Eva 01 Rigged"
(https://sketchfab.com/3d-models/evangelion-eva-01-rigged-cec471affcb445cb9231bba50267191a)
by Tokufans 3D (https://sketchfab.com/najwanazhiim) licensed under CC-BY-4.0
(http://creativecommons.org/licenses/by/4.0/). Files: `assets/models/eva01/`.
Animations: Idle, Walking, Two Cycle Sprint, Punching, Spell Cast (block),
Firing Rifle and Getting Hit (Mixamo FBX in
`assets/animations/`) are retargeted onto the model's rig by
`tools/bake_eva_animations.gd`, which writes `assets/animations/eva01_animations.tres`.
After adding or changing a clip, add it to the CLIPS list in that script and run:
`godot --headless --path . --script res://tools/bake_eva_animations.gd`
Then map it in the Player's `animation_names` in the Inspector.

Rifle model: This work is based on "M16 Assault Rifle"
(https://sketchfab.com/3d-models/m16-assault-rifle-339d0f7b21024387853dd926a5d51b50)
by Mateusz Woliński (https://sketchfab.com/jeandiz) licensed under CC-BY-4.0
(http://creativecommons.org/licenses/by/4.0/). Files: `assets/models/m16/`.

Boss model: This work is based on "Sachiel"
(https://sketchfab.com/3d-models/sachiel-b2b9e4844351447bb267f705de8e3c27)
by Tigerar1 (https://sketchfab.com/allanromanreyes) licensed under CC-BY-SA-4.0
(http://creativecommons.org/licenses/by-sa/4.0/). Files: `assets/models/sachiel/`.
In game the boss uses the rigged version below (`assets/models/sachiel_rigged/`),
with Orc Idle and Walking from `assets/animations/sachiel/`.

Rigged boss model: This work is based on "Sachiel Dancing"
(https://sketchfab.com/3d-models/sachiel-dancing-5a670ff04a434dfc87a91c4906edce41)
licensed under CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/).
The author name in the downloaded license file was a placeholder
("USER_NAME_USED"); check the Sketchfab page for the real name.
