# TAKEOVER: the macro recorder on a fresh Mac

**A live test that posts keys calls `hands.hold("name")` (tests/hands.py) before its first key.** It holds the Dispatcher's lease `keyboard`, so no guard
of another session can take a key of the test. The lease macro-recorder is still taken outside, as before. Test: `python3 tests/test_hands.py`.

**v82 (2.1.2027): `ax-focus-end`, `AXClick` and `MenuSelect` obey the same refusals.** `AXGuard.way(verb)` is the one answer
(`pressWay` = its press); `AX.focusEnd`, `AX.clickWay` and `AX.menuSelect` (moved here from Engine.swift) ask it first. In a permission question AXClick
presses by accessibility, whole label only; the other two are refused there. A refused AXClick gives 0, as AXPress does; a refused MenuSelect stops the
macro with the reason. Refusals are in ax_log.jsonl. The stored macros use them on Google Chrome, Claude and DaVinci Resolve only: none is refused.
Install: wait until the old process has ended, then open, and try again on error -600 (build.sh does both). Installed 2.1.2027, accessibility holds;
live: a fake password field refused for ax-focus-end and AXClick, MenuSelect File > New in TextEdit works. Not proven: a real dialog of macOS.

**v81 (2.1.2027): the inbox verb `ax-press` obeys the refusals of /ax.** `AXGuard.pressWay` (pure) answers refused, question or plain; `AX.press` asks it
before anything is pressed and sends a question through `AXApi.question` (whole label; two open questions = refused). Refusals and questions are in
ax_log.jsonl as `ax-press`. Tests: `sh tests/run_axguard_tests.sh`; real presses on fake dialogs: `TESTS=AXQuestionTests sh tests/run_editor_tests.sh`.
Not covered in v81: `ax-focus-end`, AXClick and MenuSelect (v82 above). Installed 2.1.2027, accessibility and
screen capture hold, a live refusal through the inbox proven. Not proven: a real question of macOS or a real password dialog.

**v80 (2.1.2027): a button in a permission question of macOS may be pressed through /ax.** `app/AXGuard.swift` (pure) holds every refusal of a write:
`refuseApp` by the app, `refusePress` by the dialog, read whole right before the press. Only the bundle com.apple.UserNotificationCenter is a question;
`AXApi.question` presses it, by accessibility alone. A password field, SecurityAgent and the rest of the list stay refused. Test, fake dialogs:
`sh tests/run_axguard_tests.sh`; the press itself, on a fake question in another process: `TESTS=AXQuestionTests sh tests/run_editor_tests.sh`.
Installed, both permissions held, released as Latest 2.1.2027. Not proven: a real question of macOS pressed. The inbox verb `ax-press` had
no refusal list up to v80 (v81 above).

**v79 (1.1.2027): a Return typed while the guard holds is never pressed again.** `app/GuardRules.swift` (pure) judges every held key: the first
Return or Enter with any modifier, ⌃J, ⌃M, or a key that carries a line end as its character ends the replay, as an app switch did before; `held` keys
go to the clipboard, the Return as a line end; nothing but line ends = the clipboard stays his. When his app cannot come back, ALL held text goes there (before, the part after an app switch was
overwritten). Open: before the replay only his APP is checked, not the focused field. Tests: `sh tests/run_guard_tests.sh` (fake keys) and
`python3 tests/test_guard.py` (installed app, he is away, lease macro-recorder, TakeOver takes the screen: its guard is the one under test).

