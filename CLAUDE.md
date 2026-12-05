# macPiano - project notes for Claude

Read this first. It holds the full change-log and every standing instruction the owner has given, so no context is lost between sessions.

## What this is
A macOS piano app in Swift (SwiftUI + AVFoundation + CoreMIDI). You play it with the computer keyboard (Logic Pro Musical Typing layout), the mouse, or a MIDI keyboard.
- Owner: Yosemite (GitHub: yosemitejazz). Project folder: ~/Development/macPiano
- Bundle id: com.leafcompany.macPiano. Universal binary (arm64 + x86_64), minimum macOS 15, ad-hoc signed. Version 1.0.0; the build number goes up by 1 on every build (see Build and run).
- Icon: assets/Icon.icon (Icon Composer), compiled by Xcode straight from assets/Icon.icon. Logo: macPiano.svg (in the asset catalog, shown top-left, tinted with the system text color).

## Design principle (most important)
macPiano's identity is a SIMPLE look, unlike its competitors. Do not add visual clutter. Ask the owner before adding ANY visual embellishment.
- Use native SwiftUI controls only (the owner wants the native Liquid Glass sliders, not custom-drawn ones).
- Keep the glassy look: popovers must be transparent, no opaque list backgrounds.
- Rejected so far: gradients and shadows on keys, a Keyboard Shortcuts sheet, grouped/labelled control rows, up/down arrows on the instrument picker, a settings gear and a search icon in the main window, loading spinners or greyed-out controls while an instrument loads.
- The owner wants honest disagreement: say so when something they ask for is wrong or a bad idea.
- Keep replies concise.

## Build and run
Normal way: Scripts/run.sh (quits the running app, deletes the old build, builds Release into build/DerivedData, copies the app to build/macPiano.app, prints version/build, opens it; about 25 s). Add --universal for a universal build. On build failure it stops, keeps the previous build/macPiano.app and opens nothing. build/ is git-ignored.
Xcode project, generated with XcodeGen from project.yml (macPiano.xcodeproj is generated: run Scripts/generate-project.sh after changing project.yml or adding/removing files).
- Release (universal): cd ~/Development/macPiano && xcodebuild -project macPiano.xcodeproj -scheme macPiano -configuration Release -destination 'generic/platform=macOS' build
- Tests: xcodebuild -project macPiano.xcodeproj -scheme macPiano -destination 'platform=macOS' test
- Version: MARKETING_VERSION (1.0.0) stays in Config/Version.xcconfig. The build number is raised by 1 on every build by a post-build script phase (project.yml, 'Bump build number'): the counter is Config/build-number (git-ignored, starts at 12) and the script writes it into the built Info.plist (CFBundleVersion) and re-signs the app ad-hoc.
- Scripts/sync-assets.sh makes the 2x downscaled copies of assets/ that go into the asset catalog. The originals in assets/ stay the source of truth.
Layout:
- project.yml  XcodeGen spec; Config/Version.xcconfig  version numbers; Scripts/  generate-project.sh, sync-assets.sh; Config/build-number  build counter (git-ignored)
- macPiano/App  MacPianoApp.swift (app entry, scenes, menus)
- macPiano/Engine  KeyMap, PianoEngine, BankReader (preset names from .sf2/.dls), Chords (ChordNamer), Scales (Scale list)
- macPiano/Views  ContentView, PianoKeyboard, Controls, InstrumentPicker, ScalePicker, Keys (key colors, KeyShape, KeyView), LogoView, AboutView
- macPiano/Settings  AppSettings (UserDefaults, keys start with s.) and the Settings window
- macPiano/Resources/Assets.xcassets  Logo svg and About images (images end up inside Assets.car, no loose files in Resources)
- macPianoTests  unit tests for ChordNamer, BankReader and Scales
- assets/  originals (Icon.icon, macPiano.svg, about images); _legacy/ (git-ignored) holds the old build.sh, macPiano.swift, .bak files and the old build folder

