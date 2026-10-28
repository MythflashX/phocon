"""Create the virtual gamepad, then press and release every button once.

Run it while `python -m evdev.evtest` watches the device in another terminal.
"""

import time

from phocon_receiver.gamepad import BUTTON_CODES, VirtualGamepad


def main() -> None:
    with VirtualGamepad() as pad:
        print(f"created {pad.device_path}; waiting 3 s so you can attach a viewer")
        time.sleep(3)
        for name in BUTTON_CODES:
            print(f"press {name}")
            pad.set_button(name, True)
            time.sleep(0.3)
            pad.set_button(name, False)
            time.sleep(0.2)
    print("device closed")


if __name__ == "__main__":
    main()
