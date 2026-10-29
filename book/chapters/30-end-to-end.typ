#import "../lib.typ": *

= End to End: Phone, PC and Game <ch-e2e>

Parts II and III tested each half separately and then together on an
emulator. This chapter is the procedure for the real thing: your phone, over
your Wi-Fi, driving a real game. Every step says what it proves and what to do
if it fails.

== Step 1: the phone reaches the PC

Start the receiver and note the address it prints:

```sh
phocon-receiver
# INFO phone can connect to 192.168.1.42 port 8765 (wlan0)
```

Before involving the app, prove the network path with the phone's browser:
open `http://192.168.1.42:8765/`. The receiver is a WebSocket server, not a web
server, so the browser shows a one-line error (HTTP status 426), and the
receiver logs:

```output
INFO connection rejected (426 Upgrade Required)
```

That one line proves packets get from the phone to the PC. If the browser
times out instead, fix the network first (@ch-network, @ch-debugging).

== Step 2: the app connects

Enter the same address in Phocon and tap *Connect*. Expected: a green
*Connected* within a second, and `client connected` in the receiver log.

== Step 3: the gamepad emits the right events

With `python -m evdev.evtest` watching *Phocon Virtual Gamepad*, press every
control once and roll a thumb around the D-pad. Each control must produce its
code with value 1, then 0:

#table(
  columns: (auto, auto, auto),
  table.header([Control], [Code shown by evtest], [Number]),
  [A], [`BTN_A` / `BTN_GAMEPAD` / `BTN_SOUTH`], [304],
  [B], [`BTN_B` / `BTN_EAST`], [305],
  [X], [`BTN_NORTH` / `BTN_X`], [307],
  [Y], [`BTN_WEST` / `BTN_Y`], [308],
  [D-pad], [`BTN_DPAD_UP`, `_DOWN`, `_LEFT`, `_RIGHT`], [544–547],
)

== Step 4: what games see

Before starting a game, check how SDL, the library behind most Linux games,
interprets the pad:

```sh
gcc tools/sdl_gamepad_check.c -o sdl_gamepad_check $(pkg-config --cflags --libs sdl3)
./sdl_gamepad_check
```

It must print `GAMEPAD ADDED: Phocon Virtual Gamepad`, a mapping containing
`a:b0,b:b1,x:b2,y:b3,dpup:b4,dpdown:b5,dpleft:b6,dpright:b7`, and the matching
SDL name for every button you press. For SDL2-based games, run
`tools/sdl2_gamepad_check.py` the same way (its docstring explains the one-time
setup). The author confirmed both SDL 3.4 and SDL 2.32 map all eight buttons
automatically.

== Step 5: a real game or emulator

Any game or emulator with controller support will do. Some free options:

- *SuperTuxKart* (racing, SDL): accelerate and steer with the D-pad, fire with A.
- *RetroArch* (emulator front end): *Settings → Input → Port 1 Controls*
  should list the pad; RetroArch's own autoconfig may ask you to bind buttons
  once.
- *Steam*: *Settings → Controller* lists connected controllers; Steam Input
  can also remap Phocon for games that only accept a keyboard.

Start the receiver and connect the phone *before* launching the game: some
games only look for controllers at start-up. In the game, check that:

+ the controller is detected, usually by name;
+ on-screen prompts say "A", "B", "X", "Y" and match the phone's buttons;
+ holding a direction keeps moving, and releasing stops immediately;
+ leaving the Phocon app (Home button) stops all movement.

#warn[This step has *not* been performed by the author, who had no game or
physical phone available in the build environment. Steps 1–4 were performed
on an Android emulator. Report your results in the acceptance checklist
(@ch-acceptance).]
