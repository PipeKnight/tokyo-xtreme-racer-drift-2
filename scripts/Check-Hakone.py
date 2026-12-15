"""Check the 1x Hakone route for gross occlusion and missing roadside fences."""

import argparse
from pathlib import Path

FRAMES = (8320, 8350, 8380, 8400, 8480, 8550, 8630)
# Pixel windows and minimum counts are specific to the fixed daytime Garaiya route.
# Keep the thresholds below the lower of the bumper and chase camera measurements.
REGIONS = {
    "sky": ((240, 10, 428, 49), 6500, lambda r, g, b: b > r + 15 and b > 154),
    "centre line": ((294, 174, 355, 218), 12, lambda r, g, b: r > 85 and r > g + 18 and g > b + 24),
    "left fence": ((0, 218, 101, 254), 930, lambda r, g, b: g > max(r, b) + 6),
    "right fence": ((540, 218, 639, 254), 650, lambda r, g, b: g > max(r, b) + 6),
}


def inspect(data):
    header = b"P6\n640 448\n255\n"
    if not data.startswith(header) or len(data) != len(header) + 640 * 448 * 3:
        raise ValueError("Expected a complete 640x448 binary PPM from the 1x route")
    pixels = memoryview(data)[len(header):]
    failures = []
    for name, ((x0, y0, x1, y1), minimum, matches) in REGIONS.items():
        count = 0
        for y in range(y0, y1):
            start = (y * 640 + x0) * 3
            for i in range(start, start + 3 * (x1 - x0), 3):
                count += matches(pixels[i], pixels[i + 1], pixels[i + 2])
        if count < minimum:
            failures.append(f"{name} ({count} < {minimum})")
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("frames", type=Path)
    args = parser.parse_args()
    failed = False
    for frame in FRAMES:
        path = args.frames / f"frame_{frame:05}.ppm"
        try:
            issues = inspect(path.read_bytes())
        except (OSError, ValueError) as error:
            issues = [str(error)]
        if issues:
            print(f"{path.name} requires review: {', '.join(issues)}")
            failed = True
    if not failed:
        print(f"Hakone visibility checks passed on {len(FRAMES)} frames. Review the mirror and moving scenery manually.")
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
