# MANTRA_MACRO — the macro recorder, and AutoHotkey on the Mac

**Records what Marko does and writes it down as a script he can read and edit. Ten slots on the
digit keys, every key his own, a script editor that suggests the next command, and an eye that
finds a button on the screen from a picture of it. Since 30.10.2026 a Swift app,
`/Applications/Macro Recorder (Mantra).app`, opened from its row in the star.**

Marko, 30.10.2026: "please convert the app open on the MacBook Display Recorder to a Swift app". The
Lua under Hammerspoon (macro.lua, script.lua, slots.lua, settings_page.lua, editor_page.lua, find.py)
became one Swift app in `app/`, with the same folder, the same settings.json, the same `.ahk` macros
and the same keys. The page on :8829 is now the app's window; the editor and the language are windows
of their own; the eye is Swift (ScreenCaptureKit and a template match with Accelerate), so it needs no
Python and no OpenCV. The Lua files stay in the repository until Marko has played his own macros with
the Swift app; nothing loads them any more.

## Accessibility first, and the spotlight (v51, 13.12.2026)
Any app is driven through its Accessibility tree by API: `POST 127.0.0.1:8829/ax/<verb>` (apps, windows, tree, find, attr,
act/press, set, focus, type, menu, window, wait, observe, focused, at), `macro ax-*`, Python `tools/macro_ax.py`, and the script
commands AXPress, AXSetValue, AXGetValue, AXMenu, AXType, AXWait, AXWindow. AX first, a click at the element's own frame
centre second, OCR last; the answer names the route. Every guarded run darkens the screens (the spotlight), waits 2 s, keeps a
hole on what is worked on and shows ELAPSED / REMAINING in the lower right. Everything: docs/AX_API.md.
v80: a button in a permission question of macOS may be pressed (logged with its text); password dialogs stay refused.
v81: the old verb `macro ax-press` obeys the same refusals. v82: so do `ax-focus-end`, `AXClick` and `MenuSelect`.

## Visual triggers and concurrent runs (v35)

- Select a macro and press **VISUAL TRIGGER**. The first picker captures the button/image; the second captures the
  search area (Esc watches every display). The trigger can be armed or cleared beside the macro picker.
- A trigger watches without taking the keyboard or mouse. When its picture first appears, the selected macro runs once;
  it arms again only after the picture disappears.
- **RUNNING MACROS** shows every active or queued job with an individual STOP key. Keyboard/mouse jobs are FIFO-queued;
  background scripts can run together.
- API: `GET /runs`, `POST /run {"name":"macro"}`, `POST /run {"name":"label","script":"..."}`, and
  `POST /stop {"id":123}` (or no id for all). Every start receives a stable job id, including queued jobs.

Marko's requests, 4.9.2026 and 5.9.2026: "It records everything I'm doing and repeating.
Control+Option+Command+R records, P plays." · "Option 1 to 0 loads a stored macro, Control 1 to 0
runs it; I assign any macro to any slot with check marks and reorder them in the web interface."
· "A script editor so the user can edit the macros himself. Copy the syntax from AutoHotkey, so the
user also learns AutoHotkey. If statements, loop statements, and all the other features." · "Load
screenshots of the buttons, so the app can click by optical recognition of the patterns on my screen."

## LOGIN for the phone: every password dialog answered (v23, 13.11.2026)

Marko, from Mantra Remote Viewing: *"When there is a pop-up ... to enter my password to allow keychain or anything while
I'm developing apps ... it searches, even the dialog does not need to be in focus ... enter my password and always allow.
The first option is always allow if there is there, if not then just OK."*

- `app/Dialog.swift`, inbox `login-dialog: <password>`, CLI `printf %s "$PW" | macro login-dialog`, STAR_API
  `POST /login-dialog {"password"}` / `starapi.login_dialog(pw)`.
- Every window of every process is searched through Accessibility: a secure text field in a dialog, a sheet or a system
  prompt (SecurityAgent, coreautha, UserNotificationCenter ...), never inside a web page. Brought forward, the password
  set (AXValue) or typed into the clicked field, then the first of ALWAYS ALLOW, ALLOW, OK, UNLOCK, MODIFY SETTINGS,
  INSTALL HELPER ... is pressed (else the default button, else Return). All dialogs on the screen in one call (up to 8);
  one that stays open is reported "STILL OPEN (wrong password?)" and never tried twice. A SecurityAgent window that
  Accessibility cannot read: brought forward, typed, the button found on its picture (Vision) and clicked.
- The password never appears in an answer or a log; the inbox file is 0600 and removed when read.

## Linux (linux/, from 5.11.2026): the same app on the VM

Marko, 5.11.2026: *"translate it to be able to run on this machine ... in the same repository we can have two versions of
the same app: one for Linux and one for macOS, already built. Make a workflow to build it for Linux and then run it
from here."*

- **What it is:** `linux/mantra_macro/`, Python + GTK 3 on X11 (what the VM has; there is no Swift or AppKit there):
  the same script language (`script.py`, the commands a macro uses: mouse, keys, Sleep, windows, Run, variables,
  if/else, Loop, while), the same `~/.mantra_macro` folder, macros, `settings.json` slots and **inbox**, and the same
  `macro` command (`linux/macro`: run, do, record, stop, list, show, version). Recording is X RECORD (`recorder.py`),
  playing is xdotool (`backend.py`).
