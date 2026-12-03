# P18 — 59.86 FPS reference (archive upload pending)

IMPORTANT: This branch was created from exp/terrain3d-p7-pixel-cost as a staging location. Its inherited project files are NOT the verified P18 project. Do not build this branch as the P18 reference until the exact archive has been uploaded and verified. Do not merge it into development.

## Verified local archive
- Filename: Terrain3D-P18-FPS-Oncelikli.zip
- Size: 95478613 bytes
- ZIP entries: 617
- ZIP CRC check: PASS
- SHA-256: 9ab7f32d8d732358b56406be343edeca546af3c9d72bc46ac3d3098abd9438b8
- Upload status: PENDING (metadata only)

## User-reported device run, 2026-12-03
- Redmi Note 8 Pro, Mali-G76 MC4
- Godot 4.8-rc1 official, hash 7c97c297793ce4711679491d34693a5719a79ebe
- Average FPS: 59.8555960416476 (60 FPS cap)
- Frames: 2694; measured seconds: 45.008323; movement: 256.558734 m
- Mean: 16.70687565 ms; P95: 20.566 ms; P99: 22.689 ms; max: 53.518 ms
- Ground misses: 0; sampled peak draws: 69
- Mobile renderer; scale_3d=0.75; mesh_size=48; mesh_lods=4; full_world_physics=true; collision_mode=3; view_occlusion=false; sun_shadows=false; exact_pbr=true
- shader SHA-256: b75d821d306ba70d7cdd8a16cbb4b9dcc0528e2e211f790fe1beaa3870437941
- GPU timing unavailable; uncapped throughput and actual power consumption are not established.

## Exact project.godot settings from the verified archive
```ini
config_version=5

[application]

config/name="Terrain3D P18 - Tek Harita"
run/main_scene="res://pbr_integrated_walk.tscn"
config/features=PackedStringArray("4.8", "Mobile")

[display]

window/size/viewport_width=960
window/size/viewport_height=540
window/frame_pacing/android/enable_frame_pacing=false

[editor_plugins]

enabled=PackedStringArray("res://addons/terrain_3d/plugin.cfg")

[rendering]

renderer/rendering_method="mobile"
scaling_3d/scale=0.75

occlusion_culling/occlusion_rays_per_thread=32
```

The archive itself is still local. This metadata commit is not a complete backup. Preserve the original bytes; do not substitute P19 or reconstruct P18 from P7.
