#import "../lib.typ": *

= Setting Up Flutter and the Android Toolchain <ch-flutter-setup>

#step[Goal]
A working Flutter SDK pinned to version *3.47.6*, an Android SDK, and an
Android target to run on: an emulator, your phone over USB, or both.
`fvm flutter doctor` reports no errors for Flutter and the Android toolchain.

#step[Prerequisites]
- Part II completed, so the receiver works on its own.
- About 10 GB of free disk space for the SDKs and an emulator image.

#step[Concepts]

=== Flutter, Dart and the Android SDK

- *Dart* is the programming language. It feels like a mix of Python's
  readability and Java's static types.
- *Flutter* is a UI toolkit written in Dart. It draws every pixel itself, which
  is why the same code looks the same on Android and iOS.
- The *Android SDK* turns the compiled Flutter app into an installable `.apk`
  and talks to devices through `adb`, the Android Debug Bridge.

=== Why FVM

FVM (Flutter Version Management) does for Flutter what a virtual environment
does for Python: each project pins its own Flutter version in a small file,
`.fvmrc`, and `fvm flutter …` runs exactly that version. Without it, a system
Flutter update can silently change how your project builds. In this book
_every_ Flutter command is prefixed with `fvm`.

#step[Implementation]

*1. Install a JDK 17* (Gradle, Android's build tool, needs Java):

```sh
sudo pacman -S --needed jdk17-openjdk          # Arch (verified)
sudo apt install openjdk-17-jdk                # Debian/Ubuntu (not verified)
```

*2. Install the Android SDK.* The simplest route is Android Studio, which
installs the SDK to `~/Android/Sdk`, the location the author used. Open it
once, let the setup wizard download the SDK, then in *Settings → Languages &
Frameworks → Android SDK → SDK Tools*, tick *Android SDK Command-line Tools*.
Alternatively, Google offers the command-line tools alone on the Android
Studio download page.

Make the tools reachable from your shell (add these to `~/.bashrc` or
`~/.zshrc`):

```sh
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
```

*3. Install FVM and Flutter 3.47.6:*

```sh
curl -fsSL https://fvm.app/install.sh | bash   # official installer
# or, on Arch, the AUR package:  yay -S fvm    (the author used fvm 4.3.2)
fvm install 3.47.6
```

*4. Accept the Android licences and check everything:*

```sh
fvm spawn 3.47.6 doctor --android-licenses
fvm spawn 3.47.6 doctor
```

*5. Prepare a device.* Use one or both:

- *Emulator:* in Android Studio, open *Device Manager* and create a virtual
  device (the author used a Pixel 5 image). It runs on your PC and reaches the
  PC's own network services at the special address `10.0.2.2`.
- *Your phone over USB:* in *Settings → About phone*, tap *Build number* seven
  times to unlock *Developer options*; there, enable *USB debugging*. Connect
  the cable and accept the prompt on the phone.

#step[Code walkthrough]
There is no code in this chapter. Two commands deserve a note:

/ `fvm spawn <version> <command>`: runs a Flutter command with a specific
  version before any project exists. Inside a project with `.fvmrc`, use
  `fvm flutter <command>` instead.
/ `doctor --android-licenses`: the Android SDK refuses to build until its
  licences are accepted once per machine.

#step[Execution]

```sh
fvm spawn 3.47.6 --version
adb devices -l
```

#step[Expected result]

```output
Spawning version "3.47.6"...
Flutter 3.47.6 • channel stable • https://github.com/flutter/flutter.git
…
List of devices attached
emulator-5554   device product:sdk_gphone64_x86_64 model:sdk_gphone64_x86_64 …
```

Your list shows whatever is running or plugged in. A phone appears with its
model name.

#step[Verification]

`fvm spawn 3.47.6 doctor` must show `[✓] Flutter` and `[✓] Android toolchain`.
A warning about "Connected device" only means nothing is running right now.

#step[Troubleshooting]

/ `Unable to locate Android SDK`: `ANDROID_HOME` is unset or wrong. Open a new
  terminal after editing your shell configuration.
/ `Android license status unknown`: Run the `--android-licenses` command and
  answer `y` to every prompt.
/ `Multiple adb binaries found`: You have both the SDK's `adb` and a system
  package. Harmless as long as `which adb` points into `$ANDROID_HOME`.
/ The phone shows `unauthorized` in `adb devices`: Unlock the phone and accept
  the "Allow USB debugging?" dialog.
/ The emulator is very slow: Hardware acceleration needs KVM. Check that
  `/dev/kvm` exists and that your user is in the `kvm` group (`groups`).
/ A system-wide `flutter` command fails with "Wrong full snapshot version": A
  distribution-packaged Flutter can break after an update. FVM's copies are
  separate and unaffected, which is one reason this book uses FVM.

#step[Checkpoint]
- ☐ `fvm spawn 3.47.6 doctor` shows Flutter and the Android toolchain as ✓.
- ☐ `adb devices` lists at least one emulator or phone in state `device`.
