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

    def test_rail_start_keeps_existing_checks(self):
        self.fill(220, 212, 410, 248, (95, 95, 95))
        self.assertFalse(checker["inspect"](self.header + self.pixels, 8659, rail=True))
        self.fill(220, 212, 295, 248, (45, 37, 29))
        self.assertIn("rail across road", checker["inspect"](self.header + self.pixels, 8659, rail=True)[0])
        self.fill(0, 0, 640, 75, (0, 0, 0))
        self.assertEqual(len(checker["inspect"](self.header + self.pixels, 8659, rail=True)), 2)

    def test_impact_requires_visible_asphalt(self):
        for frame, (rect, _) in checker["IMPACT"].items():
            self.assertTrue(checker["inspect"](self.header + self.pixels, frame))
            self.fill(*rect, (92, 96, 95))
            self.assertFalse(checker["inspect"](self.header + self.pixels, frame))

    def test_impact_at_double_scale(self):
        data = b"P6\n1280 896\n255\n" + bytes([90, 90, 90]) * 1280 * 896
        self.assertFalse(checker["inspect"](data, 9600))

    def test_post_crosses_both_road_windows(self):
        self.fill(0, 0, 640, 448, (90, 90, 90))
        self.assertFalse(checker["inspect"](self.header + self.pixels, 9290))
        self.fill(230, 196, 370, 230, (15, 15, 15))
        self.assertEqual(len(checker["inspect"](self.header + self.pixels, 9290)), 1)
        self.fill(56, 251, 171, 347, (15, 15, 15))
        self.assertEqual(len(checker["inspect"](self.header + self.pixels, 9291)), 2)

    def test_compare_time_fields(self):
        box = (100, 100, 200, 120)
        self.fill(*box, (170, 150, 100))
        self.fill(116, 100, 127, 120, (0, 0, 0))
        first = self.header + self.pixels
        self.fill(150, 100, 200, 120, (160, 140, 80))
        checker["compare_times"](first, self.header + self.pixels, box)
        self.fill(130, 102, 137, 118, (0, 0, 0))
        with self.assertRaisesRegex(ValueError, "changed"):
            checker["compare_times"](first, self.header + self.pixels, box)

    def test_empty_time_fields_do_not_pass(self):
        blank = self.header + bytes(640 * 448 * 3)
        with self.assertRaisesRegex(ValueError, "unreadable"):
            checker["compare_times"](blank, blank, (100, 100, 200, 120))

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
