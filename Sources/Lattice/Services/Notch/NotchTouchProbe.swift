// SPDX-License-Identifier: GPL-3.0-or-later
// TEMPORARY developer probe: what a touchscreen finger sends. Remove once
// touch input is understood.

#if LATTICE_DEVELOPMENT
import AppKit
import CoreGraphics

enum NotchTouchProbe {
    private static var tap: CFMachPort?
    private static var monitors: [Any] = []

    static func describe(_ event: NSEvent, _ origin: String) -> String {
        var text = "\(origin) type=\(event.type.rawValue) subtype=\(event.type.isMouseLike ? String(event.subtype.rawValue) : "-")"
        text += " win=\(event.windowNumber) loc=\(NSEvent.mouseLocation)"
        if event.type == .directTouch || event.type == .gesture || event.type.rawValue >= 29 {
            let touches = event.touches(matching: .any, in: nil)
            text += " touches=" + touches.map { "\($0.type.rawValue):\($0.phase.rawValue)@\($0.type == .direct ? $0.location(in: nil) : $0.normalizedPosition)" }.joined(separator: ",")
        }
        return text
    }

    static func start() {
        guard tap == nil else { return }
        let quiet: Set<UInt> = [NSEvent.EventType.mouseMoved.rawValue, NSEvent.EventType.flagsChanged.rawValue,
                                NSEvent.EventType.appKitDefined.rawValue, NSEvent.EventType.systemDefined.rawValue,
                                NSEvent.EventType.periodic.rawValue, NSEvent.EventType.cursorUpdate.rawValue]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .any, handler: { event in
            if !quiet.contains(event.type.rawValue) { NotchTrace.log(describe(event, "touchprobe global")) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .any, handler: { event in
            if !quiet.contains(event.type.rawValue) { NotchTrace.log(describe(event, "touchprobe local")) }
            return event
        }) { monitors.append(local) }
        // The raw stream, for event types AppKit's monitors leave out.
        let callback: CGEventTapCallBack = { _, type, event, _ in
            let raw = type.rawValue
            if raw != CGEventType.mouseMoved.rawValue && raw != CGEventType.flagsChanged.rawValue && raw != 0
                && raw != 10 && raw != 11 {
                let field = event.getIntegerValueField(.mouseEventSubtype)
                let under = event.getIntegerValueField(CGEventField(rawValue: 91)!)
                let handler = event.getIntegerValueField(CGEventField(rawValue: 92)!)
                var text = "touchprobe cg type=\(raw) subtype=\(field) at=\(event.location) under=\(under) handler=\(handler)"
                if raw == 22 {
                    text += " dy=\(event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)) dx=\(event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2))"
                    text += " phase=\(event.getIntegerValueField(CGEventField(rawValue: 99)!)) momentum=\(event.getIntegerValueField(.scrollWheelEventMomentumPhase))"
                }
                if raw == 29 || raw == 22, let ns = NSEvent(cgEvent: event) {
                    let touches = ns.type == .gesture ? ns.touches(matching: .any, in: nil) : []
                    text += " nstype=\(ns.type.rawValue) touches=" + touches.map { touch in
                        let place = touch.type == .direct ? "\(touch.location(in: nil))" : "n\(touch.normalizedPosition)"
                        return "\(touch.type == .direct ? "D" : "I"):\(touch.phase.rawValue)@\(place)"
                    }.joined(separator: ",")
                }
                NotchTrace.log(text)
            }
            return Unmanaged.passUnretained(event)
        }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                eventsOfInterest: CGEventMask.max, callback: callback, userInfo: nil)
        if let tap, let source = CFMachPortCreateRunLoopSource(nil, tap, 0) {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            NotchTrace.log("touchprobe started (cg tap on)")
        } else {
            NotchTrace.log("touchprobe started (no cg tap)")
        }
    }
}

private extension NSEvent.EventType {
    var isMouseLike: Bool {
        [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp,
         .otherMouseDown, .otherMouseUp, .mouseMoved].contains(self)
    }
}
#endif
