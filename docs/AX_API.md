# Macro Recorder: the accessibility API and the spotlight (v51, 13.12.2026)

Marko, 13.12.2026: "Please update, upgrade my macro recorder to use accessibility as much as possible. Instead of clicking on
the windows and doing it in a primitive way, it uses accessibility to do its tasks. Especially through API calls, you should be
able to control any app through macro recorder accessibility feature."

Any app on the Mac is driven through its Accessibility tree, by API. Three doors, one engine (app/AXApi.swift):

| Door | How |
|---|---|
| HTTP | `POST http://127.0.0.1:8829/ax/<verb>` with a JSON body, loopback only (GET works too, with `?app=...&role=...`) |
| CLI | `macro ax-<verb> ...` (tools/macro hands them to tools/macro_ax.py); `--json` prints the raw answer |
| Python | `sys.path.insert(0, os.path.expanduser('~/Developer/MANTRA_MACRO/tools')); import macro_ax as ax` (also `MACRO_SKILLS/tools/ax.py`) |
| Script | `AXPress`, `AXSetValue`, `AXGetValue()`, `AXMenu`, `AXType`, `AXWait` inside any macro (docs/SCRIPT.md) |

The old v10-v16 words stay as they were: `macro ax-read`, `ax-press`, `ax-quit`, `ax-focus-end`, `AXClick`, `MenuSelect`.
v81: `ax-press` obeys the refusals of `/ax/press` (one set of rules, app/AXGuard.swift): security and password dialogs, System Settings on
privacy and passwords, the WhatsApp app and password fields are refused; in a permission question of macOS only a whole label presses.
v82: `ax-focus-end`, `AXClick` and `MenuSelect` too, each as its /ax verb (focus, press, menu). Refused: AXClick gives 0, MenuSelect stops with the reason.

## The route of every action

1. **ax**: the element's own AX action or attribute. No pointer, no keys, no focus change.
2. **ax-frame-click**: a real click at the centre of the element's own AX frame, computed now (never remembered coordinates),
   only when the element is on a screen and not covered by another app; the pointer goes back.
3. **ocr**: its words read on the app's window (Apple Vision) and clicked, only when AX cannot find it at all.

Keys (`ax-type`) are a fourth, last route ("keys"): only after the field took no AX text, the app is brought front and checked.
Every answer says `"route"`. Routes 2 to 4 need input: the server answers `{"ok": false, "needs_input": true, "next": "click"}`
first; the client then takes the guard (Dispatcher keyboard lease, Marko first, his idle moment, the spotlight) and asks again
with `"fallback": "click" | "ocr" | "keys"`. The CLI and the Python client do this by themselves; `--no-fallback` stops at AX.

## Elements: queries and refs

