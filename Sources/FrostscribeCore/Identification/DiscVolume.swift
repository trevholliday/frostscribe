//
//  DiscVolume.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import CryptoKit
import Foundation

public struct DiscVolume: Sendable {

    public let url: URL

    public var name: String { url.lastPathComponent }

    public var isBluray: Bool { FileManager.default.fileExists(atPath: url.appending(path: "BDMV").path) }

    public var identityKey: String { "\(name)|\(contentHash ?? "")" }

    // MARK: - Init

    public init(url: URL) {
        self.url = url
    }

    public static func mounted() -> DiscVolume? {
        let fm = FileManager.default
        let volumes = fm.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: .skipHiddenVolumes) ?? []
        return volumes
            .first { fm.fileExists(atPath: $0.appending(path: "BDMV").path) || fm.fileExists(atPath: $0.appending(path: "VIDEO_TS").path) }
            .map(DiscVolume.init)
    }

    public static func waitForMount(seconds: Int = 10) async -> DiscVolume? {
        for _ in 0..<seconds {
            if let volume = mounted() { return volume }
            try? await Task.sleep(for: .seconds(1))
        }
        return mounted()
    }

    public static func contentHash(of files: [(name: String, size: Int64)]) -> String {
        var data = Data()
        for file in files.sorted(by: { $0.name < $1.name }) {
            withUnsafeBytes(of: file.size.littleEndian) { data.append(contentsOf: $0) }
        }
        return Insecure.MD5.hash(data: data).map { String(format: "%02X", $0) }.joined()
    }
}

// MARK: - Reading

extension DiscVolume {
    public var contentHash: String? {
        let files = hashedFiles
        return files.isEmpty ? nil : Self.contentHash(of: files)
    }

    /// Hashes to look up on TheDiscDB, best first. Its DVD hash covers every file in VIDEO_TS,
    /// but some entries (Psych season 1, disc 1) were submitted with a hash of the VOB files only.
    public var lookupHashes: [String] {
        let files = hashedFiles
        guard !files.isEmpty else { return [] }
        let official = Self.contentHash(of: files)
        let vobs = files.filter { $0.name.uppercased().hasSuffix(".VOB") }
        guard !isBluray, !vobs.isEmpty, vobs.count < files.count else { return [official] }
        return [official, Self.contentHash(of: vobs)]
    }

    private var hashedFiles: [(name: String, size: Int64)] {
        let folder = isBluray ? url.appending(path: "BDMV/STREAM") : url.appending(path: "VIDEO_TS")
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey]
        ) else { return [] }
        return entries
            .filter { !isBluray || $0.pathExtension.lowercased() == "m2ts" }
            .compactMap { file -> (name: String, size: Int64)? in
                guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
                return (file.lastPathComponent, Int64(size))
            }
    }

    public var metadataTitle: String? {
        let file = url.appending(path: "BDMV/META/DL/bdmt_eng.xml")
        guard let xml = try? String(contentsOf: file, encoding: .utf8),
              let match = xml.firstMatch(of: /<di:name>([^<]+)<\/di:name>/) else { return nil }
        let title = String(match.1).trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }
}
