//
//  PersistenceController.swift
//  CycleOne
//

import CoreData
import OSLog

/// Opens the Core Data store.
///
/// The one rule here: never delete what someone logged. If a store can't be upgraded, its files are moved aside,
/// kept on the phone, and offered back to the user.
final class PersistenceController {
    enum State: Equatable {
        case ready
        /// The old store couldn't be read. It was moved to this folder and a new one was opened.
        case startedFresh(keptAt: URL)
        case unavailable(String)
    }

    static let defaultStoreURL = storeURL(isTesting: TestRun.isOn)

    /// Tests get a folder of their own, so running them on a phone that's in use can't touch the real log.
    static func storeURL(isTesting: Bool) -> URL {
        let usual = NSPersistentContainer.defaultDirectoryURL()
        let folder = isTesting ? usual.appendingPathComponent("Testing", isDirectory: true) : usual
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("CycleOne.sqlite")
    }

    static let model: NSManagedObjectModel = {
        let url = Bundle(for: PersistenceController.self).url(forResource: "CycleOne", withExtension: "momd")
        return url.flatMap(NSManagedObjectModel.init(contentsOf:)) ?? NSManagedObjectModel()
    }()

    let container: NSPersistentContainer
    private(set) var state: State = .ready

    var context: NSManagedObjectContext {
        container.viewContext
    }

    /// - Parameters:
    ///   - url: `nil` for a store that lives only in memory.
    ///   - load: Opens the store. Tests put trouble in its place.
    init(url: URL?, load: @MainActor (NSPersistentContainer) -> NSError? = PersistenceController.load) {
        container = NSPersistentContainer(name: "CycleOne", managedObjectModel: Self.model)
        let description = NSPersistentStoreDescription(url: url ?? URL(fileURLWithPath: "/dev/null"))
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]
        container.viewContext.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
        state = open(url, load)
    }

    private func open(_ url: URL?, _ load: @MainActor (NSPersistentContainer) -> NSError?) -> State {
        guard let error = load(container) else { return .ready }
        Logger.storage.error("Store failed to open: \(error.localizedDescription)")

        guard let url, Self.isUnreadable(error), let kept = Self.moveAside(url) else {
            return .unavailable(error.localizedDescription)
        }
        guard let second = load(container) else { return .startedFresh(keptAt: kept) }
        // A new store doesn't open either, so the trouble isn't the old one. Put it back where it was.
        Self.moveBack(from: kept, to: url)
        return .unavailable(second.localizedDescription)
    }

    /// Stores load synchronously, so the error is known when this returns.
    static func load(_ container: NSPersistentContainer) -> NSError? {
        var failure: NSError?
        container.loadPersistentStores { _, error in
            failure = error as NSError?
        }
        return failure
    }

    /// True for a store that will never open, false for trouble that may pass, such as a full disk.
    static func isUnreadable(_ error: NSError) -> Bool {
        if let code = sqliteCode(in: error) {
            // 11 is a damaged database, and 26 is a file that isn't one. The rest is about the disk or access.
            return code == 11 || code == 26
        }
        return [
            NSPersistentStoreIncompatibleVersionHashError,
            NSMigrationMissingSourceModelError,
            NSMigrationMissingMappingModelError,
            NSInferredMappingModelError,
            NSFileReadCorruptFileError,
        ].contains(error.code)
    }

    /// What SQLite itself said. A failed upgrade reports it one or two errors down.
    private static func sqliteCode(in error: NSError) -> Int? {
        if let code = error.userInfo[NSSQLiteErrorDomain] as? Int {
            return code
        }
        if error.domain == NSSQLiteErrorDomain {
            return error.code
        }
        return (error.userInfo[NSUnderlyingErrorKey] as? NSError).flatMap { sqliteCode(in: $0) }
    }

    // MARK: - Kept databases

    private static let keptPrefix = "CycleOne-kept-"
    private static let suffixes = ["", "-wal", "-shm"]

    /// Moves the database and its side files into a dated folder next to it.
    static func moveAside(_ url: URL, now: Date = Date()) -> URL? {
        let manager = FileManager.default
        let folder = url.deletingLastPathComponent()
            .appendingPathComponent(keptPrefix + String(Int(now.timeIntervalSince1970)))
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try manager.moveItem(at: url, to: folder.appendingPathComponent(url.lastPathComponent))
        } catch {
            Logger.storage.error("Couldn't move the old store aside: \(error.localizedDescription)")
            try? manager.removeItem(at: folder)
            return nil
        }
        for suffix in suffixes.dropFirst() {
            let side = URL(fileURLWithPath: url.path + suffix)
            try? manager.moveItem(at: side, to: folder.appendingPathComponent(side.lastPathComponent))
        }
        return folder
    }

    static func moveBack(from folder: URL, to url: URL) {
        let manager = FileManager.default
        for suffix in suffixes {
            let original = URL(fileURLWithPath: url.path + suffix)
            try? manager.removeItem(at: original)
            try? manager.moveItem(at: folder.appendingPathComponent(original.lastPathComponent), to: original)
        }
        // Anything that couldn't be moved is the only copy, so then the folder stays.
        if files(in: folder).isEmpty { try? manager.removeItem(at: folder) }
    }

    /// Old databases that couldn't be opened, newest first.
    static func keptFolders(beside url: URL = defaultStoreURL) -> [URL] {
        let folder = url.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix(keptPrefix) }.sorted(by: >).map(folder.appendingPathComponent)
    }

    /// All files of a kept database. The recent changes are in the side files, so they belong together.
    static func files(in kept: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: kept.path)) ?? []
        return names.sorted().map(kept.appendingPathComponent)
    }

    static func removeKept(_ folders: [URL]) {
        for folder in folders where folder.lastPathComponent.hasPrefix(keptPrefix) {
            try? FileManager.default.removeItem(at: folder)
        }
    }
}
