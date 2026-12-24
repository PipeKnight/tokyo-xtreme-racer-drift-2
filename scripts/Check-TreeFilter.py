"""Compare matched native and doubled Hakone captures, without external libraries."""
import argparse
from pathlib import Path
from statistics import mean


def image(path):
    with path.open('rb') as f:
        assert f.readline().strip() == b'P6'
        w, h = map(int, f.readline().split())
        assert (w, h) in ((640, 448), (1280, 896), (2560, 1792))
        assert f.readline().strip() == b'255'
        data = f.read()
        assert len(data) == w * h * 3
    return w, data


def rows(path, box):
    w, data = image(path)
    n = w // 640
    left, top, right, bottom = (v * n for v in box)
    return [data[3*(y*w+left):3*(y*w+right)] for y in range(top, bottom)]


def energy(path):
    # High-frequency horizontal variation on the two banks of trees.
    patches = [(105, 134, 190, 209), (455, 134, 565, 196)]
    return mean(abs(a-b) for box in patches for row in rows(path, box)
                for a, b in zip(row, row[3:]))


def motion(paths):
    frames = [rows(paths[i], (460, 137, 572, 192)) for i in (8595, 8596, 8597)]
    return mean(abs(a-b) for x, y in zip(frames, frames[1:])
                for row, other in zip(x, y) for a, b in zip(row, other))


def reversals(folder, width):
    # Opposite jumps of more than 40 levels (geometric mean) in a
    # moving canopy. Work in integer RGB sums to avoid rounding.
    frames = []
    count = 0
    for field in range(8590, 8606):
        path = folder / f'frame_{field:05}.ppm'
        if image(path)[0] != width:
            raise ValueError(f"Capture scale differs at {path.name}")
        frame = b''.join(rows(path, (460, 137, 572, 192)))
        frames.append([r + g + b for r, g, b in zip(frame[::3], frame[1::3], frame[2::3])])
        if len(frames) == 3:
            count += sum((b - a) * (c - b) < -1600 * 9 for a, b, c in zip(*frames))
            frames.pop(0)
    return count


def check(before, after, sequence=False):
    def samples(folder):
        return {i: folder / f'frame_{i:05}.ppm' for i in
                (8522, 8595, 8596, 8597, 8643, 8662, 8677, 8707, 8782, 8848)}
    a, b = samples(before), samples(after)
    # Do not silently truncate the wider sample when comparing rows with zip().
    width = image(a[8522])[0]
    for path in (*a.values(), *b.values()):
        if image(path)[0] != width:
            raise ValueError(f"Capture scale differs at {path.name}")
    if sequence:
        old, new = reversals(before, width), reversals(after, width)
        print('brightness reversals', old, new)
        assert new < old
    for label, fn in [('edges', lambda d: mean(map(energy, d.values()))), ('motion', motion)]:
        base, new = fn(a), fn(b)
        print(label, round(base, 3), round(new, 3))
        assert 0.3 * base < new < base
    # Cables cross the sky below this strip on picture 8707.
    for label, box in [('road', (235, 305, 405, 380)), ('sky', (328, 1, 410, 10)),
                       ('speed', (473, 363, 622, 430))]:
        changed = sum(x != y for i in a for x, y in zip(rows(a[i], box), rows(b[i], box)))
        print(label, 'changed rows', changed)
        assert changed == 0


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    parser.add_argument('--sequence', action='store_true', help='also check every field from 8590 to 8605')
    check(**vars(parser.parse_args()))
