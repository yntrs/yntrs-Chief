# yntrs Chief

A macOS menu-bar app whose visible name is exactly **yntrs Chief**. The menu bar itself shows only the icon. Menus, settings, alerts, and panel messages are in English.

## What it does

1. The menu bar shows only one icon. A second copy of the app quits instead of adding another icon. The name **yntrs Chief** stays in the menu, the settings window, and Finder.
2. Click Change, then press the key or mouse button you want. The app saves exactly that press, including a double or triple click if that is what you did. There are no menus for button or click count.
3. When the cursor is in a text field, a long narrow listening panel with a small sound wave appears.
4. Listening continues while you are still speaking. A short breath or a pause in the middle of a sentence does not stop the recording. When speech has finished, the app waits 3 seconds and then sends. Enter sends immediately. Esc cancels and closes. A click outside the panel does not close it and does not cancel listening, transcribing, or the Grok request. If the saved trigger is a mouse button, that click does not stop the recording either. Enter still sends, and Esc still cancels. While the panel is listening or working, Enter and Esc are not delivered to the other app.
5. If nothing was heard, the panel briefly says "No speech was heard." and closes. Copy is not offered.
6. Whisper transcribes locally with `-l el` and translation off. The transcript is not shown or pasted.
7. The request goes to the local `grok` CLI. Grok follows the spoken request and returns only the field text, in the language of the request unless you ask otherwise.
8. The reply is pasted once. The panel says "Text inserted." only after the focused field contains the reply. If the cursor is not in a text field, or the reply did not land, the text stays in the panel with a Copy button and is not dismissed.
9. If Grok fails, nothing is pasted. A spoken request is allowed enough turns to finish with an answer. The CLI error "max turns reached" is never pasted. If that error still happens, the app retries once. If it still fails, the panel says "Grok failed. Nothing was pasted." Copy appears only when there is a real reply. If Grok does not answer within 60 seconds, the panel says "Grok did not answer." Esc stops a stuck call.

Default shortcut: `Control + Option + Space`.

## Requirements

- macOS 14 or later
- [Grok CLI](https://docs.grok.com/build/cli) installed and signed in: `grok login`
- Local Whisper, one of:
  - **whisper.cpp**: `brew install whisper-cpp` and a `.bin` model. If the model is at `~/whisper/ggml-large-v3.bin`, the app finds it.
  - **openai-whisper**: `pip install openai-whisper` and optionally a model name such as `base`

The app looks automatically for:
- `whisper-cli` on PATH and in `/opt/homebrew/bin`, `/usr/local/bin`
- models in `~/whisper` and other common Whisper folders
- `grok` first at `~/.grok/bin/grok` in the real home folder, then PATH and the login shell

Paths in Settings are optional.

The app does not call paid APIs and does not store secrets. It only uses local commands.

## Install without Xcode

Download `YntrsChief.app.zip`, unzip it, and open **yntrs Chief**. If macOS blocks it, right-click and choose Open.

After the first launch:

1. Open **Settings…** from the menu-bar icon.
2. Click Change, then press the trigger key or mouse button.
3. On first launch the app asks whether it should open when the Mac starts. The same choice is in Settings.
4. If the app does not find `grok`, Whisper, or the model, set the paths in Settings.
5. Grant **Microphone** and **Accessibility**. If the app is missing from the Accessibility list, add **yntrs Chief** manually.
6. Click a text field, press the trigger, and speak.

## Build from source

Needs Xcode 15+ or Command Line Tools with Swift 5.9+.

```bash
git clone https://github.com/yntrs/yntrs-Chief.git
cd yntrs-Chief
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open "dist/yntrs Chief.app"
```

Equivalent:

```bash
swift build -c release
make app
```

SwiftPM builds the `YntrsChief` executable. `scripts/build-app.sh` wraps it as `dist/yntrs Chief.app` with display name **yntrs Chief** and `LSUIElement` so it does not appear in the Dock.

## Development

```bash
swift test
swift build
./scripts/build-app.sh debug
```

## Permissions

- **Microphone**: records the request. Audio stays on the Mac and is transcribed locally.
- **Accessibility**: reads the focused field, catches Enter and Esc, hears the mouse button, and inserts only the Grok reply.