**v79, WHERE IT STANDS (1.1.2027, 11:35, queue guard4-a-return-typed):** built on this Mac, signed "Mantra Apps", installed in /Applications and running.
`python3 tests/test_guard.py` live: ALL PASS (Return, ctrl J, no Return), log in the hub, briefs/guard4/; `python3 tests/test_lease.py replay` 8 of 8
(its keys are digits now: typed letters opened TextEdit's autocorrect panel and the read timed out, twice). NOT released: `tools/release.sh` only after S
has accepted the live run.
Proposed, not built: before the replay compare the focused field with the stored one.

**v78 (29.12.2026): a notification pop-up that stands over 3 seconds is closed.** `app/NoticeWatch.swift`, one strict timer (1.01 s) on its own queue, started
with the app. It reads the process com.apple.notificationcenterui by accessibility: a pop-up is an element whose subrole begins with AXNotificationCenter;
its words are in `AXAttributedDescription`, the app's bundle id in `AXStackingIdentifier` (a permission question has none). The one thing it does is the
action whose first line is exactly `Name:Close`. The line in ~/.mantra_macro/notices.jsonl (mode 600) is written before; what cannot be written is not closed.
When he opens the Notification Center the same elements stand there: the buttons `gear`, `widget-editor-button`, `xmark` beside the list say so, and nothing
is touched. A closed permission question counts as "no" for that app (System Settings > Notifications turns it on). Switch: `noticeWatch` in settings.json,
the menu, `macro notices on|off|status|log [N]`, GET and POST /notices {on}. Not covered: a stack that offers only Clear All is left and logged; macOS in another
language names Close differently. Tests, beside the installed app, no key and no click: `python3 tests/test_notices.py` (60 s), and `open` alone when he is away.

**v75 (28.12.2026): a macro started inside the app is checked too.** Play, quick keys, KEYPAD, hotkeys, Library, recorded rows, triggers: all go through
`Engine.launchScript`, and there `WhereCheck` (app/Where.swift) starts `MACRO_SKILLS/tools/where.py attend "<name>"`, the same code as `macro run|do`. It gets
the text, gives it back with a question round every input line, answers them until the pipe ends, and says the stop (run_log.jsonl `error`, `lastError`).
Not checked here: source inbox, api, ax-api (`macro run|do` was checked before it came; POST /run is the caller's own). No where.py on the Mac: plays as
before; where.py broken or silent for 15 s: not started, and it says so. No start picture in these runs: `wincap` asks System Events, which from the app
waits for a permission dialog. Cost: about 0.3 to 0.5 s per input line; the start hides in the 2 s of dark. Test: `python3 tests/test_where_inside.py`
(installed app, lease macro-recorder, he is away, 60 s). Open, found here: an app-started run does not ask for the lease `keyboard`; the input lock swallows
the key-up of the hotkey that started a run, so the next press of that hotkey does nothing (v74 has it too).

**v74 (27.12.2026): the guard's marker stands before the first key is swallowed.** `InputLock.marked` writes ~/.mantra_macro/lock_held, then starts the
tap, and removes the file when the tap cannot start. Until v73 the file came after the bars and the dark: 2 to 9 ms in which a key was swallowed and
no marker stood. An app that types looks at the marker right before its key; /status waits for the main thread, so after the marker it says on.
Tests: `python3 tests/test_marker.py` (the installed app, lease macro-recorder), `TESTS=MarkerTests sh tests/run_editor_tests.sh` (the tap that fails).

**v73 (27.12.2026): the app no longer ends when its own window is moved by accessibility.** app/AXOwn.swift has functions with the names of the system's
AXUIElement calls and stands in front of them in the whole app: an element of our own pid is asked on the main thread, every other app on the caller's
thread as before. So `macro ax-window "Macro Recorder (Mantra)" ...` and AXWindow are covered with nothing changed at the callers. With no
window named it is the recorder window, never the lock bar or the spotlight that stand before it while a macro runs (WinMove does not list menu-bar apps).
A new AX function that is used for the first time needs its line there too. Test: `python3 tests/test_own_window.py` (installed app, lease macro-recorder).

**v71 (27.12.2026): the playback speed beside Play.** `speedControl` in RecorderView: a click on the number empties the box for another one, the arrow
has 0.25 0.5 1 2 4 (`Settings.SPEEDS`), any speed from 0.1 to 20 can be typed; gray at 1x, orange else. It is the old setting `speed` in settings.json
(Settings > Playback shows the same one); every way to play goes through `Engine.launchScript`, so Play, keys, the recorded list, the door and `macro do`
all take it, from the next run on. It divides Sleep and the time of a MouseMove, never the text, the delay between clicks or the 2 s before a run. The
watchdog's estimate follows it (`estimateSeconds(_, speed:)`); its ceiling stays 300 s, so a slow run of a macro that clicks can still reach it. Door:
POST /ui/speed {speed} or {typed}; GET /ui: speed, speed_box. Tests: `python3 tests/test_speed.py play|restart` (the installed app, lease macro-recorder),
`TESTS=LibraryTests sh tests/run_editor_tests.sh`.

**v72 (27.12.2026): every recording is in the Library at once; the Library is a table.** One store: `stopRecording` writes the macro file itself (Untitled
Macro N, or the name typed) and the row in history/ keeps only what the file cannot: length, raw events, and the last text of a deleted macro
(`deleted`). The recorded list under MACRO is gone. `intoLibrary()` runs at every start: a recording without a macro gets a file, one whose macro says
"recorded <that second>" is joined to it, a deleted one stays away (on Marko's Mac 13 of 19 came in, 6 were macros already). The table: NAME, DATE CREATED,
HOTKEY; a click on a header sorts, a second turns it (`librarySort`, `libraryAsc` in settings.json; first: newest first). DATE CREATED = the file's birth
time, or the "recorded" line of its text when that is earlier; `Macros.write` puts the birth time back after every write. Deleted macros come back from
"Deleted (n)" beside the search. Door: GET /ui/library?sort=name|created|hotkey&order=asc|desc (his order stays), POST /ui/library/sort {by} = the click;
POST /ui/record answers `macro`. Tests: `python3 tests/test_library_table.py` (installed app, lease macro-recorder), `TESTS=LibraryTableTests sh
tests/run_editor_tests.sh` (DATA=<copy of ~/.mantra_macro> tries the move on real data). His data before the change: ~/.mantra_macro.2026-12-27-before-v72.

**v70 (27.12.2026): the menu-bar icon is always the dots grid.** `AppDelegate.ICON`, one shape in every state; the colour alone tells it: orange = KEYPAD
on or a macro runs, gray = off or paused, red = recording. The item is the icon + 8 px (macOS makes that 27 px), never another width. No words beside it: the
state, the last message and the keys of KEYPAD are the first line of the menu (`statusWords`) and in the card under the pointer (`Overlay` only keeps the
text now). This replaces the ring / 123 of v69 and `Overlay.WIDTH` of v67 below. GET /ui: menu_icon, menu_colour, menu_icon_width, menu_title, menu_status.
Test: `python3 tests/test_menu_icon.py [folder for pictures]` (the installed app, six states, lease macro-recorder).

**v69 (27.12.2026): KEYPAD has two sets of keys, NUMPAD | NUMBER ROW.** `keypadKeys` in RecorderView, gray and still while KEYPAD is off (nothing in the
row moves); settings.json `keypadKeys` = numpad or row. `Engine.padsTaken()` says which key codes the tap takes: NUMPAD = the keys of the block that
hold a macro (as v60), NUMBER ROW = all ten digits, also empty ones (they say so), only bare: shift, cmd and the rest pass. An empty digit that is a
macro's own hot key stays that macro's. Menu-bar icon: ring = off, dots = NUMPAD, 123 = NUMBER ROW. Door: POST /ui/keypad-keys {keys}, POST
/ui/keypad-event {code, mods} (a made-up key through the app's own handler, never to another app); `macro quick alone numpad|row`. Tests:
`python3 tests/test_keypad_keys.py keys` and `restart` (the installed app, lease macro-recorder).

**v68 (27.12.2026): the buttons of the LIBRARY.** Every row: Open, Run (Stop, orange, while it runs), Hotkey, Delete; fixed widths, so they stand under
each other (`libraryButtons`, `rowButton` in RecorderView; what they do: app/Library.swift). Hotkey uses the one store, settings.json `triggers`, and
`learnKey`: a click waits 10 s for any key (Esc keeps the old one, a second click clears it); a key that is taken is refused with the macro's name.
`setTrigger(chord:)` = a key he pressed himself, any key, also one that types (it then no longer types, and the app says so); the inbox still refuses a plain
letter. Delete asks once; `Engine.trash` now gives every deleted macro a row in the recorded list (Save to Library brings it back), the file goes to
~/.mantra_macro/trash. Door: GET /ui/library, POST /ui/library/open|run|hotkey|delete {name}. Tests: `TESTS=LibraryButtonsTests sh
tests/run_editor_tests.sh`, `python3 tests/test_library_buttons.py` (the installed app, lease macro-recorder).

**v67 (27.12.2026): autosave.** `flush()` in RecorderView writes the text into the file of `owner`, the macro it came from (never simply
`e.current`: another hand may have changed that a moment before). It runs 2 s after the last key (`saveSoon`) and at once on another macro, a tab, Play,
Record, a rename, closing and quitting; the engine and the door reach it through `UIBridge.flush` (`Engine.flushWindow`, `UIBridge.busy()`). Text with no
name becomes Untitled Macro N in the Library. An emptied text is never written by itself (cmd S does; leaving asks). Status line: unsaved / saved
(`save_state` in GET /ui). The lock is an icon at the right end of the Find row; Delete and Search & replace are gone. The menu-bar item has one width,
`Overlay.WIDTH`; a longer message is cut, whole in the card under the pointer. Tests: `TESTS=AutosaveTests sh tests/run_editor_tests.sh`,
`python3 tests/test_autosave.py` (the installed app, 10 s). The runner now runs all suites side by side, each in its own home.

**v66 (27.12.2026): two tabs as in a browser, MACRO | LIBRARY.** MACRO = the name box, Play, Record, Stop, New macro and the key of a stored macro
(`transportBar`), the commands (`toolbar`), the text, and under it every recording (`recordedList`, the History of v63 with all its buttons; the arrow folds
it). LIBRARY = the stored macros with a search field; a click opens one in MACRO. **A name = in the Library**: Return, or leaving the box, runs `commitName`: a
stored macro is renamed (an unsaved change of its text stays unsaved), a recording or a written text is stored, an empty new macro keeps the name in
`Engine.pending` for the recording that comes. No name = `Untitled Macro N`, the next free number (`Macros.untitled`), shown gray in the empty box
(`nameHint`). An emptied box or a taken name changes nothing. File > Open, File > Save and the wide name field are gone (the folder: View > Macros folder).
Routes: POST /ui/name, /ui/new, /ui/library-open, /ui/tab {macro | library}; GET /ui: name, name_box; `row` holds both rows. Tests:
`TESTS=LibraryTests sh tests/run_editor_tests.sh` (off screen), `python3 tests/test_library.py` (the installed app, 8 s).

**v65 (27.12.2026): where the window opens.** `app/Screens.swift` (the shared module of SKELETON, Coordinator and Mantra Browser, with one
fault fixed here, see LESSONS) through `AppDelegate.place(test:)`, before every show of a closed window. No saved place: the middle of the built-in
display; else where he left it, on any screen (default `NSWindow Frame MacroRecorderWindow`). A test's opening (door `/ui/open`, launch argument
`--test`): always the built-in display, nothing saved; `/ui/open {display: "saved"}` = as he opens it. A window on the screen is never moved. GET /ui:
frame, display, place. Dashboard, Settings, script editor and Help still place themselves on the main display. Tests:
`python3 tests/test_window_place.py` (the installed app, restarts it, 40 s), `TESTS=ScreensTests sh tests/run_editor_tests.sh`.

**v64 (27.12.2026): QUICK ASSIGN EDITOR and orange/gray.** The pencil joined to Quick assign (`quickEditor` in RecorderView) lists the 16 keys; a pick
= `openSlot` -> `Engine.quickEdit`: the listed macro (Save as everywhere) or, when that macro was deleted, the key's own copy: `Engine.quickOpen` = that key,
every change goes into quick.json at once (`QuickKeys.setCopy`, refused when the key holds something else by now); saved as a macro, the key follows it.
Routes: GET /ui/quick, POST /ui/quick-edit {key}, POST /ui/save. On = `Color.on` / `ONC` #e9853b, off = `Color.idle` / `IDLEC` #a5998a; `capsule` is
the one switch. The menu-bar icon: orange = a macro runs or KEYPAD ALONE is on, gray = nothing on or paused, red = recording. The command row at its
widest (recording, 16 signs) has 15 px left. Test: `python3 tests/test_quick_editor.py` (the installed app, no real key, 10 s).

**v63 (27.12.2026): HISTORY** (since v66 a list in the tab MACRO). `app/History.swift`: one file a row, `~/.mantra_macro/history/<id>.json`,
written in `Engine.stopRecording`; no index. `settings.historyRow` = the row of the unsaved recording in the player: the window writes every
change into it (`shownRow` in RecorderView says whose text stands in the editor; any other text is "unsaved" as before). `macro` in a row =
the saved macro it became: the row follows that file, a deleted macro leaves the last text. At start every file of `recordings/` without a row
gets one, so deleting a row deletes its raw events too. Routes: GET /history, POST /history/text|rename|run|open|save|delete|delete-all, /ui/tab,
/ui/record. Tests: `sh tests/run_editor_tests.sh` (off screen), `python3 tests/test_history.py` (the installed app: quits and starts it, 17 s).

**v61 (27.12.2026): the script of the window is plain text.** `app/CodeEditor.swift` (one NSTextView + gutter; every change that is not typed
goes through `CodeText.write`: one undo step, refused by the LOCK), `app/SyntaxFix.swift` (`Script.problems` = the lines that cannot run,
`Script.fix` = the right line; it only proposes, the app's own parser judges). LOCK = `editorLocked` in settings.json. A double click on a
Sleep line opens its dialog with "Change all sleeps"; other dialogs: menu Record and Edit > Dialog for this line. Tests:
`sh tests/run_editor_tests.sh` (no screen, own home folder) and `python3 tests/test_editor.py` (the installed app, over /ui, no real key).
The command row: every control has `.inRow(name)`, `GET /ui` gives `row` (x, w, mid); the window test wants one middle line and nothing cut
at `ROW_WIDTH` (1250, the window's smallest width; v60 had 1100). A new control in the row: `.inRow`, then the test says if it fits.
**v62:** a call to /ui is followed by an empty event, else two calls are one undo step (keys and clicks bring their own event);
`POST /ui/open {display: "built-in"}` = a closed window comes up on the Mac's own display.

**tools/guard.py, 25.12.2026 (VG3, no new app version).** A guard does not begin while Vox records or writes: `wait_vox` asks 127.0.0.1:8865/debug/state, wants 1 s of idle after a take, waits 120 s at most (measured: longest of 392 takes 98 s), then begins. GUARD_VOX=0 = no wait, only for tests of Vox itself. Vox not running costs nothing. Test: `python3 tests/test_vox_wait.py` (fake servers, 15 s).

**v58 (23.12.2026), installed.** Alt+click reaches Blender: held `{Alt down}` + Click (since v56) and `Send "!{Click x y}"` (v58; modifier + wheel uses the same code, not tested). Test: `guard run -- python3 tests/test_alt_click.py` (own Blender window, takes the mouse; macro-recorder lease).

**v56 (23.12.2026), installed.** `{Ctrl down}`/`{LWin down}` post real key events with left/right bits. First user: macros/F1 Wispr hands-free.ahk (key F1, only while Wispr Flow runs and Vox does not); live test passed, also after a restart. "F1 Claude dictation" moved to ctrl+alt+f1 (off). Script tests do not compile (queued).

## v54 (22.12.2026): Send {F-key} carries the fn flag
A real keyboard sends F1...F20 with the fn flag and F-key shortcuts fire only with it; until v53 `Send "{F3}"` posted none.
One place: `KeyMap.keyFlags` (app/Keys.swift), used by `MacHost.keyEvent`. Test on screen:
`python3 ~/Developer/G815_LIGHTS/tests/f3_claude.py --macro`.
Installed 22.12.2026 (release v54, re-signed). A Send that switches apps needs `; then: app=X` above it, or the place check
stops the macro (exit 7).

## v53 (15.12.2026): the event taps off the main thread
Every filter tap makes every key and click of the Mac wait for its callback; until v52 the callbacks ran on the main run loop, behind
windows, HTTP answers (`DispatchQueue.main.sync` in LockServer) and AX work. `app/TapGuard.swift` (kit MANTRA_MANIFEST kits/tap-guard,
rules modules/input-taps.md) gives each its own thread, times its own callback and steps aside when it is slow.
- `macro keys` (FunctionKeys.swift, KeyRemap): decides from `plan`, made by `publish()` on the main thread when the armed keys, the
  learning or a Dashboard PAUSE change. KeyMap (keyboard layout, TIS) may only be asked on the main thread: names go into the plan.
- `macro guard` (Lock.swift, InputLock): decides from `view`, kept by the didSets of state, pausedAt, suspendedUntil, passKeys,
  barRects. ⌃⌥⌘Esc frees his hands in the callback itself, before the main thread hears of it. Keys and clicks go raw into GuardBook
  under a lock and are judged by `absorb()` on the main thread.
- `macro capture` (InputCapture.swift): decides, sends the work to the main thread in order.
- The recording tap (Engine.startRecording) stays listen-only on the main run loop: nothing waits for it.
`GET /keyremap` has `tap` (events, own avg/max ms); the same figures in `~/.mantra/taps/*.json`.

## v51 (13.12.2026): accessibility first, and the spotlight with its clock
Marko, 13.12.2026 (momentaryupdates.md, word for word): control any app through Macro Recorder's accessibility by API; and
"first you darken the screen, then you wait for two seconds ... then you highlight things you need to work on", with a
lower-right clock "time going forward and then backwards going time, estimated time to finish".

New files: `app/AXApi.swift` (the AX engine: apps, windows, tree, find, attr, act/press, set, focus, type, menu incl. status
items, window ops, wait, observe, focused, at; refs `w0/3/1`; queries; the route AX -> own-frame click -> OCR; refusals),
`app/Spotlight.swift` (the dark panels, the hole, the caption, the ELAPSED/REMAINING clock, POST/GET /spotlight),
`tools/macro_ax.py` (client + `macro ax-*`), `docs/AX_API.md` (every verb with an example). Touched: Lock.swift (routes /ax,
/spotlight, /estimate off the main thread; Options dim/estimate; dark at engage, fade then give-back at off, fast fade at TAKE
OVER/release-all/PAUSE; settle_ms in the /lock answer; idle clock starts after the notice), Engine.swift (`; no-dim`, the
player waits for readyAt, every Click moves the hole first, AX* commands count as input), Script.swift (AXPress, AXSetValue,
AXGetValue, AXMenu, AXType, AXWait, AXWindow), tools/guard.py (--estimate, --spotlight, --no-dim, `guard spotlight`, `guard
estimate`), tools/macro (ax-* and spotlight to macro_ax.py; MACRO_DIM, MACRO_ESTIMATE).
Kept as they were: ax-read, ax-press, ax-quit, ax-focus-end, AXClick, MenuSelect (inbox and script).
Install: `gh release download v51`, unzip, `codesign --force --deep -s "Mantra Apps"`, quit with `macro ax-quit` when
`macro status` says lock off and no runs, `open -g -a "Macro Recorder (Mantra)" --args --login`. Accessibility stayed granted
after the re-sign (GET /ax answers trusted: true).
Tests 13.12.2026 (scratchpad axtest.py): Calculator tree, find (identifiers), 7 x 6 = pressed by AX (route ax) and 42 read
back, window move; TextEdit File > New (guarded, spotlight), text area waited for, type append through AX (verified, no keys),
value read back, window frame, observe, close + Delete in the sheet; Finder windows, menu list, menu item found; WhatsApp
refused; script commands in one `macro do` (route ax, 42, AXWindow move 1). Spotlight: dark on both displays, caption, clock
"ELAPSED 0:01 / REMAINING 0:23 ≈ 05:36" lower right of each display, hole with orange edge on Calculator's 7; dark began
>= 2.4 s before the first action. Found and fixed in the same version: set filtered by its own value; the notice ate the
lease's idle time. Tests on screen were STOPPED at the master's word (Marko was working with his hands): see "not verified".
Not verified on screen: the "+m:ss over" line (shown by GET /spotlight only), the hole sitting on the target during the notice
for AX fallbacks, the fixes of the last build seen running, System Settings read-only tree (not opened), a real
ax-frame-click / OCR fallback, keys fallback of ax-type, Chrome AX (AXManualAccessibility) for the rewritten catalogue actions.

## 7.12.2026: the guard asks the Dispatcher first (tools/guard.py only, no rebuild); what the next version must change

Marko, 7.12.2026: "make sure dispatcher also works with multiple open apps. We now have a guard: when the macro recorder is
doing something I cannot do things, and then it does its thing, it brings me back to my old window and I can continue
working. That's good."

**Done (no app version).** `guard.begin()` (so `guard run/begin`, `guard.held`, macdialog, chrometabs) first takes the
Dispatcher (Mantra) `keyboard` lease (127.0.0.1:8842, repo DISPATCH_PRIVATE) unless the keyboard lease is held by this
process or one of its parents (same Claude Code session, `dispatch guard-key`, macdialog; with DISPATCH_WHO set only that
worker's lease counts). A worker of another session holding the keyboard is waited for in the Dispatcher's queue
(QUEUE_MAX_S, then exit 4 like the guard's own queue). The lease is released when the guard truly ends (the process
that took it, the owner's lock off, or `guard end`); tokens in ~/.mantra/dispatcher/guard-tokens/. Dispatcher down or not
installed: the guard works exactly as before. GUARD_DISPATCH=0 skips it. Tested 7.12.2026: another session's lease held
3 s -> `guard run` waited 3.55 s then ran; own session's lease -> 0.46 s, no wait.

**For the next Macro Recorder version (Lock.swift), not done today (live workers depend on the running copy):**
1. One queue: Lock.swift keeps its own first-come queue of holders. It should ask the Dispatcher's `keyboard` lease for the
   holder (POST :8842/acquire {resource: keyboard, who: owner, pid, app: front}) and queue there only; its own queue then
   only orders nested steps of the one holder.
2. HAZARD found 7.12.2026: under the lock ONLY events marked MACRO_MARK pass; any other synthetic key (osascript
   `keystroke`, cliclick) is swallowed like Marko's own and KEPT, then REPLAYED into Marko's window when the lock lifts
   (GuardBook.noteKey). So `guard run -- cliclick ...` (the example in guard.py's doc) and any non-macro key sender under the
   guard types into Marko's window afterwards. Fix: pass (or drop, never replay) events whose source pid is the holder's
   process tree (CGEvent field eventSourceUnixProcessID), and correct the doc example. Until then `dispatch guard-key` uses
   the guard only around `macro`/`macroskill` commands and checks the front app right before any other command.

## 5.12.2026, v49: the three brightness pairs on Fn + F1 / F2
Marko: "if I press Fn and Control at the same time, then F1 and F2 are acting as the screen's brightness ... Second screen: function Option ... This channel is for any attached monitor to the HDMI out port, not only for BenQ." Key replacements (AUTO-RUN, exact modifier match, repeat while held): **Fn+F1/F2** = keyboard backlight (CoreBrightness, 1/16), **Fn+Ctrl+F1/F2** = the Mac's own screen (`screen-brightness-down|up`, DisplayServices, 1/16), **Fn+Option+F1/F2** = every attached external monitor (`external-brightness-down|up`, DDC/CI through m1ddc, `brew install m1ddc`; a step is the monitor's own max/16, read from its reply; none attached = nothing, the key is still taken; a monitor that does not answer = skipped and logged as external_brightness). Why the screen keys had stopped: they were never Macro Recorder's, BetterDisplay did them and it no longer runs (not a login item, Clean Start). Macros: "Brightness − key (⌃ Fn+F1) to Mac screen brightness down" and so on; list them with `macro keyremap`. **⌃⌥⌘F1** (no Fn; plain F1 with the three modifiers, any keyboard incl. the G815) = `night`: Mac screen 0, every external monitor to DDC 0, MacBook backlight 1/16, G815 Lights night API when it runs; again = the saved levels (~/.mantra_macro/night.json) back, the Mac screen never below 25 %. Fn held too = a media key with those modifiers: not matched, passes to macOS. **Remembered play state (v49):** PLAY in the Dashboard saves the macro as on, PAUSE saves it in settings.json "pausedKeys" (armed but held), STOP saves it off; after any restart the same ones play and the paused ones stay paused (settings.json is written atomically, an update keeps it). The app-wide PAUSE (PauseGate) is a separate temporary gate that never touches this set. The app is not a login item: whatever opens it starts it (`open -g -a`, a session); the one switch for "with the Mac" is a login item (System Settings, Clean Start or Star) and needs Marko's yes. Do not undo this layout.

## 13.11.2026: the Linux build is the second location's hand (v3)
Marko: "Macro Recorder needs to be translated to Linux, exactly the same as here." linux-v1/v2 (GTK + xdotool, the script language, the inbox) were
already on the VM (mantra-macro.service, DISPLAY=:1). v3 adds `linux/mantra_macro/verbs.py` and the `macro` words of the Mac, same arguments:
`capture-screen|capture-rect|capture-window` (ImageMagick import), `ocr`, `find-text`, `click-text`, `wait-text` (tesseract tsv, lines with their middle x,y),
`win-list`, `win-move`, `win-snap` (all Rectangle actions on the one screen), `win-minimize|maximize|restore|top|bottom` (wmctrl/xdotool), `ax-quit` (closes the
window), `lock|unlock|lock-status|request` (bookkeeping only), and `macro has|skills` through `macroskill`. Tests: tests/test_verbs.py (snap rectangles, tsv, verb
detection), 15 in all. Built by .github/workflows/linux.yml as linux-v3, installed with `sh linux/install.sh`.
**Differs from the Mac (v25/v26):** no Accessibility (`ax-read`, `ax-press`, `ax-focus-end`: needs gir1.2-atspi-2.0 and an app that exposes it; Chrome on the VM does
not by default), no `capture-page`, `recalibrate`/`view`, `layout`, `trigger`, `login-dialog`, no real input lock (the Mac swallows Marko's input with an event tap;
on X11 that would also swallow Claude's xdotool, and nobody sits at the VM during a run), one display (`next-display` is an error), `Recorder` uses X events,
the script language is the Python interpreter of linux/mantra_macro/script.py (not Script.swift), so rare constructs may differ: test a script on the VM before trusting it.
Shared with the Mac: the macros folder format (~/.mantra_macro/macros/*.ahk), the inbox protocol, the catalogue MACRO_SKILLS. Not auto-copied between machines:
macros hold screen coordinates.  Sync: groq_ai_studio/two_locations_sync.sh installs a newer linux-vN when MANTRA_MACRO/linux changed.

1. `git clone https://github.com/markoboskoauroville/MANTRA_MACRO ~/Developer/MANTRA_MACRO`
2. The "Mantra Apps" signing certificate in the login keychain (MANTRA_MANIFEST modules/mac-app-signing.md).
3. `sh tests/run_script_tests.sh && sh build.sh`: the language's 58 checks and RECALIBRATE's 15, then
   `/Applications/Macro Recorder (Mantra).app`, signed, bundle id `community.auroville.macrorecorder`.
4. Open it (from the star's row, or the Finder). Allow it, once, in System Settings → Privacy & Security:
   **Accessibility** (to play clicks and keys), **Input Monitoring** (to record them; asked at the first
   RECORD), **Screen Recording** (to look for pictures, and for RECALIBRATE's window pictures; asked at the first FIND or ClickImage).
5. ⌃⌥⌘R records, ⌃⌥⌘P plays, ⌃⌥⌘. stops, ⌥digit loads a slot, ⌃digit runs it, ⌃⌥⌘M the window.

State is under `~/.mantra_macro/`; copy that folder to carry the macros, the pictures and the slots to
another Mac. Nothing starts by itself: the star brings it back at login only if it was on.

- 31.10.2026: done, built v4 31.10.2026: TOP on the first row between the gap and PERMISSIONS/✕, green = the window floats above every other; it uses the app's own setting onTop in ~/.mantra_macro/settings.json (already there and applied at launch), so KEEP ON TOP in WINDOW AND FOLDER went (the same switch twice), and QUIT at the bottom went (swift-apps.md No QUIT; OFF quits, now after answering the press). Every word carries an Accessibility identifier (on, off, top, close, …). Checked at the minimum width 380 by a window capture (nothing cut or overlapping) and TOP pressed through AX twice (window layer 3, then 0). Relaunched: no REC/PLAY note on screen, v3 quit through its Quit menu item (AX), v4 opened with --login, window closed again
- 31.10.2026: v5 built and installed (pid 95894 → 69629): the inbox (~/.mantra_macro/inbox, app/Inbox.swift) and tools/macro (linked as ~/.local/bin/macro); tested: a MouseGetPos/FileAppend script answered ok, a broken line answered with its error and line; first real use: Space in DaVinci Resolve. Claude Code uses it instead of Hammerspoon from now on.
- 31.10.2026: v6 built and installed (pid 69629 → 84916): MenuSelect (Accessibility, "…" = "...") and WinGetPos (CGWindowList); 56 language checks pass; used at once in Resolve (Fairlight > Presets Library, the Voice Training dialogs).
- 31.10.2026: v7 built (universal, lipo arm64 + x86_64), installed, relaunched (pid 84916 → 42781): menu-bar icon (seen in the menu bar via System Events), RELEASES → macrorecorder.markobosko.org; 56 language checks pass. DMG 1.16 MB (mounted, signature valid, both architectures). Site written in site/public; the first deploy waits for Marko's yes (the permission check stopped the publish). Star row removed.
- 1.11.2026: v8 built (universal), installed, relaunched (pid 15997 → 55219 after the test builds): RECALIBRATE. A named
  recording stores the view of each window clicked in (`~/.mantra_macro/refs/<name>/`); RECAL / `macro recalibrate` /
  `Recalibrate "name"` moves every literal click to where the window is now, checked by picture; AUTO RECALIBRATE does
  it before play when the window moved; VIEW / `macro view` stores a view for an older macro; `macro record` / `macro
  stop` for Claude. Tested end to end on a throwaway window on the MacBook screen (README, LESSONS 40–45): move+resize,
  shrink with AUTO, pure move, a patch hidden (refused, kept), two targets swapped (found by picture 97 %); every play
  logged the five targets in order. Not tested: a real change of screen scale (the BenQ was off limits).


## Publishing: the download button always gives the newest version (1.11.2026)

MANTRA_MANIFEST modules/download-always-latest.md. The button on https://macrorecorder.markobosko.org links one address that never
changes: **https://macrorecorder.markobosko.org/download/MacroRecorder.dmg**. Nobody edits the page for a new version.

- `./build.sh` builds, signs, installs, then publishes by itself: `tools/make_dmg.sh` (build/MantraMacroRecorder-<V>.dmg) and
  `tools/deploy_site.sh`. `./build.sh --no-publish` builds and installs only.
- `tools/deploy_site.sh` takes V from `let VERSION` in app/App.swift, refuses a DMG of 25 MB or more (Cloudflare Pages' limit:
  then a GitHub release, per the module), removes every .dmg from site/public, copies the DMG to
  site/public/download/MacroRecorder.dmg, adds the `site/public/_redirects` line(s) that send the old versioned names
  (`/MantraMacroRecorder-*`) to it with a 301, writes the version and the size into `<span id="app-version">` and
  `<span id="app-size">` of index.html, runs the SEO kit with `--download download/MacroRecorder.dmg`, checks no versioned
  name is left on the page, and deploys with wrangler. To publish the current version again without building:
  `tools/deploy_site.sh` (the DMG in build/ must exist).
- The check after a release: `curl -sI https://macrorecorder.markobosko.org/download/MacroRecorder.dmg` answers 200 and the page shows
  the new version.
- 1.11.2026: v8 put behind the fixed address, live checked: 200, the same bytes as build/MantraMacroRecorder-8.dmg (1366077), MantraMacroRecorder-8.dmg → 301, the page says Version 8.

## v9 (1.11.2026): Run runs an executable

`Run "/path/script.sh [args]"`: an executable file (not a folder or .app) is started as a process, as AutoHotkey's Run
does; documents, apps and addresses open as before (Engine.swift run). For Elevate Media Project Monitor's ▶ FINISH
macro, which opens iTerm with a command instead of typing into it. Published v9 (DMG + page).

## 2.11.2026 (v9 → v11)
- v10: `AX.swift`, inbox `ax-read` / `ax-press` / `ax-quit`, the Accessibility half of the common Star API (STAR_API).
- v11: `PageCapture.swift`, `CapturePage` / `macro capture-page`: the whole page as one picture (shots wait until the
  picture stands still, the overlap is found on 96-column row signatures near the expected scroll, pieces laid over
  each other's 4 edge rows). Tested on WhatsApp Web's chat list: 70 shots, 880×57432 px, clean joins. Published v11.

## 3.11.2026 (v12 → v13)

- v12 (2.11.2026, built then, committed 3.11.2026): `macro ax-focus-end "<app>" [role] [n]` focuses the n-th control of a
  role with the cursor at the end (for "he only pastes the key").
- v13: `capture-window`, `capture-screen`, `capture-rect` (app/Capture.swift, Inbox.swift, tools/macro). Every session
  captures through these (MANTRA_MANIFEST macro-recorder.md, capture section). Published to macrorecorder.markobosko.org.
- Next if needed: capture a window's region only; a short frame burst (N frames, bounded) for a moving window.

## 3.11.2026 close, v14–v16
- Triggers: settings.json "triggers" {name: {key, mods, on}}, bound in Engine.bindKeys as Carbon hot keys; inbox
  `trigger: <name> | <key> | on|off`; CLI `macro trigger`. First one: "F1 Claude dictation" on F1 (on).
- v15: Overlay writes beside the status item (dot + text), no panel; spinner = "…".
- v16: AXClick "App", "label" (AX.center + a real click, pointer restored). build.sh restarts the app (old/new pid).
- Site macrorecorder.markobosko.org deployed by build.sh (v16 dmg); release v16 Latest.

## 8.11.2026, v18
- The top of the window (Marko: "drop-down menu with all the macros ... load, unload, edit, shortcut key ... only use F keys ... also none"): section MACRO under the first row: one drop-down with every macro (its key and "(unloaded)" beside the name), then LOAD (in the player, its key plays it; green while loaded), UNLOAD (out of the player, its key does nothing; the key is kept for the next LOAD), EDIT, and KEY: NONE / F1 … F12. The key lives in settings.json "triggers", never in the script (Engine.loadForTop / unload / setFKey; a recording must be EDITed into a script once before it can have a key).
- First GitHub workflow (.github/workflows/build.yml from MANTRA_MANIFEST mac-swift.yml); build.sh takes SIGN and NO_INSTALL=1. From now on: push, GitHub builds, the Mac installs the release zip and signs it "Mantra Apps".
- 9.11.2026, v20: window moving and arranging (app/WinMgr.swift, from Rectangle, MIT, THIRD_PARTY/). Commands in docs/SCRIPT.md "Windows: move and arrange".
- 13.11.2026: v24 built by GitHub (green, run 43470037253, release v24 Latest, NOT yet installed or relaunched: Marko was using the Mac): THE INPUT LOCK, a port of the phone's Lock.kt (app/Lock.swift). Every script that runs (macro do, macro run, slots, keys, a played recording, any inbox script) takes the lock for its length and lets it go at the end; the bar sits under the menu bar on every display (CLAUDE · 0:42 left · name, or MACRO when Marko started it; TAKE OVER at the right); an active event tap (.cgSessionEventTap, .defaultTap) swallows his mouse, scroll and keys, the macro's own events carry eventSourceUserData MACRO_MARK and pass (CGEvent.markedPost() in every place the engine posts); TAKE OVER or Escape held 1 s = overridden: the macro stops at its next step with "overridden by Marko", Claude's new runs are refused, the orange blob GIVE THE MAC BACK TO CLAUDE gives it back. `macro lock "<text>" [seconds]`, `macro unlock`, `macro lock-status`, `macro request "<what>"` and 127.0.0.1:8829 (GET /status, POST /lock /unlock /through /request) like the phone. BlockInput On/Off maps to it. Watchdog: lifted after run + 30 s (estimate x2 + 30), never beyond 10 minutes. Without Accessibility it does not block and says so. Not tested on the real Mac yet: see LESSONS 48.
- 13.11.2026: v25: the lock bar's text and TAKE OVER are one group centred on the screen's centre line (text a fixed 420 pt, time in monospaced digits, cap-height centred); the blob GIVE THE MAC BACK TO CLAUDE / CLAUDE ASKS FOR THE MAC takes exactly TAKE OVER's screen, centre, size (236x22) and shape, not draggable (eye trace, MANTRA_MANIFEST alignment.md). Panels are titled "Macro Recorder input lock bar/blob", sharingType .readOnly, window layer 25 (.statusBar), owner "MacroRecorder".
- 13.11.2026: v26 (Marko: "Everything is bottom center"): the lock bar sits at the bottom of every screen, just above the Dock (visibleFrame.minY), text and TAKE OVER one centred group; the blob takes the same bottom-centre spot and size. Supersedes the "under the menu bar" placement of v24/v25.
- 14.11.2026: v27, THE ONE GUARD (Marko: "this guard should be available for any action happening by Claude or any of my star apps ... When you finish, I want to have it back. Same prompt where I was. And even if I touch something during the block, you should catch it and write it down"). Cause found first: the Keyboard and Mouse Router (8870) that `macro` called was never installed, so every call "ran as before" unguarded; firefoxctl and wa_remote.py never asked for any guard; `browsingContext.activate` fronted Firefox and his typing went into the WhatsApp box. Now the lock here IS the guard: `app/Guard.swift` (GuardBook) snapshots the front app, its focused window, focused element and caret when the lock comes on, records every swallowed key (keycode, modifiers, characters) and click, and when it lifts (end, linger, TAKE OVER, watchdog) raises the app and window, re-focuses the element, restores the caret and replays his keys there in order (⌘ only A Z X C V ⌫ arrows; ⎋, ⌃C, ⌃D never), clicks noted only; if his app will not come front, nothing is typed and his text goes to the clipboard. Notice "3 s held · 17 keys replayed into iTerm2", log ~/.mantra_macro/guard_log.jsonl, GET /last. Lock.swift: owner queue (POST /lock {text,seconds,owner,pid,restore} answers busy for another holder; nested same owner; POST /unlock {owner,linger_ms}), the holder's pid watched (gone = lifted), the blobs free the Mac instead of re-locking ownerless. Client `tools/guard.py` = `guard` on the PATH (run/begin/end/status/last/log/wait-idle, Python `guard.held()`): waits until he is still 1.5 s (max 6 s), queues, kills `guard run`'s command on TAKE OVER (exit 130). `macro run|do|click-text` take it (2.5 s linger), `macro lock/unlock` are guard begin/end. Wired: firefoxctl activate/open, wa_remote.py (all page commands; draft/send refuse without it), chrometabs go/open, the whatsapp-web skill's wa_locked.sh. Test: tests/test_guard.py (new iTerm2 window with `cat -u`, new TextEdit doc): 4/4 PASS on the real Mac, 17 keys replayed exactly, front back; queue, holder-gone and a live `firefoxctl activate` checked. Built by GitHub (run 43580426995, green), release v27 Latest, installed, signed Mantra Apps, relaunched.
- 15.11.2026: v28, the lock for a holder that owns the keyboard (Talk Mode (Mantra) v11's SPACE MODE): POST /lock {owner, text, keys: "pass" (keys are not swallowed or recorded: the holder's own tap takes them), plain_bar: true (the bar shows the holder's sentence alone, as wide as it needs), blob: false (TAKE OVER / Escape end it straight to off, no GIVE THE MAC BACK blob), esc_hold: 2 (seconds Escape is held), beat: 5 (the watchdog: no POST /beat {owner} for 5 s = the holder hangs, the lock lifts; hard limit then 2 h)}; GET /status has `ended` (unlock, takeover, escape, heartbeat, holder-gone, time) and `options`. `--bar-shot <png> "<text>"` draws that bar off screen. The bar is built by one function (makeBar) for the lock and the shot.
- 16.11.2026: v29, PAUSE / RESUME (Marko: "All our tools need to be paused at the same time and need to have this kind of API calls to be stopped."). app/Pause.swift (PauseGate): `macro pause [who]`, `macro resume [who]`, `macro pause-status` (prints paused|running, exit 0); POST 127.0.0.1:8829/pause {by}, POST /resume, GET /pause {"paused", "state", "playing", "held_at_step", "queued", "since", "by"}; inbox `pause:` / `resume:` / `pause-status:` answered at once even while a macro runs; menu bar menu "Pause macros / Resume macros", icon and text PAUSED in orange. While paused: MacHost.check() and every Sleep hold at the step boundary (the short waits inside a click, drag or key never pause), a Sleep keeps its remaining time, Run/WinActivate/MenuSelect/Win* wait too; the inbox keeps new files queued (the CLI does not count its timeout while ~/.mantra_macro/paused exists); runScript refuses keys/slots/PLAY; a new guard holder (POST /lock) is answered busy+paused and guard.py waits for RESUME however long. A lock that is on at PAUSE gives Marko his place and held keys back (GuardBook.finish "paused") and its tap lets everything through, bar "PAUSED · your Mac is yours until RESUME"; watchdog, countdown and Escape-hold are frozen; RESUME adds the paused time to the deadline, writes his new place down (GuardBook.begin), fronts the macro's app again and swallows again. Never SIGSTOP the app. The state survives a restart (the file). Registered in ~/.config/claude-control/tools.json as "Macro Recorder" (cmd entries). Updater.swift (kits/mac-updater) added: asks to update at start. Built by GitHub (run 43856043143, green), release v29 Latest, installed, signed Mantra Apps, relaunched (pid 807 → 35413). Test (screen locked, harmless FileAppend macro): 8 steps of 1 s, paused after step 4, held 5.5 s (status paused, held_at_step true, lock on and paused), a second `macro do` queued (queued 1) and did not run, RESUME: steps 5-8 continued at the same 1 s rhythm, the queued one ran, both CLIs answered ok without timeout. Not tested by hand: his keys passing under a paused lock, the orange PAUSED in the menu bar (screen was locked).

## v31 (19.11.2026): exact file rename for generic downloads

`macro file-rename "<source path>" "<new filename>"` is a new Macro Recorder command for a just-saved file whose site-generated
name is generic. It only accepts a regular file, keeps the file in the same folder and preserves the extension; it refuses
an existing destination and verifies that the source disappeared and the destination retained the same byte count.
The save-dialog workflow uses existing `capture-screen`, `ax-read`, and `ocr` before pressing Save, then reads the dialog
back and verifies the exact output. `tests/FileRenameTests.swift` passes all 9 checks. `NO_INSTALL=1 SIGN=- ./build.sh --no-publish` builds v31 successfully.
GitHub run 44547780398 passed and published Macro Recorder v31 Latest:
https://github.com/markoboskoauroville/MANTRA_MACRO/releases/tag/v31. This session did not install v31 locally.
The combined test script runs the 9 rename checks first, then stops at its existing `Script.swift` compile errors
(`PageCapture`, `Pictures`, `AX`, and `InputLock` are not included in that test command); that unrelated harness was left
unchanged.

## Menu-bar hover card and pipes (v30, 16.11.2026)
Marko: "with all my apps on the menu bar, make a comprehensive pop-up menu. When I hover over, I want to see what is it and what is it doing." and "for my apps always make a pipes before and after so I know where one app ends and other begins." `app/HoverCard.swift` is the shared kit file (MANTRA_MANIFEST kits/menubar-hover, rule modules/menubar-hover.md): hovering the item about 0.4 s shows a card with name, what it is, state and live lines; a thin grey pipe stands before and after the visible title. The app supplies its lines in the `HoverCard.attach(...)` closure. Test without a mouse: launch with `--hovercard-shot`. Change the lines in the app; change the module only in the kit.

## v32 (22.11.2026): the text blob
Marko asked for it word for word 22.11.2026 (momentaryupdates.md). Files: app/BlobRules.swift (pure: clean, duration, wrap, stack,
done gate, placement, screen index), app/BlobPanel.swift (the window: never key or main), app/Blob.swift (BlobCenter, BlobView,
the focus-screen rule), hooks in Lock.swift (`off()` -> lockReleased, `engage()` -> lockTaken for CLAUDE locks; routes POST /blob and
GET /blobs in LockServer), `--blob-shot` in App.swift, `macro blob` in tools/macro. Tests: tests/run_blob_tests.sh, a step of
.github/workflows/build.yml before the build. Nothing was removed: every earlier command and control stays.
Install: `gh release download v32`, unzip into /Applications, `codesign --force -s "Mantra Apps"`, same bundle id
community.auroville.macrorecorder, so no permission is asked again. Not proven: how the blob reads over a full-screen app on each screen.
v33 (22.11.2026): quit refused while the input lock is held (`applicationShouldTerminate`, covers menu, OFF, Apple event, ax-quit); blob ✕ ("Close blob: <text>") and sticky blobs answer `macro ax-press`; Queen's skill tell-marko-on-screen (groq_ai_studio) runs `macro blob`.

## v34 (25.11.2026): the input guard as a lease, the bar always seen
Asked word for word in momentaryupdates.md (25.11.2026). Root causes with evidence: (1) the bar existed but was never on screen
because the app was hidden (launched hidden at login, AXHidden true): CGWindowList listed both bars without kCGWindowIsOnscreen,
screenshots of both displays showed no bar; unhiding the live process through AX made a blob appear at once. (2) workers held
`guard begin --seconds 180` across their thinking (guard_log: 257 s and 197 s held for a few seconds of clicks), and a worker
that ends without `guard end` inside a long-lived Claude process is never "gone". (3) keys replayed into Chrome: his app was taken
as the app in front at lock time, which the worker had already changed.
Changes: Lock.swift (lease 4 s idle / 60 s cap renewed once / 90 s watchdog, ownerPids, FIFO queue, POST /ping, POST
/release-all off the main thread, ⌃⌥⌘Esc, stale marker ~/.mantra_macro/lock_held, bar canHide false + screen-saver level +
on-screen check every second + rebuild on display change, bigger bar, AX press on TAKE OVER and the blob, status: lease, queue,
bar, front_now), Guard.swift (HandTracker: his last real touch; keys after an app switch to the clipboard; verified give-back;
holder re-front within 2 minutes; logLine), App.swift (startupCheck, HandTracker, screen observer, unhide at start), canHide false
on BlobPanel, Overlay, HoverCard. tools/guard.py (ping, release-all, run(), clear messages and exit codes), tools/guarded,
tests/test_lease.py. Docs: MANTRA_MANIFEST modules/input-guard.md, skill macro-skills.
Install: `gh release download v34`, quit the old app with `macro ax-quit` after `/status` says lock off, unzip into /Applications,
`codesign --force --deep -s "Mantra Apps"`, `open -g -a "Macro Recorder (Mantra)" --args --login` (as at login: no window, no
permission prompt; settings, macros and the PAUSE state live in ~/.mantra_macro and come back by themselves).

## v41 (28.11.2026): the Dashboard and the run log
New files: `app/Dashboard.swift` (RunLog, the rows, PLAY/PAUSE/STOP, the /dashboard API) and `app/DashboardView.swift` (the window). Touched:
`Engine.swift` (a `source` on every run, per-job pause `MacHost.paused` / `Engine.pauseRun` / `resumeRun`, run_start / run_end lines, hotkey
paused check), `VisualTrigger.swift` (a `paused` set, the score, trigger_fired line), `Script.swift` (ClickImage reports its score and point
through `ScriptHost.noteImageClick`), `Lock.swift` (route /dashboard*), `App.swift` (menu item "Dashboard (N watching)" updated every 0.5 s,
`_ = Dashboard.shared.launched`), `Inbox.swift` (source "inbox"). settings.json is untouched by the update: a trigger that was on stays on until
Marko presses STOP in the Dashboard. The first row on the day of release was "Auto Keep Button", WATCHING, left on on purpose.
Install as for v34 above: `gh release download v41`, unzip into /Applications, `codesign --force --deep -s "Mantra Apps"`, `open -g -a "Macro Recorder (Mantra)" --args --login`.
v42 (28.11.2026): the Dashboard window kept its own size (v41 grew to 3600 px: `NSHostingView.sizingOptions = []`), and it says when the app-wide PAUSE is on
(a RESUME button; the menu item reads "Dashboard (1 watching, ALL MACROS PAUSED)"): a trigger shown WATCHING does not fire while the app is paused.

## v43 (28.11.2026): CAPTURE in every action dialog, edit mode, the script view as a code editor, bug check
Files: `app/InputCapture.swift` (InputCapture, CaptureButton, ScriptKeys, ArgList), `app/ScriptView.swift` (colours, tokens, indentation, CodeLineView),
`app/RecorderView.swift` (ActionForms, one dialog for insert and edit, edit-mode switching, the list's keys), `app/UIApi.swift` (POST /ui/*, see README), small
changes in Keys.swift (`KeyCapture.start(... timeout:)`), Engine.swift (rename/trash move the F key, stop cancels a capture), Lock.swift (route /ui), App.swift (VERSION 43).
Choice for unsaved changes in a line that is left: they are applied to the script in memory. Read README "The script view as a code editor" and LESSONS 9 to 18 before touching the dialogs.
Not proven by hand (a session cannot press a key or click for Marko): every CAPTURE, ↑ ↓ ⌥↑ ⌥↓ Return Delete in the list, the click swallow. Seen by screenshot: the script view, the key dialog, the click dialog.
Install as for v34: `gh release download v43`, unzip into /Applications, `codesign --force --deep -s "Mantra Apps"`, `open -g -a "Macro Recorder (Mantra)" --args --login`. The app was in its app-wide PAUSE and the visual trigger "Auto Keep Button" was left on (Marko stops it in the Dashboard): an update must not change either.

## v45 (30.11.2026): the top row of keys as macro actions, key replacement, AUTO-RUN
v44 (the code editor, blank window) was REVERTED on main (4 revert commits); its diff stays in claude-code SESSIONS/2026-11-28_macro_recorder_v44_wip.patch
and in history (c9cb129 and before): a later session re-applies it with `git revert` of the reverts and finds the drawing fault. v45 = v43 + this.
New: app/FunctionKeys.swift (FnRow, MacBacklight, KeyRemap). Touched: Engine.swift (bindKeys splits Carbon / tap, hotkeyFired, AUTO-RUN, learnKey,
makeKeyReplacement), Store.swift (settings "autorun", keyLabel), Script.swift (FnKey), RecorderView.swift (the KEY / AUTO-RUN bar, Misc menu, list tag),
Inbox.swift + tools/macro (fn, fn-list, fn-key, autorun, keyremap), Lock.swift (GET /keyremap, POST /fn), Dashboard.swift (row detail), App.swift (rearm).
NOTE: Window.swift (AdvancedView, the v18 chooser) is not shown anywhere since the v4x RecorderView; the main window is RecorderView.
Built by GitHub, release v45 Latest, installed with "Mantra Apps", relaunched with --login (settings.json unchanged by the update).
Tested with synthetic events (twice: v45 run 46437630580 and the final run 46439923253, both green; after the relaunch AUTO-RUN re-armed both keys by itself) (README "The top row of keys"): system-defined brightness up/down and keyDown 144 replaced (keyboard light 0 → 6 → 12 % and back,
display stayed 100 %), ⌃⌥⌘F12 replaced while plain F12 passed, FnKey through POST /run (background job, no lock), `macro fn`, POST /fn, a wrong name refused.
Levels restored (keyboard light 0, display 100 %). Not proven by hand: the real Fn+F1/F2 on his MacBook (which form it sends is handled both ways),
dictation and do-not-disturb (posted key codes 176/178, unproven), the feel of hold-to-repeat.
Install as for v34: `gh release download v45`, unzip, `codesign --force --deep -s "Mantra Apps"`, quit when /status says lock off and runs [], `open -g -a "Macro Recorder (Mantra)" --args --login`.

## v46 (5.12.2026): the input lock is uninterruptible, with rails
Marko, 5.12.2026: "make sure when Macro Recorder is working or clicking, my inputs are disabled so I cannot stop it. It needs to
do its work without me ever stopping it." (A comic-art worker saved Gemini images; his mouse and keys interfered and he clicked
Save himself.) Lock.swift: a stray key or click never ends a lock: Escape does nothing (only a holder that sends esc_hold), the
bar's button reads HOLD 3 s TO STOP and must be held 3 s (an AX press stays immediate). Ways out: ⌃⌥⌘Esc (the tap's press at once;
the hardware key state as a backup, held 1 s since v47), STOP held 3 s, POST /release-all (`macro release-all`, `guard release-all`), a
locked screen, the watchdog. Watchdog: a run gets its known length with room, at least 60 s, or its own `; max-hold: N`
(MACRO_MAX_HOLD=N for `macro do`); a guard lease 60 s renewed once to 90 s, or `max_hold` N (`guard begin --max-hold N`); nothing
beyond 300 s (runs were 600 s until v45). The watchdog and the emergency STOP the runs that use input (Engine.stopInputRuns), so
nothing clicks on unguarded. Never engaged on the lock screen / login window (refused, logged, runs refused); over Secure Input
only the mouse is held (keys are hidden from every tap by macOS). A run ends its lock after a 0.3 s settle. guard_log.jsonl lines
carry caller and end (done / watchdog / emergency / takeover / crash / screen-locked / refused). GET /status: holder,
watchdog_left, emergency, escape_ends, refused, secure_input. `macro status` (= lock-status) and `macro release-all` over HTTP.
MACRO_SKILLS macdialog takes the guard before waiting for the panel.
Tested on the installed v47 (5.12.2026, scratchpad locktest.py, events posted with a test marker, harmless only): his mouse and
Shift swallowed; max_hold 3 watchdog lifted it; Escape held 1.8 s did not end it; posted ⌃⌥⌘Esc released in 0.06 s; nested same
holder held through one unlock, a second holder queued; a short click on STOP did nothing, STOP held 3.4 s ended it; a `macro do`
with MACRO_MAX_HOLD=3 and a long Sleep was stopped at 3 s (run_log "stopped"); kill -9 while held left no tap, events passed, the
restart logged "crash" (on v46). NOT tested (no hands): real keyboard ⌃⌥⌘Esc against the system's ⌥⌘Esc Force Quit, Touch ID /
power key locking the screen during a hold, Secure Input. v47 build: https://github.com/markoboskoauroville/MANTRA_MACRO/actions/runs/47507489656


## v48 (5.12.2026): no message when the lock ends
Marko: "unnecessary is the pop-up that I can use my computer. I can see when Macro is using my computer and that's enough. When
the banner is not there, I know I can use it." Removed: the automatic "You can use the computer now" blob (BlobCenter.lockReleased
is a no-op; `macro blob` itself stays for sessions), the menu-bar overlay notices at the end of a lock (watchdog, cap, heartbeat,
⌃⌥⌘Esc, keys-replayed summary, refused on lock screen) and at the end of a run (done, overridden, error: now only the window's
note and the run log). Kept: the bar while the lock is on, and the Accessibility-missing notice (it needs his action).
Everything stays in ~/.mantra_macro/guard_log.jsonl and run_log.jsonl.

## The attention frame: `needmarko` (5.12.2026, tools/needmarko.py, no compile)
Marko: "Anything that needs my attention, anything I need to do, you need to put in one frame. The top of the frame ... my task,
what I need to do and why." and "You need to pop up in the BenQ window ... We do one spoon at a time. We don't miss anything."
`needmarko --do "..." --why "..." [--app A] [--window-title T] [--profile P] [--tab T] [--point X,Y] [--wait-for CMD] [--timeout S]
[--who W] [--id ID] [--steps file.json] [--once] [--no-wait]`; `update|next|done|cancel|wait|status <id>`, `list`, `log`.
A pyobjc daemon (started by the first call, exits 30 s after the queue is empty, never at login) is the only drawer: four
orange edge panels around the window (ignoresMouseEvents) and a dark bar inside the frame at the top (guard colours ORANGE/BARBG,
the only panel that takes clicks: Done, Not now), optional ring (click-through). The window is moved with `macro win-move` onto
the external display (built-in when none), fronted by `guard run --no-restore -- macro do WinActivate` (the guard otherwise gives
his old app back), and put back (`win-move` to the saved frame, re-minimised, his previous app fronted) at the end. Queue:
~/.mantra_macro/needmarko/queue.json under flock, one item shown at a time, Not now = back of the queue + 10 min, a new item
waits while the input lock is on, items survive a restart. Log log.jsonl; daemon.out. Tested 5.12.2026 on the BenQ: message
panel, TextEdit frame + ring, a macro click through the ring typed into TextEdit and the --wait-for closed it, window and
frame restored, steps + update + next, two items one after the other; Done pressed by Marko's own hand twice.
5.12.2026 night: the tool refuses a target it cannot see. `--app` required (browsers: +`--tab`/`--window-title`), `--no-target "<reason>"`
for plain panels, `--see "<words>"` (screencapture + Vision OCR, ring on the found text), `needmarko check <options>` (OK or
`TARGET NOT ON SCREEN: ...`, exit 3), re-check every ~10 s while showing, result word `target-lost`. Env for tests only:
NEEDMARKO_TEST=1 (no speech, no moving/fronting), NEEDMARKO_RECHECK=<s>. Why: a Suno human-check frame sat 20 min for a page on the cloud VM.
Next (v50 or later): the drawing moves into the app (the guard's overlay module), needmarko stays the client.

## v50 (11.12.2026)
Marko: "the shortcut Ctrl+Alt+Cmd+F1 does not darken the screen of BenQ ... It darkens a little bit but not completely." The night chord set only the BenQ's DDC luminance to 0, and its lowest backlight is still bright. Now it also saves each external monitor's DDC contrast, sets it to 0 and gives it back (night.json gains extContrast). Tested with `macro fn night`: BenQ read back luminance 0 / contrast 0, then 100 / 50. Screen Brightness Darkening the Screen (DARKEN_THE_SCREENS) still registers the same key; Macro Recorder takes it first (its log ends 2.12.2026).

## 14.12.2026: v52, copper menu-bar icon
Marko: "make macro recording icon on the menu bar also in the color of copper." Idle icon tinted COPPERC #e8a07a (Pause.swift), via the existing contentTintColor timer in App.swift; red/green/orange states unchanged. Install as for v51 (`gh release download v52`).
v52 also: no pipes on the Macro Recorder menu-bar item (Marko 14.12.2026: remove the pipes between AAM and Macro Recorder icons).

Installed 15.12.2026 in /Applications (the version before: ~/Backups/INPUT_TAPS_2026-12-15).

## v55 (22.12.2026): the tutorial look, `guard begin|run --tutorial`
Marko: "There should be a circle around the mouse, red circle and that's it. So I know it's tutorial and I'm blocked from touching
the screen, but it's not blacked out." app/CursorRing.swift: a click-through panel one level above the bar, 56 pt red ring, 4 pt line,
follows the pointer at 60 Hz, pulses at each marked mouse-down (seen in the tap). InputLock.syncRing turns it on and off from the
didSets of state, pausedAt and tutorial. POST /lock {tutorial: true}; GUARD_TUTORIAL=1 (also `macro do|run`, "; tutorial" in a script);
/status: look, looks, ring. /spotlight is refused during it. The dark spotlight is unchanged and the default.
Test: `python3 tests/test_tutorial.py` (about 20 s, safe with chats open: its only foreign key is Ctrl-D, never replayed).
Installed 22.12.2026 by the app's own updater; v54 kept in ~/Backups/MACRO_RECORDER_v54_2026-12-22.
Alt+click in Blender (found on v54): closed by v56 (held form) and v58 (`!{Click}`), see the top.

## v57 (23.12.2026): an infinite frame no longer takes the app down
Found by Q36: v56 went down on `macro ax-tree` of a filled Mac Cleaner list. Cause, from the system log (07:31:05, SIGABRT):
NSInvalidArgumentException "Invalid number value (infinite) in JSON write" in LockServer.answer; `try?` does not catch an
Objective-C exception. No crash report was written because ReportCrash could not reach osanalyticshelper on this Mac: look in
`/usr/bin/log show` for the process, not in DiagnosticReports. Fix: app/JSONSafe.swift encodes every /ax and general HTTP answer
(infinite or NaN = null); AXApi.frame returns nil for a frame that is not finite, so the element comes without "frame".
Tests: tests/JSONSafeTests.swift (workflow), `python3 tests/test_ax_infinite.py [--app "<app>"]` (live, macro-recorder lease).
Installed 23.12.2026 by hand from the release; v56 kept in ~/Backups/MACRO_RECORDER_v56_2026-12-23. Live: own window 3 of 3, Mac Cleaner v3 System Junk list (18 GB, 219 elements) 3 of 3, same pid. On a very busy Mac (load 120) a tree can stop at its 10 s limit and says "truncated".

## v77, 28.12.2026: a lock without its bar (queue TK9)
Marko, 28.12.2026: during a take only the text in the middle, the whole screen 50 % dark. TakeOver draws both (TAKEOVER_PRIVATE mark.py).
- POST /lock {bar: false}, or GUARD_BAR=0 for tools/guard.py: no bar on any display. Without it nothing changes. It belongs to that one lock.
- Ways to stop it then: ⌃⌥⌘Esc, `macro release-all`, the watchdog, a locked screen. The bar's HOLD 3 s button is gone with the bar, so only a holder
  that itself shows him how to stop may ask for this.
- Such a lock keeps what is clicked or named (AXApi.spot, focusPoint, POST /spotlight) as `hole` in GET /spotlight, with `active` false and no dark
  panel (Spotlight.keepTarget). A click then waits 0.28 s so the holder can show it. A lock with a bar and --no-dim keeps no target, as before.
- Tests: `~/.pyenv/versions/3.10.14/bin/python3 tests/test_no_bar.py` (6 tests, about 16 s). tests/lockhost.py runs the lock alone on port 8899 with
  a home of its own, beside the installed app: use it for any test of the lock that must not touch the running one.
- NOT tested: the keys by his hand, the chord read from the key state (1 s), PAUSE and RESUME without a bar, the screen locked during such a lock.
