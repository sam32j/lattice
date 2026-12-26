// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

#if LATTICE_DEVELOPMENT
import Darwin
import os
import QuartzCore

/// Developer builds only: timestamps for the island's Mission Control and
/// full-screen transitions, read with
/// `log stream --predicate 'category == "NotchTrace"' --level debug`.
enum NotchTrace {
    private static let logger = Logger(subsystem: "io.github.sam32j.lattice", category: "NotchTrace")
    static func log(_ message: @autoclosure () -> String) {
        let text = message()
        logger.notice("\(CACurrentMediaTime(), format: .fixed(precision: 3)) \(text, privacy: .public)")
    }

    private static var watch: CFRunLoopObserver?

    /// Reports every turn of the main loop that holds a frame up, until the watch ends.
    static func watchMainThread(_ name: String) {
        endWatch("again")
        log("\(name) began")
        var woke = CACurrentMediaTime()
        let activities = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
        let observer = CFRunLoopObserverCreateWithHandler(nil, activities, true, .max) { _, activity in
            let now = CACurrentMediaTime()
            if activity == .beforeWaiting, now - woke > 0.008 {
                log("  main thread held \(Int((now - woke) * 1000))ms\(StallWitness.shared.account())")
            }
            woke = now
            StallWitness.shared.busy(since: activity == .afterWaiting ? now : nil)
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        watch = observer
        StallWitness.shared.watch(true)
    }

    static func endWatch(_ name: String) {
        guard let observer = watch else { return }
        CFRunLoopObserverInvalidate(observer)
        watch = nil
        StallWitness.shared.watch(false)
        log("\(name) ended")
    }
}

/// Notes where the main thread is once a turn of its loop has held it for
/// long, as offsets into the app for `atos -o <app> -offset`.
private final class StallWitness: @unchecked Sendable {
    static let shared = StallWitness()
    private struct State { var watching = false, workerRunning = false, busySince: CFTimeInterval?, seen: [String] = [] }
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let mainThread = pthread_mach_thread_np(pthread_self())
    private let image = UInt(bitPattern: _dyld_get_image_header(0))
    /// Filled while the main thread is stopped, when nothing may allocate.
    private let frames = UnsafeMutablePointer<UInt>.allocate(capacity: 96)

    func busy(since moment: CFTimeInterval?) { state.withLock { $0.busySince = moment; if moment != nil { $0.seen = [] } } }

    func account() -> String {
        let seen = state.withLock { $0.seen }
        return seen.isEmpty ? "" : " at " + seen.joined(separator: " | ")
    }

    func watch(_ on: Bool) {
        let starts = state.withLock { state in
            state.watching = on
            if !on { state.busySince = nil; state.seen = [] }
            guard on, !state.workerRunning else { return false }
            state.workerRunning = true
            return true
        }
        guard starts else { return }
        Thread.detachNewThread { [self] in
            while let since = state.withLock({ state -> CFTimeInterval?? in
                guard state.watching else { state.workerRunning = false; return nil }
                return .some(state.busySince)
            }) {
                if let since, CACurrentMediaTime() - since > 0.02 {
                    let place = mainThreadPlace()
                    state.withLock { if $0.busySince == since, $0.seen.count < 5, $0.seen.last != place { $0.seen.append(place) } }
                    usleep(12_000)
                }
                usleep(4_000)
            }
        }
    }

    private func mainThreadPlace() -> String {
        guard thread_suspend(mainThread) == KERN_SUCCESS else { return "?" }
        var registers = arm_thread_state64_t()
        var size = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let read = withUnsafeMutablePointer(to: &registers) {
            $0.withMemoryRebound(to: natural_t.self, capacity: Int(size)) {
                thread_get_state(mainThread, thread_state_flavor_t(ARM_THREAD_STATE64), $0, &size)
            }
        }
        var count = 0
        if read == KERN_SUCCESS {
            frames[0] = UInt(registers.__pc)
            count = 1
            var frame = UInt(registers.__fp)
            while count < 96, frame > 4096, frame & 7 == 0 {
                let record = UnsafePointer<UInt>(bitPattern: frame)!
                frames[count] = record[1] & 0x7f_ffff_ffff
                count += 1
                guard record[0] > frame, record[0] - frame < 1 << 20 else { break }
                frame = record[0]
            }
        }
        thread_resume(mainThread)
        var info = Dl_info()
        var own: [String] = [], leaf = ""
        for index in 0..<count where dladdr(UnsafeRawPointer(bitPattern: frames[index]), &info) != 0 {
            if UInt(bitPattern: info.dli_fbase) == image {
                if own.count < 6 { own.append(String(frames[index] - image, radix: 16)) }
            } else if index == 0, let name = info.dli_sname { leaf = String(cString: name) }
        }
        return "\(leaf)[\(own.joined(separator: ","))]"
    }
}
#endif
