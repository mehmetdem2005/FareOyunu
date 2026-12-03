# FareOyunu — world development instructions

The verified game baseline is P18_verified/project.godot. Never use the inherited P7 project as the reference. Read docs/FOUR_ISLANDS_WORLD_MASTER_PLAN_TR.md before world work. Keep reference/p18-60fps unchanged.

## Terrain skills
For terrain, read .agents/skills/scenario-godot-3d-world/SKILL.md, its required scenario-godot-expert sibling, .agents/skills/godot-procedural-generation/SKILL.md and .agents/skills/gamedev-procedural-gen/SKILL.md. For level flow, read gamedev-level-design. These are pinned third-party development references, not Godot runtime addons. Inspect scripts before running; never run their project installers directly on P18 or use them to replace existing Terrain3D, renderer or physics. Their defaults (including Godot 4.7.2, Forward+, Jolt and navigation baking) do not override this project's Godot 4.8 RC1 Mobile and terrain-only scope. No light, shadow, water, painting or props until the user explicitly asks. No paid external services or credentials. Use deterministic offline generation and verify actual terrain data, editor previews and geometry, not AI concept images as proof. CI passing is not Android performance proof.

Skills are sourced from pinned upstream commits via .github/workflows/install-terrain-skills.yml. Do not add them to exported game assets. Keep licenses and source manifest.
