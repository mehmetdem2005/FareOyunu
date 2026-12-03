# V5.4 validation — real Godot 4.8.rc1.official.7c97c2977
## Local full island, fixed physics step (software/headless; not Android FPS)
- 932/932 rock colliders; 866 center samples protrude above terrain; max matched center hit error 0.00011825561523 m. Other 66 centers partially buried. 8 actual rock tops: nearest sampled paw gap ~0.006 m.
- 1080 run frames sampled in 12 directions/route segments; 1059 grounded valid frames; nearest paw gap 0.0059967041–0.0060043335 m; lower-body sampled min gap 0.0420589447 m.
- CPU skin validation 15 poses, 166485 sampled vertices: selected torso/head/foot subset min gap +0.0013732910 m; all sampled vertices minimum -0.0116062164 m at tail region. No claim all possible poses pass.
- Prior full island regressions 6/6 pass: game, controls, slope/root, island physics (jump .4886379 m, fall impact 12.0000048 m/s), close camera/audio, recorded audio.
- Independent fixture: 162 rays max error 0.0000049283 m; all 6 side approaches hit rock and did not cross; signed contact, ramp normal, no-hit pass.
- First candidate failed long run: -0.6099262 m/+0.5953712 m nearest paw gap. Rejected; fixed invariant ray anchor and manual physics-step animation, calibrated capsule, reran. Initial exact integer terrain ray coverage check missed 47 points; offset sample .017/.031 m found 932/932; runtime seam fallback .007/.011 m.
- Parallel 8-process local run exceeded environment memory for one test (exit 137); reran island contact independently, exit 0. Existing shutdown ObjectDB leak warnings remain. No full rendered Mobile/Android device test, no Vulkan device-loss fix, no FPS improvement claim.
- Source integrity: V54_CHANGED_SHA256SUMS contains exact locally tested changed scripts; CI verifies before packing.