## Features and behavior
- Keys (physical key codes, so they match Logic on any keyboard language): A W S E D F T G Y H U J K O L P ; ' = C C# D D# E F F# G G# A A# B C C# D D# E F (the apostrophe key is F, the octave above).
- Z / X octave down / up (limit set in Settings). C / V velocity down / up. 1 / 2 pitch bend down / up (hold). Space or Tab sustain pedal (down while held, up on release; it NEVER latches, standing instruction). Command-. = Reset Input (Help menu and Settings). Command-, = Settings.
- Middle C = 60 is shown as C3 (Logic naming); Settings can switch to C4.
- Sounds: AVAudioUnitSampler. Default is Apple GM (/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls). Any .sf2 or .dls can be loaded. Presets are read from the file by BankReader. Recent soundfonts (max 10, set in Settings) are in a combo box.
- Instrument picker: a popover with a search field. Apple GM is grouped by General MIDI family; other soundfonts are one flat searchable list. Return in the search field picks the first match.
- Scales (Round 17; button label changed in Round 26): a scale picker button (shows just the scale name, or the placeholder "Scale" while Off) sits beside the instrument picker. Popover like the instrument one (transparent, search field, Return picks the first match): Off, Major group, Minor group, then a folding Advanced group (DisclosureGroup). Choice saved in s.scale (scale id; empty = Off). Mapping rule (standing instruction): with a scale on, the white-key row A S D F G H J K L ; ' (11 keys, KeyMap.scaleRow) plays scale steps 0...10; step i = intervals[i % n] + 12 * (i / n), added to the same base note as before (Transpose and octave shift still work as the song key). Example minor blues: A=C S=Eb D=F F=F# G=G H=Bb J=C K=Eb L=F ;=F# '=G. The black-key letters (W E T Y U O P) are SILENT while a scale is on. Scale Off = exactly the old chromatic behaviour. Mouse and MIDI stay chromatic. The on-screen keyboard follows the scale (Round 18): with a scale on it shows ONLY white keys, one per scale degree (about 5*n+1 keys for n notes, equal width, no black keys), starting at displayStart (a C = the scale root); the note label (e.g. C3) sits on every root key; the letters A S D F G H J K L ; ' sit on the keys they play (letter i = base note + intervals[i % n] + 12*(i / n)); letters whose note is above the top key have no key. Layout logic is in Scale.keyboardNotes / Scale.letterIndex (Engine/Scales.swift, tested). Z/X shift by one scale octave (n keys). Root keys (the ones with the C octave label) are filled darker gray than the other white keys in scale mode (KeyColors.root: #CCCCCC light, #BDBDBD dark; normal white #FAFAFA / #FEFEFE); the pressed accent fill still sits on top. Scale grouping rule (standing instruction): Major group = scales with a major third (4), Minor group = scales with a minor third (3), everything else is Advanced; groups are ordered by brightness, then pentatonic, then blues. Scale Off keyboard is unchanged. MIDI stays chromatic (a note not on a scale key lights nothing). The note is stored per held key at press time, so release is correct if the scale or octave changes while held. Scale data is in Engine/Scales.swift.
- Pitch bend: native slider that springs back (release is about 3x faster than bending). Range +/-1 or +/-2 semitones, set in Settings, sent as MIDI RPN 0 (measured: 466.2 Hz at +1, 494.3 Hz at +2 for A4).
- Mouse: one drag gesture over the whole keyboard so you can slide across keys. Velocity follows where you click on the key (front = loud, up to the velocity slider value); can be turned off in Settings.
- MIDI input via CoreMIDI: note on/off, velocity, pitch wheel, sustain (CC64), other CCs passed through, program change. Per-device on/off, channel filter, ignore program change in Settings.
- Chord display (top right of the controls row): jazz chord notation (maj7 as a triangle or as maj7, half-diminished, diminished, alterations such as 7b9, 7alt, slash chords). Reads the sounding notes including transpose. Can be hidden in Settings.
- Settings tabs: Audio and MIDI (output device, MIDI inputs, channel, program change, soundfont history), Keyboard (default velocity, velocity step, bend range and speed, sustain key, octave limit, mouse velocity, Reset Input), Tuning (transpose +/-12, A4 reference 400-480 Hz), Appearance (Follow system / Light / Dark, key letters, chord display, major 7 symbol, middle C name).
- Keys on screen: white keys are slightly dimmed (not pure white), flat colors. Gray outline on white keys only; a pressed key is filled with the accent color over the outline. White keys are rounded at the bottom only (the first and last visible key also round their outer top corner). Black keys are rounded at the bottom only. Key letters use the system font (size 13, semibold SF, not rounded; see Round 16), same size as the C octave label.
- Error messages appear in a banner above the keyboard (Dismiss, and Choose Another... for failed loads). VoiceOver labels exist on all controls and keys (not yet tested with VoiceOver).

