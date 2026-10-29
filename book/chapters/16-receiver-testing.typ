#import "../lib.typ": *

= Testing and Diagnosing the Receiver Without a Phone <ch-receiver-testing>

The receiver is half of Phocon, and it can be tested completely without a
phone. This chapter collects the tools for that: the automated test suite, a
hand-typed WebSocket session, and a checklist for the Linux errors you are
most likely to meet.

== The automated test suite

```sh
cd receiver && source .venv/bin/activate
pytest -v
```

#table(
  columns: (auto, auto, 1fr, 1fr),
  table.header([File], [Tests], [What it proves], [What it does not prove]),
  [`test_protocol.py`], [39], [Every valid message is accepted; 22 kinds of malformed input are rejected; error texts never echo input.], [That nothing else reaches the gamepad. See the server tests.],
  [`test_server.py`], [10], [Over real WebSockets: welcome; press/release order; release on disconnect, on silence (ping timeout) and on oversize; busy refusal; address listing.], [Behaviour with the real kernel device (uses a fake gamepad).],
  [`test_gamepad.py`], [3], [The real `/dev/uinput` accepts our device with exactly 8 buttons; events arrive in order; `release_all` works.], [How a game interprets the device.],
  [`test_receiver_process.py`], [2], [The real program: SIGTERM mid-press releases the button and exits 0; a busy port gives a clean error.], [Anything about phones or Wi-Fi.],
)

The last two files need write access to `/dev/uinput`. Where it is missing,
pytest reports them as *skipped*. A skipped test proves nothing, so treat a
skip as a failure on your own machine.

== A phone-free manual session

Three terminals reproduce everything the phone does:

```sh
# 1: the receiver, logging every press
phocon-receiver --verbose
# 2: the Linux side
python -m evdev.evtest            # choose "Phocon Virtual Gamepad"
# 3: play the phone, typing protocol messages
python -m websockets ws://127.0.0.1:8765
```

In terminal 3 you first receive the welcome. Then type, for example:

```output
{"type": "button", "name": "up", "pressed": true}
{"type": "button", "name": "up", "pressed": false}
{"type": "button", "name": "a", "pressed": 1}
```

The first two lines appear in `evtest` as `BTN_DPAD_UP` 1 and 0. The third is
answered with `{"type": "error", "message": "pressed must be true or false"}`.

== Diagnosing common Linux errors

#table(
  columns: (1fr, 1fr),
  table.header([Symptom], [Check and fix]),
  [`GamepadUnavailable: … [Errno 13] Permission denied`],
  [`ls -l /dev/uinput` and `getfacl /dev/uinput`. Install the udev rule from @ch-gamepad and log in again. Over SSH, `uaccess` does not apply: run the receiver in your desktop session.],
  [`GamepadUnavailable: … [Errno 2] No such file or directory`],
  [`zcat /proc/config.gz | grep UINPUT`; `sudo modprobe uinput`. In a container, `/dev/uinput` must be passed in explicitly.],
  [`cannot listen on 0.0.0.0:8765: … address already in use`],
  [`ss -ltnp | grep 8765` shows the process. Stop it, or start with `--port 8766`.],
  [`pip install` fails compiling `evdev`],
  [Install a C compiler and kernel headers (`base-devel linux-api-headers` on Arch, `build-essential linux-libc-dev` on Debian).],
  [Device exists but `evtest` cannot open it],
  [Read access to `/dev/input/eventN` comes from systemd's `uaccess` for joysticks. Check `getfacl /dev/input/eventN`; you must be logged in locally.],
  [udev does not mark it `ID_INPUT_JOYSTICK=1`],
  [The capabilities must include gamepad buttons (`BTN_GAMEPAD` = `BTN_A`). Compare `/proc/bus/input/devices` with @ch-gamepad.],
  [Ctrl+C does nothing],
  [The process runs in the background of a non-interactive shell; use `kill <pid>`.],
)

== Reading the receiver log

Every line has a level and a fixed wording, so the log is easy to search:

#table(
  columns: (auto, 1fr),
  table.header([Line], [Meaning]),
  [`created virtual gamepad at /dev/input/eventN`], [uinput works; the gamepad exists.],
  [`phone can connect to A port P (wlan0)`], [The address to type on the phone.],
  [`client connected: (ip, port)`], [A phone was accepted and welcomed.],
  [`refused (ip, port): a controller is already connected`], [A second phone tried to connect.],
  [`rejected message from …: reason`], [A malformed message; the phone got an error reply.],
  [`a down` / `a up` (only with `--verbose`)], [A validated button change.],
  [`client disconnected: … (all buttons released)`], [The safety net ran.],
  [`last network round-trip: X ms`], [The latest ping RTT; see @ch-latency.],
  [`stopping` … `stopped`], [Clean shutdown after Ctrl+C or SIGTERM.],
)
