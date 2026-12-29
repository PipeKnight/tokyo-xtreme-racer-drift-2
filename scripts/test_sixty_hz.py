"""The setting "60 Hz" for the European disc, without a disc: finding the place, and the way from the launcher to the game."""

import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]
PATCH = ROOT / "patches/ps2-native-recomp-zz-sixty-hz.patch"
CODE = (0x27BDFFD0, 0x3C020040, 0xFFBF0000, 0x24030001, 0xAC44DEB8, 0x24050055)
BASE = 0x120000


def finder():
    """The file scripts/sixty_hz.py that the patch adds to the source tree."""
    text = PATCH.read_text(encoding="utf-8").replace("\r\n", "\n").split("+++ b/scripts/sixty_hz.py\n", 1)[1]
    lines = [line[1:] for line in text.splitlines() if line.startswith("+")]
    scope = {"__name__": "sixty_hz"}
    exec(compile("\n".join(lines), "sixty_hz.py", "exec"), scope)
    return scope["places"]


def program(*words):
    body = struct.pack(f"<{len(words)}I", *words)
    header = b"\x7fELF\x01\x01" + bytes(22) + struct.pack("<I", 52) + bytes(10) + struct.pack("<2H", 32, 1) + bytes(6)
    return header + struct.pack("<8I", 1, 84, BASE, BASE, len(body), len(body), 5, 16) + body


class SixtyHzTests(unittest.TestCase):
    def test_finds_the_start_of_the_game(self):
        places = finder()
        self.assertEqual(places(program(0, 0, 0, *CODE, 0)), [BASE + 4 * 6])
        self.assertEqual(len(places(program(*CODE, 0, *CODE))), 2)  # the setup then leaves the disc at 50 Hz
        for at in range(len(CODE)):
            other = list(CODE)
            other[at] ^= 0x80000000
            self.assertEqual(places(program(*other)), [], at)
        self.assertEqual(places(b"no program"), [])

    def test_off_by_default_and_last_in_the_launcher(self):
        manifest = json.loads((ROOT / "recomplauncher.json").read_text(encoding="utf-8-sig"))
        self.assertEqual(manifest["settings"][-1]["id"], "refresh-rate")
        self.assertEqual([choice["args"] for choice in manifest["settings"][-1]["choices"]], [[], ["--sixty-hz"]])
        for step in ("start", "prepare"):
            self.assertNotIn("--sixty-hz", manifest[step]["args"])

    def test_every_launcher_hands_it_on(self):
        windows, = (ROOT / "scripts").glob("*Recomp.cs")
        for file in (windows, ROOT / "scripts/AppRun"):
            text = file.read_text(encoding="utf-8-sig")
            self.assertIn("--sixty-hz", text)
            self.assertIn("PS2_SIXTY_HZ", text)

    def test_both_ways_to_start_on_windows_let_it_through(self):
        # They drop every other word that begins with PS2_.
        for name, end in (("Run-PreparedWindows.py", "}"), ("Run-Windows.ps1", ")")):
            text = (ROOT / "scripts" / name).read_text(encoding="utf-8-sig")
            start = text.index("PS2_PAD_PROFILE")
            self.assertIn("PS2_SIXTY_HZ", text[start:text.index(end, start)], name)


if __name__ == "__main__":
    unittest.main()
