import runpy
import unittest
from pathlib import Path

checker = runpy.run_path(str(Path(__file__).with_name("Check-Hakone.py")))


class VisibilityTests(unittest.TestCase):
    def setUp(self):
        self.header = b"P6\n640 448\n255\n"
        self.pixels = bytearray(640 * 448 * 3)
        self.fill(0, 0, 640, 75, (145, 172, 190))
        self.fill(313, 170, 317, 226, (150, 100, 25))
        self.fill(0, 208, 120, 262, (55, 75, 43))
        self.fill(529, 208, 640, 262, (55, 75, 43))

    def fill(self, x, y, end_x, end_y, rgb):
        for row in range(y, end_y):
            i = 3 * (row * 640 + x)
            self.pixels[i:i + 3 * (end_x - x)] = bytes(rgb) * (end_x - x)

    def test_clear_road_and_fences(self):
        self.assertEqual(checker["inspect"](self.header + self.pixels), [])

    def test_impact_requires_visible_asphalt(self):
        for frame, (rect, _) in checker["IMPACT"].items():
            self.assertTrue(checker["inspect"](self.header + self.pixels, frame))
            self.fill(*rect, (92, 96, 95))
            self.assertFalse(checker["inspect"](self.header + self.pixels, frame))

    def test_impact_at_double_scale(self):
        data = b"P6\n1280 896\n255\n" + bytes([90, 90, 90]) * 1280 * 896
        self.assertFalse(checker["inspect"](data, 9600))

    def test_invalid_capture(self):
        for data in (b"", self.header + self.pixels[:-1], b"P6\n320 224\n255\n" + self.pixels):
            with self.assertRaises(ValueError):
                checker["inspect"](data)

    def test_obstructed_scene(self):
        self.fill(0, 0, 640, 448, (52, 45, 37))
        self.assertEqual(len(checker["inspect"](self.header + self.pixels)), 4)

    def test_fence_regression(self):
        self.fill(538, 202, 640, 280, (58, 60, 59))
        failures = checker["inspect"](self.header + self.pixels)
        self.assertEqual(len(failures), 1)
        self.assertIn("right fence", failures[0])
