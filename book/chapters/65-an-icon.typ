#import "../lib.typ": *

= An Icon <ch-icon>

#step[Goal]

Replace Flutter's default blue icon with one that says what the app is, and
generate every file Android asks for from a single script rather than from
a drawing program nobody will have in a year.

#step[Prerequisites]

Milestone 11, and Pillow — `pip install pillow` — which is the only
dependency the script has.

#step[Concepts]

*An icon is a glyph, not a picture.* At 48 pixels there is room for one
idea. A whole controller shrinks into a grey smudge; a D-pad cross and two
red caps stay legible, and they are the two parts of Phocon's own screen
that a player would recognise. Everything is drawn in the app's palette, so
the icon and the thing it launches are plainly the same object.

*Android wants five sizes of three or four different icons.* The legacy
square (`ic_launcher`) for old launchers, a pre-rounded variant
(`ic_launcher_round`) for those that ask for one, and — since Android 8 —
an *adaptive* icon: a background layer and a foreground layer, each 108
units square, which the launcher moves, masks and animates independently.
Android 13 adds a fourth, `monochrome`, a silhouette the system tints to
match the user's wallpaper.

*The adaptive canvas is mostly margin.* Of those 108 units a launcher shows
only the middle 72, and it may mask that to a circle, a squircle or a
rounded square; only the central 66 are guaranteed to survive every mask.
Art drawn to fill the canvas gets its edges eaten. Art drawn too small
floats in the middle of a coloured disc, which is the mistake this chapter
made first — the fix was simply to scale the glyph up until it filled the
visible circle while staying inside the safe one.

*Draw big, then shrink.* Pillow's shapes are not antialiased. Drawing at
4096 pixels and resampling down with `LANCZOS` gives clean edges for two
lines of code, and costs about a second.

#step[Implementation]

The glyph, which both the square icon and the adaptive foreground share:

#src("m12", "app/tool/make_icon.py", lines: (39, 80))

Sizing and centring, done by measuring what was actually drawn rather than
by arithmetic on the canvas:

#src("m12", "app/tool/make_icon.py", lines: (82, 119))

Every file Android needs, in one pass:

#src("m12", "app/tool/make_icon.py", lines: (123, 166))

#step[Code walkthrough]

/ `make_icon.py`, lines 44–58: One nested function draws the cross twice —
  once in translucent black, offset downwards, as the shadow, then again in
  charcoal. The whole icon is lit from above, like the app.

/ `make_icon.py`, lines 68–80: Each red cap is three circles: a dark rim, the
  cap, and a lighter crescent across the top. That crescent is the only
  reason the caps read as domed rather than flat.

/ `make_icon.py`, line 80: `img.crop(img.getbbox())` trims the layer to the
  pixels that were drawn, which is what lets `centred` place the glyph by
  its real extent. Centring by construction would have left the icon
  visibly off to one side, because the cross and the caps are not
  symmetric about the canvas.

/ `make_icon.py`, lines 100–112: The foreground layer uses a smaller glyph
  fraction than the square icon: the same art has to survive a circular
  mask and a launcher that may scale it up.

/ `make_icon.py`, lines 114–121: The monochrome layer thresholds the alpha
  channel rather than redrawing anything — the shape is already there, the
  colours are not wanted.

/ `make_icon.py`, lines 132–166: Five densities × four files, plus the two
  `anydpi-v26` XML files that bind the layers together and a colour
  resource for the background. Re-running the script is the whole update
  procedure.

#step[Execution]

```bash
cd app
python3 tool/make_icon.py android/app/src/main/res
fvm flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The manifest needs one extra line, next to the icon it already names:

```xml
android:roundIcon="@mipmap/ic_launcher_round"
```

#step[Expected result]

#figure(
  image("../images/launcher-icon.png", width: 42%),
  caption: [The icon in the launcher on an Android 17 emulator, masked to a
  circle by the launcher itself.],
)

This milestone also tunes the layout by hand, which is the sort of change
no test can ask for: the sticks and the D-pad are smaller than they were
(84% and 92% of the cluster), the action buttons sit lower, and the
shoulders are larger. Those numbers came from holding the thing, not from
reasoning about it.

#figure(
  image("../images/controller-v4.png", width: 100%),
  caption: [The finished controller: fourteen buttons, two sticks, and the
  connection reduced to a lamp.],
)

#step[Verification]

*1. Every file exists at every density.*

```bash
ls app/android/app/src/main/res/mipmap-*/
```

Five folders, each with `ic_launcher.png`, `ic_launcher_round.png`,
`ic_launcher_foreground.png` and `ic_launcher_monochrome.png`, plus
`mipmap-anydpi-v26` with the two XML files.

*2. The launcher shows it.* Install and look — the figure above is that
check. A default Flutter icon means the build did not pick up the new
resources; `flutter clean` and build again.

*3. The controls still fit.* The layout test sweeps three screen sizes
after every size change, and 58 Flutter tests still pass.

#step[Troubleshooting]

/ The icon is a small glyph on a large coloured disc: the foreground art is
  too small for the mask. Scale it up until it fills the middle 72 units,
  keeping it inside the central 66.

/ The corners of the art are cut off: the opposite mistake. The launcher's
  mask is not a rectangle, and the corners of a 108-unit canvas are never
  shown.

/ Android Studio shows the old icon: it caches them. Uninstall the app on
  the device rather than installing over it.

#step[Checkpoint]

The app has a face, and one script regenerates it. Tag: `m12`.
