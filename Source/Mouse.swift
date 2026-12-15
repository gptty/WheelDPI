import Foundation
import IOKit.hid

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct Cycle {
    let a: Int
    let b: Int
    var current: Int
    var pending = 0
    mutating func wheel(_ delta: Int) { pending += abs(delta) }
    mutating func next() -> Int? {
        guard pending > 0 else { return nil }
        pending -= 1
        return current == a ? b : a
    }
}

func packet(_ feature: UInt8, _ function: UInt8, _ value: Int, _ id: UInt8) -> [UInt8] {
    var p: [UInt8] = [17,255,feature,function | id]
    if feature != 0 { p.append(0) }
    p += [UInt8(value >> 8), UInt8(value & 255)]
    return p + Array(repeating: 0, count: 20 - p.count)
}

func word(_ p: [UInt8], _ i: Int) -> Int { Int(p[i]) * 256 + Int(p[i+1]) }

func supported(_ bytes: [UInt8]) -> [Int] {
    var result = [Int]()
    var i = 0
    while i+1 < bytes.count {
        let n = word(bytes, i)
        if n == 0 { break }
        i += 2
        if n >= 0xe000 {
            let step = n & 8191
            guard step > 0, let last = result.last, i+1 < bytes.count,
                  word(bytes,i) > last else { return [] }
            result += stride(from: last+step, through: word(bytes,i), by: step)
            i += 2
        } else { result.append(n) }
    }
    return result
}

func wheelDelta(_ report: UnsafeBufferPointer<UInt8>) -> Int {
    guard report.count == 8 && report[0] == 2 || report.count == 7 else { return 0 }
    return Int(Int8(bitPattern: report[report.count-2]))
}

final class Mouse {
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var feature: UInt8 = 0
    private var id: UInt8 = 0
    private var outgoing = [UInt8]()
    private var response: [UInt8]?
    private var failure: Failure?
    private var removed = false
    var wheel: (Int) -> Void = { _ in }
    var disconnected: () -> Void = {}
    deinit { close(); buffer.deallocate() }

    func close() {
        if let d = device {
            IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(d, 0)
            device = nil
        }
    }

    func connect() throws -> [Int] {
        close()
        removed = false
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        IOHIDManagerSetDeviceMatching(manager, ["VendorID":1133,"ProductID":45110] as CFDictionary)
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
              let d = devices.first else { throw Failure("Wake your Pebble M350s and connect it over Bluetooth.") }
        guard devices.count == 1 else { throw Failure("Connect only one Pebble M350s.") }
        let status = IOHIDDeviceOpen(d, 0)
        guard status == 0 else { throw Failure(String(format:"Mouse access failed (0x%08x). Allow Input Monitoring and relaunch.",status)) }
        device = d
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterRemovalCallback(d, { ctx,_,_ in
            let m = Unmanaged<Mouse>.fromOpaque(ctx!).takeUnretainedValue()
            m.removed = true
            m.disconnected()
        }, ctx)
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { ctx,status,_,_,rid,ptr,count in
            guard status == 0 else { return }
            let m = Unmanaged<Mouse>.fromOpaque(ctx!).takeUnretainedValue()
            // M350s report 2 contains two button bytes, packed X/Y, wheel, padding.
            if rid == 2, count == 8 || count == 7 {
                let delta = wheelDelta(UnsafeBufferPointer(start: ptr,count: count))
                if delta != 0 { m.wheel(delta) }
            } else if rid == 17, count == 20 || count == 19 {
                let data = Array(UnsafeBufferPointer(start: ptr, count: count))
                m.receive(count == 19 ? [17]+data : data)
            }
        },ctx)
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        feature = 0
        feature = try request(0,0x2201)[4]
        guard feature != 0 else { throw Failure("Mouse lacks HID++ Adjustable DPI (0x2201).") }
        let list = try request(0x10,0)
        let values = supported(Array(list[5...]))
        guard values.count >= 2 else { throw Failure("Could not read supported DPI values.") }
        return values
    }

    private func receive(_ p: [UInt8]) {
        guard !outgoing.isEmpty, p[0] == 17, p[1] == 255 || p[1] == 0 else { return }
        if p[2] == 255 && p[3] == outgoing[2] && p[4] == outgoing[3] {
            failure = Failure("HID++ error \(p[5]). Check mouse settings.")
        } else if p[2] == outgoing[2] && p[3] == outgoing[3] { response = p }
    }

    private func request(_ function: UInt8, _ value: Int) throws -> [UInt8] {
        guard let d = device, !removed else { throw Failure("Mouse disconnected.") }
        id = id % 15 + 1
        let bytes = packet(feature,function,value,id)
        outgoing = bytes
        defer { outgoing = [] }
        response = nil
        failure = nil
        let status = IOHIDDeviceSetReport(d,kIOHIDReportTypeOutput,17,bytes,bytes.count)
        guard status == 0 else { throw Failure(String(format:"HID++ send failed (0x%08x).",status)) }
        let end = ProcessInfo.processInfo.systemUptime + 1.25
        while ProcessInfo.processInfo.systemUptime < end && !removed {
            if let error = failure { throw error }
            if let reply = response { return reply }
            CFRunLoopRunInMode(.defaultMode,0.02,true)
        }
        throw Failure(removed ? "Mouse disconnected." : "No HID++ reply. Wake the mouse and retry.")
    }

    func read() throws -> Int {
        let p = try request(0x20,0)
        let dpi = word(p,5)
        let result = dpi == 0 ? word(p,7) : dpi
        guard result > 0 else { throw Failure("Invalid DPI response.") }
        return result
    }

    func write(_ dpi: Int) throws { _ = try request(0x30,dpi) }
}
