# PROJECT: BAHAW-BAHAW ONLINE

## 1. Game Overview
- Genre: Competitive multiplayer action game.
- Inspiration: Traditional Filipino playground game Bahaw-Bahaw.
- Perspective: First-person.
- Dimension: 3D.
- Platform: Windows PC initially, with potential Steam release.
- Multiplayer: Online competitive matches.
- Art direction: Stylized 3D graphics with Filipino-inspired environments.

## 2. Technology Stack
- Game engine: Godot 4.8.
- Programming language: GDScript.
- Renderer: GL Compatibility.
- Physics: Jolt.
- 3D modeling: Blender.
- Version control: Git and GitHub.
- Future multiplayer backend: Evaluate Nakama or another suitable authoritative multiplayer solution.
- Future database: PostgreSQL if required.

## 3. Gameplay Concept
The game is based on traditional Filipino playground mechanics.

Potential gameplay mechanics include:
- Two opposing teams.
- Each team has a home base.
- Players can tag opposing players.
- Tagged players may become prisoners.
- Teammates can rescue imprisoned players.
- Players attempt to capture or reach the opposing team's base.

These rules are initial design concepts. Do not assume every rule is finalized. Keep gameplay systems modular so rules can be changed later.

## 4. Development Principles
- Build the game incrementally through milestones.
- Prioritize a functional first-person prototype before multiplayer.
- Use modular, reusable and maintainable GDScript.
- Separate player controls, gameplay mechanics, UI, networking and game systems.
- Use Godot-native features whenever practical.
- Avoid unnecessary plugins and dependencies.
- Do not introduce multiplayer complexity before the single-player prototype works.

## 5. Performance Requirements
- Optimize for lower-end Windows PCs.
- Use efficient 3D models, textures and lighting.
- Avoid unnecessarily expensive shaders and visual effects.
- Maintain scalable graphics settings.
- Consider performance on systems with limited RAM and GPU memory.

## 6. Code Quality and Safety
- Use Godot 4.8-compatible APIs and GDScript.
- Follow consistent naming conventions.
- Explain significant architectural decisions.
- Never overwrite or delete existing files without approval.
- Before modifying important files, inspect their existing contents.
- Test scripts and scenes whenever possible.
- Explain errors and how to fix them.
- Do not claim something works without verifying it.

## 7. Claude Code Working Rules
- Inspect the project before making changes.
- Explain the purpose of significant changes.
- Work on one milestone at a time.
- Ask for approval before major architectural changes or adding dependencies.
- Keep documentation updated when architecture changes.
- Preserve compatibility with the current Godot project.

## 8. Current Development Milestone

- Phase 1 – Development Environment Setup: COMPLETE.
- Phase 2.1 – First-Person Prototype: COMPLETE. Implemented and tested:
  - Player controller (`scenes/player/player.tscn`, `scripts/player/player_controller.gd`).
  - Test map (`scenes/maps/test_map.tscn`), set as the main scene.
  - HUD with a centered crosshair (`scenes/ui/hud.tscn`, `scripts/ui/hud.gd`, `scripts/ui/crosshair.gd`).
  - Movement with smooth acceleration and deceleration.
  - Jumping.
  - Sprinting.
  - Collision with the environment.
- Phase 2.2 – Planning: COMPLETE. Approved implementation order:
  - Phase 2.3 – Player Foundation (input and movement split, movement config, player state, reset, local/remote modes, physics layers).
  - Phase 2.4 – Game Scene, Spawn and Respawn.
  - Phase 2.5 – Settings and Pause Menu.
  - Phase 2.6 – Interaction System.
  - Phase 2.7 – Placeholder Player Body and Animation.
- Approved Phase 2.2 decisions:
  1. Character body: placeholder built only from Godot primitives. No Blender and no downloaded or third-party character assets yet. Keep the model modular so a proper rigged model can replace it later.
  2. Movement settings: player preferences are mouse sensitivity, invert Y, field of view, and hold/toggle sprint. Movement speeds are game rules controlled by the game, not player-adjustable preferences.
  3. project.godot: changes are approved milestone by milestone. Explain the changes and show the proposed diff, then apply them only after approval.
  4. Automated tests: lightweight headless tests live in `tests/` and use built-in Godot functionality only. No testing plugins.
  5. Git: work on the `Developer` branch. Before committing, verify the branch and show `git status` and the exact files and changes. Commit or push only after explicit approval.
- Phase 2.3 – Player Foundation: COMPLETE. Implemented and tested:
  - Input collection (`PlayerInput`, `PlayerInputState`) separated from the movement simulation (`PlayerController.simulate()`).
  - Movement rules in `MovementConfig` (`resources/player/default_movement.tres`); Phase 2.1 movement feel unchanged.
  - Local and remote player modes (`setup_local()`, `setup_remote()`, `set_input_state()`).
  - Movement-state signals (`jumped`, `landed`, `sprint_changed`) and `reset_to()`.
  - Named physics layers: 1 world, 2 players, 3 interactables, 4 triggers.
  - Headless tests in `tests/`; run with `godot --headless --fixed-fps 60 --path . --script res://tests/run_tests.gd`.
- Phase 2.4 – Game Scene, Spawn and Respawn: COMPLETE. Implemented and tested:
  - Game scene (`scenes/main/game.tscn`, `scripts/game/game.gd`) is now the main scene; it owns the map, players and HUD.
  - `scenes/maps/test_map.tscn` is a map-only scene with team spawn points and a kill zone.
  - `SpawnPoint` markers with placeholder teams A and B (`Teams`).
  - `PlayerSpawner` creates, places and respawns every player. It refuses invalid or duplicate IDs, a second local player, and spawns without a free spawn point, and never places players overlapping.
  - `KillZone` below the map; players who fall respawn instantly through `reset_to()`, reusing the same node.
  - Mouse capture moved from `PlayerInput` to the game scene (`MouseCapture`).
  - Development-only F9 respawn key (`DebugRespawn`), active in debug builds only.
- Next milestone: Phase 2.5 – Settings and Pause Menu.

Do not implement Phase 2.5 yet.
