"""Windows only: a click on "60 Hz (European disc only)" in the window reaches the game and is remembered.

The real launcher is compiled with a driver that opens its window, clicks the box and "Play", and with a made-up Run-Windows.ps1. No game data."""
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parent
DRIVER = r"""
using System; using System.IO; using System.Reflection; using System.Windows.Forms;
static class Driver {
    static Control Find(Control parent, Predicate<Control> wanted) {
        foreach (Control c in parent.Controls) { if (wanted(c)) return c; var inner = Find(c, wanted); if (inner != null) return inner; }
        return null;
    }
    [STAThread] static int Main(string[] args) {
        var timer = new Timer { Interval = 200 };
        timer.Tick += delegate {
            if (Application.OpenForms.Count == 0) return;
            timer.Stop();
            var form = Application.OpenForms[0];
            var box = (CheckBox)Find(form, c => c is CheckBox && c.Text.StartsWith("60 Hz"));
            File.WriteAllText(args[1] + ".box", box.Visible && box.Enabled ? box.Checked.ToString() : "not usable");
            if (args[2] == "click") box.AccessibilityObject.DoDefaultAction();
            Find(form, c => c is TextBox).Text = args[0];
            ((Button)Find(form, c => c is Button && c.Text == "Play")).PerformClick();
        };
        timer.Start();
        return (int)typeof(LAUNCHER).GetMethod("Main", BindingFlags.NonPublic | BindingFlags.Static).Invoke(null, new object[] { new string[0] });
    }
}"""


@unittest.skipUnless(os.name == "nt", "Windows .NET Framework launcher")
class WindowsBoxTests(unittest.TestCase):
    def test_a_click_reaches_the_game_and_is_remembered(self):
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            root = Path(folder)
            build = next(SCRIPTS.glob("New-Windows*.ps1")).read_text(encoding="utf-8")
            sources = [SCRIPTS / name for name in re.findall(r"\$PSScriptRoot '(\w+\.cs)'", build) if name != "ToolIntegrity.cs"]
            (root / "NoPins.cs").write_text("internal static class ToolIntegrity { public static void Verify(string portable) {} }")
            (root / "Driver.cs").write_text(DRIVER.replace("LAUNCHER", sources[0].stem))
            (root / "Run-Windows.ps1").write_text("[IO.File]::WriteAllText($env:BOX_REPORT + '.game', '[' + $env:PS2_SIXTY_HZ + ']')\n", encoding="utf-8-sig")
            (root / "disc.iso").write_bytes(b"")
            compiler = Path(os.environ["SystemRoot"]) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
            subprocess.run([compiler, "/nologo", "/platform:x64", "/reference:System.Windows.Forms.dll", "/reference:System.Drawing.dll", "/main:Driver",
                            "/resource:Run-Windows.ps1,support/scripts/Run-Windows.ps1,private", "/out:window.exe", *sources, "NoPins.cs", "Driver.cs"],
                           cwd=root, check=True)
            env = {k: v for k, v in os.environ.items() if not k.startswith(("PS2_", "RECOMPLAUNCHER"))}
            seen = []
            for number, action in enumerate(("leave", "click", "leave", "click")):
                report = root / f"report{number}"
                done = subprocess.run([root / "window.exe", root / "disc.iso", report, action], timeout=120, stdin=subprocess.DEVNULL,
                                      env={**env, "RECOMPLAUNCHER_DATA": str(root / "data"), "BOX_REPORT": str(report)}, creationflags=subprocess.CREATE_NO_WINDOW)
                seen.append((done.returncode, Path(f"{report}.box").read_text(), Path(f"{report}.game").read_text()))
            self.assertEqual(seen, [(0, "False", "[]"), (0, "False", "[1]"), (0, "True", "[1]"), (0, "True", "[]")])


if __name__ == "__main__":
    unittest.main()
