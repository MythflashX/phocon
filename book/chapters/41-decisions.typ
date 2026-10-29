#import "../lib.typ": *

= Design Decisions <ch-decisions>

Every decision below had a reasonable alternative. Knowing why the current
choice was made tells you when it is safe to change it.

#table(
  columns: (auto, 1fr, 1fr),
  table.header([Decision], [Why], [Revisit when]),
  [Virtual gamepad via `uinput`, not keyboard emulation], [Games recognise a controller; only 8 buttons are reachable (security); no focus problems (@ch-vs-keyboard).], [Never for games; keyboard mapping belongs in tools like Steam Input.],
  [WebSocket over TCP, not UDP], [Reliable, ordered delivery means a release can never be lost or overtake its press; message framing and keep-alive for free (@ch-network).], [Analog sticks: a lost stick position is harmless, so UDP could cut tail latency.],
  [JSON text messages], [Readable and typeable while debugging; ~50 bytes is negligible on Wi-Fi.], [High-rate analog data, where a compact binary format would help.],
  [Explicit press/release messages, not "tap"], [The receiver never guesses how long to hold; holding works naturally (@ch-protocol).], [—],
  [Receiver releases everything on disconnect], [The only party guaranteed to see every disconnect is the receiver (@ch-protocol).], [—],
  [One gamepad, created at start-up], [Games often scan for controllers only at launch.], [Multiplayer: one gamepad per phone, created at start-up for a fixed number of players.],
  [One controller at a time], [Two phones on one pad would release each other's buttons (@ch-reliability).], [Multiplayer (see above).],
  [`BTN_DPAD_*` for the D-pad, not hat axes], [SDL prefers D-pad buttons when present (verified in SDL 3.4's source and with SDL 2.32); press/release maps 1:1 to the protocol.], [A game that only reads hats: add `ABS_HAT0X/Y` alongside.],
  [Xbox A/B/X/Y codes (`BTN_X` = north)], [SDL maps `BTN_X`/`BTN_Y` to X/Y for non-Sony pads, so prompts match the phone (@ch-input).], [A PlayStation-style layout would need the Sony convention.],
  [No vendor/product spoofing (0000:0000, `BUS_VIRTUAL`)], [Honest identity; SDL's automatic mapping works without pretending to be an Xbox pad.], [A game that only accepts known controllers; Steam Input is the better fix.],
  [Ping 2 s / timeout 2 s / close 1 s], [A vanished phone's buttons are released within 5 s, without false disconnects from normal Wi-Fi hiccups.], [If players report disconnects on weak Wi-Fi, raise the timeout.],
  [D-pad as one widget with 8 sectors], [Allows rolling the thumb between directions and diagonals (@ch-full-controller).], [—],
  [`Listener`, not `GestureDetector`], [Raw down/up/cancel, no tap detection delay (@ch-touch-flow).], [—],
  [`dart:io` WebSocket, no package], [No dependency; works on Android and iOS.], [A web build (not supported by `dart:io`).],
  [FVM-pinned Flutter, exact Python pins], [The book's listings and the real build stay identical over time.], [When upgrading deliberately: update pins, rerun all tests, rebuild the book.],
  [Book listings exported from git tags], [A listing cannot drift from the code it claims to show.], [—],
)
