
v22 (9.11.2026): the LAYOUTS section is a drop-down (RECALL A LAYOUT, newest first): picking a name runs it, its Delete submenu removes one; NEW stores the windows as they are now under today's date (d.m.yyyy, a second one " 2"); `macro layout new`; a layout file whose name starts with _ is hidden from the list.

## The input lock (v24, 13.11.2026)

Every script that runs takes the input lock for its length, whoever started it (Claude, Queen, Marko): a bar under the menu
bar says `CLAUDE · 0:42 left · <macro name>` (`MACRO` when Marko started it), his mouse, scroll and keys are swallowed, and
TAKE OVER (or Escape held for one second) gives the Mac back; the macro stops at its next step ("overridden by Marko").
`BlockInput "On"` makes sure the lock is on, `BlockInput "Off"` lifts it for the rest of the run. A line `; lock-seconds: 90`
(or `MACRO_SECONDS=90 macro do ...`) sets the countdown; else it is estimated from the Sleeps and steps. Held across
several calls: `macro lock "text" [seconds]`, `macro unlock`, `macro lock-status`, `macro request "what for"`, or POST
127.0.0.1:8829 /lock /unlock /through /request, GET /status (the phone's routes).

## The top row of keys (v45, 30.11.2026)

`FnKey "keyboard-light-up"` does what a key of the Mac's top row does: `brightness-down`, `brightness-up`, `keyboard-light-down`,
`keyboard-light-up`, `keyboard-light-max`, `keyboard-light-off`, `mission-control`, `launchpad`, `spotlight`, `dictation`,
`do-not-disturb`, `previous`, `play-pause`, `next`, `mute`, `volume-down`, `volume-up`. No mouse, no focus, no input lock.
A macro made of FnKey lines only, given a key, REPLACES that key: the key is taken before any app sees it and the function is
done instead (repeated while a step key is held). The key can be F1 … F12 (also with ctrl/alt/shift/cmd), a chord with
ctrl/alt/cmd, or a top-row key in its media form: `brightness-down-key`, `brightness-up-key`, `mission-control-key`,
`spotlight-key`, `launchpad-key`, `dictation-key`, `do-not-disturb-key`, `keyboard-light-down-key`, `keyboard-light-up-key`,
`previous-key`, `play-pause-key`, `next-key`, `mute-key`, `volume-down-key`, `volume-up-key` (with "standard F keys" on, that is
Fn + the key). AUTO-RUN on a macro = active whenever Macro Recorder runs: its key is armed at every start; a macro without a
key runs once, 5 s after the start. Quit the app and every key is the Mac's again.
