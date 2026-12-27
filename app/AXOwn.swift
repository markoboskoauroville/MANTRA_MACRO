// AXOwn.swift: v73 (27.12.2026). Accessibility on the app's OWN windows goes through the main thread.
// macOS answers an AX call on another app by a message to that app; on the calling app itself it runs AppKit right there, on the
// thread that called. /ax/*, the scripts and the window commands call from their own threads, so `macro ax-window "Macro Recorder
// (Mantra)" move ...` moved an NSWindow off the main thread and AppKit ended the app.
// These functions have the names of the system's and stand in front of them in the whole app: nothing at the callers changes, and
// a new caller is covered too. Another app's element (and the system-wide one, pid 0) is asked on the caller's thread as before:
// a hung app must never hold our main thread.
import AppKit
import ApplicationServices

enum AXOwn {
    static func on<T>(_ e: AXUIElement, _ f: () -> T) -> T {
        if Thread.isMainThread { return f() }
        var p: pid_t = 0
        AXUIElementGetPid(e, &p)
        return p == getpid() ? DispatchQueue.main.sync(execute: f) : f()
    }
}

@discardableResult func AXUIElementSetAttributeValue(_ e: AXUIElement, _ n: CFString, _ v: CFTypeRef) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementSetAttributeValue(e, n, v) }
}
@discardableResult func AXUIElementPerformAction(_ e: AXUIElement, _ n: CFString) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementPerformAction(e, n) }
}
@discardableResult func AXUIElementCopyAttributeValue(_ e: AXUIElement, _ n: CFString, _ v: UnsafeMutablePointer<CFTypeRef?>) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementCopyAttributeValue(e, n, v) }
}
@discardableResult func AXUIElementCopyParameterizedAttributeValue(_ e: AXUIElement, _ n: CFString, _ p: CFTypeRef, _ v: UnsafeMutablePointer<CFTypeRef?>) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementCopyParameterizedAttributeValue(e, n, p, v) }
}
@discardableResult func AXUIElementCopyAttributeNames(_ e: AXUIElement, _ v: UnsafeMutablePointer<CFArray?>) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementCopyAttributeNames(e, v) }
}
@discardableResult func AXUIElementCopyParameterizedAttributeNames(_ e: AXUIElement, _ v: UnsafeMutablePointer<CFArray?>) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementCopyParameterizedAttributeNames(e, v) }
}
@discardableResult func AXUIElementCopyActionNames(_ e: AXUIElement, _ v: UnsafeMutablePointer<CFArray?>) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementCopyActionNames(e, v) }
}
@discardableResult func AXUIElementIsAttributeSettable(_ e: AXUIElement, _ n: CFString, _ v: UnsafeMutablePointer<DarwinBoolean>) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementIsAttributeSettable(e, n, v) }
}
@discardableResult func AXUIElementGetAttributeValueCount(_ e: AXUIElement, _ n: CFString, _ v: UnsafeMutablePointer<CFIndex>) -> AXError {
    AXOwn.on(e) { ApplicationServices.AXUIElementGetAttributeValueCount(e, n, v) }
}
