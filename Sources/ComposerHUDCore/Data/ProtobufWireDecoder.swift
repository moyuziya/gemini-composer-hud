import Foundation

/// Minimal, zero-dependency, overflow-safe Protobuf wire decoder for read-only local SQLite telemetry blobs.
public struct ProtobufMessage: Sendable {
    public enum WireValue: Sendable {
        case varint(UInt64)
        case fixed64(UInt64)
        case bytes(Data)
        case fixed32(UInt32)
    }

    public let fields: [Int: [WireValue]]

    public init(fields: [Int: [WireValue]]) {
        self.fields = fields
    }

    public var isEmpty: Bool { fields.isEmpty }

    public func hasField(_ fieldNumber: Int) -> Bool {
        guard let list = fields[fieldNumber] else { return false }
        return !list.isEmpty
    }

    /// Scalar Protobuf semantics: last value wins. Clamps safely to Int range.
    public func getVarint(_ fieldNumber: Int, default defaultValue: Int = 0) -> Int {
        guard let list = fields[fieldNumber] else { return defaultValue }
        for item in list.reversed() {
            if case .varint(let v) = item {
                return Int(bitPattern: UInt(truncatingIfNeeded: v))
            }
        }
        return defaultValue
    }

    /// Non-negative clamped scalar varint for token/count fields (defends against corrupt negative/huge wire values).
    public func getNonNegativeInt(_ fieldNumber: Int, default defaultValue: Int = 0) -> Int {
        guard let u = getUInt64(fieldNumber) else { return defaultValue }
        if u > UInt64(Int.max) { return defaultValue }
        return Int(u)
    }

    public func getUInt64(_ fieldNumber: Int) -> UInt64? {
        guard let list = fields[fieldNumber] else { return nil }
        for item in list.reversed() {
            if case .varint(let v) = item { return v }
        }
        return nil
    }

    public func getVarintList(_ fieldNumber: Int) -> [Int] {
        guard let list = fields[fieldNumber] else { return [] }
        var out: [Int] = []
        for item in list {
            switch item {
            case .varint(let v):
                out.append(Int(bitPattern: UInt(truncatingIfNeeded: v)))
            case .bytes(let data):
                var idx = 0
                let bytes = [UInt8](data)
                while idx < bytes.count {
                    guard let (val, next) = ProtobufWireDecoder.readVarint(bytes, from: idx) else { break }
                    out.append(Int(bitPattern: UInt(truncatingIfNeeded: val)))
                    idx = next
                }
            default:
                break
            }
        }
        return out
    }

    public func getData(_ fieldNumber: Int) -> Data? {
        guard let list = fields[fieldNumber] else { return nil }
        for item in list.reversed() {
            if case .bytes(let d) = item { return d }
        }
        return nil
    }

    public func getDataList(_ fieldNumber: Int) -> [Data] {
        guard let list = fields[fieldNumber] else { return [] }
        return list.compactMap {
            if case .bytes(let d) = $0 { return d }
            return nil
        }
    }

    public func getString(_ fieldNumber: Int) -> String {
        guard let d = getData(fieldNumber) else { return "" }
        return String(data: d, encoding: .utf8) ?? String(decoding: d, as: UTF8.self)
    }

    public func getSubmessage(_ fieldNumber: Int) -> ProtobufMessage? {
        guard let d = getData(fieldNumber), !d.isEmpty else { return nil }
        return ProtobufWireDecoder.decode(d)
    }

    public func getSubmessages(_ fieldNumber: Int) -> [ProtobufMessage] {
        getDataList(fieldNumber).map { ProtobufWireDecoder.decode($0) }
    }
}

public enum ProtobufWireDecoder {
    public static func decode(_ data: Data) -> ProtobufMessage {
        guard !data.isEmpty else { return ProtobufMessage(fields: [:]) }
        let bytes = [UInt8](data)
        var pos = 0
        var map: [Int: [ProtobufMessage.WireValue]] = [:]

        while pos < bytes.count {
            guard let (tag, nextPos) = readVarint(bytes, from: pos) else { break }
            pos = nextPos
            let fieldNumber64 = tag >> 3
            guard fieldNumber64 > 0, fieldNumber64 <= UInt64(Int.max) else { break }
            let fieldNumber = Int(fieldNumber64)
            let wireType = Int(tag & 0x07)

            switch wireType {
            case 0: // Varint
                guard let (val, after) = readVarint(bytes, from: pos) else { return ProtobufMessage(fields: map) }
                pos = after
                map[fieldNumber, default: []].append(.varint(val))

            case 1: // 64-bit
                guard bytes.count - pos >= 8 else { return ProtobufMessage(fields: map) }
                var val: UInt64 = 0
                for i in 0 ..< 8 { val |= UInt64(bytes[pos + i]) << (i * 8) }
                pos += 8
                map[fieldNumber, default: []].append(.fixed64(val))

            case 2: // Length-delimited (overflow-safe bounds check)
                guard let (lenU64, afterLen) = readVarint(bytes, from: pos) else { return ProtobufMessage(fields: map) }
                pos = afterLen
                let remaining = bytes.count - pos
                guard remaining >= 0, lenU64 <= UInt64(remaining) else { return ProtobufMessage(fields: map) }
                let len = Int(lenU64)
                let slice = Data(bytes[pos ..< (pos + len)])
                pos += len
                map[fieldNumber, default: []].append(.bytes(slice))

            case 5: // 32-bit
                guard bytes.count - pos >= 4 else { return ProtobufMessage(fields: map) }
                var val: UInt32 = 0
                for i in 0 ..< 4 { val |= UInt32(bytes[pos + i]) << (i * 8) }
                pos += 4
                map[fieldNumber, default: []].append(.fixed32(val))

            default:
                return ProtobufMessage(fields: map)
            }
        }
        return ProtobufMessage(fields: map)
    }

    static func readVarint(_ bytes: [UInt8], from start: Int) -> (UInt64, Int)? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        var pos = start
        while pos < bytes.count {
            let b = bytes[pos]
            pos += 1
            result |= UInt64(b & 0x7F) << shift
            if (b & 0x80) == 0 {
                return (result, pos)
            }
            shift += 7
            if shift >= 64 {
                return nil
            }
        }
        return nil
    }

    /// Parses google.protobuf.Timestamp or google.protobuf.Duration (field 1 = seconds, field 2 = nanos).
    public static func parseSeconds(_ data: Data?) -> Double {
        guard let data, !data.isEmpty else { return 0 }
        let msg = decode(data)
        let sec = Int64(bitPattern: msg.getUInt64(1) ?? 0)
        let nanos = Int64(bitPattern: msg.getUInt64(2) ?? 0)
        return Double(sec) + Double(nanos) / 1_000_000_000.0
    }
}
