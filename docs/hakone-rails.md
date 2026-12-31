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

## Foliage sampling, 20 December 2026

The square 128 and 256 pixel four-bit cutouts at the start of daytime Hakone show strong stripes and shimmer when the camera moves. The new GPU filter estimates the area of texture covered by a pixel from perspective coordinates. Where that footprint exceeds 1.25 texels, it uses four rotated bilinear samples before testing alpha. The extent is capped at five texels. This leaves the geometry guard independent and excludes the rectangular rail textures. Some overhead cables share the cutout pass and can also look smoother.

Load the same bumper view at 8447. Hold Cross at 8455 for 340 fields. Save PPM captures at 8522, 8595–8597, 8643, 8662, 8677, 8707, 8782 and 8848 with and without the canopy patch. Use identical lighting and camera settings. Run `python scripts/Check-TreeFilter.py before after` separately at each scale. Review the moving foliage visually too. Less variation alone could also indicate excessive blur.

On Direct3D 12, average horizontal RGB differences in the tree regions fell from 17.91 to 13.34 at 1× and 12.78 to 10.64 at 2×. Differences between successive frames in the right bank fell from 21.98 to 15.20 and 19.62 to 16.42 respectively. The sampled road, clear sky and speed readout stayed byte-identical. Two native runs with four logical processors available reached 59.94 and 59.89 Hz with the shader, versus 59.89 twice before. This covers one 510-field segment. Other tracks and the exact location reported by the player remain unverified.

### Rotated footprint follow-up

The initial Y tap order was 1, 0, 3, 2. That favors a diagonal. The revised 1, 3, 0, 2 permutation balances both axes with the same four samples. On the ten pictures above, the motion score was 14.79 at native scale and 16.13 at 2×, down from 15.20 and 16.42 with the earlier filter. With Cross delayed to 8477 for 190 fields, the native motion scores were 22.43 unfiltered, 14.92 with the original grid and 14.47 with the revision. The sampled road, sky and HUD regions matched in all three trials. These checks cover one daylight course. Additional camera angles, night lighting and the exact player location still need verification.

### Vulkan and 4× coverage

Repeat the ten-picture test with all samples from the same internal scale.
The checker now accepts 2560×1792 and rejects mixed scales. Native Vulkan
reproduced the Direct3D motion scores of 21.982 and 14.786. At 4× on
Direct3D 12 the score moved from 20.990 to 20.211. The road, sky and
speed readout still matched in every sampled row on both backends.

For timing, disable captures and full hitch tracing, keep the 4× tile and
submission workers enabled, and hold Cross for 340 fields. In 900 fields
the filtered runs reached 52.00 and 59.94 Hz against 59.06 and 59.73 Hz
without filtering. In a second group of 1120 fields with the order reversed,
filtered runs reached 59.97 and 60.00 Hz and controls reached 59.95 and
59.97 Hz. At native Vulkan the corresponding rates were 59.98 and 59.96 Hz.
The slower first sample did not repeat. Do not extrapolate to other courses.

## 22 December 2026 · additional daylight starts

Use Record Challenge, Time Attack, downhill, fine weather, daytime, no ghost,
automatic Garaiya. Replay the same acceleration from frame 10100 on
Hiroshima and Haruna. Sample 10140 through 10320 every 20 fields and
10500 as a separate control. Compare the embedded shader source with
canopy() disabled and enabled by override on D3D12. Mean absolute RGB
differences across the first ten frames include normal camera motion.

| Course | Scale | Left trees before / after | Right trees before / after |
|---|---|---|---|
| Hiroshima | 1× | 10.112 / 10.135 | 21.289 / 21.176 |
| Hiroshima | 2× | 9.930 / 9.951 | 21.022 / 21.018 |
| Haruna | 1× | 16.338 / 15.992 | 10.262 / 10.087 |
| Haruna | 2× | 16.148 / 16.129 | 9.846 / 9.826 |

Regions at 640×448 are (0,98,161,116) and (493,143,147,75) as x,y,w,h.
The road at (205,321,200,94) was identical. Background foliage behind
the translucent HUD also changed. The improvement on Hiroshima is mixed.
These checks do not prove that every tree atlas renders correctly.

With the same Hiroshima checkpoint, request 1× → 3× → 1× → 3× at
120-picture intervals. With PS2_PREWARM_STANDARD=0 the first 3× build
took 2385 ms and the queue ran dry for 2.20 s. With prewarming enabled
all three changes reused programs, the queue never ran dry and all four
sampled pictures matched. Low Spec, Auto and external shaders are excluded.
New courses may still compile VU code. Revision 1.01 is eligible for the
same optional opening rehearsal. Its cache selection and reuse passed
fixture tests. Gameplay here used the 1.00 disc.

## Follow-up on 23 December

The current filter uses the entire 0–128 console alpha range for partial coverage on the recognized cutout pass. The footprint multiplier increases from 1.57 to 1.80. The sample count, depth test and alpha write policy stay the same. Fine branches are slightly softer.

Compare stock v0.1.20 to the patched shader at fields 8590–8605. In the 112 by 55 region at (460, 137), count a brightness reversal when consecutive differences of the mean RGB value have a product below −1600. Scale the box along with internal resolution. Counts fell from 1026 to 865 at 1× and 11028 to 9636 at 2×. The road, sky and speed controls in Check-TreeFilter.py matched. The change was smaller on Haruna and mixed on Hiroshima. This metric does not cover missing branches or entire trees disappearing.

## Temporal check on 24 December

The cutout filter now uses a fixed 4 by 4 grid instead of eight staggered samples. It starts covering the full footprint at 0.85 texels and caps each axis at eight texels. The depth test and alpha write policy are unchanged. Extra texture reads can cost more on older GPUs.

Run scripts/Check-TreeFilter.py BEFORE AFTER --sequence on two matched Hakone capture folders. Include fields 8522, 8590 through 8605, 8643, 8662, 8677, 8707, 8782 and 8848. Use the same scale, camera and sharpness setting. On the SDL Low Spec path, large brightness reversals fell from 865 to 553 at 1× and 9614 to 8004 at 2×. The road, sky and speed readout samples matched. These are counts within one moving patch. Some shimmer remains. On Haruna and Hiroshima the changes in the wider roadside samples were smaller and sometimes neutral. The asphalt controls matched at both scales.

## The cause, 31 December 2026

The torn fences, leaves and black bars had one cause. The vector unit starts a drawing packet with XGKICK, and the console reads the packet one instruction later. The backend read it at once, so the last value the game wrote into the packet was missing and one corner of a strip kept an old position. The kick-delay patch waits for that instruction.

PS2_TXRD2_FOLIAGE_GUARD is therefore off by default. The two patches with the workaround stay in place and 1 switches it on for comparison. On the US disc at 1x and 4:3, drawn by the processor, v1.0.2 differed strongly from the patched version in the lower half of 87 of 180 pictures of a daytime drive and in 10 of 187 pictures of a night battle. In the largest differences v1.0.2 showed leaves, streaks or black bars over the road and the patched version showed none. Other courses were not compared.