## Change-log (oldest first)
1. First version (called KeyboardPiano): Logic keyboard layout, octave change, pitch bend, sustain, soundfonts, MIDI input, universal build.
2. Renamed macPiano, moved to ~/Development/macPiano, icon from Icon.icon. Real preset names read from soundfonts. Bend range +/-1 / +/-2. Drag across keys with the mouse. Fixed bend slider lag (bend value isolated in its own object).
3. Native sliders back. Recent soundfonts combo box. Logo at top-left. Keys read through hardware polling (CGEventSource.keyState) so notes are not lost or stuck while a mouse button is held down. Settings window (four groups). Output device, A4 reference, transpose, MIDI device toggles.
4. Chord display. Bend range moved next to the slider, then into Settings. Faster bend release. Velocity and volume moved into their own object (smooth sliders). Key handling pauses while a menu is open.
5. New key apostrophe = F. Panic renamed Reset Input (Settings + Help menu, Command-.). Appearance setting (system / light / dark).
6. Design review fixes: notes only play when the piano window is focused (Settings is keyboard-usable), VoiceOver labels, error banner, dimmed white keys, flat controls row with flexible slider widths, searchable instrument popover grouped by GM family, mouse velocity by click position, note state moved out of the engine so playing notes does not redraw menus (fixed the picker jumping to the last item).
7. Reverts after owner feedback: removed key gradients and shadows, the Keyboard Shortcuts sheet, grouped controls, instrument arrows; popover made transparent; debug log turned off (the stuck-key bug was confirmed fixed).
8. Removed the settings gear and the search icon in the main window; removed the loading spinner and the greyed-out controls while an instrument loads; key outline on white keys only and hidden when pressed; per-corner rounding for white and black keys; moved key drawing to Keys.swift; created this file.

## How Claude works on this Mac (lessons learned)
- Claude edits the project on the owner's Mac through the osascript tool (AppleScript). It cannot send keystrokes, click, or take screenshots (no Accessibility permission), so UI changes cannot be seen by Claude. Say so honestly and ask the owner to check by eye. Audio and logic can be tested offline (render with AVAudioEngine manual rendering and measure the pitch with a Goertzel filter; the chord namer has a test table).
- Tool calls time out after roughly 30 seconds: start builds in the background (nohup xcodebuild with a log and a done-file) and poll with calls that wait 20 seconds or less.
- Editing method: write a small Python patch script that replaces exact, unique strings and aborts without writing if a string is not found exactly once. To avoid AppleScript quoting problems, source text is written with the caret character in place of double quotes and with no backslashes at all, then converted with tr before use.
- If the Mac tool stops answering for minutes, ask the owner to check the Claude Desktop app for a pending approval prompt.
- Keep CLAUDE.md up to date: add a change-log line for every round of changes and record every new owner instruction.

## Known gaps
- Key and layout changes have not been seen rendered by Claude; VoiceOver is untested; multi-bank soundfonts use a best-guess bank mapping (a fallback and a status message cover failures); only the apostrophe-key and Logic layout are mapped (no mod wheel keys 3-8 yet). No known build warnings.


## Round 9 change-log
- Chord namer: added sus(b2) type (C Db G = Csus(b2)); an 11th with no 5th is penalised so D F G B reads G7/D, not Dm6add11. Checked against scales-chords.com (built-in browser, GET form /findnotes_en.php).
- Keys: white #FAFAFA / outline #E5E5E5 (light), white #FEFEFE / outline #E5E5E5 (dark, changed from #A9A9A9); outline is drawn inside the key (clipped stroke) so neighbours never lose half their outline; black keys unchanged.
- Controls row: sliders, buttons and octave control share a fixed 24 pt height, row is center-aligned (not verified by eye).
- Bundle ID is now com.leafcompany.macPiano (old settings copied once from com.yosemite.macpiano); minimum macOS is 15 (swiftc targets, actool, LSMinimumSystemVersion).
- Assets moved to assets/ (Icon.icon, macPiano.svg). build.sh embeds the SVG into build/LogoData.swift, so no .svg ships in Resources (only Assets.car and Icon.icns remain, needed for the app icon).
- Single window: Window scene plus NSWindow.allowsAutomaticWindowTabbing = false (no Show Tab Bar).