- **Keys:** Ctrl+Alt+Super+R records, P plays the last, S stops; **Ctrl+Super+1…0** plays a slot (Ctrl+1…0, as on the
  Mac, are Chrome's tab keys on Linux).
- **Not yet on Linux:** RECALIBRATE and the picture commands (ClickImage, WaitImage, ImageSearch), AXClick/MenuSelect,
  CapturePage. A script using them stops with "unknown command" on its line.
- **Build:** `linux/build.sh` runs the tests (`linux/tests`, no screen needed) and writes
  `linux/dist/N-mantra_macro_linux-vN.pyz` (one file, any CPU: the VM is arm64). **GitHub Actions**
  (`.github/workflows/linux.yml`) does the same on every push to `linux/` and publishes release **`linux-vN`**, keeping
  the last two. A push with an unchanged `VERSION` (linux/mantra_macro/__init__.py) fails on purpose.
- **Install / update on the VM:** `sh linux/install.sh` takes the newest `linux-vN` release, puts it in
  `~/.local/share/mantra_macro/` and `~/.local/bin/macro`, and restarts `mantra-macro.service` (a systemd user unit).
- **Star:** it is the first app of the Linux star (STAR_SWIFT/linux), drawn in the VM's status bar.
- **Reloading the Suno controller** (SUNO_SONGS) is a macro: `macro run "Reload suno_controller"`.

## Claude Code drives the Mac through it (v5, 31.10.2026)

Marko: *"Please don't use Hammerspoon anymore. We have application called Macro Recorder. If it cannot do something, you
need to improve it."* Any script dropped as `~/.mantra_macro/inbox/<id>.ahk` runs at once (one at a time, never while
recording) and its answer is written next to it as `<id>.result.json` (`{"ok":…, "message":…, "line":…}`). A file
holding only `run: <name>` plays that stored macro. The command does both and waits:

```
macro run "Resolve - Voice Convert Render"
macro do 'WinActivate "DaVinci Resolve"
Send "{Space}"'
macro do - < script.ahk
```

