//
//  MediaInfo.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import AVFoundation
import Foundation

public struct MediaInfo: Equatable, Sendable {

    public var height: Int?
    public var durationSeconds: Int?

    // MARK: - Init

    public init(height: Int? = nil, durationSeconds: Int? = nil) {
        self.height = height
        self.durationSeconds = durationSeconds
    }

    public static func read(_ url: URL) async -> MediaInfo {
        if url.pathExtension.lowercased() == "mkv" {
            guard let handle = try? FileHandle(forReadingFrom: url) else { return MediaInfo() }
            defer { try? handle.close() }
            let data = (try? handle.read(upToCount: 4 << 20)) ?? Data()
            return matroska(data)
        }
        let asset = AVURLAsset(url: url)
        let duration = try? await asset.load(.duration)
        let track = try? await asset.loadTracks(withMediaType: .video).first
        let size = try? await track?.load(.naturalSize)
        return MediaInfo(
            height: size.map { Int(abs($0.height)) },
            durationSeconds: duration.map { Int($0.seconds.rounded()) }
        )
    }

    public static func matroska(_ data: Data) -> MediaInfo {
        var parser = MatroskaParser(bytes: [UInt8](data))
        parser.walk(from: 0, to: parser.bytes.count)
        let seconds = parser.duration.map { Int(($0 * parser.timecodeScale / 1_000_000_000).rounded()) }
        return MediaInfo(height: parser.height, durationSeconds: seconds)
    }
}

// MARK: - Matroska

private struct MatroskaParser {
    let bytes: [UInt8]
    var height: Int?
    var duration: Double?
    var timecodeScale = 1_000_000.0
    var reachedClusters = false

    static let containers: Set<UInt32> = [0x1853_8067, 0x1549_A966, 0x1654_AE6B, 0xAE, 0xE0]

    mutating func walk(from start: Int, to end: Int) {
        var offset = start
        while offset < end, !reachedClusters,
              let (id, idLength) = readID(at: offset),
              let (size, sizeLength) = readSize(at: offset + idLength) {
            let body = offset + idLength + sizeLength
            let bodyEnd = size.map { min(body + $0, end) } ?? end
            switch id {
            case 0x1F43_B675:
                reachedClusters = true
            case _ where Self.containers.contains(id):
                walk(from: body, to: bodyEnd)
            case 0xBA where height == nil:
                height = uint(from: body, to: bodyEnd)
            case 0x2A_D7B1:
                timecodeScale = Double(uint(from: body, to: bodyEnd) ?? 1_000_000)
            case 0x4489:
                duration = float(from: body, to: bodyEnd)
            default:
                break
            }
            guard size != nil || Self.containers.contains(id) else { return }
            offset = size == nil ? end : bodyEnd
        }
    }

    func readID(at offset: Int) -> (UInt32, Int)? {
        guard offset < bytes.count, bytes[offset] != 0 else { return nil }
        let length = bytes[offset].leadingZeroBitCount + 1
        guard length <= 4, offset + length <= bytes.count else { return nil }
        let id = bytes[offset..<offset + length].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return (id, length)
    }

    func readSize(at offset: Int) -> (Int?, Int)? {
        guard offset < bytes.count, bytes[offset] != 0 else { return nil }
        let length = bytes[offset].leadingZeroBitCount + 1
        guard offset + length <= bytes.count else { return nil }
        var value = UInt64(bytes[offset] & (0xFF >> length))
        var allOnes = value == UInt64(0xFF >> length)
        for byte in bytes[offset + 1..<offset + length] {
            value = value << 8 | UInt64(byte)
            allOnes = allOnes && byte == 0xFF
        }
        return (allOnes ? nil : Int(clamping: value), length)
    }

    func raw(from start: Int, to end: Int) -> UInt64? {
        guard start < end, end - start <= 8 else { return nil }
        return bytes[start..<end].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
    }

    func uint(from start: Int, to end: Int) -> Int? {
        raw(from: start, to: end).map { Int(clamping: $0) }
    }

    func float(from start: Int, to end: Int) -> Double? {
        guard let bits = raw(from: start, to: end) else { return nil }
        switch end - start {
        case 4: return Double(Float(bitPattern: UInt32(truncatingIfNeeded: bits)))
        case 8: return Double(bitPattern: bits)
        default: return nil
        }
    }
}
