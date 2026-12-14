// Reads the AirPods USB-C case's vendor HID input reports and prints them as hex.
// Usage: hidread [seconds]
import Foundation
import IOKit.hid

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "60") ?? 60
let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 0x05AC, kIOHIDProductIDKey: 0x139E] as CFDictionary)

let fmt = DateFormatter(); fmt.dateFormat = "HH:mm:ss.SSS"
var buffers: [UnsafeMutablePointer<UInt8>] = []

let callback: IOHIDReportCallback = { _, result, _, type, reportID, report, length in
    let bytes = UnsafeBufferPointer(start: report, count: length)
    let hex = bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    print("\(fmt.string(from: Date())) id=\(reportID) len=\(length) \(hex)")
    fflush(stdout)
}

IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
let openResult = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
print("open result: 0x\(String(UInt32(bitPattern: openResult), radix: 16))")

guard let devices = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>, !devices.isEmpty else {
    print("case not found (is it plugged in by USB-C?)"); exit(1)
}
for dev in devices {
    let page = IOHIDDeviceGetProperty(dev, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? -1
    let r = IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone))
    print("device usagePage=0x\(String(page, radix: 16)) open=0x\(String(UInt32(bitPattern: r), radix: 16))")
    let size = 128
    let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
    buffers.append(buf)
    IOHIDDeviceRegisterInputReportCallback(dev, buf, size, callback, nil)
    IOHIDDeviceScheduleWithRunLoop(dev, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
}
print("listening for \(Int(seconds))s...")
CFRunLoopRunInMode(.defaultMode, seconds, false)
print("done")
