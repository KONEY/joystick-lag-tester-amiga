Create an Amiga executable program with name "joylagtest.exe" which opens in a custom 320x256 screen and exits with ESC.

It will test separately joysticks in both ports.

F1 select joy in port 1, F2 joy in port 2

In each frame, compare if there were changes in either direction, fire button, on/off. If two frames have the same value assume the frame was dropped. Ideally, in real hardware and with an autofire, no frame should ever result as dropped.

Print live results every 1s.

HELP key resets the counter.

Print a small explainatory text with keys used. And program name, by KONEY 2026.

Black background, multicolor text. All uppercase.

Compile the program into a bootable .adf, with s/startup-sequence already set to load it

Ask me questions before.
