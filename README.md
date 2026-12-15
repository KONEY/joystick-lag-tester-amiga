# Joystick Lag Tester Amiga
Tests Amiga joystick ports for dropped frames. Works on real hardware but mostly useful to test USB adapter. Vibe coded.

---------------------
As a Kickoff 2 player myself I'm quite concerned about performances of joysticks behind USB adapters, both for emulated environments and online matches.
There are plenty of testers for USB controllers which measure lag and FPS but none of them really shows the picture of how it translates to the real 50 FPS game itself.

This tool performs the test in an empirical way: read directions and button changes @50fps and consider a frame dropped if all values are the same from the frame before. In games like Kickoff 2 this is crucial: the outcome of a movement polled with a one frame delay can be a ball shot in a completely different direction and therefore a missed goal.
By using it, I finally figured out which of my USB adapters performed best!

![Lag Tester Amiga](https://github.com/KONEY/joystick-lag-tester-amiga/blob/main/joylagtest_002.png?raw=true)

USAGE: run .exe or boot from .ADF. Program takes over the hardware, just like a game would.
Best way to perform the test is by connecting and moving very fast a mouse so it's easier to generate many different directions in short timespans. Reset the counter while moving and keep moving until frame drop percentage is steady.

Frame Drop rate is the final value we're interested in. For example a percentage of 50% means there are 1 out of 2 chances that your movement is polled on next frame.

On real hardware, the percentage turns out to be between 10% and 20%, so an average of 15% is very good. If behind a USB controller and on an emulated Amiga you get 25%, it's quite good.

----------------------
### Recorded performances
| DEVICE | FRAME DROP |
| ------------- | ------------- |
| A1000 real HW | 10% - 12%  |
| Retro Joystick Adapter v2.0 | 27% - 37% |
| Genesis Controller USB | 35% - 45%  |
| (S)NES/Atari_USB | 18% - 25%  |
