//
//  FileCache.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/28/2026.
//

import Foundation

/// Keeps the last decoded contents of a file, and decodes again only when the file changes.
/// Other processes write these files too, so every read checks the file itself. Callers do the locking.
struct FileCache<Value> {

    private struct Signature: Equatable {
        var inode: UInt64
        var size: Int64
        var seconds: Int
        var nanoseconds: Int

        init?(_ url: URL) {
            var info = stat()
            guard stat(url.path, &info) == 0 else { return nil }
            inode = info.st_ino
            size = info.st_size
            seconds = info.st_mtimespec.tv_sec
            nanoseconds = info.st_mtimespec.tv_nsec
        }
    }

    private var signature: Signature?
    private var value: Value?

    mutating func read(_ url: URL, decode: (Data) throws -> Value) throws -> Value {
        // Taken before the read, so a write that lands in between is picked up next time.
        let current = Signature(url)
        if let value, let current, current == signature { return value }
        let decoded = try decode(Data(contentsOf: url))
        signature = current
        value = decoded
        return decoded
    }

    mutating func clear() {
        signature = nil
        value = nil
    }
}
