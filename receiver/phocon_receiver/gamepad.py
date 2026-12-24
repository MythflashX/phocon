"""Milestone 2: a Linux virtual gamepad built on uinput via python-evdev.

Milestone 8 adds the two analog sticks, which are absolute axes (EV_ABS)
rather than buttons (EV_KEY): a button is down or up, an axis has a position.

Milestone 13 adds the pool: one device per player, so two phones on the same
Wi-Fi are two gamepads on the same PC rather than one phone waiting its turn.
"""

from evdev import AbsInfo, UInput, UInputError, ecodes

DEVICE_NAME = "Phocon Virtual Gamepad"

# How many phones may play at once by default, and the most that may be asked
# for. Four is what couch games and most consoles assume; the ceiling only
# keeps a typo from asking the kernel for a hundred devices.
DEFAULT_PLAYERS = 4
MAX_PLAYERS = 8


def device_name(player: int) -> str:
    """The kernel name of one player's pad.

    Every pad is numbered, player 1 included. Two devices with one name are
    indistinguishable in a game's controller list, and a game that remembers
    "Phocon Virtual Gamepad 2" should get the same pad next time.
    """
    return f"{DEVICE_NAME} {player}"


# Protocol button name -> Linux input event code.
# A/B/X/Y follow the Xbox convention that SDL expects for non-Sony pads:
# BTN_X and BTN_Y are the kernel's aliases of BTN_NORTH and BTN_WEST.
BUTTON_CODES: dict[str, int] = {
    "a": ecodes.BTN_A,
    "b": ecodes.BTN_B,
    "x": ecodes.BTN_X,
    "y": ecodes.BTN_Y,
    "up": ecodes.BTN_DPAD_UP,
    "down": ecodes.BTN_DPAD_DOWN,
    "left": ecodes.BTN_DPAD_LEFT,
    "right": ecodes.BTN_DPAD_RIGHT,
    # Milestone 7. SDL reports BTN_START as "start" and BTN_SELECT as "back";
    # games show them as Start/Select, Menu/View or Options/Share.
    "start": ecodes.BTN_START,
    "select": ecodes.BTN_SELECT,
    # Milestone 11, the shoulders. L1/R1 are the bumpers the kernel calls
    # BTN_TL/BTN_TR; L2/R2 are the triggers, BTN_TL2/BTN_TR2. A real trigger
    # is an axis that reports how far it is squeezed, but a finger on glass
    # has no such thing to report, so these four are plain buttons.
    "l1": ecodes.BTN_TL,
    "r1": ecodes.BTN_TR,
    "l2": ecodes.BTN_TL2,
    "r2": ecodes.BTN_TR2,
}

# Protocol stick name -> (horizontal axis, vertical axis).
# ABS_X/ABS_Y are the left stick and ABS_RX/ABS_RY the right one; that is the
# layout the kernel's gamepad specification defines and SDL expects.
STICK_AXES: dict[str, tuple[int, int]] = {
    "left": (ecodes.ABS_X, ecodes.ABS_Y),
    "right": (ecodes.ABS_RX, ecodes.ABS_RY),
}

# The signed 16-bit range real gamepads report. On both axes, positive is
# right and down: y grows downwards, as it does on the phone's screen.
AXIS_MAX = 32767
AXIS_MIN = -32768


def scale_axis(value: float) -> int:
    """Turn a -1.0 … 1.0 stick position into the kernel's integer range."""
    return max(AXIS_MIN, min(AXIS_MAX, round(value * AXIS_MAX)))


class GamepadUnavailable(RuntimeError):
    """Raised when the kernel will not let us create a virtual device."""