- A **query** is any of `role`, `subrole`, `title`, `label` (title, description, value, identifier, help, placeholder, or the
  words of a static-text child), `identifier`, `value`, `description`, `help`, with `exact` (default: contains, ranked exact >
  prefix > contains, no case), `index` (the n-th match, from 1), `enabled`, `window` (index or title part), `within` (a ref),
  `menus` (search the menu bar and status items too), `focused: true` (the app's focused element).
- The short form `q`: `"Save"` (a label), `"role=button&title=Save&index=2"`, `"#identifier"`, `"ref:w0/3/1"`.
- A **ref** is the path from the app: `w0/3/1` = window 0, its child 3, that one's child 1. Roots: `wN` windows, `m` menu bar,
  `x` status items (AXExtrasMenuBar), `cN` the app's own children, `f` the focused window. A ref given WITH a query is checked
  against it; a stale ref is found again by the query. Prefer `identifier` when an element has one: it never moves.
- `app` is a name (exact, prefix, contains), a bundle id, `pid:123`, or `front`.

## Verbs

| Verb | Body (besides `app`) | CLI example |
|---|---|---|
| `GET /ax` | (none): the verb list, the version, whether Accessibility is granted | `curl -s 127.0.0.1:8829/ax` |
| `apps` | `all` (agents too) | `macro ax-apps` |
| `windows` | | `macro ax-windows TextEdit` |
| `tree` | query or `window`; `depth` (6), `max` nodes (800), `menus`, `flat` | `macro ax-tree Calculator --depth 4` |
| `find` | query; `limit` (20) | `macro ax-find TextEdit --role button --title Save` |
| `attr` | query or `window` (none = the app); `name` for one attribute | `macro ax-get Calculator "#Seven"` |
| `act` | query; `action` (AXPress, AXShowMenu, AXIncrement, AXDecrement, AXConfirm, AXCancel, AXRaise, AXPick, AXScrollToVisible, or any); `fallback` | `macro ax-do Calculator AXPress "#Seven"` |
| `press` | = act with AXPress | `macro ax-click Calculator "#Seven"` |
| `set` | query; `value` (text, number, true/false, `{x,y}`, `{w,h}`, `{x,y,w,h}`, `{location,length}`); `attribute` (AXValue) | `macro ax-set TextEdit "hello" "role=textarea"` |
| `focus` | query; `activate` (true) | `macro ax-focus TextEdit "role=textarea"` |
| `type` | `text`; query (none = the focused field); `mode` insert (at the caret, AXSelectedText) / replace / append; `fallback: keys` | `macro ax-type TextEdit "hello world"` |
| `menu` | `path` "File > Export > PNG" (or a list); `extras` true/false (status items / menu bar only); `list` | `macro ax-menu TextEdit "Format > Font > Bold"` |
| `window` | `op` raise, focus, move, resize, frame, minimize, unminimize, fullscreen, exit-fullscreen, toggle-fullscreen, close, zoom, list; `window`; `x y w h` | `macro ax-window TextEdit move --x 100 --y 120` |
| `wait` | query or `window` (none = the app is running); `until` appears / disappears / value / enabled / focused; `equals`; `exact` (true); `timeout` (10, max 600); `interval` (0.25) | `macro ax-wait TextEdit --title Untitled --timeout 5` |
| `observe` | query (none = the app); `notifications` (AX names, default a useful dozen); `seconds` (5, max 120); `first` | `macro ax-observe TextEdit --seconds 3` |
| `focused` | (none): focused app, window, element | `macro ax-focused` |
| `at` | `x`, `y` (screen points): the element under them | `macro ax-at 400 300` |

Answers: `{"ok": true, ...}` with `element` (role, subrole, title, description, identifier, value, enabled, focused, frame,
actions, children_count, ref). HTTP 200 ok, 404 not found, 403 refused, 408 a wait that timed out, 409 needs input or paused.
CLI exit: 0 ok, 1 failed, 2 usage, 3 not running, 4 timeout, 5 refused, 130 Marko took over.

## Safety

- **Refused always**: the WhatsApp app (WhatsApp is used only in Firefox), password fields (AXSecureTextField: never read, set,
  focused, pressed or typed into; the tree shows `"secure": true` and no value), and every write into security dialogs
  (SecurityAgent, coreautha, LocalAuthentication, universalAccessAuthWarn, CoreServicesUIAgent, Screen Time, tccd,
  authorizationhost, Keychain Access, Passwords, 1Password, Bitwarden, Installer; System Settings while a window shows Privacy,
  Security, Password, Users & Groups, Login, Touch ID or Lock Screen). The rules: app/AXGuard.swift.
- **A permission question of macOS** (UserNotificationCenter, "Allow ... to find devices on local networks?"): since v80 a button in
  it may be pressed: `macro ax-click UserNotificationCenter "Allow"`. Only `press` (or `act` with AXPress), only a button, by its
  whole label, by accessibility alone (no click, no OCR, whatever `fallback` says); with two questions open say `window` or `ref`.
  Refused when the dialog has a password field, or cannot be read to its end. The answer and the log line carry `dialog` (its text)
  and `button`. Read the text first (`ax-tree`): the app does not judge which question deserves a yes, the caller does.
- **PAUSE**: while Macro Recorder is paused every write answers 409 paused; reads still work.
- **The guard**: pure AX reads and AX actions on an element do not move the pointer or take focus and run without it. These
  take it: `focus`, `menu`, `window` raise/focus/fullscreen/close/minimize/unminimize/zoom, `set` of AXFocused/AXMain/AXFrontmost,
  and every fallback (frame click, OCR, keys). Real clicks and keys go through the engine (Engine.runScript): the input lock,
  PAUSE and MACRO_MARK hold as for any macro.
- Every write is logged in `~/.mantra_macro/ax_log.jsonl` (texts and values only as their length; a permission question with its text and the button).
- Limits: AX messaging timeout 3 s per app (`ax_timeout`), searches stop at 20 000 nodes or 8 s, tree at 800 nodes.

## Notes per kind of app

- Cocoa apps (TextEdit, Finder, Calculator, System Settings): everything works; identifiers are common.
- Chrome / Electron: the tree appears only when accessibility is asked for (Chrome turns it on for VoiceOver-like clients;
  setting `AXEnhancedUserInterface` or `AXManualAccessibility` true on the app helps: `macro ax-set "Google Chrome" true --attr AXManualAccessibility`
  with no query targets the app). Setting AXValue in a web field may not fire the page's input events: use `ax-type` (it
  falls back to keys when the value does not take).
