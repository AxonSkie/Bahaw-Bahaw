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
- Next milestone: Phase 2.2 – Planning.

Do not implement Phase 2.2 yet.
