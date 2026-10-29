#import "../lib.typ": *

= Virtual Gamepads versus Keyboard Emulation <ch-vs-keyboard>

Many phone-controller apps take a shortcut: they turn each button into a
keyboard key, so the D-pad becomes the arrow keys and A becomes `Z`. Phocon
instead creates a real gamepad. This chapter explains why the extra work is
worth it.

== What games actually look for

Most Linux games, and practically all emulators and Steam/Proton titles, read
controllers through *SDL* (Simple DirectMedia Layer). SDL has a *gamepad API*
that presents every supported controller as the same abstract pad: buttons
named `a`, `b`, `x`, `y`, `dpup`, `dpdown`, `start`, and so on.

On Linux, SDL finds gamepads like this:

+ It asks udev for input devices marked `ID_INPUT_JOYSTICK=1`.
+ It looks the device's identity up in its database of known controllers.
+ If the device is unknown but advertises `BTN_GAMEPAD`, SDL builds a mapping
  automatically from the device's capabilities. It prefers `BTN_DPAD_*` buttons
  for the D-pad and falls back to hat axes.

Phocon relies on step 3. Because we declare standard gamepad codes, SDL needs no
configuration file to understand our pad. The author verified this against
SDL 3.4's source (`src/joystick/linux/SDL_sysjoystick.c`,
`LINUX_JoystickGetGamepadMapping`) and by running SDL itself in @ch-gamepad.

== Comparison

#table(
  columns: (auto, 1fr, 1fr),
  table.header([], [Keyboard emulation], [Virtual gamepad (Phocon)]),
  [Recognised as a controller], [No. Games that require a controller ignore it.], [Yes. Appears in SDL, Steam and emulator controller settings.],
  [On-screen button prompts], [Keyboard prompts ("Press Z")], [Gamepad prompts ("Press A")],
  [Focus], [Keys go to whichever window is focused, even a terminal.], [Gamepad events go only to programs that read gamepads.],
  [Local multiplayer], [All "players" share one keyboard.], [Each virtual pad is a separate player.],
  [Conflicts], [Fights with your real keyboard bindings.], [None.],
  [Security], [Must be able to type into any window.], [Can only press gamepad buttons.],
  [Setup], [Often none.], [Needs `/dev/uinput` access (one udev rule).],
)

The security row is easy to miss. A keyboard-emulating receiver can, by
design, type into your terminal. A gamepad-only receiver cannot, however badly
it is attacked over the network.

== When keyboard emulation is still useful

Some old or poorly ported games accept only keyboard input. For those, a tool
like Steam Input or `antimicrox` can map Phocon's gamepad buttons to keys on
the PC side. Keeping that mapping on the PC, not inside Phocon, keeps Phocon
small and keeps its security properties.
