# joystick-lag-tester-amiga
Tests Amiga joystick ports for dropped frames. Works on real hardware but mostly useful to test USB adapter. Vibe coded.
---------------------
As a Kickoff 2 player myself I'm quite concerned about performances of joysticks behind USB adapters, both for emulated environments and online matches.
There are plenty of testers for USB controllers which measure lag and FPS but none of them really shows the picture of how it translates to the real 50 FPS game itself.
This tool performs the test in an empirical way: read directions and button changes @50fps and consider a frame dropped if all values are the same from the frame before. In games like Kickoff 2 this is crucial: the outcome of a movement polled with a one frame delay can be a ball shot in a completely different direction and therefore a missed goal.
Using the test I figured out the best USB adapter

----------------------
The best way to use it is by connecting and moving very fast a mouse so it's easier to generate many different directions in a short time.
Then check Frame Drop rate, for example a percentage of 50% means there are 
