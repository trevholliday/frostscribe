//
//  Worker.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

enum Worker {
    static func kick() {
        Task.detached {
            let list = Process()
            list.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            list.arguments = ["list"]
            let pipe = Pipe()
            list.standardOutput = pipe
            list.standardError = FileHandle.nullDevice
            try? list.run()
            list.waitUntilExit()

            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let line = output.split(separator: "\n").first { $0.contains("com.frostscribe.worker") }
            let pid = line?.split(separator: "\t").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "-"
            guard pid == "-" else { return }

            let start = Process()
            start.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            start.arguments = ["start", "com.frostscribe.worker"]
            start.standardOutput = FileHandle.nullDevice
            start.standardError = FileHandle.nullDevice
            try? start.run()
        }
    }
}