v6 (31.10.2026) added the two commands those scripts needed most: `MenuSelect` (an app's menu item by its names,
through Accessibility) and `WinGetPos` (a window's position and size, so clicks are relative to the window).

## Released on its own (v7, 31.10.2026)

Marko: *"Macro Recorder should have a website. Let's try to get some donations going ... make a nice installation file.
Then let people use it. It is not part of the Start menu anymore. It is now released as an independent release."*

- **Website:** https://macrorecorder.markobosko.org (`site/public`, deployed by `tools/deploy_site.sh`): what it does,
  the download with its counter (`data-dl-app="macro"`), install steps (Open Anyway: it is signed "Mantra Apps", not
  notarized), the keys, privacy, the donation bowl (Revolut), the visit counter, the Speechify line.
- **Installer:** `tools/make_dmg.sh` → `build/MantraMacroRecorder-<v>.dmg`: the app (Apple Silicon + Intel), a shortcut to
  Applications, "Read me first.txt", the app's icon on the volume.
- **App:** a dots icon in the menu bar (red while recording, orange while playing or while KEYPAD is on, else gray) with open, record, play, the website, quit;
  the version link opens the website. The star's row is gone (STAR_SWIFT rows.json).

## RECALIBRATE: the clicks follow the window (v8, 1.11.2026)

Marko: *"If some actions were recorded for a certain piece of software, recalibrate should take a screenshot of that
software, so that all mouse actions land in the same places, corrected. The screen resolution may have changed, or the
user may have moved the window somewhere else on the screen ... by comparing the current view with the stored view."*

- **The view.** While it records, the window under the pointer is pictured the first time the pointer comes over it
  (before any click changes it). When a named recording stops, every window that was clicked in is stored with the
  macro: `~/.mantra_macro/refs/<macro>/view.json` (app, bundle id, title, frame in points, the screen's size and
  scale) and `w0.png` (the window alone, ScreenCaptureKit, even if covered). Floating windows count (level 0 to 19:
  an app with TOP on sits at 3). VIEW (or `macro view "<name>" ["App"]`) stores it again on demand, from the windows
  under the macro's clicks as they are now; that is how an older macro gets a view.
- **RECALIBRATE** (RECAL beside the macro, `macro recalibrate "<name>"`, or `Recalibrate "<name>"` in a script): the
  window is found again (same bundle id, same title, else its biggest window) and pictured. Each literal x, y inside
  the stored window gets up to sixteen likely places (on each axis kept to the left or right edge, the centre, or
  scaled); each is checked by matching a 48-point patch of the stored picture around the click in the new picture
  (normalised cross-correlation on grey at one pixel per point, so 2× and 1× screens compare; ±8 points around each
  place). The first place seen at 80 % or more wins; else the patch is searched in the whole window (found by
  picture). A plain area grows the patch to 80 and 128 points. Not seen anywhere: a window that only moved still
  moves the point by its offset (exact); a resized one keeps the old point and the report says NOT FOUND. The file is
  rewritten (numbers only, one `; recalibrated …` comment under the first line), the version before goes to
  `trash/<name> <stamp> (before recalibrate).ahk`, the new view is stored, and the report is
  `refs/<name>/report.txt`.
- **AUTO RECALIBRATE** (PLAYBACK, on as it comes, setting `autoRecal`): before a stored macro plays (slot, ▶, PLAY,
  `macro run`) its windows are looked up; one that moved or changed size is recalibrated first (it costs one window
  list when nothing moved).
- **For Claude:** `macro record "<name>"` and `macro stop` record through the inbox (only `stop:` is taken while it
  records), so a macro can be recorded and checked without the keys.

```
$ macro recalibrate "recal test"
window testwin: was 420×328 at 2700, 120 (scale 2.0×), now 560×420 at 2800, 300 (scale 2.0×)
line 4  Click 2765, 192  → 2865, 372  moved by offset (+100, +180), seen 100%
line 6  Click 3055, 200  → 3295, 380  kept to the right edge across, top edge down (+240, +180), seen 100%
line 10  Click 2772, 402  → 2872, 674  kept to the left edge across, bottom edge down (+100, +272), seen 100%
recal test: 5 moved, 0 where they were, 0 not found (kept)
```

## Captures for every session (v13, 3.11.2026)

Marko: *"For any capturing work, screen capturing ... macro recorder, which can grab or press and do many things, and use
it for your work."* *"If some features are missing, you need them. Please code them inside that app."*

    macro capture-window "<app or title part>" [file.png]   the window's own pixels, also on another Space or behind
                                                             other windows; nothing comes to the front, no focus taken
    macro capture-screen <display name part | 1, 2 ..> [file.png]   one whole display
    macro capture-rect "x, y, w, h" [file.png]               a rectangle in global points, at the screen's pixels
    macro capture-page "x,y,w,h"|front [down|up] [file.png]  a whole scrolling page, stitched (v11)

Without a file the picture goes to `~/.mantra_macro/captures/<name>_<date-time>.png`; the answer is the path with the
size. A picture of one flat colour is refused as blank (exit 1), so an empty frame is never taken for a capture. Made with
ScreenCaptureKit (`app/Capture.swift`): every window is listed, also off screen, and the biggest normal window of the
app (or with that title) is shot as a desktop-independent window. Proven on DaVinci Resolve on another Space, where
`screencapture -l` gave a blank white picture.

## The keys, as they come

```
⌃⌥⌘R    record; press again to stop. A red dot with REC sits bottom right while it records.
⌃⌥⌘P    play what is in the player; press again to stop. A green dot with PLAY.
⌃⌥⌘.    stop whatever runs. A recording that is stopped this way is saved.
⌃⌥⌘N    new macro: a box asks the name, then it records until the record key.
⌃⌥⌘M    the settings window, small.
⌥1..⌥0  put the macro in that slot into the player.
⌃1..⌃0  run the macro in that slot, now.
```

Every one of these is changed from the settings page. The two slot chords are sets of modifiers
(⌃ ⌥ ⇧ ⌘, tick the ones you want); they must differ and each must hold at least one. A key already
in use is refused, never bound twice. "Back to the default keys" puts all of this back.

The dots icon in the menu bar turns red while recording and orange while playing (v70).

Note that ⌥ with a digit normally types a symbol (¡ ™ £ …). While the recorder runs, those ten
chords are its; untick it, or move loading to another chord, and they type again.

## A macro is a script

Every macro is `~/.mantra_macro/macros/<name>.ahk`, in the syntax of AutoHotkey v2. A recording is
written down as one the moment it stops:

```
; 5.9. 10.42, recorded 2026-09-05 10:42:07
Click 381, 644
Sleep 900
Send "^c"
Sleep 500
Send "Hello{Enter}"
```

The language is in **[docs/SCRIPT.md](docs/SCRIPT.md)**, served at `/docs` from the page: the mouse,
the keyboard (`^c`, `!{Tab}`, `#v`, `{Ctrl down}`), waiting, pictures (`ClickImage "button.png"`,
`WaitImage`, `ImageSearch`), variables and expressions, `If`, `Loop`, `While`, `For`, `Break`,
`Continue`, functions with `&ref` parameters and `global`, arrays and maps, text and number functions,
`WinActivate`, `Run`, `MsgBox`. Directives from a Windows script (`#Requires`, `#SingleInstance`,
`SendMode`) are read and ignored, so a script written for AutoHotkey runs as it is, with `#` meaning
Command.

A `.json` recording from before the language still lists and plays; it becomes a script when it is
saved from the editor. The raw events of every recording are also kept under `recordings/` by date.

## The script editor

```
http://127.0.0.1:8829/editor?name=<macro>
```

Opened from a macro's **Edit** on the settings page, from the star menu, or by "Write new" on the
page. CodeMirror with a mode for the language; as you type at the start of a line the commands are
suggested, the likely next one first (after a Click comes a Sleep, after a Sleep a Send or a Click,
after a WaitImage a Click); inside `{` the key names; inside the quotes of an image command the
pictures in the folder; elsewhere the functions, the `A_` variables and the names the script has
assigned. A panel on the right lists every command with its shape and one line of what it does; click
to insert. ⌘S saves, ⌘↩ saves and runs, Check parses without running. An error names its line and
lights it; a script that fails while running reports its line in the window too. ⌥⎋ (or Esc in the
menu's Complete) asks for the suggestions at any place.

## The eye

"Snap button" on the settings page starts the system's own cross-hair: drag over a button, and
`~/.mantra_macro/images/<name>.png` is there. In a script, `ClickImage "name.png"` finds it on the
screen and clicks its centre; `WaitImage "name.png", 10` waits for it to appear; `find` beside a
picture on the page looks for it now, moves the mouse there and says the score.

**A search zone, or every screen.** Each picture either searches all screens, or a rectangle you
draw. On the page, "zone" lets you draw the zone with the cross-hair (the same one that snaps a button)
over where the button appears; "all" clears it back to every screen; "Snap & set zone" does the two
steps together, snap then zone. A zone is faster (only
that rectangle is shot) and cannot be fooled by something similar elsewhere. Zones live in
`settings.json` beside the picture's name.

**A spinner while it looks.** A small turning spinner sits bottom middle with "searching for a
pattern" and goes when the search ends. Every status line of the recorder shows there, centred along
the bottom, not in a corner (his request, 6.9.2026). It can turn because the search does not block: each region is
shot and handed to `find.py` as a background task, and the script's coroutine waits for the result
rather than freezing Hammerspoon.

`find.py` does the looking with OpenCV: a fast coarse pass on a downscaled screen, then the one
candidate it likes is verified at full resolution, so speed never costs a wrong click. The picture is
tried at its own size first, then half and double for a different-DPI screen; the best match across
every screen searched wins. The snapshot rectangle is in the screen's own coordinates; the result
comes back in the global points the clicks use.

## The slots

Ten slots, in keyboard order 1 2 3 4 5 6 7 8 9 0. A macro sits in one slot at most. A new macro,
recorded or written, lands in the first free slot by itself. On the page each slot row has ▶ (run
now), ▲ ▼ (swap with the neighbour), × (empty it), and the rows drag to reorder. A slot whose macro
was renamed or removed in the Finder says "not in the folder" rather than pretending.

## The window

One window, resizable, opened from the star's row or the settings key ⌃⌥⌘M (which also closes it).
The first row is MACRO RECORDER  ON  OFF with ✕ at the far right: OFF lets go of every key and quits,
✕ closes only the window and the keys keep working. Top to bottom: the transport with a readout (RECORD,
PLAY, STOP, "Record new", "Write new"), the slots, the macros (click a name to rename it, a digit puts
it in that slot, ▶, LOAD, EDIT, BIN), the pictures (Snap button, Snap & set zone, FIND, ZONE, ALL, BIN),
the keys (CHANGE, then press the chord; the two slot chords as ⌃ ⌥ ⇧ ⌘ toggles), playback (speed,
delay between clicks), the window and the folders, the language. QUIT at the bottom right, the version
at the bottom left (a click opens the latest release). Words are the keys; green is on, grey off,
amber the one in the player.

The page and its server on :8829 are gone with the Lua: nothing listens on the network.

## Files

    app/App.swift          the app: the window, the menu, ON / OFF, the version
    app/Engine.swift       record (an event tap), play (the host the language runs on), the slots and the keys from
                           the keyboard, pictures and zones, the status line and the spinner bottom middle
    app/Script.swift       the language: lexer, parser, interpreter, Send strings, recording to script. Foundation only
    app/Store.swift        the folder, settings.json, the ten slots, the macros on disk
    app/Keys.swift         key names (Hammerspoon's, from the current layout), the global chords (Carbon), catching a chord
    app/Eye.swift          the eye: a picture found on a screen shot, ScreenCaptureKit + Accelerate
    app/Recalibrate.swift  v8: the stored view (refs/), the windows on screen, RECALIBRATE, VIEW, the view while recording
    app/Coords.swift       v8: the literal coordinates of a script read and written back, the likely places (pure)
    app/Window.swift       the window (SwiftUI)
    app/Editor.swift       the script editor and the language window
    icon/make_icon.swift   the icon, drawn, with the version under it
    build.sh               swiftc, the icon, signed "Mantra Apps", installed in /Applications
    docs/SCRIPT.md         the language, shown in the language window (copied into the app)
    tests/run_script_tests.sh  the language against a fake host (58 checks) and RECALIBRATE's coordinates
                           (tests/RecalTests.swift, 15 checks), no app needed
    tests/*.lua            the Lua tests of the Lua version, kept with it
    ~/.mantra_macro/settings.json   speed, clickDelay, keys, slots, zones, window
    ~/.mantra_macro/macros/         the macros, <name>.ahk
    ~/.mantra_macro/images/         the pictures
    ~/.mantra_macro/last.ahk        the plain last recording
    ~/.mantra_macro/recordings/     the raw events of every recording, kept
    ~/.mantra_macro/trash/          whatever the bin removed, and every macro as it was before a recalibration
    ~/.mantra_macro/refs/<name>/    v8: the macro's stored view (view.json, w0.png …, report.txt)

Build and test:

```
sh tests/run_script_tests.sh && sh build.sh
```

The star's row `macro` is `"kind": "app"` (STAR_SWIFT rows.json). A click on it opens the app; OFF in
the window quits it.

## Triggers: a macro on its own key (v14, 3.11.2026)
Marko: "A switcher on our application is just enabling or disabling that macro remotely inside the macro recorder."
A macro can have its own key (F1, or a chord like ctrl+alt+k) that plays it, each one on or off, kept in
settings.json under "triggers". From outside: `macro trigger "<name>" f1 on`, `... off`, or only the name for the
state; the inbox line is `trigger: <name> | <key> | on|off`. A key already used by an action, a slot chord or another
trigger is refused. First user: "F1 Claude dictation" (WinActivate "Claude", Sleep 150, Send "{F2}"), switched from the
Elevate Media Project Monitor.

## Eyes: reading the text on the screen, OCR (v19, 9.11.2026)

Marko, 9.11.2026: *"take this free algorithm from Google ... the SDK to read the text on screen. Build it in a macro. It is
OCR actually. And then it can read what's on the page ... scroll through the list and see my websites, and check if there are
doubles."* Google's free on-device OCR is ML Kit Text Recognition v2, Android and iOS only. On the Mac the same kind of
thing is Apple's **Vision** framework (`VNRecognizeTextRequest`, accurate, en/de, no correction so addresses stay as they
are): built into macOS, no download, offline. `app/Ocr.swift`.

- **Script:** `OcrText(area)`, `FindText(text [, area])`, `ClickText text [, secs [, area]]`, `WaitText text, secs [, area]`
  (docs/SCRIPT.md). **Command line:** `macro ocr [area] [--json]`, `macro find-text`, `macro click-text`, `macro wait-text`.
  Area: `screen`, `screen:N`, `window:<app or title>`, `rect:x,y,w,h`; every box is in global points, so a click lands on it.
- **Screen Recording** is the one permission (already used for pictures).
- **Use case, the list of websites:** `tools/ocr_dedupe.py` normalises addresses read by OCR (http/https, www, trailing slash,
  case) and reports exact duplicates; the macro `partnernet-list` scrolls the PartnerNet website list and feeds it.
  Deleting an extra entry is done only after two reads agree, keeping one, and read back.
- **Phones, planned (not built):** ML Kit Text Recognition v2 in the Android remote app (Mantra Remote), the *bundled* model
  `com.google.mlkit:text-recognition:16.0.1` (offline, Latin script), fed by a MediaProjection frame or an AccessibilityService
  screenshot; the same four commands (`ocr`, `find-text`, `click-text`, `wait-text`) over the remote's existing socket, boxes
  in the phone's pixels. Left as the documented next step: the Pixel 7 emulator (Pixel_7_API_35) can test it, GitHub builds it.

## Saving through native dialogs, and naming downloads (v31, 19.11.2026)

The webpage and the native Save panel are different surfaces. Capture the display with `macro capture-screen 1`, inspect
the returned PNG, and read the dialog with `macro ax-read "<app>"` first or `macro ocr screen` when Accessibility does not
expose it. Use the exact field and button names that are actually shown; after entering the requested filename, read the
panel again before pressing Save. If the panel remains open, capture and inspect it again instead of sending Save repeatedly.

For websites that auto-download a generic name, rename only the exact new file:
`macro file-rename "<source path>" "<new filename>"`. The command only renames a regular file in its current folder,
preserves its extension, refuses to overwrite an existing destination, and verifies the result. It never uses a wildcard.
Register the expected destination with Download Monitor before starting the export, then verify the exact file and mark the
download complete only after it exists and has nonzero size.

## Windows: move and arrange (v20)

WinMove, WinSnap (Rectangle's halves, thirds, quarters, maximize, center, next/previous display), WinMinimize, WinMaximize, WinRestore, WinMoveTop/Bottom and `macro win-list|win-move|win-snap`, through Accessibility only. Ported from Rectangle (MIT): THIRD_PARTY/LICENSE.md. See docs/SCRIPT.md.

## The text blob: "You can use the computer now" (v32, 22.11.2026)
Marko: "the text blob which needs to pop up and if something needs to be said to me while I'm working on computer and you are
working in the background." A session or worker has something short to say; it appears on his screen without taking his focus.

    macro notices [on|off|status|log [N]]      a notification that stands over 3 seconds is closed (v78); log = what they said
    macro blob "<text>" [--seconds N] [--sticky] [--kind info|done|ask] [--id ID]
    macro blob --clear <id|all>
    curl -s -X POST 127.0.0.1:8829/blob -d '{"text":"...","kind":"done","seconds":8,"id":"x"}'     (GET /blobs: what is up, the last 20 events)

- Look: a dark rounded panel (#101114), white text 15 pt, a 5 pt accent stripe on the left (info grey, done green, ask amber), a small
  grey ✕ at the right. Top centre, 12 pt under the menu bar, on the screen where he is working (insertion point, focused element,
  focused window, mouse: the rule of FocusScreen.swift in MANTRA_VOICE_TO_TEXT, copied into Blob.swift with a note). The bottom
  centre belongs to the lock bar and Vox to Txt's ellipse, so the blob never covers them. At most three, newest on top, older leave
  first. Text wraps to three lines, longer text ends with an ellipsis (the full text is in the log). Plain text, no markup.
- Behaviour: never key, never main, never activates the app, every Space and over full-screen apps (status-bar level like the lock
  bar), the mouse passes through except its own ✕ (a sticky blob closes on a click anywhere). Fade in and out, no sound.
- Time: default 6 to 30 s by length (4 s + 0.07 s per character); `--seconds N` as given (1 to 120); `--sticky` stays until clicked.
  The same `--id` replaces a blob in place; `--clear id|all` removes it.
- By itself: the input lock is released (a CLAUDE lock, not his own MACRO run) and no other lock follows within 2 s, and the busy
  stretch lasted 2 s or more: "You can use the computer now" (green, 8 s, id lock-done). A new lock takes it away again.
- Log: ~/.mantra_macro/blob_log.jsonl, one line per event (shown, replaced, closed with how: time over, clicked by Marko, evicted,
  cleared, lock taken again) with time, id, kind and the full text.
- Test without a screen: `MacroRecorder --blob-shot out.png "text" [info|done|ask]` draws one blob off screen (no server, no lock).
- Rules in tests/BlobTests.swift (workflow step): duration, wrap and cut, stack, replace and clear, the done gate, placement on the
  portrait BenQ 1440x2560 + MacBook layout, and the pin that the blob window can never become key or main.
- Not for questions: a question that needs him is asked in the chat (and by voice when the voice is on). A blob needs no answer.

## The input guard as a lease (v34, 25.11.2026)
Marko, 25.11.2026: "I have a system already in place which just shows that you took over and that I can take over. And now it's
not appearing anymore. ... I see you have finished the task and I still cannot use my computer for a long time." The guard
(Lock.swift + Guard.swift, `guard`, MANTRA_MANIFEST modules/input-guard.md) shares the Mac by bursts:

    guard run [--what X] -- <cmd>        one command (or: guarded <cmd>); exit 130 = aborted by Marko, 3 = no guard, 4 = queued too long
    guard begin "<what>" ... guard end   a sequence; never held while thinking
    guard ping | release-all | status | last | log [N]
    POST :8829/lock {owner, pid, text, seconds, idle, place}   /ping {owner}   /unlock {owner}   /release-all   GET /status /last

- Lease: every guarded step (lock again, ping, beat, a macro step) renews it; 4 s without one = his again (place and keys back);
  60 s at most, renewed once while busy, 90 s the watchdog. Every process that asked for it gone = lifted within a quarter second.
  Holders queue first come first served. Talk Mode's Space Mode (beat) keeps its own heartbeat rule.
- The bar: bottom of every screen, 42 pt, screen-saver level (over full-screen apps), never hidden with the app (canHide false),
  checked on screen every second, rebuilt when the displays change: CLAUDE · yours in N s unless it acts · m:ss max · what ·
  TAKE OVER (260x32). TAKE OVER and GIVE THE MAC BACK also answer an Accessibility press.
- His place: the app his hands were last in (hardware keys and clicks, or a remote-control app's; not an agent's posted events),
  its window, field and caret; checked in front before and after the replay. Keys after ⌘⇥ / ⌘` / ⌘Space / ⌃←→ / ⌘H Q W M go
  to the clipboard; ⌘ shortcuts other than A Z X C V ⌫ ⌦ arrows are never replayed. A holder that retakes within 2 minutes
  gets its own app and field front again.
- A Return is never pressed again (v79): the first Return or Enter (any modifier), ⌃J or ⌃M ends the replay. What he typed before it
  comes back in his field; it and everything after go to the clipboard, "(after Return)" in `guard last`
  (nothing but line ends held: his clipboard is left alone). Rules: app/GuardRules.swift.
- Failsafes: Escape held 1 s (TAKE OVER), ⌃⌥⌘Esc (everything released), `guard release-all` (answered off the main thread;
  kills and restarts the app if it does not answer in 2 s), the 90 s watchdog, a stale-lock marker cleared and logged at start.
- Tests: `sh tests/run_guard_tests.sh` (the key rules, fake keys), `python3 tests/test_guard.py` (installed app, he is away, 45 s),
  `python3 tests/test_lease.py all` (a few seconds each, simulated holders, AX presses, keys only into a new TextEdit doc).

## The Dashboard and the run log (v41, 28.11.2026)

Marko, 28.11.2026: "This should not happen again. I need to see when I open the macro ... make a dashboard just in the main menu ...
I need to have a macro dashboard so I can run multiple macros or stop multiple macros." Why: the visual trigger "Auto Keep Button"
(v35) was armed at every login and fired 57 times between 26 and 28.11.2026, each time taking the keyboard lock bar, and nothing showed it.

- **Menu-bar icon > Dashboard (1 watching)**: opens the Dashboard window (plain resizable window, titled once). The menu item always
  says how many things are armed or running ("Dashboard (1 watching, 2 running)", plain "Dashboard" when nothing is), and so does the
  icon's hover card.
- **One row for everything that can act**: every visual trigger (WATCHING / PAUSED / STOPPED), every macro hotkey (ARMED / PAUSED / STOPPED),
  every running, paused or queued job, and the two channels that start macros for a caller (the Inbox folder and the local API). Columns:
  name, kind, state, since, how many times it fired or ran, last time, PLAY PAUSE STOP. Armed-at-login items are there the moment the
  window opens (SINCE is the app's start).
- **STOP** on a trigger switches it off and saves `"on": false` in settings.json (off after a restart and at login); **PLAY** switches it on
  and saves; **PAUSE** holds it until PLAY, for this run of the app only. On a running job STOP is the engine's stop path (the input lock is
  released), PAUSE stops it between script lines and gives Marko his keyboard back, PLAY continues. Tick rows for PLAY / PAUSE / STOP TICKED;
  **STOP ALL** switches every trigger off and stops every job. START MACROS: tick stored macros and PLAY CHECKED (the engine queues the ones
  that need the mouse and keyboard).
- **Run log**: `~/.mantra_macro/run_log.jsonl`, one JSON line per event with `time`, `at`, `event`, `name`, `by`: `trigger_fired` (visual
  trigger: `score`, `match` box, `image`; hotkey), `run_start` (`by`: visual trigger / api / inbox / slot key / hotkey trigger / dashboard /
  window), `click_image` (`score`, `match`, `point`, `clicked`: false when the second search found nothing and no click was posted),
  `run_end` (`result`, `seconds`, `clicks_posted`, `last_click`), `dashboard` (every button pressed). The "fired" and "last" columns are counted from it.
- **API** (127.0.0.1:8829, same server as /status): `GET /dashboard` (the rows), `GET /dashboard/log?limit=N`, `POST /dashboard/play|pause|stop`
  `{"id":"vt:Name"}` or `{"ids":[...]}` (ids: `vt:<macro>` visual trigger, `hk:<macro>` hotkey, `run:<n>` job), `POST /dashboard/stop-all`
  `{"except":["name"],"kinds":["run"]}` (the window's button sends neither), `POST /dashboard/start {"macros":[...]}`,
  `POST /dashboard/open {"focus":false}` (answers the window number; a capture by window id then needs no click), `POST /dashboard/close`.
- What can start a macro by itself, in the code: visual triggers, a macro's own hotkey, the inbox, the API. No schedule, no autorun.


## The script view as a code editor, and CAPTURE in every action dialog (v43, 28.11.2026)

Marko, 28.11.2026: "any command, mouse, and text key should have a capture button ... I can capture any key, enter, escape, whatever, and
I don't need to type ... If I say click and the dialog for finding the click is opening up, you can also click capture, and then next click
is registered. In that way, we are recording step by step ... When I double-click the action, the edit action is opening up ... when I click
on the next action, its edit action is opening up ... I wanted this user interface with all these actions to look like a programming
interface ... I'm missing the line numbers, and also I'm missing the color coding. Also check the whole thing for bugs."

- **One module, `app/InputCapture.swift`, plugged into the insert dialog and the edit dialog (they are the same dialog).** `CaptureButton`
  is the one button; it turns into "Press a key…  (click to cancel)" while it waits. Arming one capture ends another. The key capture is the
  recorder's own `KeyCapture` (Keys.swift): the key never reaches the dialog, so Enter does not confirm and Esc does not close. The mouse
  captures use an event tap in the style of `Engine.startRecording`, but a DEFAULT tap, so the captured click is swallowed (the recorder's
  own record tap only listens, so a recorded click does reach the app under it). Without Accessibility the default tap cannot be made; a
  listen-only tap is used then and the app says the click also reaches the app under it. The window steps out of the way while a mouse capture
  waits; a panel at the top of the screen says what is awaited and has CANCEL; Esc cancels; 60 s end it. The tap, the panel and the hidden
  window are put back whatever ends the capture (a click, Cancel, Esc, the dialog closing, the window closing, the app quitting).
- **What each dialog captures.** Key press and Shortcut: CAPTURE KEY (any key, any ⌘ ⌥ ⌃ ⇧ combination, written as `Enter`, `F5`, `^c`, `^{Enter}`,
  `+{Tab}`). Click, double click, right click: CAPTURE CLICK (position, button, click count: a second click within the system double-click time
  makes 2). Move mouse: CAPTURE START, CAPTURE END, CAPTURE START → END (press, drag, release). Drag: CAPTURE DRAG. Mouse wheel: CAPTURE SCROLL (direction
  and notches, a notch = 30 points as in a recording; coasting after the fingers lift is not counted). Click image, Wait for image, Snap button:
  CAPTURE PICTURE (the system cross-hair, `Engine.snap`) and a menu of the stored pictures. Click text, Wait for text, Find text, OcrText: CAPTURE REGION (drag a
  rectangle, written as `"rect:x,y,w,h"`). Activate window, Wait for window, WinMinimize/Maximize/Restore/MoveTop/MoveBottom, WinSnap, AXClick, MenuSelect,
  WinGetPos: CAPTURE WINDOW (click a window, its app name is filled in); WinMove also takes its place and size. PixelGetColor: CAPTURE POINT + COLOUR. Nothing to capture
  (and so none): Type text, Set clipboard, Wait (milliseconds), Run, Comment. Hotkey fields (Define hotkey…, CHANGE in the settings) already had their own capture (`Engine.captureKey`).
- **Edit mode in the script view.** While the editor is open, ONE click on another line switches the editor to that line (no double click), and so do ↑ and ↓.
  Double click (or Return) opens the editor when it is closed. What was changed in the line you leave is APPLIED to the script in memory (never dropped, never
  asked); Cancel closes the editor and throws the open line's changes away; Save writes the file. A NEW action that was not touched since it was opened is simply not inserted
  when you click another line; one that is half filled (a field empty or not a number) is not applied and the app says so. New actions are inserted after the selected line.
- **The script view looks like a code editor** (`app/ScriptView.swift`): a line-number gutter (right-aligned, dimmed, the number belongs to its row so it stays aligned
  when the list scrolls and when a long line wraps over several lines), monospaced lines, the current line highlighted, an amber bar on the line being edited, indentation by
  block (`{` `}` of Loop, If, While, For and function bodies; display only, the saved text keeps the indentation it had). Colours on the Mantra ground #0B0D10 with sand ink:
  commands amber bold, block words (If Else Loop While For Break Return and or not) blue bold, strings green, pictures and files cyan, numbers salmon, keys inside Send
  (`{Enter}`, `^ ! + #`) pink, A_ variables lavender, brackets and commas dimmed sand, comments and labels grey italic. Keys of the list: ↑ ↓ select, ⌥↑ ⌥↓ move the line,
  Return edit, Delete remove (only while the list has the keyboard, never while a field or a CAPTURE has it). Drag-to-reorder of the old table is gone: ⌥↑ ⌥↓ and the Record and Edit menu move a line.
- **API** (127.0.0.1:8829, UIApi.swift): `POST /ui/open {"focus":false}` (window number back), `/ui/preview {"macro":"name"}` (shows a stored macro without loading it into the player and without touching
  settings.json), `/ui/dialog {"kind":"key|click|move|drag|wheel|text|image|waittext|window"}`, `/ui/select {"line":N}`, `/ui/edit {"line":N}`, `/ui/close-dialog`, `/ui/reset`, `/ui/close`, `GET /ui`.
  A picture of the window without a click: `screencapture -l <window_number> file.png`.
- **Bugs fixed with it**: see LESSONS 9 to 17.

## The top row of keys and AUTO-RUN (v45, 30.11.2026)

Marko, 30.11.2026: "have the whole row of functions available as macros, which means I can define a hotkey, choose the function,
and then it is going to change ... I'm missing actually one switch for macro. It means auto-run ... it's going to be active."

- **A function as an action**: Misc → Top-row key function inserts `FnKey "<function>"`: brightness-down/up, keyboard-light-down/up/max/off
  (the MacBook backlight through CoreBrightness, as G815 Lights), mission-control, launchpad, spotlight (his own chord from System Settings,
  ⌃Space on this Mac), dictation, do-not-disturb, previous, play-pause, next, mute, volume-down/up. `macro fn <function>`, `POST /fn`.
- **A key that does it instead**: a macro made only of FnKey lines, given a key, REPLACES the key (app/FunctionKeys.swift, KeyRemap: one active
  event tap, only while such a key is armed). The KEY picker under the macro bar offers F1 … F12 and the media forms of the top row (with
  "standard F keys" on, Fn+F1 = `brightness-down-key` …); "Press a key…" takes the next key in any form. Exact matches only (ctrl/alt/shift/cmd
  compared, Fn ignored); every other key passes untouched; the down and its up are swallowed together; step functions repeat while held;
  a tap the system disables is enabled again; the tap is made again when an app starts or the screens change, so it stays ahead of
  BetterDisplay and SoundSource. Quit or crash = the keys are the Mac's again (no hidutil, nothing persistent). A plain letter is refused as a key.
- **AUTO-RUN** (switch beside the KEY picker; the tag says how it runs; the macro list shows AUTO-RUN): on = active whenever Macro Recorder runs
  (its key armed at every start; UNLOAD or NONE also switches it off); a macro without a key runs once, 5 s after the start. Off = its key does
  nothing. Off by default; settings.json "autorun" (a list of names). `macro autorun "<name>" on|off`, `macro fn-key <key> <function> [on]`
  (writes the macro), `macro keyremap` / `GET /keyremap` (armed keys, count, last).
- **Conflicts are said**: F1/F2 = Vox to Txt's talk keys (English / Croatian), F1 = Speechify; the media keys are also tapped by BetterDisplay
  (brightness), SoundSource (volume), G815 Lights (Ctrl + volume): the tag line shows ⚠ and the CLI answer says NOTE.
- The example: "Brightness − key (Fn+F1) to Keyboard backlight down" and "Brightness + key (Fn+F2) to Keyboard backlight up", AUTO-RUN off.
