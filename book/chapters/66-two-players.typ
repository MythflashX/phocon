#import "../lib.typ": *

= Two players <ch-two-players>

#step[Goal]

Let a second phone join, with its own gamepad, without disturbing the
first.

#step[Prerequisites]

Milestone 9, because the slot is claimed after pairing and that is the
thing being multiplied.

#step[Concepts]

*One slot was a decision, not an oversight.* Up to here the receiver owned
one `VirtualGamepad` and one variable, `active`, holding the one connection
allowed to use it. A second phone that knew the code was closed with 4001
and the message "another controller is connected". That was the right
shape while the question was whether any of this worked at all. It stops
being right the moment two people are in the room.

*A pool, not a list of devices.* The replacement is a `GamepadPool`: a
number of slots, each of which may hold a pad. Two decisions make it behave
the way a game expects.

Pads are created *lazily*, when a slot is first claimed. A pool of four
that creates four devices at startup shows a game four controllers, three
of them permanently idle; a game that assigns player 1 to whichever pad it
enumerates first may hand the first seat to a device nobody is holding.

Pads are *kept* once created, and only released — buttons up, sticks
centred — when their player leaves. A game that has already decided which
device is player 2 keeps that decision when the phone drops off Wi-Fi and
comes back, because the device never disappeared. Destroying and recreating
it would look to SDL like one controller being unplugged and a different
one plugged in.

*Lowest free slot wins.* `claim` scans from 1 upward rather than handing
out the next unused number. The player who quits and immediately rejoins
gets their own pad back.

*Every pad is numbered, including the first.* The kernel name is now
`Phocon Virtual Gamepad 1`, not `Phocon Virtual Gamepad`. Two devices with
one name are indistinguishable in a game's controller list and in anything
that remembers a binding, and a numbering scheme that starts at the second
item is a numbering scheme people get wrong. The cost is honest: a game
that had saved a binding against the old name needs it set again once.

*A new field, not a new protocol version.* The welcome message gained
`"player": 2`. Version 2 of the handshake still means what it meant, and an
app built before this milestone ignores a key it does not know — which is
exactly right, since one player is the correct answer for it.

#step[Implementation]

The pool. Nine lines of it are the whole policy:

#src("m13", "receiver/phocon_receiver/gamepad.py", lines: (177, 211))

What the connection handler does once a phone has proved it knows the code:

#src("m13", "receiver/phocon_receiver/server.py", lines: (117, 136))

And the release, which now hands a slot back rather than clearing the one
gamepad:

#src("m13", "receiver/phocon_receiver/server.py", lines: (156, 160))

#step[Code walkthrough]

/ `gamepad.py`, lines 185–192: `pad` is the only place a device is built.
  Everything else asks for a slot and gets whatever is there.

/ `gamepad.py`, lines 200–205: The loop takes the lowest free slot. `pad`
  is called *before* `_taken.add`, so a kernel that refuses a new device
  raises out of `claim` with the slot still free: the next phone to try may
  succeed, and the failure has not quietly burned a seat.

/ `gamepad.py`, lines 207–211: `release` is deliberately not `close`. The
  pad stays, the buttons do not.

/ `server.py`, lines 117–133: Three outcomes, each with its own message to
  the phone: the kernel refused a device, every slot is taken, or here is
  your pad. The busy close carries the count, so the app can say "all 2
  controller slots are in use" rather than guessing.

/ `server.py`, lines 156–160: Whatever ended the connection — a close
  frame, a dropped Wi-Fi connection, an exception — the slot goes back and
  that player's buttons come up. The other players are untouched, which is
  the property worth testing and the one tested below.

#step[Execution]

```bash
cd receiver && .venv/bin/pytest -q
.venv/bin/phocon-receiver --players 2 -v
```

#step[Expected result]

```output
INFO created virtual gamepad at /dev/input/event19 (Phocon Virtual Gamepad 1)
INFO up to 2 players; each phone that connects gets its own gamepad
INFO player 1 connected: ('192.168.1.5', 42870) (Phocon Virtual Gamepad 1)
INFO player 2 connected: ('192.168.1.9', 51114) (Phocon Virtual Gamepad 2)
```

#step[Verification]

*1. Two phones, two pads, no bleed.* `test_two_phones_get_two_gamepads`
connects two clients to a real server, presses A on one and B on the
other, and asserts each landed on its own pad and on no other.
`test_one_phone_leaving_does_not_disturb_the_other` holds a button on
player 1, lets player 2 connect and disconnect, and checks that player 1
released nothing.

*2. The same slot comes back.*
`test_the_lowest_free_slot_is_reused_rather_than_a_new_one` connects,
disconnects, reconnects, and asserts both that the player number is 1
again and that the pool created exactly one device.

*3. Through the real kernel.*
`test_two_phones_drive_two_real_gamepads_at_once` starts the actual
receiver process with `--players 2`, opens two WebSockets, and reads
`BTN_A` from `/dev/input` for player 1 and `BTN_B` for player 2 — on two
different device nodes.

*4. What a game sees.* With two clients connected, SDL 2.32:

```output
controllers SDL sees: 2
  index 0: 'Phocon Virtual Gamepad 1'  guid=06008c4250686f636f6e205669727400
  index 1: 'Phocon Virtual Gamepad 2'  guid=0600cc4350686f636f6e205669727400
```

Two names, two GUIDs. A couch game needs nothing else to tell them apart.

*5. The phone knows which it is.* The app reads `player` from the welcome
and shows it as a badge on the pill; `the welcome says which gamepad this
phone was given` checks it appears and, just as importantly, that it is
cleared on disconnect, so a stale "P2" cannot linger over an offline lamp.

#step[Troubleshooting]

/ A game shows four controllers with nobody holding three of them: a
  receiver from before this milestone, or one started with `--players 4`
  by something that also creates pads eagerly. This one creates them on
  demand; only connected players exist.

/ Player 2's inputs arrive as player 1: the game is reading by device
  index rather than by name, and the indices depend on what else is
  plugged in. Re-detect the pads in the game's settings.

/ A saved binding for "Phocon Virtual Gamepad" stopped matching: the name
  is `Phocon Virtual Gamepad 1` now. Bind it once more.

#step[Checkpoint]

As many players as the pool allows, each with their own device, verified
from two phones to two nodes in `/dev/input` to two entries in SDL's
controller list. Tag: `m13`.
