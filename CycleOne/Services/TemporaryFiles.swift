//
//  TemporaryFiles.swift
//  CycleOne
//

import Foundation

/// Files made for sharing. They hold health data in the clear, so none of them stays longer than it's needed.
enum TemporaryFiles {
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Shared", isDirectory: true)

    static func write(_ data: Data, name: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    static func clear() {
        try? FileManager.default.removeItem(at: folder)
    }
}
