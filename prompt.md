Write and compile an assembly Amiga program with name "joylagtest.exe" which opens in a custom 320x256 screen and exits with ESC. 

It will test separately joysticks in both ports. F1 select joy in port 1, F2 joy in port 2

Poll the CIA registers at each frame, compare if there were changes in either direction, fire button, on/off. If two frames have the same value assume the frame was dropped. Ideally, in real hardware and with an autofire, no frame should ever result as dropped. Make sure there is a mechanism to reckognize if the user stopped input at all, otherwise don't update results. If otherwise the controller is being actively used, print live results every 1s. Results must let the user understand if the joysting poll is working at full 50fps or if frames are dropped, and how many.

HELP key resets the counter.

Print a small explainatory text with keys used. And program name, by KONEY 2026.

hex #345 background, white and gray text. All uppercase. Follow the screenshot for graphic layout.

Compile the program into a bootable .adf, with s/startup-sequence already set to load it

Ask me questions before.
