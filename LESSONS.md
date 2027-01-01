# LESSONS — the macro recorder

1. **Carry the modifiers on each event, do not record flagsChanged.** A shift-click is a mouse
   event with `shift` in its mods; a ⌘C is a key event with `cmd`. Recording the modifier keys
   themselves would also record the ⌃⌥⌘ he pressed to stop, and play it back.

2. **The hotkey is seen by the eventtap.** The tap sits ahead of the hotkey, so the R that starts
   the recording arrives inside the recording. Any record, play or stop chord, or its key within
   the first second, is dropped, and any trailing one is cut off at the end. Now that the keys are
   his to change, this check reads the settings, never a constant.

3. **Rhythm must not break order.** Putting every click a fixed delay after the last one and leaving
   the events between them where they were would let a key land after the click it preceded. So the
   span between two clicks is scaled as a whole: the inner events keep their proportions and the
   order is exactly the recorded order. `M.schedule` is pure and tested for this.

4. **Skip autorepeat on record.** A held key repeats by itself when the keyDown is posted; recording
   every repeat and posting them all doubles the letters.

5. **The status is a badge, bottom right, not an alert.** His rule from the keyboard: never mid
   screen, never a fright. One canvas, made once, moved to the screen the pointer is on. A badge
   that cannot be drawn (no screen, a test stub) is caught, so a word can never break the action
   that spoke it.

6. **The slots are a pure file.** `slots.lua` knows nothing of Hammerspoon: assign, clear, move,
   swap, rename, remove, auto-place, normalise. Every rule about the ten slots (one macro in one
   slot, a move shifts the rows between, a hand-edited file with a name twice keeps the first) is
   a line in `tests/test_slots.lua` and runs in plain lua5.4 in a blink.

7. **One chord, one thing.** A key is refused rather than bound twice, and the two slot chords must
   differ: `hs.hotkey.bind` will happily bind ⌃3 twice and only one of them fires. `usedBy` is asked
   before any key is set, including the ten digits under a new modifier set.

8. **Rebind by letting go first.** `bindKeys` always deletes every handle it made before binding
   from the settings. A changed key otherwise leaves its old chord alive.

9. **The page keeps no state.** The macros come from the folder each poll (event counts cached by
   mtime), the slots from the settings, the keys from the settings. A file renamed in the Finder
   shows on the next poll; a slot that still names the old file says "not in the folder". A rename
   in progress is the one thing not redrawn under the cursor.

10. **Localhost by default.** This page can press keys and click. It listens on 127.0.0.1 unless
    "reachable from the phone" is on, and the server is rebuilt on that switch because the
    interface cannot be changed under a running one.

11. **`hs -c` and a posted keystroke do not mix.** Testing the key capture by posting a chord
    through `hs -c 'hs.eventtap.keyStroke(...)'` hung the IPC client, and every later `hs -c` with
    it, until that client process was killed. The capture itself worked. Test captures with a real
    key, or call `MACRO.setKey` directly.

12. **The stop key is ⌃⌥⌘. (full stop).** Every letter near R and P was a word he might want; the
    full stop is the one key on the row that says stop and types nothing worth keeping.

13. **The language is a pure file with a host.** `script.lua` never mentions `hs`. Every click,
    key, wait and picture goes through a host table; Hammerspoon gives the real one, the test a
    fake that writes a log. Sixty checks run in plain lua5.4 in a blink, and the same code runs
    the Mac.

14. **Sleep yields, it never blocks.** The interpreter runs in a coroutine; `host.sleep` yields
    the seconds and a timer resumes it. The stop key drops the coroutine. Every four hundred
    statements the interpreter yields on its own, so a loop with no Sleep can be stopped and never
    freezes Hammerspoon. Lua 5.4 lets a coroutine yield across `pcall`, which the interpreter
    leans on for Break, Continue and Return.

15. **Command arguments end at the line.** Inside brackets a newline is nothing; in command style
    (`Click 100, 200`) the line is the statement. Skipping newlines after every argument, as one
    does inside brackets, ate the next line and reported "unexpected 'Click'" at the wrong place.

16. **`a.b` is a member, `a . b` is a join.** AutoHotkey's own rule, and the lexer keeps it by
    noting whether the dot had space on both sides. Two values side by side (`"x" y`) also join.

17. **`hs.image:size()` answers in points.** The PNG a Retina screen shot writes is twice as wide.
    Trusting `size()` for the scale put every found picture at twice its coordinates; find.py now
    reports the screen image's pixel width and the scale is pixels over points.

18. **A capital on its own is text.** `Send "A"` is typed, not pressed as shift+a, because
    `hs.eventtap.keyStrokes` handles any character including ones with no key. With a modifier
    (`Send "^A"`) or a held one (`{Shift down}`), it is a key with shift.

19. **The recorder writes what can be read.** Mouse travel is dropped (a click carries its own
    place), a drag is one line, a double click is `Click x, y, 2`, keys typed within a second and
    a half join into one `Send "…"`, Enter and Tab ride inside it, a shift-click is wrapped in
    `{Shift down}` and `{Shift up}`, scrolls within a third of a second join into one wheel.

20. **`timeout` does not exist on macOS.** `timeout 10 hs -c ...` silently ran nothing and the
    "reload" it wrapped never happened; the old server answered `/health` and the new routes were
    "missing". Check the command exists before trusting its silence.

21. **Never serve binary through hs.httpserver.** The response body is turned into a UTF-8
    NSString; a PNG's bytes are not valid UTF-8, the conversion returns nil, and the server
    crashes Hammerspoon with a bad access in objc_retain — the whole app went down and the star
    menu with it (5.9.2026). Pictures now go out as base64 inside a JSON string (always valid
    UTF-8) and the page shows them with a `data:` URI, cached so each is fetched once. Every
    httpserver response in this project is text: HTML, JSON, plain.

