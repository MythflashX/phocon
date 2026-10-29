#import "../lib.typ": *

#set heading(numbering: none)
= Preface

This book teaches you to build *Phocon*, a small free program that turns an
Android phone into a game controller for a Linux PC. The phone and PC talk over
your home Wi-Fi, and the PC exposes a genuine virtual gamepad, so games see a
controller, not a keyboard.

The book follows the approach of _Crafting Interpreters_: we build the program
one working piece at a time, explain each decision as we make it, and test every
milestone before moving on. By the end you should be able to maintain and extend
Phocon without help.

== Who this book is for

You already write Python professionally. You do _not_ need prior experience
with Linux input internals, network protocols, `asyncio`, or Flutter. Each of
those is introduced when we first need it.

== What we build

The first release is deliberately small:

- *Controls:* a D-pad (up, down, left, right) and four face buttons (A, B, X, Y).
- *Phone:* Android. The Flutter code avoids Android-only APIs, so an iOS build
  is possible later on a Mac.
- *PC:* Linux only.
- *Transport:* WebSocket over local Wi-Fi.

Analog sticks, triggers, iOS packaging, macOS support, Bluetooth and USB are
out of scope for this edition. Chapter-by-chapter, the book shows only what the
delivered application actually does.

== How to read the listings

Every source listing in this book is exported automatically from the project's
git repository when the book is built. The label above each listing shows the
file path and the commit it was taken from:

- *tag m1, m2, …* — the file as it was at the end of that milestone. If you
  follow along chapter by chapter, your file should match this listing exactly.
- *final* — the file as it is in the finished project.

You can always compare your work with the reference:

```sh
git clone https://github.com/MythflashX/phocon.git
cd phocon
git checkout m1          # the state of the project after milestone 1
git diff m1 m2 --stat    # what milestone 2 changed
```

The repository is private at the time of writing; if the clone fails with
"Repository not found", ask the author for access or use the source archive
that accompanies this book (it contains the full git history and tags).

Terminal commands appear in dark blocks like the one above. Program output
appears in light, bordered blocks. Lines starting with `#` inside a terminal
block are comments; you do not type them.

== The chapter format

Every chapter that changes code uses the same ten steps: *Goal*,
*Prerequisites*, *Concepts*, *Implementation*, *Code walkthrough*, *Execution*,
*Expected result*, *Verification*, *Troubleshooting* and *Checkpoint*. Do not
move on until the checkpoint at the end of a chapter is satisfied; later chapters
assume it.

== Verified versus unverified

Each milestone was tested on EndeavourOS (Arch-based, kernel 6.18 LTS) with
Python 3.14, Flutter 3.47.6, and an Android emulator (Pixel 5 image). The
author had no physical phone or game in the build environment, so real Wi-Fi
and real games are *not* verified. Every chapter says which results were
observed and which are left for you; @ch-acceptance collects them in one
checklist.
