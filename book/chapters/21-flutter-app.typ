#import "../lib.typ": *

= Creating the Flutter App <ch-flutter-app>

#step[Goal]
An `app/` directory beside `receiver/`, containing a Flutter project pinned to
Flutter 3.47.6, prepared for local networking on Android and iOS, that runs a
placeholder screen on your emulator or phone.

#step[Prerequisites]
- @ch-flutter-setup completed: `fvm`, the Android SDK and a device work.

#step[Concepts]

=== What `flutter create` generates

#table(
  columns: (auto, 1fr),
  table.header([Path], [Purpose]),
  [`lib/`], [Your Dart code. Almost everything we write lives here.],
  [`test/`], [Automated tests, run with `flutter test`.],
  [`pubspec.yaml`], [The project's name, version and dependencies: Dart's `pyproject.toml`.],
  [`pubspec.lock`], [The exact resolved versions: Dart's pinned `requirements.txt`. Commit it.],
  [`android/`], [A small native Android project that hosts the Flutter engine.],
  [`ios/`], [The same for iOS. We generate it now so an iOS build later needs no restructuring.],
  [`analysis_options.yaml`], [Lint rules, like our `ruff` configuration.],
)

=== Platform permissions

Flutter code runs inside a native app, and the native app must declare what it
is allowed to do:

- *Android* requires the `INTERNET` permission for any network socket. Debug
  builds get it automatically, which hides the problem until you build a
  release. We add it explicitly to the main manifest.
- *iOS* 14 and later asks the user before an app may talk to devices on the
  local network, and shows a sentence you provide explaining why. Without that
  sentence, the connection silently fails.

#step[Implementation]

From the repository root:

```sh
mkdir app && cd app
fvm use 3.47.6 --force           # writes .fvmrc; warns that pubspec.yaml is missing (fine)
fvm flutter create . --project-name phocon --org io.github.mythflashx \
    --platforms android,ios --empty
rm -f README.md phocon.iml && rm -rf .idea
```

`--empty` produces a minimal "Hello World" instead of the counter demo. The
`--org` value becomes the reverse-domain prefix of the Android application id
`io.github.mythflashx.phocon`. Use your own if you publish the app.

The pinned version file FVM created:

#src("m3", "app/.fvmrc")

`fvm use` created a `.gitignore` before `flutter create` ran, so Flutter kept
it and did not write its own. Replace it with a complete one:

#src("m3", "app/.gitignore")

Edit `pubspec.yaml` so the description says what the app is:

#src("m3", "app/pubspec.yaml")

Add the `INTERNET` permission and a friendly app name to the top of
`android/app/src/main/AndroidManifest.xml`:

#src("m3", "app/android/app/src/main/AndroidManifest.xml", lines: (1, 5))

Add the local-network explanation at the top of the `<dict>` in
`ios/Runner/Info.plist`:

#src("HEAD", "app/ios/Runner/Info.plist", lines: (3, 6))

#step[Code walkthrough]

/ `.fvmrc`: The only FVM file you commit. The `.fvm/` directory beside it is a
  per-machine link to the SDK cache and is ignored.
/ `.gitignore`: Excludes build output, the tool cache in `.dart_tool/`,
  machine-specific `local.properties`, and signing keys (`*.jks`, `key.properties`),
  which must never be committed.
/ `pubspec.yaml`, line 3: `publish_to: 'none'` stops anyone from accidentally
  publishing the app to pub.dev as a library.
/ `pubspec.yaml`, line 4: `0.1.0+1` means version name `0.1.0`, build
  number `1`. Android uses the build number to order updates.
/ `pubspec.yaml`, lines 6–7: `sdk: ^3.13.5` accepts Dart 3.13.5 and later 3.x
  releases, matching Flutter 3.47.6's Dart.
/ `pubspec.yaml`, lines 9–16: No third-party packages. The WebSocket client
  comes from Dart's standard library, `dart:io`.
/ Manifest, line 3: `uses-permission` must be a direct child of `<manifest>`,
  outside `<application>`.
/ Info.plist, lines 5–6: `NSLocalNetworkUsageDescription` is the text iOS shows
  in its permission prompt.

#step[Execution]

```sh
fvm flutter pub get
fvm flutter run            # picks the running emulator or connected phone
```

#step[Expected result]

After the first, slow, Gradle build (a minute or two), the device shows a white
screen with *Hello World!* in the middle. The terminal shows
`Flutter run key commands`. Press `q` to quit.

#step[Verification]

```sh
fvm flutter analyze        # No issues found!
git status --short         # no build/, .dart_tool/ or .fvm/ entries
```

#step[Troubleshooting]

/ `No supported devices connected`: Start the emulator or plug in the phone,
  then check `adb devices`.
/ Gradle fails downloading dependencies: The first build needs internet access
  to fetch Gradle and Android libraries. Later builds work offline.
/ `Unsupported class file major version`: Gradle is running on a JDK that is
  too new. Point Flutter to JDK 17 with
  `fvm flutter config --jdk-dir /usr/lib/jvm/java-17-openjdk`.
/ `fvm: command not found` inside `app/`: Open a new terminal after installing
  FVM, or add its `bin` directory to your `PATH`.

#step[Checkpoint]
- ☐ `app/.fvmrc` pins 3.47.6.
- ☐ The placeholder app runs on your device.
- ☐ `fvm flutter analyze` finds no issues.
