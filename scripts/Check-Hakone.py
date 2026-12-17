"""Check the Hakone route for gross occlusion and missing roadside fences."""

import argparse
from pathlib import Path

FRAMES = (8320, 8350, 8380, 8400, 8480, 8550, 8630, 9270, 9600)
# Pixel windows and minimum counts are specific to the fixed daytime Garaiya route.
# Keep the thresholds below the lower of the bumper and chase camera measurements.
REGIONS = {
    "sky": ((240, 10, 428, 49), 6500, lambda r, g, b: b > r + 15 and b > 154),
    "centre line": ((294, 174, 355, 218), 12, lambda r, g, b: r > 85 and r > g + 18 and g > b + 24),
    "left fence": ((0, 218, 101, 254), 930, lambda r, g, b: g > max(r, b) + 6),
    "right fence": ((540, 218, 639, 254), 650, lambda r, g, b: g > max(r, b) + 6),
}


# Later, the Garaiya hits the rails. Use asphalt away from the car and HUD.
# At frame 9270 the original obstruction left 28% visible, the fix at least 87%.
# At frame 9600 the corresponding ranges are 67% and 74% in the fixed route.
IMPACT = {
    9270: ((70, 265, 215, 324), 0.65),
    9600: ((402, 252, 569, 310), 0.70),
}


def unpack(data):
    for scale in (1, 2, 3, 4):
        width, height = 640 * scale, 448 * scale
        header = f"P6\n{width} {height}\n255\n".encode("ascii")
        if data.startswith(header) and len(data) == len(header) + width * height * 3:
            break
    else:
        raise ValueError("Expected a complete 640x448 binary PPM or an integer multiple")
    return scale, width, memoryview(data)[len(header):]


RAIL_FRAMES = (8607, 8629, 8641, 8651, 8655, 8659, 8663, 8667, 8671, 8677, 8689)


def inspect(data, frame=None, *, rail=False):
    scale, width, pixels = unpack(data)
    regions = REGIONS
    if frame in IMPACT:
        rect, fraction = IMPACT[frame]
        x, y, end_x, end_y = rect
        minimum = int((end_x - x) * (end_y - y) * fraction)
        regions = {"visible asphalt": (rect, minimum, lambda r, g, b:
                   max(r, g, b) - min(r, g, b) < 19 and min(r, g, b) > 62)}
    if frame in range(9286, 9297):
        # The alternate line reaches the inside fence at 88 mph. A nearby post
        # previously hid the road centre and then the left side in consecutive frames.
        regions = {
            "centre road": ((230, 196, 370, 230), 3800, lambda r, g, b: r > 68),
            "left road": ((56, 251, 171, 347), 9200, lambda r, g, b: r > 68),
        }
    if rail:
        # The input starts at 8477. The broken rail leaves 49-76% of this
        # window clear on the three bad frames. Corrected samples exceed 87%.
        regions = {**regions, "rail across road": ((220, 212, 410, 248), 5472, lambda r, g, b: r > 68)}
    failures = []
    for name, ((x0, y0, x1, y1), minimum, matches) in regions.items():
        count = 0
        for y in range(y0 * scale, y1 * scale):
            start = (y * width + x0 * scale) * 3
            for i in range(start, start + 3 * (x1 - x0) * scale, 3):
                count += matches(pixels[i], pixels[i + 1], pixels[i + 2])
        minimum *= scale * scale
        if count < minimum:
            failures.append(f"{name} ({count} < {minimum})")
    return failures


def time_mask(data, bounds):
    scale, width, pixels = unpack(data)
    left, top, right, bottom = bounds
    return bytes(pixels[3 * (width * y + x)] < 38
                 for y in range(top * scale, bottom * scale)
                 for x in range(left * scale, right * scale))


def compare_times(first, second, bounds):
    a, b = time_mask(first, bounds), time_mask(second, bounds)
    if len(a) != len(b) or not 0.06 < sum(a) / len(a) < 0.25:
        raise ValueError("Missing or unreadable time fields, or mismatched scales")
    changes = sum(x != y for x, y in zip(a, b))
    if changes > len(a) // 500:
        raise ValueError(f"Time field changed at {changes} of {len(a)} pixels")


def check_restart(frames):
    # Compare glyphs only. Menu backgrounds and cursor highlights animate.
    for mode, before, after, box in (
        ("ranking", 32000, 4510, (64, 193, 594, 212)),
        ("replay", 25700, 4130, (480, 274, 586, 299)),
    ):
        source = frames / f"frame_{before:05}.ppm"
        restored = frames.parent / mode / "frames" / f"frame_{after:05}.ppm"
        compare_times(source.read_bytes(), restored.read_bytes(), box)
        print(f"Restored {mode} fields match.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("frames", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--fence-camera", action="store_true")
    mode.add_argument("--opening", action="store_true")
    mode.add_argument("--rail-start", action="store_true",
                      help="Garaiya bumper view, Cross held for 190 frames from frame 8477")
    mode.add_argument("--saved-times", action="store_true")
    args = parser.parse_args()
    if args.saved_times:
        check_restart(args.frames)
        return 0
    frames = RAIL_FRAMES if args.rail_start else FRAMES
    if args.opening or args.fence_camera:
        frames = tuple(n for n in FRAMES if n not in IMPACT)
    if args.fence_camera:
        frames += tuple(range(9286, 9297))
    failed = False
    for frame in frames:
        path = args.frames / f"frame_{frame:05}.ppm"
        try:
            issues = inspect(path.read_bytes(), frame, rail=args.rail_start)
        except (OSError, ValueError) as error:
            issues = [str(error)]
        if issues:
            print(f"{path.name} requires review: {', '.join(issues)}")
            failed = True
    if not failed:
        print(f"Hakone visibility checks passed on {len(frames)} frames. Review the mirror and moving scenery manually.")
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
