#import "../lib.typ": *

= What `uinput` Does <ch-uinput>

`uinput` is a kernel module that lets an ordinary program create an input
device. The program describes the device (its name and capabilities), the
kernel creates a real `/dev/input/eventN` for it, and from then on every event
the program writes appears on that device as if hardware had produced it.

== The life of a uinput device

#diagram(
  flow(
    node[open\ `/dev/uinput`],
    node[declare\ capabilities],
    node[`UI_DEV_SETUP`\ name, IDs],
    node[`UI_DEV_CREATE`\ → `eventN` appears],
    node[write events\ + `SYN_REPORT`],
    node[close →\ device removed],
  ),
  caption: [The steps a program takes to create a virtual device.],
)

In C, these steps are `ioctl` calls on the open `/dev/uinput` file; the
kernel's uinput documentation walks through them. We will not write that C
code. The `python-evdev` library wraps all of it in one class, `UInput`, which
@ch-gamepad uses. It still helps to know what happens underneath:

- *Capabilities are fixed at creation.* You cannot add a button later. To change
  the layout you destroy the device and create a new one.
- *Closing the file destroys the device.* If the receiver crashes, the kernel
  removes the gamepad automatically. A crash cannot leave a ghost device behind.
- *Do not rely on destruction to release keys.* When a device disappears,
  readers see it removed, but how a game treats buttons that were held at that
  moment is up to the game. Phocon always writes explicit releases before
  closing. It must do that anyway for the more common case: the phone
  disconnects while the virtual device stays alive.

== Device identity

`UI_DEV_SETUP` takes a name and four numbers: *bus type*, *vendor ID*, *product
ID* and *version*. Games and SDL use them to recognise known controllers.

Phocon uses the name `Phocon Virtual Gamepad`, bus type `BUS_VIRTUAL` and
vendor/product `0000:0000`. We deliberately do *not* pretend to be an Xbox
controller by copying Microsoft's IDs. Spoofing would make SDL apply an Xbox
button mapping that assumes buttons we do not have. Instead SDL builds a mapping
from our declared capabilities, which @ch-gamepad verifies.

== Is the module available?

`uinput` ships with every mainstream distribution kernel, usually as a module.
Check your kernel's configuration:

```sh
zcat /proc/config.gz | grep CONFIG_INPUT_UINPUT
# CONFIG_INPUT_UINPUT=m   -> built as a module (the usual case)
# CONFIG_INPUT_UINPUT=y   -> built into the kernel
```

You normally do not need to load it by hand. The device node `/dev/uinput`
exists from boot as a "static node", and the kernel loads the module the first
time a program opens it. If you ever need to load it manually:

```sh
sudo modprobe uinput
lsmod | grep uinput
```

== Permissions

On a default system, `/dev/uinput` belongs to `root` and normal users cannot
open it:

```sh
ls -l /dev/uinput
# crw-------  1 root root 10, 223 ... /dev/uinput     <- typical default
# crw-rw----+ 1 root root 10, 223 ... /dev/uinput     <- '+' means an ACL grants extra access
```

There are three common ways to give your user access. Phocon uses the first.

/ `uaccess` udev tag (recommended): A udev rule tags the device with `uaccess`.
  systemd-logind then grants read/write access to whoever is logged in at the
  machine's local seat (keyboard and screen), and removes it when they log out.
  SSH users do not get it. The Steam package uses exactly this rule for the
  Steam Controller, which is why some systems already allow access.
/ A dedicated group: A rule like `GROUP="uinput", MODE="0660"` plus adding your
  user to that group. This works over SSH too, which is broader than we need.
/ Running as root: This works but is a bad idea. The receiver parses data from
  the network, and network-facing code should not run as root.

Phocon's rule lives in `receiver/udev/60-phocon-uinput.rules`. @ch-gamepad
installs it.

== Security: what uinput access really means

#warn[A program that can write to `/dev/uinput` can create a virtual
*keyboard* and type anything into your desktop session, including commands into
a terminal. Granting uinput access is a real privilege.]

Phocon limits the risk in two ways that you will see in the code:

+ The receiver only ever declares gamepad buttons. Its device has no keyboard
  keys, so even a fully compromised message stream can only press `A`, `B`,
  `X`, `Y` and the D-pad.
+ Every network message is validated against a fixed list of allowed button
  names before anything is written to the device.
