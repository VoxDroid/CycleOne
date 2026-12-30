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

    static let shared = PersistenceController(url: defaultStoreURL)

    static var defaultStoreURL: URL {
        NSPersistentContainer.defaultDirectoryURL().appendingPathComponent("CycleOne.sqlite")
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

    /// Pass `nil` for a store that lives only in memory.
    init(url: URL?) {
        container = NSPersistentContainer(name: "CycleOne", managedObjectModel: Self.model)
        let description = NSPersistentStoreDescription(url: url ?? URL(fileURLWithPath: "/dev/null"))
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]
        container.viewContext.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
        state = open(url)
    }

    private func open(_ url: URL?) -> State {
        guard let error = load() else { return .ready }
        Logger.storage.error("Store failed to open: \(error.localizedDescription)")

        guard let url, Self.isUnreadable(error), let kept = Self.moveAside(url) else {
            return .unavailable(error.localizedDescription)
        }
        if let retryError = load() {
            return .unavailable(retryError.localizedDescription)
        }
        return .startedFresh(keptAt: kept)
    }

    /// Stores load synchronously, so the error is known when this returns.
    private func load() -> NSError? {
        var failure: NSError?
        container.loadPersistentStores { _, error in
            failure = error as NSError?
        }
        return failure
    }

    /// True for a store that will never open, false for trouble that may pass, such as a full disk.
    static func isUnreadable(_ error: NSError) -> Bool {
        let codes = [
            NSPersistentStoreIncompatibleVersionHashError,
            NSMigrationError,
            NSMigrationMissingSourceModelError,
            NSMigrationMissingMappingModelError,
            NSInferredMappingModelError,
            NSFileReadCorruptFileError,
        ]
        let isDamagedDatabase = error.userInfo[NSSQLiteErrorDomain] as? Int == 26
        return codes.contains(error.code) || isDamagedDatabase
    }

    /// Moves the database and its side files into a dated folder next to it.
    static func moveAside(_ url: URL, now: Date = Date()) -> URL? {
        let manager = FileManager.default
        let stamp = Int(now.timeIntervalSince1970)
        let folder = url.deletingLastPathComponent().appendingPathComponent("CycleOne-kept-\(stamp)")
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try manager.moveItem(at: url, to: folder.appendingPathComponent(url.lastPathComponent))
        } catch {
            Logger.storage.error("Couldn't move the old store aside: \(error.localizedDescription)")
            return nil
        }
        for suffix in ["-wal", "-shm"] {
            let side = URL(fileURLWithPath: url.path + suffix)
            try? manager.moveItem(at: side, to: folder.appendingPathComponent(side.lastPathComponent))
        }
        return folder
    }
}
