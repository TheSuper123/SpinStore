import Foundation

enum SpinLoopback {
    // Only TCP between these two addresses. Swapping the pair preserves both
    // the IPv4 checksum and the TCP pseudo-header sum.
    static func reflect(_ input: Data) -> Data? {
        var data = Data(input)
        guard data.count >= 40, data[0] == 0x45, data[9] == 6,
              Int(data[2]) * 256 + Int(data[3]) == data.count,
              data[6] & 0x3f == 0, data[7] == 0,
              data[12..<20].elementsEqual([10,7,0,0,10,7,0,1]),
              data[32] >> 4 >= 5, 20 + Int(data[32] >> 4) * 4 <= data.count else { return nil }
        data.swapAt(15, 19)
        return data
    }
}

struct SpinLifetime {
    let start: TimeInterval
    var heartbeat: TimeInterval
    func expired(at time: TimeInterval) -> Bool {
        time < start || time - start >= 180 || time - heartbeat >= 30
    }
}
