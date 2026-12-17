# Hakone rail checks

The daytime Garaiya start can draw a roadside fence across the bumper camera. On 18 December 2026 a controller check reproduced it with and without the runner's widescreen flag. Both runs loaded the same state, so this comparison alone does not test a different lens or every display mode.

## Reproduce

1. Use the SLUS-21394 test route and the state immediately before frame 8447 in the Garaiya bumper view. Keep the original game data and the state local.
2. Hold Cross from frame 8477 for 190 frames. Release without steering. In the controller regression use virtual B after swapping the bottom and right buttons.
3. Capture the eleven frames listed in RAIL_FRAMES in [Check-Hakone.py](../scripts/Check-Hakone.py). Save each as a binary PPM named frame_NNNNN.ppm.
4. Run the visibility check below. Review moving scenery and the rear-view mirror separately.

```powershell
python scripts/Check-Hakone.py path/to/frames --rail-start
```

## Diagnosis and limits

Draw 7787 on GS frame 8657 used a 128 by 32 indexed rail texture. The strip endpoint spanned nearly the whole road. Draw 7690 on frame 8675 mixed positive and negative Q with wrapped depth. The rail patch extends the existing Drift 2 cutout check for the matching clamp region and depth pass. It skips only the affected triangles and leaves strip history intact. PS2_TXRD2_FOLIAGE_GUARD=0 disables both workarounds for comparison.

Before the change the check failed on pictures 8659, 8667 and 8677. The test counts pixels above a brightness threshold in the road window. It also checks the sky, yellow line and both fences. The road window passed at 87% or more on all eleven sampled pictures after the change. The gate is 80%. All three runs passed on Intel UHD 770 with Direct3D 12, twice at 640 by 448 with the widescreen flag on and off, and once at 1280 by 896 with it on.

This is a guard for the measured texture and projection pattern. Other tracks, cars and viewpoints can have different geometry. Keep this rule gated to Drift 2.
