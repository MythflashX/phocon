/* Prints what SDL3 (the library most Linux games use) sees: gamepads being
 * added or removed, the mapping SDL chose, every button press, and every
 * stick movement.
 *
 * Build: gcc tools/sdl_gamepad_check.c -o sdl_gamepad_check \
 *            $(pkg-config --cflags --libs sdl3)
 * Run:   ./sdl_gamepad_check        (watches for 30 seconds)
 */
#include <SDL3/SDL.h>
#include <stdio.h>

#define WATCH_MS 30000

int main(void)
{
    setvbuf(stdout, NULL, _IOLBF, 0); /* flush each line, even when piped to a file */

    if (!SDL_Init(SDL_INIT_GAMEPAD)) {
        printf("SDL_Init failed: %s\n", SDL_GetError());
        return 1;
    }

    Uint64 end = SDL_GetTicks() + WATCH_MS;
    SDL_Event ev;
    while (SDL_GetTicks() < end) {
        while (SDL_PollEvent(&ev)) {
            switch (ev.type) {
            case SDL_EVENT_GAMEPAD_ADDED: {
                SDL_Gamepad *pad = SDL_OpenGamepad(ev.gdevice.which);
                char *mapping = SDL_GetGamepadMapping(pad);
                printf("GAMEPAD ADDED: %s\n", SDL_GetGamepadName(pad));
                printf("mapping: %s\n", mapping);
                SDL_free(mapping);
                break;
            }
            case SDL_EVENT_GAMEPAD_REMOVED:
                printf("GAMEPAD REMOVED\n");
                break;
            case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
            case SDL_EVENT_GAMEPAD_BUTTON_UP:
                printf("%s %s\n",
                       SDL_GetGamepadStringForButton(ev.gbutton.button),
                       ev.gbutton.down ? "down" : "up");
                break;
            case SDL_EVENT_GAMEPAD_AXIS_MOTION:
                /* SDL reports -32768..32767, the same range the receiver
                 * writes to the kernel. */
                printf("axis %s %d\n",
                       SDL_GetGamepadStringForAxis(ev.gaxis.axis),
                       ev.gaxis.value);
                break;
            }
        }
        SDL_Delay(5);
    }
    SDL_Quit();
    return 0;
}
