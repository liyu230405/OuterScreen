import CoreGraphics
import Foundation
import IOKit

// VESA DDC/CI, luminance (VCP 0x10) only. Validate replies before any write.
struct Level: Equatable {
    let value, maximum: Int
    var percent: Int { Int((Double(value) * 100 / Double(maximum)).rounded()) }
    func adjusting(to percent: Int) -> Level {
        Level(value: (min(100, max(0, percent)) * maximum + 50) / 100, maximum: maximum)
    }
    static func decode(_ r: [UInt8]) -> Level? {
        guard r.count == 11, r.starts(with: [0x6e, 0x88, 2, 0, 0x10]),
            r.reduce(0, ^) == 0x50
        else { return nil }
        let max = Int(r[6]) << 8 | Int(r[7])
        let value = Int(r[8]) << 8 | Int(r[9])
        return max > 0 && value <= max ? Level(value: value, maximum: max) : nil
    }
    var packet: [UInt8] {
        let bytes: [UInt8] = [0x84, 3, 0x10, UInt8(value >> 8), UInt8(value & 255)]
        return bytes + [bytes.reduce(0x6e ^ 0x51, ^)]
    }
}

struct DDC {
    private typealias Open = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias IO = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private static let framework = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
    private static let open = framework.flatMap { dlsym($0, "IOAVServiceCreateWithService") }.map {
        unsafeBitCast($0, to: Open.self)
    }
    private static let send = framework.flatMap { dlsym($0, "IOAVServiceWriteI2C") }.map { unsafeBitCast($0, to: IO.self) }
    private static let receive = framework.flatMap { dlsym($0, "IOAVServiceReadI2C") }.map { unsafeBitCast($0, to: IO.self) }
    private let service: CFTypeRef

    // Match the framebuffer's own display pipe. Never choose a monitor by order.
    init?(_ id: ScreenID) {
        guard CGDisplayIsBuiltin(id) == 0, CGDisplayIsActive(id) != 0,
            let dict = Symbols.info?(id)?.takeRetainedValue() as? [String: Any],
            let location = dict["IODisplayLocation"] as? String,
            let pipe = location.split(separator: "/").dropLast().last?.split(separator: "@").first
        else { return nil }
        let ports: [CFTypeRef] = Hardware.externalServices { entry in
            var path = [CChar](repeating: 0, count: 4096)
            guard IORegistryEntryGetPath(entry, kIOServicePlane, &path) == KERN_SUCCESS,
                String(cString: path).split(separator: "/").dropLast().last?.split(separator: ":").first == pipe
            else { return nil }
            return Self.open?(nil, entry)?.takeRetainedValue()
        }
        guard ports.count == 1 else { return nil }
        service = ports[0]
    }

    private func write(_ payload: [UInt8]) -> Bool {
        var data = payload
        return Self.send?(service, 0x37, 0x51, &data, UInt32(payload.count)) == KERN_SUCCESS
    }

    func read() -> Level? {
        // Standard Get VCP checksum, then the variant accepted by some Apple adapters.
        for check: UInt8 in [0xac, 0xfd, 0xac] {
            guard write([0x82, 0x01, 0x10, check]) else { continue }
            usleep(55000)
            var response = [UInt8](repeating: 0, count: 11)
            if Self.receive?(service, 0x37, 0, &response, 11) == KERN_SUCCESS, let level = Level.decode(response) {
                return level
            }
            usleep(22000)
        }
        return nil
    }
    func set(_ level: Level) -> Bool { write(level.packet) }
}
