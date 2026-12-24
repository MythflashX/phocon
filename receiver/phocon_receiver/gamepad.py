"""Milestone 2: a Linux virtual gamepad built on uinput via python-evdev."""

from evdev import UInput, UInputError, ecodes

DEVICE_NAME = "Phocon Virtual Gamepad"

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
}


class GamepadUnavailable(RuntimeError):
    """Raised when the kernel will not let us create a virtual device."""


class VirtualGamepad:
    """Owns one uinput device and remembers which buttons are currently held."""

    def __init__(self) -> None:
        capabilities = {ecodes.EV_KEY: list(BUTTON_CODES.values())}
        try:
            self._device = UInput(
                capabilities,
                name=DEVICE_NAME,
                vendor=0x0000,
                product=0x0000,
                version=1,
                bustype=ecodes.BUS_VIRTUAL,
            )
        except (OSError, UInputError) as exc:
            raise GamepadUnavailable(
                f"cannot create virtual gamepad: {exc}. "
                "Is the uinput module loaded and /dev/uinput writable by you?"
            ) from exc
        self._held: set[str] = set()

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

    def release_all(self) -> None:
        """Release every held button so nothing stays stuck."""
        for name in sorted(self._held):
            self._device.write(ecodes.EV_KEY, BUTTON_CODES[name], 0)
        self._device.syn()
        self._held.clear()

    def close(self) -> None:
        self.release_all()
        self._device.close()

    def __enter__(self) -> "VirtualGamepad":
        return self

    def __exit__(self, *exc_info) -> None:
        self.close()