22. **Catch every throw before it reaches the server.** The httpserver callback is now wrapped in
    pcall: a Lua error out of the handler answers 500 rather than propagating into the C server,
    which can also crash the app. One bad request must never kill the machine.

23. **hs.screen:snapshot(rect) is in the screen's own coordinates, not global.** On a one-monitor
    Mac the main screen sits at the origin so global and local agree, and an earlier probe passed
    by luck. With a second monitor the main screen was at global (872, 1478) and every sub-rectangle
    snapshot returned nil, because its y was past the screen's height. Convert a global rectangle to
    a screen by subtracting that screen's fullFrame origin before snapshotting; map the result back
    by adding it again.

24. **The search must not block, or the spinner cannot turn.** find.py through hs.execute froze the
    main thread for the length of the match, so a status spinner would sit still. Now each region is
    shot and handed to find.py as an hs.task; the player's coroutine yields an await marker and the
    task's callback resumes it. Lua 5.4 yields across the interpreter's pcall, so this is invisible
    to the language: ImageSearch looks synchronous, the machine stays live, the spinner turns.

25. **Downscale to be fast, verify to be right.** Matching a template against a full Retina screen
    (5120×2880) three times over is slow; a search of every screen does it per screen. The coarse
    pass runs on a screen downscaled to 1600px — but a small template downscaled matches generic
    regions at a high score. So the one candidate the coarse pass likes is re-scored at full
    resolution, and only that verified score counts. Fast and not fooled.

26. **Prefer scale 1.0, and take the best across screens.** A template cut on the screen it is
    searched on matches at 1.0; trying 0.5 and 2.0 as well and keeping the highest let a coincidental
    larger-scale match beat the true one. Take the first scale whose verified score clears the bar,
    1.0 first. Across screens, keep the highest verified score rather than the first hit, so a real
    0.98 on one screen beats a near-miss on another.

27. **A throwaway screenshot is a BMP.** Encoding a full Retina screen to PNG for a one-shot search
    is slow; hs.image:saveToFile(path, "bmp") writes it uncompressed in a blink, and find.py reads
    it just the same. The kept pictures (the templates) stay PNG.

28. **hs -c is flaky while timers run.** Probing the app through the `hs` command line during an
    active search or play would hang the IPC client for good and had to be killed, while the app
    itself stayed healthy the whole time. Verify through the settings page's own API with curl, not
    through hs -c, whenever the app is doing something.
29. **A canvas at a high window level swallows the mouse before an eventtap sees it.** The drag
    overlay for choosing a search zone (a screenSaver-level canvas plus an hs.eventtap for the mouse)
    never received a leftMouseDown: the canvas took the clicks first. Rather than fight the level,
    the zone is chosen with the SAME native cross-hair that snaps a button (screencapture -i). The
    selected region is saved, its rectangle is recovered by finding that image back on the screen
    with the ordinary search, and the image is thrown away. One capture path, and it just works.

30. **Recover coordinates by locating the capture.** screencapture -i gives an image, not a
    rectangle. To turn the drag into coordinates, the captured region is searched for on the screens
    (it is there, a fraction of a second old, and distinctive because it holds the button), and the
    match's position is the zone. Verified: a region captured at global 260,180 came back at 261,181.

31. **Bottom middle, not the corner.** His request 6.9.2026 for the macro recorder: every status
    line and the search spinner are centred along the bottom edge, a little above it to clear the
    Dock, rather than in the bottom-right corner the other apps use.
## The Swift app (30.10.2026)

32. **One thread per run replaces the coroutine.** The player runs the script on its own thread; Sleep
    sleeps that thread in hundredths of a second and checks the stop flag; every host call throws
    `ScriptStopped` once the stop key is pressed; the interpreter calls `sleep(0)` every four hundred
    statements, so a loop with no Sleep still stops. The search for a picture runs on the same thread,
    so the main thread stays free and the spinner turns without any await marker.

33. **The eye without OpenCV.** find.py's method kept: grey copies, a coarse pass on the screen
    downscaled to 1600 px (smaller still when the picture is big, so the pass stays near a tenth of a
    second), the correlation by `vImageConvolve_PlanarF` with the zero-mean picture as the kernel
    (vImage does not flip it; its centre sits on the output pixel), normalised by integral images, then
    the candidate verified at full resolution within one coarse step around it. Measured 30.10.2026 on
    the BenQ (2560×1440) and the MacBook (3024×1964): exact place, score 1.0, 0.05–0.11 s; a picture at
    half size (cut on a 1× screen) found by the 2.0 scale at the exact place. A flat patch (all black)
    has no variance and is never "found", as with OpenCV.

34. **The same words as Lua, proved.** `last.json` (376 events) written down by the Swift
    `Script.fromEvents` gives exactly the `last.ahk` Lua wrote, byte for byte; all 8 kept recordings
    convert and parse. The key names come from the current layout (UCKeyTranslate), as hs.keycodes did.

35. **Lua wrote an empty table as `[]`.** settings.json had `"slots": []` and `"zones": []`; the Swift
    reader takes a dictionary or nothing, never fails on the array, and writes `{}` back.

36. **Carbon hot keys need no permission; recording does.** The chords are `RegisterEventHotKey`; the
    recording is a listen-only `CGEventTap` (Input Monitoring); playing posts `CGEvent`s (Accessibility);
    the eye is ScreenCaptureKit (Screen Recording). Each is asked the first time it is used.

37. **Catching a new chord lets every chord go first.** A chord that is already a hot key is swallowed
    by its own binding before the window sees it; the capture unbinds all, then binds again when done.

