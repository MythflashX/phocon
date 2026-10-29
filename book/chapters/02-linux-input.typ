#import "../lib.typ": *

= How Linux Input Devices Work <ch-input>

Before we create a gamepad, we need to know what a gamepad _is_ to Linux.
The answer is surprisingly small: a file that produces a stream of fixed-size
event records.

== The input subsystem

Every keyboard, mouse, touchpad and gamepad on a Linux machine passes through
one kernel component, the *input subsystem*. It has three layers:

#diagram(
  flow(
    node[*Device drivers*\ USB HID, Bluetooth,\ `xpad`, … `uinput`],
    node[*Input core*\ one common\ event format],
    node[*Event handlers*\ `evdev` →\ `/dev/input/eventN`],
    node[*Programs*\ X11/Wayland,\ SDL, games],
  ),
  caption: [The Linux input subsystem.],
)

- *Drivers* know how to talk to specific hardware and translate it into
  standard events. `uinput`, which we use, is a driver whose "hardware" is a
  user-space program.
- The *input core* gives all devices a common vocabulary.
- The *evdev handler* exposes each device as a character device file,
  `/dev/input/event0`, `/dev/input/event1`, and so on. Programs read events
  from these files.

Because a game only sees `/dev/input/eventN`, it cannot tell whether the
events came from a USB cable or from our Python program. That is the whole
trick behind Phocon.

== One event, field by field

Reading from an event file returns records of type `struct input_event`,
defined in `/usr/include/linux/input.h`:

```c
struct input_event {
    struct timeval time;  /* when it happened */
    __u16 type;           /* what kind of event: EV_KEY, EV_ABS, EV_SYN, ... */
    __u16 code;           /* which key/axis: BTN_A, ABS_X, ...                */
    __s32 value;          /* the new state: for keys 1 = down, 0 = up         */
};
```

The three fields we care about are `type`, `code` and `value`:

#table(
  columns: (auto, auto, 1fr),
  table.header([Type], [Example code], [Meaning of `value`]),
  [`EV_KEY`], [`BTN_A`, `KEY_SPACE`], [`1` pressed, `0` released, `2` auto-repeat (keyboards)],
  [`EV_ABS`], [`ABS_X`, `ABS_HAT0X`], [an absolute position, such as a stick axis],
  [`EV_REL`], [`REL_X`], [a relative movement, such as a mouse],
  [`EV_SYN`], [`SYN_REPORT`], [marks the end of one consistent group of events],
)

Gamepad buttons, including the D-pad buttons we use, are all `EV_KEY` events.

== Frames and `SYN_REPORT`

Events arrive in *frames*. A frame is any number of events followed by one
`EV_SYN`/`SYN_REPORT` event. Readers are expected to collect events until they
see `SYN_REPORT` and then treat the whole frame as having happened at once.

Pressing A and then releasing it therefore looks like this on the wire:

```output
type EV_KEY  code BTN_A       value 1
type EV_SYN  code SYN_REPORT  value 0     <- frame 1: A went down
type EV_KEY  code BTN_A       value 0
type EV_SYN  code SYN_REPORT  value 0     <- frame 2: A went up
```

#warn[If a program writes `BTN_A = 1` but never writes `SYN_REPORT`, many
readers will not act on the press at all. Forgetting the sync is the most common
`uinput` bug.]

== Capabilities

Every input device advertises its *capabilities*: which event types and codes
it can produce. A keyboard says "I can produce `EV_KEY` with codes `KEY_A` to
`KEY_Z`, …". Our gamepad will say "I can produce `EV_KEY` with `BTN_A`,
`BTN_B`, `BTN_X`, `BTN_Y` and the four `BTN_DPAD_*` codes".

Capabilities matter because programs use them to _classify_ devices. udev, the
system's device manager, looks at them and attaches properties such as
`ID_INPUT_KEYBOARD=1` or `ID_INPUT_JOYSTICK=1`. Games, through SDL, only look at
devices marked as joysticks.

== Gamepad codes and the kernel's gamepad specification

The kernel document _Linux Gamepad Specification_ (see References) defines how
a gamepad should report itself. Three rules affect Phocon:

+ Every gamepad reports `BTN_GAMEPAD`. This is the same number as `BTN_SOUTH`
  and `BTN_A` (`0x130`), the bottom face button.
+ Face buttons are named by _position_: `BTN_SOUTH`, `BTN_EAST`, `BTN_NORTH`,
  `BTN_WEST`.
+ A digital D-pad may be reported as four buttons, `BTN_DPAD_UP`, `…_DOWN`,
  `…_LEFT`, `…_RIGHT`, or as two "hat" axes, `ABS_HAT0X` and `ABS_HAT0Y`.
  Applications are told to support both.

There is one historical wrinkle. The older names `BTN_X` and `BTN_Y` are
_aliases_ of `BTN_NORTH` and `BTN_WEST`:

#table(
  columns: (auto, auto, auto),
  table.header([Number], [Names], [Xbox label at that position]),
  [`0x130`], [`BTN_A` = `BTN_SOUTH` = `BTN_GAMEPAD`], [A (bottom)],
  [`0x131`], [`BTN_B` = `BTN_EAST`], [B (right)],
  [`0x133`], [`BTN_X` = `BTN_NORTH`], [Y (top)],
  [`0x134`], [`BTN_Y` = `BTN_WEST`], [X (left)],
)

So the code called `BTN_X` actually means "north", where an Xbox pad has its
_Y_ button. Real Xbox controllers on Linux (the `xpad` driver) still send
`BTN_X` for X and `BTN_Y` for Y, and SDL knows about this: for non-Sony pads it
maps `BTN_X` to X and `BTN_Y` to Y. Phocon follows the same Xbox convention, so
the labels games show match the labels on the phone. @ch-gamepad shows SDL
confirming this.

== Seeing it for yourself

You can list every input device the kernel knows about without any tools:

```sh
cat /proc/bus/input/devices
```

Each block describes one device. The `H:` line shows its event file and the
`B: KEY=` line is its key capability bitmap. The receiver chapters use
`python -m evdev.evtest`, which comes with `python-evdev`, to watch events
live.