- Menus: `AXPress` on a menu item often answers "cannot complete" while the menu closes; the API counts that as pressed.
- Status items (menu extras) belong to their own app (`Control Center`, `SystemUIServer`, or the app itself): `macro ax-menu "Control Center" --extras`.

## THE SPOTLIGHT and its clock (v51, 13.12.2026)

Marko: "While you are testing anything, you need to darken the screen and highlight only what you are testing ... First you
darken the screen, then you wait for two seconds so I can notice it, and then you start action." and "I need to have a
countdown ... lower right corner ... time going forward and then backwards going time, estimated time to finish."

- Every hold of the guard by Claude (guard begin/run, `macro do/run`, AX fallbacks) darkens every display (0.4 s fade to 78 %
  black, click-through). The first action waits until 2 s after the fade (`settle_ms` in the /lock answer; guard.py sleeps it;
  a macro run's player waits). Marko's own MACRO runs (his keys) are never darkened.
- A clear rounded hole with a thin orange outline sits on what is worked on and glides there (0.25 s) before every AX action
  and every click (the element under the click); window work = the window frame. A calm caption sits under it.
- Lower right of every dark screen (above the Dock and the bar; upper right when the hole is there): **ELAPSED** m:ss since it
  went dark, **REMAINING** m:ss to the estimate with the clock time it should end ("≈ 05:42"); past the estimate "+0:12 over" in
  grey; without an estimate "estimate unknown"; an optional step line ("step 3 of 7").
- The estimate: `guard run|begin --estimate N` (GUARD_ESTIMATE=N, MACRO_ESTIMATE=N for `macro do`), POST /lock `{estimate}`,
  POST /spotlight `{estimate, step}`, POST /estimate `{seconds, step}` (`guard estimate N --step "step 3 of 7"`). Default: the
  lock's own seconds. **Every worker passes --estimate.**
- At the end it fades out (0.4 s), THEN the guard gives his app, window, caret and keys back. TAKE OVER, ⌃⌥⌘Esc, release-all and
  PAUSE fade it out at once.
- `POST /spotlight` `{rect: {x,y,w,h}}` | `{app, window}` | `{app, q|ref|role/title...}` | `{caption}` | `{off: true}`;
  `GET /spotlight` (active, hole, clock lines, elapsed, remaining). CLI `macro spotlight "TextEdit|role=textarea"`,
  `guard spotlight 100,100,400,300`, `guard run --spotlight "Calculator|#Seven" --estimate 20 -- <cmd>`. Without a lock the
  spotlight is standalone and ends by itself after `seconds` (30).
- Skip it only for very short invisible jobs: `--no-dim`, GUARD_DIM=0, MACRO_DIM=0, a `; no-dim` line in a script, `{dim: false}`.
- The panels are kept out of screen captures where macOS allows it (sharingType none); MACRO_SPOT_CAPTURE=1 at launch makes
  them capturable (for tests and screenshots of the spotlight itself).
