# Storyteller

First-person walking simulator with puzzles and logs to read and listen to.
"Storyteller" is a working title.

Built with **Godot 4.7.2** (standard build, GDScript), Forward+ renderer, Jolt physics.

## Running it

Open `project.godot` in Godot.

- **F5** runs the project and opens the **scene launcher**, which lists every scene under `levels/`. Pick one to play it.
- **F6** runs the scene you have open in the editor directly, skipping the launcher.
- In a level, **Esc** opens the pause menu: resume, restart the scene, go back to the scene list, or quit.

### Controls

| Action   | Keyboard / mouse | Gamepad          |
| -------- | ---------------- | ---------------- |
| Move     | W A S D          | Left stick       |
| Look     | Mouse            | Right stick      |
| Sprint   | Shift            | Left stick click |
| Jump     | Space            | A                |
| Crouch   | Ctrl or C (hold) | B (hold)         |
| Interact | E                | X                |
| Pause    | Esc              | Start            |

Bindings live in Project Settings > Input Map.

## Layout

```
assets/               Raw art and audio, grouped by type
  materials/blockout/   Flat-colour materials for blocking out levels
  audio/ models/ textures/
interaction/          Interactable (the thing you use) and Interactor (the player's ray)
levels/               One folder per level; everything here shows up in the launcher
  sample_room/          Two-room test level set up for light baking
player/               Drop-in first-person player and its HUD
tools/                Scripts for working on the project; hidden from Godot by .gdignore
ui/
  pause_menu/           Global pause menu (autoload "PauseMenu")
  scene_launcher/       Start screen that lists the levels (the project's main scene)
```

Scenes and the scripts that belong to them sit side by side. New systems (logs, puzzles, audio) get their own top-level folder, like `interaction/`.

## How to...

### Add a level

Create `levels/<name>/<name>.tscn`. It appears in the launcher automatically. Every `.tscn` under `levels/` is listed, except those in folders whose name starts with `_`, so pieces of a level that are not playable on their own can go in something like `levels/<name>/_parts/`.

### Make a scene playable

Instance `player/player.tscn` into it. Its origin is at the feet, and it starts out looking along its own -Z axis, so rotate it around Y to choose the starting direction. Nothing else is needed: the player brings its own camera and HUD and captures the mouse.

Movement speeds, jump height, mouse sensitivity and stance heights are exported on the `Player` node, so they can be tuned per level in the inspector.

### Make something interactable

Add an `Interactable` node (an Area3D) to the object, give it a CollisionShape3D covering the part the player should aim at, and either connect its `interacted` signal or extend the script. `levels/sample_room/light_switch.gd` is a small example. `prompt` is the text shown next to the key on the HUD.

### Physics layers

| Layer | Name         | Used by                                                     |
| ----- | ------------ | ----------------------------------------------------------- |
| 1     | world        | Level geometry and props (the default for new bodies)       |
| 2     | player       | The player's body                                           |
| 3     | interactable | `Interactable` areas; the player's ray scans layers 1 and 3 |

## Baking lights

`levels/sample_room/sample_room.tscn` is ready to bake but ships unbaked, so until you bake it you see direct light only.

1. Open the scene and select `Environment/LightmapGI`.
2. Click **Bake Lightmaps** in the toolbar above the 3D viewport.
3. The result is saved next to the scene as a `.lmbake` file plus `.exr` textures. Both are tracked with Git LFS.

What is in the scene to test with:

- **Sun** and **WarmLampBaked** use bake mode *Static*: fully baked, direct light and shadows included.
- **DisplaySpotRealtime** uses bake mode *Disabled*: a normal realtime light on top of the bake. The switch on the green wall toggles it.
- **EmissivePanel** lights the second room purely through its emissive material.
- The red and green walls are there to show colour bleeding.
- **ProbeLitSphere** has GI mode *Dynamic*: it is not baked and is lit by the lightmap probes, the way moving objects will be.

For your own geometry: a mesh needs a second UV channel to be baked. For primitive meshes tick **Add UV2**; for imported models set *Meshes > Light Baking* to *Static Lightmaps* in the Import dock. Lightmap resolution is controlled by `texel_scale` on the LightmapGI node (2 in the sample).

The sample level also has a doorway, a low crawl opening, a ramp and a platform for trying out the player.

## Automated check

`tools/smoke_test.gd` plays through the basics (launcher, movement, look, crouch, jump, interaction, pause menu) and exits with 0 when everything passed. Run it from the project folder through `tools/run_hidden.py`, which gives the game a real window and GPU but keeps it off your desktop: nothing appears, focus stays where it is, and the mouse is left alone (Windows only, needs Python 3).

```
python tools/run_hidden.py <path to godot.exe> --path . --disable-vsync --fixed-fps 60 --script tools/smoke_test.gd
```

Add `-- --shots=<folder>` to save screenshots along the way. `run_hidden.py` is not specific to this project and works for any program.

## Notes

- **Physics interpolation is on** (Project Settings > Physics > Common), which keeps movement smooth at any refresh rate. The player's camera is positioned by hand each frame so mouse look stays immediate; see `_update_camera()` in `player/player.gd`.
- **UI scale**: the UI is laid out for 1920x1080 and stretches with the window. The default theme is scaled 1.5x (Project Settings > GUI > Theme).
- **VR**: not set up yet. When it is, the camera and HUD under the player's `Head` are the parts to swap for an XR rig; movement and interaction do not depend on them.
