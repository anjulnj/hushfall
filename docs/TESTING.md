# Testing

## Automatic

`bash scripts/test.sh` builds the app and checks:

1. logic and artwork (window edges, piling, movement, settings, every friend and accessory)
2. real windows on screen: landing, sliding, pointer, friends, games, visitors, all scenes, smoothness
3. processor and memory use over 15 seconds

`bash scripts/test.sh --quick` runs only step 1.

## By hand

Use a normal desktop with two small windows, one lower than the other.

| Do this | You should see |
|---|---|
| Pick Snowfall and wait 15 seconds | Snow caps on both windows |
| Circle the pointer through falling snow | Flakes swirl after it |
| Sweep quickly through a cap | Snow flies and lands lower down |
| Sweep slowly along a cap | A snowball grows |
| Drag a snowy window quickly | Snow peels off its trailing end |
| Fling a snowball at a friend | It bursts and the friend reacts |
| Click a friend a few times | Different reactions; three quick clicks tickle it |
| Controls: Snowball fight, Yeti, Santa | Each plays and tidies up after itself |
| Menu: Slow motion | Smooth paths, no jumps |
| ⌃⌥⌘S twice, then ⌃⌥⌘Q | Pause, resume, quit |