38. **The star's colour is a distributed notification.** The app posts `community.auroville.star.tint` with "red",
    "green" or "" and Star (Mantra) v7 redraws its sign in that colour. Proven by capturing the star's own status
    window (`screencapture -l <id>`) after each signal; the star sits on the BenQ's menu bar, the main display.

39. **Input Monitoring was never asked.** The listen-only tap recorded with Accessibility alone (30.10.2026), so the
    window counts Input Monitoring as allowed when Accessibility is. Screen Recording is the one the eye needs.

## 31.10.2026: the Macro Recorder becomes Claude's hand (v5, v6)

- Marko stopped Hammerspoon for all clicks and keys: a `hs` call timed out between mouse-down and mouse-up and dragged a
  clip in DaVinci Resolve. The app now has an inbox (`~/.mantra_macro/inbox`, `tools/macro`), one script at a time,
  answered in a result file: a timeout can no longer leave a button held.
- Qt menus (Resolve) open a submenu only after slow real mouse-moves along the row (60 ms steps); `MenuSelect` through
  Accessibility avoids that altogether for the menu bar.
- Dialogs: click relative to the dialog's own window (`WinGetPos`), not to the main window's centre; the offsets moved.

## 1.11.2026: RECALIBRATE (v8)

40. **A window kept on top is not at level 0.** The first test recorded the view of the Download Monitor window behind
    the test window, because the window list was filtered to layer 0 and the test window floats (layer 3, as any of
    Marko's apps with TOP on). The view takes levels 0 to 19 now; the window list is front to back, so the first window
    holding the point is the one clicked.
41. **Picture the window before the click, not at it.** The view is taken the first time the pointer is over a window
    (moves are looked at every 0.15 s, and the window under the pointer when recording starts), so the stored picture
    shows the state the macro starts from, which is also the state RECALIBRATE sees before playing.
42. **Compare at one pixel per point.** Both pictures are drawn to grey at the window's size in points, so a 2× and a 1×
    screen, or a changed resolution, compare directly; a half-size copy makes the whole-window search quick (a whole
    recalibration of five clicks took 0.47 s).
43. **Geometry first, then the picture.** Each click is tried at its likely places (kept to an edge, the centre,
    scaled) and only then searched everywhere: a row of identical buttons stays right because the nearest likely place
    wins. A centred button and its scaled place are usually the same spot; the report names the nearest.
44. **Never guess silently.** A patch not seen anywhere: if the window only moved, the offset is exact and is used
    (said so); if it was resized, the point is kept and the report says NOT FOUND. Tested by hiding a target's spot in
    the stored picture (best 13 %, kept). A flat patch grows to 80 and 128 points first, so a click on empty background
    near buttons is still placed by its neighbours (88 % in the test).
45. **A test recording overwrites last.ahk.** The plain last recording is rewritten by every recording, named or not; it
    was put back from `recordings/30.10. 09.28.json` after the test. Tests should leave `last.*` as they found them.

46. **A download link with the version in its name goes stale** (1.11.2026): the page linked MantraMacroRecorder-8.dmg and was right only because a session edited it by hand. Now the button links download/MacroRecorder.dmg, build.sh publishes every new version to that one address, and the version on the page is written from VERSION at deploy. Check the DMG on the bowl page is under 25 MB, else it needs a GitHub release.

- (2.11.2026) A CGBitmapContext's memory starts with the picture's TOP row; flipping it made every overlap search fail.
- (2.11.2026) Smooth scrolling moves the page after the event returns: shoot until two shots in a row are equal.
- (2.11.2026) A shot's edge rows carry the pane's hairline; lay each piece over the last one's edge rows.
- (3.11.2026) `screencapture -l <id>` of a window on another Space returns a white picture; ScreenCaptureKit with
  onScreenWindowsOnly false and a desktop-independent window filter returns the real pixels (Resolve, 2560x1415).
- (3.11.2026) A capture tool must refuse a flat one-colour picture, or a blank frame passes for a capture.
- (3.11.2026) v12 sat built and installed but uncommitted for a day; commit what is installed before building the next.

## 3.11.2026 (v14)
- Triggers: a Carbon hot key per macro (no permission), bound in bindKeys with the slots; a trigger never fires while a macro plays or records.

## 3.11.2026 (v15, v16)
- v15: every message and status goes beside the menu bar icon (dot + text), never a panel on the screen; the spinner is "…" there.
- v16: AXClick "App", "label" clicks the middle of an element found through Accessibility and puts the pointer back. F1 Claude dictation: WinActivate, AXClick "Claude", "Prompt", F2. Tested 3.11.2026 15:39: Claude front, caret in Prompt, Speechify dictating, menu bar showed the macro name.
- build.sh restarts the app every build and prints old and new pid (Marko: "so I never end up testing the old version").

- 8.11.2026: the app has its own `struct Binding` (Store.swift, a key chord). In SwiftUI code write `SwiftUI.Binding<…>`;
  a bare `Binding(get:set:)` made swiftc time out ("unable to type-check this expression") and then "cannot specialize
  non-generic type 'Binding'".

- 9.11.2026 (v19): Google ML Kit text recognition is Android/iOS only; on the Mac use Vision (VNRecognizeTextRequest). Vision's
  boxes are normalised with the origin bottom left: flip y before clicking. Language correction off for web addresses.
  tests/run_script_tests.sh no longer compiles on its own (Script.swift needs AX and PageCapture since v11/v16): the tests are
  checked only where the whole app builds.

46. **Windows move through Accessibility, never the mouse (v20, 9.11.2026).** Rectangle's own order is size, position, size
    again, because macOS limits a size to the screen the window is on; with AXEnhancedUserInterface on, an app animates and
    the sets fail, so it is switched off for the move and back. NSScreen is bottom-left origin, Accessibility top-left of the
    main screen: flip with the main screen's maxY. `visibleFrame` already leaves out the menu bar and the Dock. AXRaise only
    lifts a window within its own app; WinMoveBottom is likewise per app. Code and licence: app/WinMgr.swift, THIRD_PARTY/.
47. **Layouts match windows by id first (v21).** Two windows of one app can share a title (Firefox "New Tab"); matching by title swapped them. A layout stores the window id; the id is stable while the window lives. Across apps the stacking cannot be restored without bringing apps forward, so only each app's own windows are raised back to front. A test of 9 windows x 20 snaps and `layout run` returned every frame within 2 pt.

48. **The input lock (v24, 13.11.2026): ported from the phone, with these differences, none of them tested yet by hand.** The phone's overlay swallows touches in a full-screen layer; the Mac has no such layer, so an active CGEventTap does it, and the macro's own events are told apart by `eventSourceUserData = MACRO_MARK` (CGEvent.markedPost(), the only way the engine posts). Events from another process (osascript, cliclick started by `Run`) carry no mark and are swallowed too while the lock is on. Swallowing a mouseMoved does not stop the cursor drifting, which is what lets Marko reach TAKE OVER; so the engine keeps its own pointer (InputLock.pointer()) and warps back before each click. The tap never blocks without Accessibility (the lock reports it and stays off). The bar has no camera-hole gap: on a notched MacBook it sits under the menu bar, not beside the notch. Escape held 1 s is read from the HID key state by the 1 s ticker. The old Router guard in tools/macro (port 8870, badge in the middle) still runs on `macro do|run`; with the lock it is redundant, take it out once Marko has tried this. Test: the steps in momentaryupdates.md.

49. **Eye trace (v25).** What replaces a control appears in its place, same size and shape; a group of text and button is centred as one and the text has a fixed width, or the countdown moves everything. Text is centred by cap height with a drawn view (CapText), not by an NSTextField's line box. The lock panels are at window layer 25 (.statusBar); a CGWindowList check that keeps only layer 0 or an owner name other than "MacroRecorder" will not see them: filter by owner MacroRecorder, any layer, or use `macro capture-screen`.

## Linux / two locations (13.11.2026)
- `wmctrl -e` cannot resize a window the VM's `chromium-vm-refit` service has snapped: a `win-snap` on the "Claude Code" window changed its height by 2 px only and
  `win-move` could not put it back. Test window verbs on a throwaway window (xterm), never on Marko's live ones.
- The first VM test script used `FileAppend x " " y` (not valid AutoHotkey v2 anyway) and the interpreter said "cannot read": write `FileAppend(x " " y, file)`.
- Linux macro wrapper: the answer prints the message for every verb except run/do (OCR text, paths, window lists).

50. **The guard that "slept" (14.11.2026).** A guard that callers reach "if it is running, else run as before" is no guard: the Router on 8870 was never installed, and nobody noticed for two days because every caller fell through silently. The guard is now in the app that is always running (Macro Recorder starts at login and already has Accessibility), typing callers REFUSE without it, and `guard status` / `guard log` show it working. Fronting a window is the dangerous moment, not typing: BiDi input goes to the page inside Firefox, but `browsingContext.activate` raises Firefox on the Mac, and from then on Marko's own keys land in the WhatsApp box. Anything that fronts a window holds the guard until his front app is given back.
51. **Give back = app + window + element + caret, then the keys.** Activate (and AXFrontmost), AXRaise the window, set AXFocusedUIElement and AXSelectedTextRange, wait until NSWorkspace says it is front (poll, never block the main thread), only then replay as marked events with his own keycodes, modifiers and characters. Never replay into an app that did not come back: the clipboard keeps the text. A new holder is refused while a give-back is still replaying, or the next automation fronts Firefox under his replayed keys.
52. **Test fixtures lie too.** iTerm2's default profile sends "claude" at start and TextEdit capitalises the first letter: both made the first end-to-end run fail with the guard working perfectly. Read the failure before touching the code.

53. **Pause = a gate at the step boundary, never a frozen process (v29, 16.11.2026).** SIGSTOP on the app would freeze its event
    tap with the lock on and trap Marko's keyboard. The gate lives in MacHost.check() (every action calls it first) and in the
    Sleep wait (which adds the paused time to its end); the tiny waits INSIDE a click, double click, drag or key take
    `pausable: false`, or a pause could leave a mouse button held down while he has the Mac. The inbox is single-file and
    `busy` while a macro runs, so pause/resume must be read BEFORE the busy check (and answered without clearing busy), and
    HTTP :8829 answers them on its own queue. A caller waiting on a paused app must not time out: the CLI stops counting while
    ~/.mantra_macro/paused exists and guard.py keeps waiting while /status says paused. Playback speed is 4 in settings.json:
    a test Sleep 500 lasts 125 ms, so time a pause test with long Sleeps.

## Lesson: hover card and pipes (16.11.2026)
Poll the mouse (macOS draws a status item once per display, only one copy owns the button, so a tracking area misses the other display). The panel needs `titleVisibility = .hidden` for the one-title guard. A non-activating NSPanel at statusBar+1 never takes focus. Pipes for text items: attributed title; for icon items: pipedIcon + rightPipe; for view items: drawPipes or PipesView.

## Lesson: the text blob (v32, 22.11.2026)
A window that must never take focus AND let clicks through cannot be one window: `ignoresMouseEvents = true` on the body, and a
separate 30x30 transparent panel on top for the ✕ (sticky blobs take the mouse on the body instead). Hit-testing to nil inside a
window does not pass the click to the window below. Put every rule that can be tested without a window (duration, wrap, stack,
done gate, placement) in a file with Foundation and CoreGraphics only, so the workflow compiles it alone; the Mac has no compiler
for it (compile-on-github.md). The "lock released" notice needs a debounce: workers take the lock several times in a row, so the
release only counts after 2 s without a new lock, and only when the busy stretch was 2 s or more. Marko's own MACRO runs give no
notice. Which screen he works on: copy FocusScreen's rule (caret, element, window, mouse); AX y is top-left of the primary screen.

## Round 1: 8 of 10 (22.11.2026, v32 -> v33)
Fable's score 8 of 10: full-screen never seen, and no Queen skill. Closed in v33. (1) Proof over a real full-screen Space: a throwaway python/AppKit window
(not his apps) toggled to full screen on the MacBook screen, the lock held with `macro lock`; screenshot of that screen shows the blob (top centre, under the
black menu-bar strip) and the lock bar with TAKE OVER at the bottom, both over the full-screen window; a stack of three (newest on top) and the blob on the MacBook
screen (the focus was there) fine; front app the same before and after, the guard gave it back. No change to levels was needed (.statusBar + fullScreenAuxiliary +
canJoinAllSpaces). (2) The blob's windows were listed by Accessibility but had no children: a view is an AX element only when `isAccessibilityElement()` says so;
now the ✕ is "Close blob: <text>" and a sticky blob is a button with its text; `macro ax-press` closes them (the log says "clicked by Marko" for that too: it cannot tell
a press from a click). (3) Quit: an Apple-event quit (`osascript quit`) and `macro ax-quit` both reach `applicationShouldTerminate`, so one guard covers every way;
v32 had none, v33 refuses to quit while the input lock is held or the guard is giving his keys back (a blob says so) and the swap is done with `macro ax-quit` after
checking `/status` lock off. The rule "AX quit, not osascript" is kept for the swap; the real protection is the guard. (4) Queen: skill tell-marko-on-screen in
groq_ai_studio (queen_skills + qwen_app/queen_python_skills/tell_marko.py), tested by `queen "tell Marko on screen that ..."`. Not tried: the blob over Ableton's or
Chrome's own full-screen Spaces (only the throwaway window).

## v34 (25.11.2026): the bar nobody saw, and the lock held across thinking
1. A hidden app shows NO windows, not even a status-level, all-Spaces, non-activating panel. Macro Recorder had been launched
   hidden at login (lsappinfo: LSLaunchedHidden=true; AX: AXHidden=true, while NSRunningApplication.isHidden said false), so the
   lock bar and every blob were created, listed by CGWindowList, and never on screen (kCGWindowIsOnscreen missing). Setting
   AXHidden false on the live process made the next blob appear at once. Fix: canHide = false on every overlay, the app unhides
   itself at start, and the bar is proven on screen (CGWindowList per window) every second. "The window exists" is not "Marko
   sees it": check kCGWindowIsOnscreen and a screenshot.
2. NSRunningApplication.isHidden can lie for another process; ask its AX application element (AXHidden).
3. A lock with a timer is held for as long as its holder thinks: "Gmail draft to Slate · 257 s held" for seconds of clicks.
   An agent cannot be trusted to release; the lock must lease: renewed by real steps, dropped after 4 s idle, capped at 90 s.
4. "The front app when the lock comes on" is not his app: the worker had already fronted Chrome, and his typing (after ⌘⇥ x3)
   was replayed into the Gmail page. Take his app from his own last key or click, and never replay what he typed after he tried
   to switch apps.
5. Two pushes in a row: the slower run finishes last and its `--clobber` upload wins. Re-run the workflow on the head commit
   (or wait) before installing, and check the asset's time against the run that built the head.
6. A GitHub test that compiles one file alone (BlobPanel.swift in run_blob_tests.sh) breaks when that file names a type from
   another file: keep such files self-contained.
7. **A trigger armed at login that nobody can see (28.11.2026).** The visual trigger "Auto Keep Button" (a 47 x 28 picture of VS Code's Keep
   button, searched every 0.3 s in the bottom 400 px of the screen at 85 %) was switched on by the app at every login and fired 57 times in two
   days. Each firing took the input lock for 0.1 to 1.1 s (the bar flashed, one of Marko's Cmd+Q was swallowed) and then looked for the picture
   again before clicking. It was only found by reading guard_log.jsonl, because nothing wrote down WHY a macro started or whether a click was
   posted. Rule: anything that can start a macro by itself has a row in the Dashboard from the moment it is armed, and every start, every picture
   score and every click point goes to run_log.jsonl. A new kind of automatic start is not finished until it has its row.
8. A per-job pause is not the global PauseGate: a paused job that uses the keyboard still occupies the single input slot (`state != "queued"`),
   and it gives the input lock back to Marko while it is paused (InputLock.pauseLock / resumeLock).


9. **The Insert text dialog wrote `\"` and `\n`, which the language does not read (v43).** Strings in the script are escaped with a backtick (`` `" ``, `` `n ``,
   `` `t ``), never a backslash. `SendText "say \"hi\""` ended the string at the quote after the backslash ("a string that never closes"), and a line break
   was typed as the two characters backslash and n. Now one function (`ArgList.quote` / `unquote`) writes and reads them, and the comment splitter uses the same escape.
10. **Opening a line and pressing OK rewrote lines the dialog could not hold.** `Send "hello{Enter}"` was opened as a Key press, its braces were stripped and it was saved as
    `{helloEnter}`; `Send "^{Enter}"` became `"^Enter"` (Ctrl+E then text); a recorded right click `Click x, y, "Right"` became `MouseClick "Left", x, y, "Right"`; `MouseMove x, y` became
    `MouseMove 0, 0, x, y, 50, 0` (the pointer jumped to the top left corner first, a hot corner). Now every dialog form (`ActionForms`) says whether a line is exactly its shape;
    any other line opens in the generic Action and Value editor, and a line is only rewritten when a field was changed.
11. **A new action started with a live default** (a click at 100, 100, a typed "A", the text "text"): OK on a template clicked or typed something nobody asked for. New actions
    of those kinds start empty and OK waits until the fields are filled (CAPTURE fills them).
12. **The editor pointed at a stale line.** Delete on the line being edited left the editor open and its OK appended a new line; a reload (a run ending, another macro) under an open
    editor kept an index of the old script. Now delete and reload close the editor, and an edit whose line is gone changes nothing.
13. **Unsaved changes were replaced silently** when another macro was opened or a new macro was made (the rows were reloaded over them). Now a Save / Don't save / Cancel box asks first,
    and what is typed in the editor is applied before Save, PLAY and the macro switch.
14. **PLAY from the window played the saved file, not what the window shows.** With unsaved changes PLAY now runs the changed script (nothing is written), as "Play from selected action" did.
15. **Renaming a macro lost its F key** (`settings.triggers` is keyed by the macro name and was not moved; the Dashboard still listed the old name ARMED), and moving a macro to the trash left its key. Both follow the macro now.
16. **The menu item "Wait for window" wrote `WinWaitActive "App", 10`**: the seconds are the third argument (`WinWaitActive "App", , 10`), the 10 sat in the ignored second.
17. **The comment splitter cut `'a;b'` in two** (it knew only double quotes and any `;`) and wrote it back as `'a ; b'`; it now reads quotes, the backtick escape and "a ; starts a comment only after a space", as the lexer does.
18. The selection followed the line index of the file; after a Save the lines are numbered again without the blank ones and the selection jumped to another line. It now stays on the same line number.


## v45 (30.11.2026): the top row of keys
1. **The window Marko sees is RecorderView, not AdvancedView.** The v18 chooser (LOAD / UNLOAD / KEY) in Window.swift is no longer shown anywhere; the first v45
   build put AUTO-RUN there and nobody could see it. Before adding a control, find the view the window really hosts (grep its constructor).
2. **A top-row key arrives in two forms.** With "standard F keys" (fnState 1) the key alone is keyDown 122 (F1) and Fn+key is the media form: a
   system-defined event (type 14, subtype 8, NX_KEYTYPE_* in data1 >> 16, state 0xA down / 0xB up, bit 0 = repeat) or, on some keyboards, keyDown 144/145.
   Carbon hot keys only see the first; only an event tap sees both. Match the key type AND the key code.
3. **Several apps tap the media keys** (BetterDisplay, SoundSource, G815 Lights: CGGetEventTapList shows them). The newest head tap sees the event first,
   so ours is made again when an app launches or the screens change. Our own posts carry MACRO_MARK and pass our tap, so a replacement never loops.
4. **A key replacement is not a run.** Through the engine every key press would take the input lock and show PLAY; a macro of only FnKey lines is done
   directly in the tap's callback (async on main) and only logged (trigger_fired, replaced: true).
5. Test the tap with synthetic events posted at the HID level (NSEvent.otherEvent systemDefined, CGEventCreateKeyboardEvent): they pass through
   session taps like real keys, and the backlight and display levels (CoreBrightness, DisplayServices) are read before and after, then restored.

## v46–v47 (5.12.2026): the uninterruptible lock
1. **Uninterruptible and safe are two different exits.** Marko wants no stray key or click to stop a run, so Escape and a single
   click on the bar do nothing now; the safety comes from exits a hand cannot hit by accident (⌃⌥⌘Esc, STOP held 3 s,
   `macro release-all`, a locked screen) and from the watchdog, which also STOPS the run (before v46 the watchdog only lifted the
   lock and let the run go on clicking under his hands).
2. **Synthetic key events leave the modifier state stale.** A posted ⌃⌥⌘Esc with flags but no modifier release left
   CGEventSourceKeyState(⌃/⌥/⌘) true for over a minute; the next plain Escape then read as the chord. The key-state path must be held
   1 s; the tap's own press (the event's own flags) stays immediate. Tests post a clean flagsChanged after any chord.
3. **Testing a lock without hands:** post events with a test marker in eventSourceUserData at the HID tap and count them with a
   listen-only tap at kCGAnnotatedSessionEventTap/tail: swallowed = 0 arrive. Mouse moves to the current point and Shift are harmless;
   Escape and the chord only while the lock is on. Every hold in a test uses max_hold 3–8 s and a background `release-all` as backstop.
   The cursor position is NOT a valid test (the window server moves the cursor before a session tap swallows the move).
4. **A killed app takes its tap with it:** kill -9 while held → CGGetEventTapList has no tap of that pid within 0.6 s, events pass;
   the next start logs the stale marker as end "crash".
5. **A lease test must keep pinging:** a 3.4 s STOP hold without /ping lost the lock to the 4 s idle lease first.
6. **Sleep in a run is scaled by the playback speed** (Sleep 8000 took 2 s): a watchdog test needs a long Sleep.
7. Secure Input hides keys from every tap, so the lock over it holds only the mouse (a password field always gets his keys); the lock
   screen and the login window refuse the lock and every run that uses input.

## v49 (5.12.2026): screen brightness keys
1. The media key arrives with the real modifier flags, so ctrl and alt entries beside the plain one never leak: the tap needs an exact set match (Fn itself is not counted).
2. The Mac screen is DisplayServicesGetBrightness/SetBrightness (private, no BetterDisplay); an external monitor is DDC/CI only (m1ddc), found again at each press and read for its own maximum; software dimming is not brightness and is never used.
3. DDC works on this MacBook Pro M1 Pro over the built-in HDMI port (BenQ read, written, read back). Other Apple Silicon Macs (e.g. Mac mini HDMI) may not answer: then the key does nothing and the log says so.

## v51 (13.12.2026): accessibility first, the spotlight and its clock
1. A request body that carries both the element's query and the value to set must keep them apart: `set` first used every
   body key as a filter, so `value: "hello"` searched for an element whose value WAS "hello" and found none. The value to
   set is never a filter; `match_value` filters by value.
2. The spotlight's 2 s notice must not count as the holder's idle time: the lease drops after 4 s without a guarded step, and
   a `guard run` was lifted as "idle" 4.4 s after the dark began (2.4 s of it were the notice). The idle clock now starts at
   readyAt, and guard.py pings right after its settle sleep.
3. `sharingType = .none` keeps the dark panels out of `screencapture` on this macOS (15): OCR and captures see the real
   screen. For screenshots of the spotlight itself: `POST /spotlight {"capture": true}` (or MACRO_SPOT_CAPTURE=1 at launch).
4. AX hit-testing (AXUIElementCopyElementAtPosition) at a point under our own click-through panels can answer with our own
   process: our pid never counts as "covering" an element, and the hole falls back to a box round the point.
5. Calculator (macOS 15) has identifiers on every key (`#Seven`, `#Multiply`, `#Equals`, `#AllClear`): identifiers are the
   stable way in; the display is the second AXStaticText. TextEdit's text view is `#First Text View` (AXTextArea, AXValue settable).
6. `open -g -a TextEdit` already makes an Untitled document; File > New makes a second one, so "the text area disappears"
   never comes true while the first is open: wait on the window (title) instead of the role.
7. A test that darkens the screens must check that Marko is not working with his hands: the HID idle time read 0 s while
   another worker drove the Mac and while Marko activated a plugin himself. Darkness over his own work stopped the tests
   (13.12.2026): ask the master before any visible test.

## 15.12.2026: taps (v53)
- A filter tap on the main run loop makes the whole Mac wait for the app's main thread, even when the callback itself is short. Own thread, always.
- KeyMap.codes / names come from the keyboard layout (TIS), main thread only: prepare them for the tap, never ask in it.
- What the callback reads must be a copy kept ready (didSet -> publish); reading another object's live dictionary from the tap's thread is a crash waiting.

- 22.12.2026 (v55): a brightness test needs its reference with the SAME window active: TextEdit's toolbar alone lights up 5 %. The dark
  panels are left out of captures (sharingType none): POST /spotlight {"capture": true} first, or a "not dark" test proves nothing.
- 22.12.2026: a GitHub build that fails after 15 min with no steps was never given a Mac runner (annotation "not acquired by Runner"):
  `gh run rerun <id>`, nothing to fix in the code.

## v56: a held modifier must be a real key event (23.12.2026)
`{Ctrl down}` only remembered the modifier and posted nothing, so `Send "{LWin down}{LCtrl down}..."` reached no app.
Wispr Flow (hands-free = Command+Control) also needs the left-key bits in the flags (0x8 Command, 0x1 Control) and a
HID-state source: measured by the microphone turning on. A script releases what it still holds when it ends.

## v58: a modifier on a click must be pressed as a key too (23.12.2026)
`Send "!{Click x y}"` set only the Alt flag on the mouse event; Blender takes modifiers from the key events and saw a plain
click. Now it presses the key around the click or wheel. Proof: tests/test_alt_click.py (own Blender window, event.alt).

## guard.py: idle hands are not an idle man (25.12.2026, VG3)
The guard waited only for still hands, so it began while he spoke. It asks Vox now. Two traps: Vox says idle a moment BEFORE it
pastes (so 1 s of unbroken idle is wanted after a take), and a wait that was given up must not be asked again after the queue
(a hung Vox was waited for twice until the test caught it).

## v61: the editor is text (27.12.2026)
1. The parser stops at its first error: to mark every wrong line, the wrong one is made neutral (its braces stay) and the text read again.
2. `Click 100 200` and `Send hello` parse: two values side by side join, an unknown name is empty. They are marked from the tree, not the parser.
3. An open ( swallows the next line, so the parser names the line below: the mark goes to the line that opened it.
4. `NSTextView.keyDown` types nothing in an app that is not active; `insertText` and `doCommand` do, and still ask `isEditable`.

## v65: a saved window place on the second screen (27.12.2026, MW1)
`setFrameUsingName` / `setFrameAutosaveName` carry a place saved on the second screen over to the MAIN one while the window is not shown (saved
2721,138 on the MacBook, came back 805,470 on the BenQ). Read the saved numbers yourself and `setFrame` them, after the autosave name is set
(`Screens.keep`). And a move while the autosave name is on is written down at once: take the name off before a test's placement.

## v66: a name box that saves when it is left (27.12.2026, MU1)
A SwiftUI button does not take the focus out of a TextField on the Mac: a name typed and then Play or a tab pressed was never "left". Every button that
acts on the open macro calls `leaveName()` first. And a macro set by code while the box has the focus needs `syncName(force: true)`, else the old name,
still in the box, is committed onto the new macro a moment later.

## v67: an autosave needs to know whose text it holds (27.12.2026, MU2)
With a Save button "the open macro" is good enough. With a timer it is not: a quick key or a rename can change `e.current` between the last key and the
save, and the text of one macro would land in the file of another. The text remembers its owner, and everything that reads, plays or renames a macro
flushes the window first. The same for an emptied text: select all, delete, think for 2 seconds must not wipe a macro.

## v68: a key name can be a plus (27.12.2026, MU5)
A chord written as "ctrl+alt+x" and split on "+" loses the keypad plus ("pad+"). A key that was pressed is handed on as a Binding (mods, key), never as
text. And while a key is waited for, all hot keys are off: every way out (taken, refused, Esc, cleared) must call `bindKeys()`.

## v69: a language file that grew into the app (27.12.2026, MU3)
tests/run_script_tests.sh compiled Script.swift alone and broke when the script reached AXApi, PageCapture and FnRow. It links to the whole app as a module
now, like the other suites. And a window test with a fixed wait of 0.12 s fails on a loaded Mac (load 98): a step that opens a dialog waits longer.

## v70: a shape he likes is not a place for a state (27.12.2026, MB1)
v69 changed the menu-bar icon's shape with the mode; with KEYPAD off his dots became a ring and he read it as a broken icon. State = colour, mode = words in
the card and the menu. And a test of something the app refreshes twice a second waits for everything it reads, not only for the colour, which may have been right already.

## v71: a setting nobody sees is a surprise (27.12.2026, MU4)
The speed had been in Settings since the Lua, stood at 4x on his Mac, and nothing in the window said so. What changes how every macro plays stands beside
Play, orange when it is not 1x. And the prompt of a SwiftUI TextField is drawn in AppKit's own gray whatever colour it is given: a value that must be
orange is a Text over the empty field. A slower playback also needs a longer watchdog.

## v72: two lists of the same thing (27.12.2026, ML1)
An atomic write makes a new file under the old name, so the birth time must be read before it and put back after it, else every edit is "created today".
And before two stores become one, find what is in both: the names said nothing (a recording saved as CZ), the "recorded <second>" line in the text did.
A deleted thing needs a mark of its own, or a move that runs at every start brings it back.

## v73: accessibility on yourself is not a message (27.12.2026)
An AX call on another app is a message to it; on the calling app itself macOS runs AppKit at once on the calling thread. From a server's thread a move of an
own window ends the app, with no crash report. A move to the same place does nothing and hides it: the two calls logged "ok" before the fall were such ones.
A Swift function in the module with the name of a system function stands in front of it everywhere, so the rule lives in one file and not at 60 callers.

## v74: a sign for others stands before the thing it announces (27.12.2026)
The marker file was written after the tap, the bars and the dark: 2 to 24 ms in which a key was swallowed and no marker stood. Order: sign, then act; act
failed, sign away. Seen from outside only with a stream of made-up keys (F20 key-ups, nothing keeps or replays them) and a tap at the end of the chain.

## Live tests: hold the lease of the thing you use (27.12.2026)
test_keypad_keys failed once in 3 runs: "a posted key ran nothing". The run log, the guard log and the lease history side by side gave it in minutes: another
session's input guard came on between two keys, held the posted 7 as his and replayed it into the app in front; the next guard held the lock while the chord
came, and no quick key starts under the lock. The app was right. The test held `macro-recorder`, but a guard asks for `keyboard`. Now tests/hands.py holds
that one for the length of every test that posts keys; `python3 tests/test_hands.py` lets a rival ask for it during a real test, and the rival waits.
Second: a test that compares all his files blamed the app for a macro another program rewrote in those 5 seconds. What others write is not compared.
And: save the whole output of every live run. "1 check failed" without its line cannot be explained afterwards, and was passed on as "a line was lost".

**28.12.2026 (v75): a tool that works in a terminal can hang when the app starts it.** `wincap` runs an osascript to System Events; under the app that needs an
Automation permission of its own, so it waited for a dialog nobody saw. Anything the app starts is tried FROM the app, and has a time limit that says its name.
**A lost second hotkey press is a swallowed key-up.** The lock engages between down and up; macOS then takes the next press for a repeat. An extra up before
the press made 3 of 3 work, without it 0 of 4.
**TextEdit in a live test:** documents may be tabs of one window; typed letters can open its autocorrect panel, which stops it from answering (type digits);
coming in front without a window it opens an empty Untitled. Prove the front title and the frame, do not wait a guessed second.

## v78: notifications by accessibility (29.12.2026)
**An element with no title, value or help may still have its words:** list every attribute name before saying "not readable" (AXAttributedDescription here).
**The same element means two things.** Old notices in the opened Notification Center have the subroles and the Close of a pop-up; a watcher that knows only
the pop-up would have emptied it under his eyes. Look at the place in its other state before acting on what stands there.
**A plain dispatch timer is stretched when the Mac is busy** (1.01 s became 1.13 s, load 35); `.strict` with a small leeway holds it.
`NSUserNotificationAlertStyle` = alert in Info.plist is ignored by macOS 15: a new app gets banners. A permission question is a persistent alert.
`hdiutil attach` said "Device not configured" once and stopped the release; the same command went through a minute later: run tools/release.sh again.
**A look that comes some hundredths early costs a whole round:** the age was read after the slow accessibility read, 2.99 s waited for the next look (stood 4.2 s).

## v79: a held Return (1.1.2027)
**A replayed key is an action, not text.** "His app is in front" does not say the same chat is: a Return pressed again can send. End the replay at the first
Return and keep the rest together on the clipboard; dropping only the Return would glue two lines into one.
**TakeOver holds the guard itself,** so a test that takes its own guard cannot run inside it (busy). Let TakeOver's guard be the one under test, and ask
`his_app` in /status before every posted key: the give-back goes to the app his hands were last in, not to the test's document.
**WinActivate with a window title fronts the app only,** its front document stays: open a second document of the same app by its path.
**build.sh needs the desktop session:** without it `iconutil` says "Invalid Iconset" and the bundle stays without Info.plist and signature.
