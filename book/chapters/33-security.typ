#import "../lib.typ": *

= Security and Permissions Review <ch-security>

This chapter reviews Phocon as an attacker would: what can someone on your
network do with it, what does it need from your system, and what does it
deliberately not protect against.

== What the receiver exposes

- *A TCP port (8765) on every interface* by default. Anyone who can reach the
  PC on that port can connect, if no phone is already connected.
- *Eight gamepad buttons* in this edition, ten and two sticks after
  @ch-start-select and @ch-sticks. That is the entire effect a connected
  client can have. There is no message that types text, moves a mouse, runs a command or
  reads a file.

== Defences in the code

#table(
  columns: (auto, 1fr),
  table.header([Defence], [Where]),
  [Strict allow-list of message shapes and button names], [`protocol.py`, `parse_message`],
  [Size limit before parsing (256 bytes, close 1009)], [`serve(max_size=…)` and `parse_message`],
  [Error replies never echo input], [`ProtocolError` messages are fixed strings],
  [Gamepad-only device: no keyboard keys are declared], [`gamepad.py`, `capabilities`],
  [One controller at a time; others refused], [`make_handler`, `active`],
  [No shell, `eval`, file access or dynamic imports driven by input], [the whole receiver],
  [Runs as your normal user, never root], [udev `uaccess` rule],
  [Buttons released on every kind of disconnect], [handler `finally`, signals, timeouts],
)

== Permissions it needs

/ `/dev/uinput` write access: granted to the user logged in at the local seat
  by the `uaccess` rule. *Any* program you run in that session can then create
  virtual input devices, including keyboards. This is a real privilege of your
  session, not just of Phocon. Steam requests the same one. If you do not want
  it, remove `/etc/udev/rules.d/60-phocon-uinput.rules` when you stop using
  Phocon.
/ Read access to the gamepad's event file: granted by systemd to the local
  session for all joysticks. Games need it anyway.
/ Android: only `INTERNET`. iOS: local network access, with an explanation.

== What is deliberately not protected

#note[This chapter describes v0.1.0, the version built in Parts I–IV.
@ch-pairing adds a pairing code, which removes the first half of the warning
below but not the second: the traffic is still unencrypted.]

#warn[Phocon has *no authentication and no encryption*. Being on your local
network does not make it safe: any device on the same network, such as a
guest's phone or a compromised smart device, can connect when no phone is
connected and press the eight buttons, and anyone who can capture Wi-Fi
traffic can see which buttons you press.]

Consequences and mitigations:

+ *Do not run the receiver on networks you do not trust* (cafés, hotels,
  shared offices). Stop it when you are not playing.
+ *Limit the interface*: `phocon-receiver --host 192.168.1.42` listens only on
  that address, not on VPN, Docker or other interfaces.
+ *Use the firewall* to allow port 8765 only from your phone's address, for
  example with ufw:
  `sudo ufw allow from 192.168.1.50 to any port 8765 proto tcp`.
+ Once your phone is connected, nobody else can take over, because of the
  one-controller rule. Before that, the first device to connect wins.

The receiver logs no secrets because it has none: there are no tokens or
passwords in this edition. Pairing with a code was the most valuable security
improvement available, and @ch-pairing implements it: from v0.2.0 the receiver
prints six digits that the phone must repeat before it can press anything, and
the code is kept in `~/.config/phocon/pairing-code` with mode `0600`. The
traffic itself is still unencrypted, so the rest of this chapter stands.

== Checklist

- ☐ The receiver runs as your user, not root: `ps -eo user,args | grep [p]hocon`
  shows your user name. (The brackets stop grep from finding itself.)
- ☐ `ls -l /dev/uinput` shows access only through the ACL (`+`), not
  world-writable permissions such as `crw-rw-rw-`.
- ☐ On untrusted networks, the receiver is not running.
- ☐ If you share the network, the firewall restricts port 8765 or `--host`
  limits the interface.
