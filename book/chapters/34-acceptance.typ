#import "../lib.typ": *

= The End-to-End Acceptance Test <ch-acceptance>

This is the checklist that decides whether a Phocon build is ready to play.
The *Status* column records the author's results. Rows marked *yours* need a
physical phone, real Wi-Fi or a real game, which the build environment did not
have. Fill them in yourself; the procedure for each is in the referenced
chapter.

== Linux receiver

#table(
  columns: (1fr, auto, auto),
  table.header([Criterion], [How], [Status]),
  [Receiver installs from a clean clone], [README steps in a fresh directory], [passed],
  [Receiver starts; gamepad is created], [@ch-reliability], [passed],
  [Linux classifies it as a joystick (`ID_INPUT_JOYSTICK=1`)], [@ch-gamepad], [passed],
  [SDL 3 and SDL 2 map all 8 buttons with correct labels], [@ch-e2e, step 4], [passed],
  [All 54 receiver tests pass, none skipped], [`pytest`], [passed],
  [Clean shutdown on Ctrl+C and SIGTERM releases buttons], [@ch-reliability], [passed],
)

== Android app

#table(
  columns: (1fr, auto, auto),
  table.header([Criterion], [How], [Status]),
  [App builds (debug and release) from a clean clone], [README steps], [passed],
  [All 26 app tests pass], [`fvm flutter test`], [passed],
  [Connects to the receiver; status turns green], [@ch-first-button (emulator)], [passed],
  [Every control produces the right Linux event, press and release], [@ch-full-controller (emulator, release build)], [passed],
  [D-pad roll presses the diagonal on the way], [@ch-full-controller (emulator)], [passed],
  [Clear messages for wrong address, refused, busy, wrong protocol], [@ch-app-reliability (emulator)], [passed],
)

== No stuck buttons

#table(
  columns: (1fr, auto, auto),
  table.header([Criterion], [How], [Status]),
  [App killed mid-press: released], [@ch-test-recovery (emulator)], [passed (0.3 s)],
  [App frozen mid-press: released within 5 s], [@ch-test-recovery (emulator)], [passed (4.8 s)],
  [App sent to background mid-press: released], [@ch-test-recovery (emulator)], [passed (67 ms)],
  [Phone leaves Wi-Fi range mid-press: released within 5 s], [@ch-test-recovery], [*yours*],
)

== Real hardware and real use

#table(
  columns: (1fr, auto, auto),
  table.header([Criterion], [How], [Status]),
  [Physical phone connects over Wi-Fi], [@ch-e2e, steps 1–2], [*yours*],
  [Every control works from the physical phone], [@ch-e2e, step 3], [*yours*],
  [A real game or emulator detects *Phocon Virtual Gamepad*], [@ch-e2e, step 5], [*yours*],
  [In-game prompts match the phone's A/B/X/Y], [@ch-e2e, step 5], [*yours*],
  [Network round trip on your Wi-Fi (median of 5)], [@ch-latency], [*yours*],
  [Playing for 10 minutes: no stuck buttons, no disconnects], [play], [*yours*],
)

== Cookbook

#table(
  columns: (1fr, auto, auto),
  table.header([Criterion], [How], [Status]),
  [Every listing is exported from git (a milestone tag or the final commit)], [`book/build.py`], [passed],
  [No listing line wraps (≤ 92 characters shown)], [`book/build.py`], [passed],
  [Every chapter appears in the PDF bookmarks], [`book/build.py`], [passed],
  [Milestone 1 reproduces from the book alone], [@ch-env, @ch-server, against tag `m1`], [passed (author)],
  [Whole project rebuilds from a clean setup by following the book], [Parts II–III], [*yours*: the real test of a book is a reader],
)