class VirtualGamepad:
    """Owns one uinput device and remembers which buttons are currently held."""

    def __init__(self, player: int = 1) -> None:
        self.player = player
        self.name = device_name(player)
        # fuzz=0: the phone sends exact numbers, so the kernel must not
        # smooth them. flat=0: the dead zone is applied on the phone, where
        # the thumb is, not here.
        axis = AbsInfo(
            value=0, min=AXIS_MIN, max=AXIS_MAX, fuzz=0, flat=0, resolution=0
        )
        capabilities = {
            ecodes.EV_KEY: list(BUTTON_CODES.values()),
            ecodes.EV_ABS: [
                (code, axis) for pair in STICK_AXES.values() for code in pair
            ],
        }
        try:
            self._device = UInput(
                capabilities,
                name=self.name,
                vendor=0x0000,
                product=0x0000,
                version=1,
                bustype=ecodes.BUS_VIRTUAL,
            )
        except (OSError, UInputError) as exc:
            raise GamepadUnavailable(
                f"cannot create virtual gamepad {player}: {exc}. "
                "Is the uinput module loaded and /dev/uinput writable by you?"
            ) from exc
        self._held: set[str] = set()
        self._deflected: set[str] = set()  # sticks not currently centred

    @property
    def device_path(self) -> str:
        return self._device.device.path

    def set_button(self, name: str, pressed: bool) -> None:
        """Press or release one button and flush it to the kernel immediately."""
        code = BUTTON_CODES[name]
        self._device.write(ecodes.EV_KEY, code, 1 if pressed else 0)
        self._device.syn()
        if pressed:
            self._held.add(name)
        else:
            self._held.discard(name)

    def set_stick(self, name: str, x: float, y: float) -> None:
        """Move one stick. Both axes are written, then flushed together, so a
        diagonal reaches the game as one position and never as two steps."""
        horizontal, vertical = STICK_AXES[name]
        self._device.write(ecodes.EV_ABS, horizontal, scale_axis(x))
        self._device.write(ecodes.EV_ABS, vertical, scale_axis(y))
        self._device.syn()
        if x or y:
            self._deflected.add(name)
        else:
            self._deflected.discard(name)

    def release_all(self) -> None:
        """Release every held button and centre every stick: nothing stays stuck.

        A stick left deflected is worse than a stuck button: the character
        keeps walking into a wall with nothing on screen to explain it.
        """
        for name in sorted(self._held):
            self._device.write(ecodes.EV_KEY, BUTTON_CODES[name], 0)
        for name in sorted(self._deflected):
            for code in STICK_AXES[name]:
                self._device.write(ecodes.EV_ABS, code, 0)
        self._device.syn()
        self._held.clear()
        self._deflected.clear()

    def close(self) -> None:
        self.release_all()
        self._device.close()

    def __enter__(self) -> "VirtualGamepad":
        return self

    def __exit__(self, *exc_info) -> None:
        self.close()


class GamepadPool:
    """Up to `players` virtual gamepads, one handed to each connected phone.

    A pad is created the first time its slot is claimed, and then kept until
    the receiver stops. Creating them lazily means a game started before
    anyone connects does not see three idle controllers; keeping them
    afterwards means a game that has already decided which device is player 2
    keeps that decision when the phone drops off Wi-Fi and comes back.
    """

    def __init__(self, players: int = DEFAULT_PLAYERS, factory=VirtualGamepad) -> None:
        if not 1 <= players <= MAX_PLAYERS:
            raise ValueError(f"players must be between 1 and {MAX_PLAYERS}")
        self.players = players
        self._factory = factory
        self._pads: dict[int, VirtualGamepad] = {}
        self._taken: set[int] = set()

    def pad(self, player: int) -> VirtualGamepad:
        """The pad for one slot, created on first use.

        Raises GamepadUnavailable if the kernel refuses a new device.
        """
        if player not in self._pads:
            self._pads[player] = self._factory(player)
        return self._pads[player]

    def claim(self) -> tuple[int, VirtualGamepad] | None:
        """Take the lowest free slot, or None when every slot is in use.

        Lowest free, not next unused: the player who drops out and comes
        straight back gets their own pad again rather than a new one.
        """
        for player in range(1, self.players + 1):
            if player not in self._taken:
                pad = self.pad(player)  # before _taken: a failure claims nothing
                self._taken.add(player)
                return player, pad
        return None

    def release(self, player: int) -> None:
        """Give a slot back, with nothing left pressed on its pad."""
        self._taken.discard(player)
        if player in self._pads:
            self._pads[player].release_all()

    @property
    def in_use(self) -> int:
        return len(self._taken)

    def close(self) -> None:
        for pad in self._pads.values():
            pad.close()
        self._pads.clear()
        self._taken.clear()

    def __enter__(self) -> "GamepadPool":
        return self

    def __exit__(self, *exc_info) -> None:
        self.close()
