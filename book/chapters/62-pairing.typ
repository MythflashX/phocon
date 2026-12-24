#import "../lib.typ": *

= A Pairing Code <ch-pairing>

#step[Goal]
Milestone 9: the receiver prints a six-digit code, and a phone that cannot
repeat it is turned away before it can press anything. This closes the gap
@ch-security was written around — "any device on the same network can connect"
— and it is the one improvement in this part that changes the protocol itself,
which is why it also brings version 2.

#step[Prerequisites]
- @ch-sticks completed (tag `m8`).

#step[Concepts]

=== What a short code can and cannot do

Pairing answers one question: *is this the phone I am holding?* It does not
make the connection private. The code and every press still travel in clear
text, so anyone who can capture your Wi-Fi traffic can read both.

#table(
  columns: (auto, 1fr),
  table.header([Threat], [After this milestone]),
  [A guest's phone, or a stranger on the café Wi-Fi, connects to your idle
    receiver], [Stopped: they have not seen the code.],
  [A device on the network keeps your own phone out by holding the one
    controller slot], [Stopped: the slot is claimed only after pairing.],
  [Someone guesses the code], [A million possibilities, one guess per
    connection, one second per failure.],
  [Someone captures your Wi-Fi traffic], [*Not stopped.* They read the code
    and your presses. Only TLS would fix that.],
)

#note[Being honest about the second half of that table matters more than the
first. A feature called "pairing" invites people to assume privacy they do not
have.]

=== The handshake

The phone must speak first:

#diagram(
  flow(
    node[phone opens\ WebSocket],
    node[`hello`\ protocol + code],
    node[receiver\ checks],
    node[`welcome`\ or close 4002],
    labels: ("TCP + upgrade", "first frame", "constant time"),
  ),
  caption: [Protocol version 2: nothing else is read until the hello is
  accepted.],
)

Three properties of that order are deliberate:

+ *Nothing else is read first.* `authenticate` does a single `recv()` and
  demands a `HelloMessage`; a button arriving first is refused outright.
+ *The controller slot is claimed after pairing, not when the socket opens.*
  Otherwise a stranger could keep your own phone out by connecting and saying
  nothing — denial of service without knowing a thing.
+ *A phone that says nothing at all is dropped* after five seconds, so a dead
  connection cannot sit in the handshake forever.

=== Comparing secrets in constant time

`==` on strings stops at the first byte that differs. The time it takes
therefore leaks how long a shared prefix was, and an attacker who can measure
it can find a secret digit by digit instead of guessing the whole of it.
`hmac.compare_digest` always looks at every byte:

```python
if not hmac.compare_digest(message.code, code):
    raise Unauthorized("wrong pairing code")
```

Over Wi-Fi the timing difference is buried in network jitter, so this is not
the attack that will break Phocon. It is a one-word habit that costs nothing
and is right everywhere, including the places where it does matter.

=== `secrets`, not `random`

`random` is a Mersenne Twister: fast, repeatable, and reconstructable from a
few outputs. `secrets` draws from the operating system's cryptographic
generator. A pairing code is small, but it is still a secret, and the two
modules cost the same to call.

=== Why the code is saved, not regenerated

From @ch-app-reliability the app reconnects by itself after Wi-Fi drops. If
the receiver invented a new code at every start, every restart would break
every reconnection and the code would have to be retyped. So it lives in
`$XDG_CONFIG_HOME/phocon/pairing-code` (`~/.config/phocon/pairing-code`),
created with mode `0600`:

```sh
cat ~/.config/phocon/pairing-code     # 135791
ls -l ~/.config/phocon/pairing-code   # -rw------- 1 you you 7 ...
```

`--new-code` replaces it, `--code` overrides it for one run without saving,
and `--no-pairing` switches the check off for a network you fully trust.

#warn[`O_CREAT` with mode `0600` is used instead of writing the file and
fixing its permissions afterwards. The second way leaves a short window in
which the secret exists and anyone can read it.]

=== Version 2, and saying so

The handshake is a breaking change: a version 1 app sends a button first and is
refused. Rather than let that look like a mysterious disconnection, both ends
name the mismatch — the receiver refuses a hello whose protocol is not 2 with a
sentence the app displays, and the app still checks the version in the welcome.

#step[Implementation]

The code itself: making it, storing it, reading it back.

#src("m9", "receiver/phocon_receiver/pairing.py", lines: (23, 67))

The new message and its validation:

#src("m9", "receiver/phocon_receiver/protocol.py", lines: (87, 99))

The handshake, and the refusals:

#src("m9", "receiver/phocon_receiver/server.py", lines: (57, 79))
#src("m9", "receiver/phocon_receiver/server.py", lines: (86, 118))

Choosing the code at start-up:

#src("m9", "receiver/phocon_receiver/server.py", lines: (252, 264))

On the phone, the hello goes out as soon as the socket opens, and a refusal is
reported in the receiver's own words:

#src("m9", "app/lib/connection.dart", lines: (14, 25))
#src("m9", "app/lib/connection.dart", lines: (171, 181))
#src("m9", "app/lib/connection.dart", lines: (219, 236))

#step[Code walkthrough]

/ `pairing.py`, `config_path`: `XDG_CONFIG_HOME` first, `~/.config` second.
  That is the convention every Linux desktop program is expected to follow.
