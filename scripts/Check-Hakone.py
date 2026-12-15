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


def inspect(data, frame=None):
    for scale in (1, 2, 3, 4):
        width, height = 640 * scale, 448 * scale
        header = f"P6\n{width} {height}\n255\n".encode("ascii")
        if data.startswith(header) and len(data) == len(header) + width * height * 3:
            break
    else:
        raise ValueError("Expected a complete 640x448 binary PPM or an integer multiple")
    regions = REGIONS
    if frame in IMPACT:
        rect, fraction = IMPACT[frame]
        x, y, end_x, end_y = rect
        minimum = int((end_x - x) * (end_y - y) * fraction)
        regions = {"visible asphalt": (rect, minimum, lambda r, g, b:
                   max(r, g, b) - min(r, g, b) < 19 and min(r, g, b) > 62)}
    pixels = memoryview(data)[len(header):]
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("frames", type=Path)
    args = parser.parse_args()
    failed = False
    for frame in FRAMES:
        path = args.frames / f"frame_{frame:05}.ppm"
        try:
            issues = inspect(path.read_bytes(), frame)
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
