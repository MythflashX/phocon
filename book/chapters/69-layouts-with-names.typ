#import "../lib.typ": *

= Layouts with names <ch-profiles>

#step[Goal]

Keep more than one arrangement — one per game — and switch between them
in two taps.

#step[Prerequisites]

@ch-rearranging, which made a single layout editable and saveable.

#step[Concepts]

*One layout was one too few.* Milestone 14 let the pad be rearranged, and
the moment it worked the limitation showed: a fighting game wants a large
D-pad and the face buttons under the thumb, a kart racer wants the
shoulders big and the sticks out of the way. With one slot, setting up for
one game means destroying the setup for the other. The editor was right;
being able to save only one result was not.

*A profile is a named layout, and nothing else.* No per-game settings, no
button remapping, no separate address book — just `Map<String, PadLayout>`
plus the name of the one in use. Everything already built on `PadLayout`
keeps working, and the editor does not know profiles exist: it edits "the
active layout", and the active layout is a lookup.

*Every edit goes through one method.* `replacing` writes to the active
entry and returns a new set. That is the only way a layout changes, so it
is impossible for a drag to land in the wrong profile — not because the
drag code is careful, but because it has no way to name a profile at all.

*A new layout copies the one on screen.* Starting from the defaults sounds
cleaner and is worse: the second layout is usually the first one with the
D-pad moved. Copying what is visible means the common case is two gestures
rather than fifteen.

*Deleting the last one is refused.* The pad has to be drawn as something,
and an empty set has no answer for that. Rather than inventing a fallback
at every read, `removedActive` simply declines when one profile is left,
and the menu greys the entry out.

*An upgrade must not cost an arrangement.* Milestone 14 saved under the key
`layout`; this one saves under `profiles`. `decode` reads the old key when
the new one is absent and adopts that layout as the first profile. The
alternative — silently resetting everybody's pad to the defaults on
update — is the kind of thing that gets an app deleted.

#step[Implementation]

The set of layouts, and the one rule that keeps edits in the right one:

#src("m15", "app/lib/profiles.dart", lines: (66, 98))

Loading, with the old single layout honoured:

#src("m15", "app/lib/profiles.dart", lines: (108, 142))

Names have to be worth typing and possible to tell apart:

#src("m15", "app/lib/profiles.dart", lines: (21, 42))

#step[Code walkthrough]

/ `profiles.dart`, lines 68–69: `replacing` spreads the map and overwrites
  one key. Nothing else writes a layout, which is why no test has to check
  that editing one profile leaves the others alone — though one does.

/ `profiles.dart`, lines 83–90: `renamedActive` rebuilds the map in order
  rather than removing and re-adding, so renaming a layout does not send
  it to the bottom of the menu.

/ `profiles.dart`, lines 115–141: Three falls back, in order: a readable
  profiles file, the single layout from milestone 14, and the shipped
  default. Each step is a bad file away from the next.

/ `profiles.dart`, lines 35–40: Names are compared case-insensitively so
  "kart" and "Kart" cannot both exist, but `self` lets a profile keep its
  own name — including changing only its capitalisation.

#step[Execution]

```bash
cd app && fvm flutter test && fvm flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

#step[Expected result]

The connection panel gains a *LAYOUT* row: the name of the layout in use,
and *ARRANGE* beside it. The name is a menu — the saved layouts, then
*NEW LAYOUT…*, *RENAME…* and *DELETE*.

#step[Verification]

*1. A new layout copies the one on screen.* The test moves the D-pad,
makes a profile, and asserts the stored copy has the moved D-pad rather
than the default one.

*2. Editing one layout leaves the others alone.* Two profiles, each
rearranged differently; switching back finds the first one unchanged.

*3. Names cannot collide.* `Kart` against `Kart` and `kart` are both
refused; `Karts` is allowed; and a profile being renamed may keep its own
name.

*4. The last layout survives deletion.* `removedActive` on a single
profile returns the same set, and the menu entry is disabled.

*5. Milestone 14's layout is still there after the upgrade.* A test seeds
only the old `layout` key, starts the app, and finds the D-pad where that
layout put it.

*6. On a device.* On the emulator: make *Street Fighter*, watch it become
active and drop into the editor, force-stop the app, reinstall, relaunch —
the picker still reads *Street Fighter*.

#step[Troubleshooting]

/ The naming box was unusable in landscape: it was. An `AlertDialog` with
  a title, a field and a button row needs more height than a landscape
  phone has with the keyboard up, and Flutter lays the buttons over the
  field rather than shrinking. It is a plain `Dialog` now, with the field
  and both buttons sharing one line and the character counter turned off.

/ The panel sat on top of the editor after making a layout: making one
  opens the editor, which means closing the panel in the same `setState`.

/ *DELETE* is grey: there is one layout left. Make another first.

#step[Checkpoint]

A pad that remembers an arrangement per game. Tag: `m15`.
