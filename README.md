<p align="center">
  <img src="docs/icon.png" width="128" alt="Corners icon">
</p>

<h1 align="center">Corners</h1>

<p align="center">
  Rounded corners for your Mac's display, matched to the hardware.<br>
  <sub>macOS 14+ · Swift & AppKit · no dependencies · MIT</sub>
</p>

<p align="center">
  <img src="docs/hero.png" width="880" alt="A MacBook display with all four corners rounded to the same curve">
</p>

A MacBook's screen is rounded at the top and square at the bottom. Corners
rounds the bottom too, with the same radius and the same curve as the panel, so
the display reads as one clean shape, like the new OLED MacBook Pro.

Full-screen apps get the same treatment. On a Mac with a notch they start below
a black band, with two square corners at the top. Corners rounds those as well.

It runs in the background, with no Dock or menu bar icon, and does nothing at
all while you work.

<table>
  <tr>
    <th>Before</th>
    <th>After</th>
  </tr>
  <tr>
    <td><img src="docs/fullscreen-before.png" width="420" alt="Top-left corner of a full-screen app, square under the black band"></td>
    <td><img src="docs/fullscreen-after.png" width="420" alt="Top-left corner of a full-screen app, rounded under the black band"></td>
  </tr>
  <tr>
    <td><img src="docs/corner-before.png" width="420" alt="Bottom-left corner of the display, square"></td>
    <td><img src="docs/corner-after.png" width="420" alt="Bottom-left corner of the display, rounded"></td>
  </tr>
</table>

## Install

```sh
git clone https://github.com/subils/Corners.git
cd Corners
./build.sh --install
```

That builds the app, signs it locally for your Mac, copies it to
`/Applications` and opens it. You need macOS 14 or later and Xcode or the
Command Line Tools (`xcode-select --install`). Because the app is built on your
own machine, Gatekeeper doesn't get in the way.

On its first run, Corners turns on Launch at Login, so it's back after every
restart. You can switch that off in the settings.

## Using it

There's nothing to do: once it's open, it works.

To change something, **open Corners again** (Spotlight, Launchpad or Finder) and
its settings appear. Close them and it carries on in the background.

<p align="center">
  <img src="docs/settings.png" width="480" alt="The Corners settings window">
</p>

- **Rounded corners** turns everything on or off.
- **Full-screen apps** rounds their top corners below the notch.
- **Corners** picks which of the four to round.
- **Match the display** gives each screen the exact radius of its own hardware
  corners. An external monitor borrows the built-in panel's.
- **Radius** sets your own value, from 0 to 40 pt, and switches matching off.
- **Show in screenshots** is off by default. Turn it on if your screenshot tool
  freezes the screen while you select: otherwise the corners vanish from that
  frozen picture.
- **Quit Corners** stops it.

## How it works

**The radius comes from the hardware.** macOS's window server keeps a record of
each panel's physical corner radius (`SLSDisplayGetCornerRadii`). On a 13-inch
MacBook Air with M3 that's 35.44 physical pixels, which is 23.7 pt at the
default scaled resolution and 17.7 pt at 1280×832. Corners reads it again
whenever the resolution changes, so the curve always lines up with the glass.

**The curve is Apple's, not an approximation.** Apple's corners aren't circular
arcs. They use a continuous curve that eases into the straight edge (the
"squircle"). Corners doesn't redraw that shape itself: it asks Core Animation
for it (`cornerCurve = .continuous`). It draws a screen-sized layer with a thick
black border whose inner edge is the rounded outline, and the window server's
GPU renderer does the rest. I checked the result pixel by pixel against Apple's
own rendering at the hardware radius, and they match.

**Tiny windows, not one big one.** The obvious design is one transparent,
click-through window over the whole screen. That turns out to be expensive: the
cursor is always over it, and the window server wakes the app on every mouse
move. In 30 seconds of normal use that was about 3,300 wakeups. Corners uses
one small window per corner instead, just big enough for the curve, and wakes
about 30 times in the same 30 seconds.

**It stays put when you switch Spaces.** Windows that appear on every Space
still belong to a Space, so they slide away during the three-finger swipe and
pop back afterwards. Corners puts its windows in a dedicated layer above all
Spaces, the way the menu bar and the Dock work, so the corners never move.

**In full screen, the corners belong to the app.** Each full-screen app lives in
its own Space, so Corners puts a pair of windows inside each one. They slide
away with the app when you swipe, and they sit under the menu bar, so it covers
them when it drops down. They're updated when you switch Spaces, never by
watching the cursor.

**Screenshots don't see it.** By default the windows are excluded from
screenshots and screen sharing, the same as the real corners of the glass.

## Performance

Measured on a MacBook Air (M3) running macOS 27.

| | Measured |
|---|---|
| Memory | ~12 MB in the background, ~29 MB with the settings open |
| CPU while idle | 0.0 % |
| Wakeups while idle | none: no timers, no polling, no redraws |
| App size | 0.2 MB without the icon |
| Code | ~540 lines of Swift |

The corner layers are touched only when you change a setting, switch Spaces or
change displays, such as a monitor plugged in or a new resolution. Display
changes are debounced to 200 ms.

## Uninstall

Open Corners again, turn off **Open at login** and click **Quit Corners**, then:

```sh
rm -rf /Applications/Corners.app
defaults delete local.corners
```

## Notes

Corners uses a few private macOS window-server functions: one for the
panel's corner radius and a few for working with Spaces. They're looked up at
runtime. If a future macOS drops one, Corners falls back quietly: to the manual
radius, to ordinary all-Spaces windows, or to leaving full-screen apps alone.
The same private calls are why it can't go on the Mac App Store.

## License

MIT. See [LICENSE](LICENSE).

Made by [Gsubils](https://gsubils.com).
