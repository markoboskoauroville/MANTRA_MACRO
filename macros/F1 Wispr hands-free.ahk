; no-dim
; F1 = Wispr Flow hands-free (Command+Control), his keyboard has no Fn (Marko, 23.12.2026)
; Only while Wispr Flow runs and Vox to Txt does not (Vox running: F1 is Vox's).
if WinExist("Wispr Flow") && !WinExist("Vox to Txt")
    Send "{LWin down}{LCtrl down}{LCtrl up}{LWin up}"
