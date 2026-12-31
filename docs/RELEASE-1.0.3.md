### Changes since v1.0.2

**No more stray shapes across the road.** The game could draw large black bars, pieces of leaves and dark streaks over the road and the car, most visibly at night. Earlier versions hid some of them with a workaround and missed others. Now the cause is gone: the drawing data left the PS2's vector unit one step too early. I checked a daytime and a night drive, not every course.

**Setup works with an EXE from the browser.** Windows marks files that a browser saved. With such an EXE the setup stopped at the build tools with a message about a "network location". This affected v0.1.22 to v1.0.2. It works now, and you do not need to unblock the file.

**A virus scanner no longer ends the setup** when it looks at new build tools for a moment. Setup tries for up to ten seconds to put them in place.

**The European disc can run at 60 Hz.** It shows 50 pictures a second and runs 17 % slower than its own race clock. The new setting **Refresh rate** in RecompLauncher, the box **60 Hz (European disc only)** in the window of the EXE or `--sixty-hz` on Linux and macOS gives it the 60 Hz mode that the game brings along. It is off by default. Memory cards work in both modes. I have not tried ghosts and replays from 50 Hz at 60 Hz. The other discs stay as they were.

**A second start no longer takes the memory card away.** Whoever started the game again while it was already running got a second window. That window had no memory card, so nothing played there could be saved. Now the second start says that the game is already running.

**Setup shows how far it is in its last long step.** It plays the start of the game unseen and stood at 90 % the whole time. Now it names the picture it has reached.

**On Windows, ending the program ends everything with it.** Whoever ended only the EXE in the Task Manager left the setup or the game running in the background. Now they end together with it.

Setup builds the game once more after this update, so keep the disc image at hand. Your memory card, keys and settings stay.
