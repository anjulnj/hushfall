# Hushfall

**Your Mac, but it snows.** Weather that lands on your windows, and little friends who live there.

[![Hushfall in motion](docs/images/preview.gif)](https://github.com/anjulnj/hushfall/releases/download/v1.0/Hushfall_launch.mp4)

## [⬇ Download Hushfall for Mac](https://github.com/anjulnj/hushfall/releases/latest/download/Hushfall.dmg)

macOS 14 or newer. Open the downloaded file, drag Hushfall to Applications, and see
[the first launch](#install) below. [Zip instead](https://github.com/anjulnj/hushfall/releases/latest/download/Hushfall.zip) ·
[All versions](https://github.com/anjulnj/hushfall/releases) · [What changed](CHANGELOG.md)

**[▶ Download the 37-second film, with sound](https://github.com/anjulnj/hushfall/releases/download/v1.0/Hushfall_launch.mp4)**

Hushfall is a small, free, open-source macOS app. Snow, leaves, petals or rain fall on your desktop,
pile up on the tops of your windows and react to your pointer. It stays behind the window you are working in.

## Features

**Weather with real movement**
- Wind with gusts and swirls; near things are bigger and quicker than far ones
- Leaves swing and flip, petals flutter, bubbles wobble, fireflies wander
- Snow settles on window tops, slides off windows you move, and flies when you sweep through it
- Drawn with Metal, in step with your screen

![The scenes](docs/images/scenes.png)

**12 scenes** that can follow the time of day and the season: Snowfall, Christmas, Sakura, Autumn,
Rainy day, Fireflies, Party, Hearts, Bubbles, Spooky, Crystal lab and Starry night

**13 friends** you build yourself: hats, faces, scarves, outfits, things to hold and colours.
They peek in from the side of the screen, watch your pointer, and react when you click them.

![The friends](docs/images/friends.png)

**Play**
- Roll snowballs, throw them, or start a snowball fight
- Chase away a yeti who is after your snowman
- Catch the present Santa drops, and decorate your own tree

## Install

1. Download **[Hushfall.dmg](https://github.com/anjulnj/hushfall/releases/latest/download/Hushfall.dmg)** and open it.
2. Drag Hushfall onto Applications, then open it.
3. **First launch only:** macOS says it could not verify the app, because this free app is not registered with
   Apple. Click *Done*, open **System Settings › Privacy & Security**, and click **Open Anyway** next to Hushfall.

To update, use *Check for updates* in the menu bar, then drag the new version over the old one.

### Or build it yourself

With the Swift compiler installed (`xcode-select --install`), nothing needs approving:

```bash
git clone https://github.com/anjulnj/hushfall.git
cd hushfall
bash scripts/install.sh
```

## Use

| To | Do this |
|---|---|
| Open the controls | Menu bar item **Hushfall** › Controls, or click the Dock icon |
| Pause or resume | ⌃⌥⌘S |
| Quit | ⌃⌥⌘Q |

**Where it shows:** *Behind my windows* (default), *In front*, or *Front + full screen*.
In the default, weather is on the desktop and on the tops of smaller windows. Windows that fill most of
the screen are left clear, and a full-screen app shows nothing.

**Play:** sweep the pointer slowly along a snow cap to roll a ball; drag it and let go fast to throw it.
Click a friend to play; right-click it to dress it up. Menu › **Slow motion** shows the movement at quarter speed.

## Privacy

- No network connection, no account, no tracking
- It reads where your windows are, never what is in them; no Screen Recording permission
- Accessibility is optional and only used to find the exact outline of the Dock

## Performance

Measured on a MacBook Air (M5): about 4 to 11 % of one processor core and 75 to 110 MB of memory while the
weather is visible; about 0.2 % and 40 MB when it is hidden. macOS's own drawing cost comes on top.
On battery it draws half as many flakes at 30 pictures a second.

## Status

Built and tested on macOS 27 with Apple silicon. The download also contains an Intel version, which has not
been tried on an Intel Mac. Older macOS versions and setups with several screens are also untested. Reports and fixes are welcome.

## Develop

```bash
bash scripts/test.sh --quick   # build and logic checks
bash scripts/test.sh           # also the on-screen checks
```

| File in `Sources/` | Holds |
|---|---|
| `Themes.swift` | the scenes (copy one entry to make a new one) |
| `Motion.swift` | wind, pointer wake, and how each kind of thing moves |
| `Weather.swift`, `Renderer.swift` | the particle engine and its Metal drawing |
| `Overlay.swift`, `Surfaces.swift` | desktop sheets, piles, window edges |
| `FriendArt.swift`, `Friends.swift` | how friends look and behave |
| `Play.swift`, `Sky.swift` | games, visitors and the sky |
| `App.swift`, `Panel.swift`, `Wardrobe.swift` | menu, controls, dressing room |
| `Core.swift` | piles, settings and the day plan |
| `SelfTest.swift`, `UITest.swift` | automatic checks |

All artwork is drawn in code; there are no image files to license. Some small icons are the system's emoji.

## Licence

[MIT](LICENSE)