## Round 10 change-log
- About window rebuilt from the Figma design (AboutView.swift): macPiano banner, Leaf Company banner, version line read from Info.plist, Made using Claude Sonnet 5.5, Ko-fi badge, copyright, heart (#59614B light / #2D3126 dark) and GitHub link (https://github.com/yosemitejazz/macPiano). Light/dark image variants from assets/about; build.sh downsizes them with sips and embeds them in build/AboutData.swift (nothing extra in Resources). Opened from the app menu via a Window scene (id about); only the close button is enabled.
- The Ko-fi badge is not clickable yet: set koFiURL in AboutView.swift once the owner gives the Ko-fi link.
- Round 10b: About banners and Ko-fi badge are links (macPiano banner: https://www.leaf.industries/macPiano, Leaf banner: https://www.leaf.industries, Ko-fi: https://ko-fi.com/yosemitejazz). Version set to 1.0.0 (10) in build.sh. About window is fixed size (not resizable); copyright line font 11 so it no longer truncates. The Ko-fi badge did not show in the first build (cause not confirmed; image decodes fine) so all three images now use one LinkedImage view.
- Round 11: build.sh adds 1 to the build number on every build (counter in .build-number; this build is 1.0.0 (11)). White key outline is now 1 pt clipped inside each key so the shared edge between two keys is 1 pt, not 2 (trade-off: a pressed key hides its own half, the neighbour keeps its half). About heart in dark mode is #A4AC96 (light stays #59614B).
- Round 12: About links (banners, Ko-fi, GitHub) ignore clicks while the About window is not the active window (controlActiveState).

## Round 13 change-log
- Migrated from build.sh/swiftc to an Xcode project (XcodeGen, project.yml). macPiano.swift split into files by role (App, Engine, Views, Settings). Images moved from embedded base64/generated Swift to an asset catalog (Assets.xcassets). Added unit tests for ChordNamer and BankReader (9 tests). Legacy files (build.sh, old macPiano.swift, .bak files, old build/) moved to _legacy/ (git-ignored). Git repo initialised (branch main, no remote). No behaviour or UI changes.
- Earlier change-log entries that mention build.sh, build/LogoData.swift or build/AboutData.swift describe the old build; the asset catalog replaces them.
- Known build warnings (added to Known gaps): onChange(of:perform:) is deprecated at InstrumentPicker.swift:135; non-constant range warnings at PianoKeyboard.swift:42 and 48.

## Round 14 change-log
- Automatic build bump restored: build number +1 on every build (counter in Config/build-number, git-ignored; written into the built Info.plist by a build phase; Scripts/bump-build.sh removed). onChange(of:) in InstrumentPicker moved to the two-parameter form (deprecation warning gone).

## Round 15 change-log
- Key letters use the regular system font (same as the C octave label), no longer bold rounded; non-constant ForEach range warnings fixed with indices; no warnings left.

## Round 16 change-log
- Key letters are now semibold SF (.system(size: 13, weight: .semibold)). Added Scripts/run.sh (quit, delete old build, build Release into build/DerivedData, ditto to build/macPiano.app, print version, open; --universal option; stops without opening a stale app on failure). Builds in about 23 s. Unit tests pass (9).

## Round 17 change-log
- Scales feature (see Features): Engine/Scales.swift (38 scales: 8 Major, 5 Minor, 25 Advanced), KeyMap.scaleRow/blackKeys/offset(for:scale:), PianoEngine.scale, AppSettings.scaleID (s.scale), Views/ScalePicker.swift in the header row, macPianoTests/ScalesTests.swift (9 tests; 18 tests total, all pass).

## Round 18 change-log
- On-screen keyboard follows the scale: scale mode hides black keys and shows one key per scale degree (see Features). PianoKeyboard.swift builds the key list from Scale.keyboardNotes; KeyMap.scaleLabels; 5 new tests in ScalesTests (23 total, all pass). Mouse drag, glissando, velocity by y, highlighting and chord display work on the scale keys unchanged.

## Round 19 change-log
- Scales regrouped by the third: Dorian, Phrygian, Locrian moved to Minor (Minor now: Dorian, Melodic, Natural, Harmonic, Phrygian, Locrian, Minor Pentatonic, Minor Blues); Major: Lydian, Ionian, Mixolydian, Major Pentatonic, Major Blues. Others (Harmonic Major, bebop, etc.) stay Advanced. Root keys on the scale keyboard are gray (see Features). New test testGroupsFollowTheThird (24 tests, all pass).

## Round 20 change-log
- Scales reordered and renamed (picker order = array order in Engine/Scales.swift). Major: Major (Ionian), Mixolydian, Lydian, Major Pentatonic, Major Blues. Minor: Minor (Aeolian), Dorian, Phrygian, Locrian, Melodic Minor, Harmonic Minor, Minor Pentatonic, Minor Blues. Advanced unchanged.
- Standing instruction (owner's ordering preference): Major group goes Ionian, Mixolydian, Lydian; Minor group goes Aeolian, Dorian, Phrygian, Locrian, then Melodic, Harmonic, Pentatonic, Blues. Never call Aeolian "Natural Minor" in the UI.
- Scale ids are saved in s.scale, so a renamed scale keeps its old id: Scale.init takes an optional id (Minor (Aeolian) keeps natural-minor-aeolian). Scale.aliases adds search terms (Scale.matches, used by ScalePicker): "natural" still finds Minor (Aeolian). New test testPickerOrderAndSearch (25 tests, all pass).

## Round 21 change-log
- Unmapped keys are silently ignored (standing instruction): the local key monitor in PianoEngine (startKeyboardCapture, swallowsUnmapped) returns nil for plain unmapped keyDown events while the piano window is key, so they never reach the responder chain / NSBeep. Left alone: Command/Control/Option combos (menu shortcuts), any key while a text field/text view is first responder, Space, Tab and the arrow keys (focus, buttons, focused sliders), and everything while a popover/menu is open or another window (Settings, About) is key (keysSuspended). Notes/sustain still come from polling plus the monitor as before. The beep itself cannot be tested offline; verified by code path only.
- Scale picker now sits immediately left of the Soundfont box in the header row (standing instruction); order: logo, Scale, Soundfont, Load..., Instrument.
- Black keys are #121212 in light and dark (KeyColors.black, standing instruction). Pressed state and white label logic unchanged.

## Round 22 change-log
- Pedal lock switch (Views/PedalSwitch.swift) replaces the Sustain toggle button. Caption 'Pedal (Space)'; a 104x24 pt rounded track (dark #2A2A2C, light #E3E3E5) holds a 'Sustain' pill (dark #3A3A3C, light #FAFAFA, white/primary text) and a padlock (SF Symbol, secondary color). Design frames (owner's Figma, dark): unlocked = pill at the LEFT, closed padlock (lock.fill) at the RIGHT; locked = pill at the RIGHT, open padlock (lock.open.fill) at the LEFT. The padlock shows what moving the pill there does. Standing instruction: this is a custom switch; drag the pill (follows the mouse, snaps to the nearest end on release) or click the padlock/track to toggle the lock; press and hold the pill without dragging = momentary pedal. Pill gets a subtle accent tint while the pedal is physically down (Space, mouse or CC64). Spring animation (response 0.3, damping 0.8). Flat, no shadows or gradients. Always starts unlocked (not saved).
- Pedal logic: PedalState (lock, space, mouse, midi); pedal is down if ANY is down; PianoEngine.pedal sends CC64 on change. Unlocking while Space is held keeps it down. Reset Input (panic) releases all sources and unlocks; switching to another app releases the physical sources but keeps the lock (panic(keepLock:)).
- Removed the 'latch sustain' setting and code (old UserDefaults key s.sustainLatch is ignored). 'Sustain key' (Space/Tab/both) stays.
- VoiceOver: track = 'Pedal lock' (value locked/unlocked, action Toggle lock); pill = 'Sustain pedal'. Tests: macPianoTests/PedalStateTests.swift. Checked by screenshot in dark mode (unlocked, locked, padlock click); light mode and mid-drag not seen.

## Round 23 change-log
- Pedal switch reshaped from the owner's Figma mockup (measured at 2x: track 202x56 px, button 142x48 px, radii ~16/12 px, inset 2 pt, lock slot 28 pt): track 100x28 pt with corner radius 8, inner Sustain button 70x24 pt with radius 6 (concentric, continuous corners), 2 pt inset, lock slot 28 pt wide, 'Sustain' text 13.5 pt. NOT a capsule.
- Standing instructions: (1) the switch uses small corner radii, never a pill. (2) LOCKED = the Sustain button is filled with the FULL opaque system accent color (Color.accentColor) with white text; unlocked = neutral gray button. Space/mouse-hold feedback uses the same full accent fill. (3) While the pedal is LOCKED the Space/Tab sustain key is disabled: pressed silently, does nothing (no beep), and mouse-hold on the button does nothing too; CC64 from a MIDI keyboard still works. Locking clears any held Space/mouse source (PedalState.setLocked/setSpace/setMouse; PianoEngine uses them). Tests: PedalStateTests (33 tests total, all pass).
- Light and dark mode checked by screenshot (locked and unlocked). The track is now 28 pt, 4 pt taller than the 24 pt controls beside it (the mockup says so; row stays centre-aligned).

## Round 24 change-log
- Pedal switch: both padlocks (lock.fill right, lock.open.fill left) stay loaded in fixed slots with no opacity change or transition; only the Sustain pill moves over them (pill drawn on top covers one and reveals the other).

## Round 25 change-log
- Controls row order is now: octave, pedal switch (with 'Pedal (Space)' caption), velocity, volume, pitch bend, chord display (standing instruction). Row fits at the minimum window width (1040 pt at the time, since raised to 1120 pt in Round 27), checked by screenshot.
- The 'MIDI: ...' status text under the keyboard is not rendered at all (no space reserved) when no MIDI input is active (standing instruction). With devices connected it shows as before; it follows PianoEngine.midiSources, which refreshes on hotplug (setup-changed/added/removed notifications). Hotplug itself not tested with real hardware. Tests pass (33).

## Round 26 change-log
- Scale picker button shows only the scale name (no 'Scale: ' prefix). While Off the button shows the placeholder 'Scale'; the first item in the popover is 'OFF' (standing instruction). Search: 'of' / 'off' finds OFF (Return picks it); scale names and aliases still match as before.
- (Replaced by an arrow stepper in Round 27) Key / Transpose picker (Views/KeyPicker.swift, now deleted), immediately right of the Scale box. Header order (standing instruction): logo, Scale, Key/Transpose, Soundfont, Load..., Instrument. Widths: Scale 150, Key 70 (fits at the 1040 pt minimum, checked by screenshot). It edits settings.transpose (same s.transpose key, -12...12, transposes everything). Scale OFF = Transpose: button 'Transpose' at 0, else '+3' / '-2'; list +12 ... 0 ... -12. Scale ON = Key: button 'Key' at 0, else the key name (+3 -> E♭); list = the 12 key names, C first. Picking a key stores the equivalent transpose closest to the current value (NoteNames.transpose(forKey:current:); +3 then G = +7, -5 then G stays -5; tie goes up), so the octave range is kept. Value survives switching scale on/off. Root keys on the scale keyboard are labelled with the sounding root (E♭3 at +3; PianoEngine.soundingName). Chromatic keyboard labels are unchanged.
- Settings > Tuning: the Transpose stepper is gone; 'Accidentals' (Flats default / Sharps, s.accidentals 0/1) added. It drives key names, root labels and the chord display's root and slash-bass names (ChordNamer.name(notes:major7Style:sharps:), default flats). New Engine/NoteNames.swift; PianoEngine.noteName takes sharps and no longer crashes below note 0. 38 tests pass (AccidentalsTests added).

## Round 27 change-log
- Logo never shrinks (standing instruction): LogoView has a fixed 26 pt height and a fixed width from the image aspect (fixedSize, layoutPriority 1). If the header gets tight, raise the main window's minimum width instead. Minimum width is now 1120 pt (ContentView): measured needed width 1074 pt (Layout probe, sizeThatFits(.zero)) plus about 46 pt slack. Checked by screenshot at 1120 pt (nothing clipped or compressed) and at 1680 pt. Re-measure and raise it whenever a header or controls-row item gets wider.
- Key / Transpose is an arrow stepper like the octave control (standing instruction; Views/KeyStepper.swift replaces KeyPicker.swift): caption above ('Transpose' with the scale Off, 'Key' with a scale on), '-' button, value, '+' button (the same '-' / '+' glyphs and native buttons as the octave control), 24 pt high, header order unchanged (Scale, stepper, Soundfont...). Down/up = one semitone, clamped silently to -12...12 (the octave control also just clamps, no repeat on hold). Value: scale Off the signed semitone count ('0', '+3', '-2'); scale On the key name per the flats/sharps setting ('C', 'E♭'). Same stored value s.transpose, root-key labels unchanged. The button row (not the caption) is aligned with the other header controls (alignment guide). The stepper is fixedSize so its buttons never squash. VoiceOver: 'Key down' / 'Key up' (value 'E flat' via NoteNames.spoken) or 'Transpose down' / 'Transpose up'. NoteNames.transpose(forKey:current:) is kept and tested but no longer used by the UI. 38 tests pass.

## Round 28 change-log
- Key / Transpose stepper (Views/KeyStepper.swift) reworked after owner feedback. Standing instruction: it uses SF Symbols chevron.down (-1 semitone, left) and chevron.up (+1 semitone, right) instead of -/+, and has NO caption above; the caption is inside the control as a placeholder. The middle text is 'Transpose' (scale Off) or 'Key' (scale on) while the value is the default (transpose 0), shown in secondary color like the Scale button's 'Scale'; otherwise the value ('+3', '-2', or the key name 'E♭'). Note: key mode at +/-12 shows 'C' (not the placeholder), since only 0 is the default. Text logic is NoteNames.stepperText (tested, KeyStepperTextTests). The middle is a fixed 72 pt wide so nothing jumps. The control is 24 pt high like the other header items, so the old alignment guide is gone and it centres with Scale/Soundfont/Load. The octave control is unchanged (-/+ with caption).
- VoiceOver: middle text label 'Transpose' / 'Key', value the semitone count ('3 semitones' style: '+3 semitones') or the spoken key ('E flat'); buttons 'Down one semitone' / 'Up one semitone'.
- Minimum window width raised from 1120 to 1230 pt (ContentView): measured by resizing the real window (System Events size, button widths via Accessibility): the Load... button starts to squash below about 1185 pt, so 1230 leaves about 45 pt slack. Checked by screenshot at 1230 pt: scale Off at 0 and +3, scale on at C and E♭, nothing clipped, logo full size. The 1074 pt figure in Round 27 is out of date.
- Tests: 40 pass (KeyStepperTextTests added). Build 61.

## Round 29 change-log
- Key / Transpose stepper (Views/KeyStepper.swift): the two chevron buttons are now exactly 24 x 24 pt squares (measured via Accessibility: before they were 38 x 16 pt), same native bordered style and height as Scale / Soundfont / Load... (all 24 pt, same top edge). Glyphs are 11 pt (were 13), same weight. Middle text frame is 72 x 24 pt. How: a native bordered button adds 24 pt of width and 8 pt of height around its label (measured), so the label is a zero-width, 16 pt high clear view with the glyph as an overlay; the bezel comes out 24 x 24. If the bezel padding ever changes with a macOS update, re-measure.
- Minimum window width lowered from 1230 to 1200 pt (ContentView). Measured by resizing the real window with a temporary minimum of 1000: everything is at full size down to about 1190 pt (Scale button 174 pt); Scale starts to compress below that (173 at 1180, 160 at 1140), Load... squashes below about 1145 pt (59 pt at 1140, 65 normal); the logo stays 150 x 26 at every width. 1200 keeps Scale uncompressed with about 55 pt before Load squashes. Re-measure whenever a header item gets wider.

## Round 30 change-log
- Standing instructions: (1) stepper button glyphs must be OPTICALLY centered, measured by ink bounding box (not by layout frame): SF Symbols and text glyphs have asymmetric boxes. (2) The octave control's '-' and '+' buttons are 24x24 pt squares, same native bordered style and technique as the Key stepper (shared helper squareButtonLabel in Views/KeyStepper.swift: zero-width 16 pt label, glyph as overlay with a per-glyph .offset(x:y:)). Octave text in the middle keeps minWidth 80; behavior, VoiceOver labels and Z/X shortcuts unchanged.
- Measured (screencapture -l of the window at 2x, flood-fill bezel, sub-pixel 50% ink edges; ink-bbox center minus bezel center, pt, + = right/down). Before: chevron.down dx +0.19 dy +0.38; chevron.up dx +0.15 dy +0.38 (ink sat low); octave '-' dx -0.16 dy +1.19; '+' dx -0.19 dy +1.15 (text glyphs sit low). Offsets applied: chevrons (0, -0.4), '-' (+0.15, -1.2), '+' (+0.2, -1.15). After (dark): down +0.19/-0.12, up +0.15/-0.12, '-' +0.09/+0.19, '+' +0.06/+0.15; after (light): down +0.16/-0.09, up +0.12/-0.09, '-' +0.08/+0.23, '+' +0.08/+0.23. All within 0.25 pt. Note: offsets render snapped to whole device pixels (0.5 pt at 2x), so a fractional offset moves the glyph in 0.5 pt steps; re-measure after changing any offset, glyph size or macOS version.
- Row heights: every header item and octave/pedal control is 24 pt (checked via Accessibility). Minimum window width re-measured by resizing with a temporary minimum of 1000: Scale 174 pt down to 1190, then compresses (173 at 1180, 160 at 1140); Load... 65 pt down to 1150, 59 at 1140, 42 at 1130; logo fixed. The octave change does not affect the header, so the minimum stays 1200 pt.

## Round 31 change-log
- Standing instruction: the MINIMUM window size equals the owner's mockup (_legacy/refs/window-mockup.png, measured at 2x by alpha edge: window 2400 x 774 px = 1200 x 387 pt including the 32 pt title bar, so content 1200 x 355 pt). Set in ContentView: .frame(minWidth: 1200, minHeight: 355); padding is now 18 left/right, 14 top, 18 bottom (the mockup's logo row sits 14 pt under the title bar); layout at the minimum: header 26, gap 14, controls row 61 (chord box), gap 14, keyboard 208. Checked: real window clamps to exactly 1200 x 387 pt, and the keys top (322 px), keys bottom and chord box top match the mockup within 2 px. The keyboard is no longer a fixed 210 pt: .frame(minHeight: 208, idealHeight: 210, maxHeight: .infinity), so it grows with the window height. Before this the minimum was 1200 x 502 pt (470 content + 32 title bar) with a fixed 210 pt keyboard, i.e. the old minimum was TALLER than the mockup; the default size is now the minimum (1200 x ~389) unless a saved window frame exists. With a MIDI device connected the footer line adds about 27 pt to the minimum height.
- Down chevron of the Key / Transpose stepper moved 2 pt lower (dy -0.4 -> +1.6); owner override of the Round 30 optical centering for this glyph (the up chevron is unchanged at -0.4). Do not re-center it automatically.
- Tests: 40 pass.

## Round 32 change-log
- Logo lowered 4 pt (owner's request, tried to look balanced; may be revised): LogoView has .offset(y: 4), render-only, so its size, the header row height and the window minimum size are unchanged and no other item moves. Not clipped (checked by screenshot). Tests pass (40).

## Round 33 change-log
- Standing instruction: the keyboard height is FIXED at 210 pt (supersedes the flexible 208...infinity keyboard of Round 31). Extra window height is empty space with the content block centered, never stretched. Horizontal resizing is unchanged (keyboard and controls scale in width).
- How: ContentView wraps the VStack in `CenteredBlock` (custom Layout, same file). The block keeps its natural height; at the minimum height it sits 14 pt below the top and 18 pt above the bottom; in a taller window the extra height goes first 0...4 pt to the top (14 -> 18, so the margins become equal), then is split in half (equal space above and below, same window background). The minimum window height now follows the content: 14 + 26 + 14 + 61 + 14 + 210 + 18 = 357 pt content = 389 pt with the 32 pt title bar (was 387 with the 208 pt keyboard). A status banner or the MIDI footer raise the minimum automatically. The explicit minHeight is gone; minWidth stays 1200. Default window size = the minimum, 1200 x 389 pt (looks right, unchanged).
- Checked by screenshot at the minimum (1200 x 389; a request for 300 pt high clamps to 389) and at 1200 x 760: header, controls and keyboard keep their size, empty space above (~202 pt) and below (~202 pt) equal. MIDI footer case not seen on screen (no device connected); it is covered by construction (the layout uses the content's natural height). 40 tests pass.

## Round 34 change-log
- Upper header row (Scale, Key stepper, Soundfont, Load..., Instrument; not the logo) is rendered 1 pt lower via per-item .offset(y: 1) (render-only, layout and minimum size unchanged, still 1200 x 389 pt). Logo offset 4 -> 3 pt (raised 1 pt). Chord box caption 'CHORD' -> 'Chord' (same font/size/color; VoiceOver label was already 'Chord'). Checked by screenshot; 40 tests pass; build 83.

## Round 35 change-log
- Down chevron of the Key / Transpose stepper raised 1 pt: dy +1.6 -> +0.6 (owner request; up chevron unchanged at -0.4). Checked by screenshot; 40 tests pass; build 85.

## Round 36 change-log
- Standing instructions: (1) the upper header row (Scale, Key stepper, Soundfont, Load..., Instrument) renders 0.5 pt lower than its layout position (.offset(y: 0.5); was 1 pt; 0.5 pt = 1 device pixel at 2x), chevron glyph offsets unchanged (they inherit the row offset). (2) The macPiano logo is as high as the row's buttons (24 pt, was 26) and vertically aligned with them: same .offset(y: 0.5) as the row, old +3 pt logo offset removed; width follows the aspect ratio (about 138 pt, was 150), still never shrinks. The header HStack has .frame(height: 26) so the row height and the window minimum height stay 357 pt content / 389 pt window. (3) The main window's title text 'macPiano' is hidden (.toolbar(removing: .title) in ContentView; traffic lights stay, title bar height unchanged, the window keeps its title for the Window menu / accessibility). Settings and About windows are unchanged.
- Measured (screencapture -l at 2x, ink/bezel bounding boxes): logo ink 36..313 x 95..142 px = 24 pt high; buttons 95..142 px = 24 pt; both centred at y = 119.0 px. Row top moved 96 -> 95 px (one device pixel). Window minimum size still 1200 x 389 (a request for 300 pt high clamps to 389). Minimum width re-measured with a temporary minimum of 1000: Scale 171 pt wide down to 1180 pt, 170.5 at 1170, 167.5 at 1160, then compresses; Load... 62 pt down to 1140, 57.5 at 1130, 48 at 1120. So the shorter logo would allow about 1190 pt (was 1200), but the minimum stays 1200 (standing mockup rule, Round 31). Tests: 40 pass.
