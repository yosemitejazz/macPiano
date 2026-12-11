# macPiano

A simple piano for your Mac. Play it with your computer keyboard, your mouse or trackpad, or a MIDI keyboard.

## Download

Get the latest version from [Releases](https://github.com/yosemitejazz/macPiano/releases) or [leaf.industries](https://www.leaf.industries).

Open the download and drag macPiano to Applications. If macOS says it can't check macPiano for malware, open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

Requires macOS 15 or later. Runs on Apple silicon and Intel.

## Play

The keys follow Logic Pro's Musical Typing layout:

| Key | Does |
| --- | --- |
| A W S E D F T G Y H U J K O L P ; ' | Notes, from C up to the F an octave above |
| Z / X | Octave down / up |
| C / V | Velocity down / up |
| 1 / 2 | Pitch bend down / up (hold) |
| Space or Tab | Sustain pedal (hold) |
| ⌘. | Reset Input (releases every note) |
| ⌘, | Settings |

- Click and drag across the keys for a glissando. Velocity follows where you click on the key.
- The Sustain switch locks the pedal down.
- MIDI keyboards work too: notes, velocity, pitch wheel, sustain pedal and program change.

## Features

- Apple's General MIDI sounds, or any .sf2 or .dls soundfont, with a searchable instrument list
- Pitch bend range of 1 or 2 semitones
- Transpose up to 12 semitones either way, A4 tuning from 400 to 480 Hz
- Chord display in jazz notation
- Scale mode: 38 scales, the home row plays only the notes of the scale
- Light, dark or follow the system; middle C as C3 or C4; flats or sharps
- Touch Mode on macOS 27 (not yet tested on touch hardware)

## Build

macPiano is a SwiftUI app. The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`.

```sh
Scripts/generate-project.sh   # after changing project.yml or adding files
Scripts/run.sh                # build Release and open the app
```

Tests:

```sh
xcodebuild -project macPiano.xcodeproj -scheme macPiano -destination 'platform=macOS' test
```

## Support

macPiano is free. If you enjoy it, you can support it on [Ko-fi](https://ko-fi.com/yosemitejazz).

Made by Leaf Company.
