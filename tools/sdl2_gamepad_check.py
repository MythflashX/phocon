"""Show what SDL2 (used by most Steam/Proton and older Linux games) sees.

Prints gamepads as SDL2's GameController API reports them, with the button
mapping SDL chose, then every button press and stick movement, for 30 seconds.

pygame-ce bundles its own SDL2, so this needs no compiler. Install it in a
separate virtual environment; it is not a Phocon dependency:

    python3 -m venv /tmp/sdl2check && /tmp/sdl2check/bin/pip install pygame-ce
    /tmp/sdl2check/bin/python tools/sdl2_gamepad_check.py
"""

import os
import time

os.environ.setdefault("SDL_VIDEODRIVER", "dummy")  # no window needed

import pygame  # noqa: E402  (must come after the environment variable)
from pygame._sdl2 import controller  # noqa: E402

# SDL2's SDL_GameControllerButton numbering. SDL calls Select "back".
BUTTONS = {0: "a", 1: "b", 2: "x", 3: "y", 4: "back", 6: "start"}
BUTTONS |= {9: "leftshoulder", 10: "rightshoulder"}
BUTTONS |= {11: "dpup", 12: "dpdown", 13: "dpleft", 14: "dpright"}

# SDL_GameControllerAxis. Phocon's L2 and R2 are buttons on the wire and in
# the kernel, but SDL presents every trigger as an axis: 0 or full scale.
AXES = {0: "leftx", 1: "lefty", 2: "rightx", 3: "righty"}
AXES |= {4: "lefttrigger", 5: "righttrigger"}


def main() -> None:
    pygame.init()
    controller.init()
    print(f"SDL {'.'.join(map(str, pygame.get_sdl_version()))}, watching 30 s")
    end = time.monotonic() + 30
    while time.monotonic() < end:
        for event in pygame.event.get():
            if event.type == pygame.CONTROLLERDEVICEADDED:
                pad = controller.Controller(event.device_index)
                print(f"GAMEPAD ADDED: {pad.name}\nmapping: {pad.get_mapping()}")
            elif event.type == pygame.CONTROLLERDEVICEREMOVED:
                print("GAMEPAD REMOVED")
            elif event.type in (pygame.CONTROLLERBUTTONDOWN, pygame.CONTROLLERBUTTONUP):
                state = "down" if event.type == pygame.CONTROLLERBUTTONDOWN else "up"
                print(BUTTONS.get(event.button, event.button), state)
            elif event.type == pygame.CONTROLLERAXISMOTION:
                print(f"axis {AXES.get(event.axis, event.axis)} {event.value}")
        time.sleep(0.01)


if __name__ == "__main__":
    main()