/ `load_or_create`: A missing, unreadable or damaged file is replaced rather
  than trusted; `is_wellformed` is what "damaged" means. Whitespace is
  stripped, because a code edited by hand usually gains a newline.
/ `save`: `os.open` with `0o600`, then `chmod` as well, for the case where the
  file already existed with wider permissions.
/ `protocol.py`, `_parse_hello`: Exactly three keys; `protocol` an `int` but
  not a `bool`; `code` a string no longer than `MAX_CODE_LENGTH`, which bounds
  what a stranger can make the receiver compare.
/ `server.py`, `authenticate`: One `recv`, one type check, one version check,
  one constant-time comparison. `code is None` means `--no-pairing`, and even
  then the hello is still required: it carries the version.
/ `asyncio.timeout(HELLO_TIMEOUT)`: Wraps the whole handshake, so a phone that
  connects and freezes is dropped.
/ The four `except` arms: timeout, the phone vanishing (nothing to report), a
  malformed or wrong-version hello, and a wrong code. Only the last one pauses
  first — `WRONG_CODE_DELAY` is the anti-guessing cost, and it is paid after
  the comparison, never before it.
/ `active` is assigned *after* all of that: the slot belongs to a paired phone.
/ `pairing_code`: `--no-pairing` warns in the log, because a receiver that
  accepts anyone should say so every time it starts.
/ `connection.dart`, `validateCode`: Six digits, or empty for a receiver
  running without pairing. Checking on the phone turns a refused connection
  into an immediate message.
/ `socket.add(helloMessage(_code))`: Sent before the listener is attached and
  before the welcome timer starts; the receiver is silent until it arrives.
/ `_refusal`: The receiver's own error text, remembered so that the close that
  follows can be explained as "wrong pairing code" rather than "connection
  lost". Close 4002 is never retried: hammering a receiver with a code it has
  already rejected helps nobody.

#step[Execution]

```sh
cd receiver && .venv/bin/pytest -q
cd ../app && fvm flutter test
phocon-receiver --port 8766          # prints its code
```

#step[Expected result]

```output
INFO created virtual gamepad at /dev/input/event19
INFO pairing code: 135 791  (type it into the app once)
INFO listening on ws://0.0.0.0:8766
INFO phone can connect to 192.168.100.32 port 8766 (wlan0)
```

Type the address and the six digits into the app, tap *Connect*, and the
status turns green. Type the wrong six digits and the app says
`The PC refused this phone: wrong pairing code`.

#figure(
  image("../images/controller-v2.png", width: 100%),
  caption: [The v0.2.0 controller, paired and connected: the two menu keys
  from @ch-start-select, the sticks from @ch-sticks, and the code field.
  Taken on an Android 17 emulator, with the receiver on the host.],
)

#step[Verification]

*1. A wrong code changes nothing.*
`test_a_wrong_code_is_rejected_and_touches_nothing` checks the error message,
the close code 4002, and that the gamepad was never touched.

*2. A failed guess does not lock out the real phone.*
`test_the_right_code_is_accepted_whatever_the_wrong_ones_did` makes three
wrong attempts and then pairs successfully.

*3. A stranger cannot hold the slot.*
`test_a_silent_stranger_does_not_occupy_the_controller_slot` opens a
connection, says nothing, and the phone that knows the code still gets in.

*4. Against the real program.*
`test_the_real_receiver_prints_its_code_and_refuses_a_wrong_one` starts
`python -m phocon_receiver --code 135791`, checks the grouped code in its
output, and is refused with 4002 when it guesses `000000`.

*5. From the app, on an emulator.* The receiver was started with
`--code 135791 --port 8766`; the app was given `10.0.2.2`, the port and the
code. The log shows the handshake and then the play:

```output
INFO connection open
INFO client connected: ('127.0.0.1', 54130)
DEBUG up down / up up
DEBUG a down / a up
DEBUG select down / select up
DEBUG start down / start up
DEBUG stick left +0.02 +0.00
DEBUG stick left +0.04 +0.00
...
DEBUG stick left +0.70 -0.01
DEBUG stick left +0.00 +0.00
```

The stick reports are 17 ms apart: the rate limit from @ch-sticks, measured
from the other end of the network. The last line is the release, which is sent
without waiting.

#step[Troubleshooting]

/ The app reports that the PC refused the pairing code: Read the code from
  the receiver's first lines again, or run it with `--new-code` and type the
  new one. The code is six digits, with no space.
/ The app connects, then disconnects, saying the protocols differ: The phone
  and the receiver are from different versions. Reinstall both from the same
  tag.
/ `cannot read or write the pairing code`: `~/.config` is not writable, or
  `XDG_CONFIG_HOME` points somewhere that does not exist. `--code` works
  without touching the disk.
/ You want no code at all on a trusted network: `--no-pairing`. The receiver
  warns at every start, which is the point.

#step[Checkpoint]
- ☐ The receiver prints a code and `~/.config/phocon/pairing-code` is
  `-rw-------`.
- ☐ The right code connects; a wrong one is refused with an explanation and
  not retried.
- ☐ The code survives a restart of the receiver, and the app reconnects by
  itself.
- ☐ Your files match tag `m9`.
