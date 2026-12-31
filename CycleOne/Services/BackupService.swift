//
//  BackupService.swift
//  CycleOne
//

import CommonCrypto
import CryptoKit
import Foundation

/// Everything the user logged, in a form that can leave the app and come back.
struct Backup: Equatable {
    struct Dose: Equatable {
        let medication: UUID
        let day: CalendarDay
    }

    var entries: [DayEntry] = []
    var customSymptoms: [SymptomType] = []
    var medications: [MedicationItem] = []
    var doses: [Dose] = []
    var excludedStarts: [CalendarDay] = []
}

enum BackupError: Error, Equatable {
    case notABackup
    case newerVersion
    case wrongPassword

    var message: String {
        switch self {
        case .notABackup: L10n.string("backup.error.not_a_backup")
        case .newerVersion: L10n.string("backup.error.newer_version")
        case .wrongPassword: L10n.string("backup.error.wrong_password")
        }
    }
}

/// Seals a backup with a password. AES-GCM does the sealing, and PBKDF2 turns the password into a key.
enum BackupService {
    static let minimumPasswordLength = 6
    static let fileExtension = "cycleone"
    private static let version = 1
    private static let format = "cycleone-backup"
    /// The count OWASP recommends for PBKDF2 with HMAC-SHA256.
    static let defaultIterations = 600_000

    private struct Envelope: Codable {
        var format: String
        var version: Int
        var iterations: Int
        var salt: Data
        var sealed: Data
    }

    static func seal(_ backup: Backup, password: String, iterations: Int = defaultIterations) throws -> Data {
        try sealData(JSONEncoder().encode(BackupPayload(backup)), password: password, iterations: iterations)
    }

    static func sealData(_ plain: Data, password: String, iterations: Int) throws -> Data {
        let salt = Data((0 ..< 16).map { _ in UInt8.random(in: .min ... .max) })
        let key = deriveKey(password: password, salt: salt, iterations: iterations)
        // `combined` is only missing for nonces of an unusual size, and this one is the default.
        let sealed = try AES.GCM.seal(plain, using: key).combined ?? Data()
        return try JSONEncoder().encode(Envelope(
            format: format,
            version: version,
            iterations: iterations,
            salt: salt,
            sealed: sealed
        ))
    }

    static func open(_ data: Data, password: String) throws -> Backup {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.format == format,
              (1 ... 10_000_000).contains(envelope.iterations)
        else {
            throw BackupError.notABackup
        }
        guard envelope.version <= version else { throw BackupError.newerVersion }

        let key = deriveKey(password: password, salt: envelope.salt, iterations: envelope.iterations)
        guard let box = try? AES.GCM.SealedBox(combined: envelope.sealed),
              let plain = try? AES.GCM.open(box, using: key)
        else {
            throw BackupError.wrongPassword
        }
        guard let payload = try? JSONDecoder().decode(BackupPayload.self, from: plain) else {
            throw BackupError.notABackup
        }
        return payload.backup
    }

    /// Writes a sealed backup to a temporary file that can be shared.
    static func write(_ backup: Backup, password: String, today: CalendarDay = .today) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("CycleOne \(today.isoString).\(fileExtension)")
        try seal(backup, password: password).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    private static func deriveKey(password: String, salt: Data, iterations: Int) -> SymmetricKey {
        var key = [UInt8](repeating: 0, count: 32)
        let passwordBytes = Array(password.precomposedStringWithCanonicalMapping.utf8CString)
        CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            passwordBytes, passwordBytes.count - 1,
            Array(salt), salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
            UInt32(iterations),
            &key, key.count
        )
        return SymmetricKey(data: key)
    }
}

/// The stored form of a backup. Plain numbers and strings, so later versions can still read it.
private struct BackupPayload: Codable {
    struct Day: Codable {
        var date: String
        var flow: Int16
        var pain: Int
        var mood: Int16?
        var energy: Int16?
        var symptoms: [String]
        var temperature: Double?
        var cervicalFluid: Int16?
        var ovulationTest: Int16?
        var intimacy: Int16?
        var sleepHours: Double?
        var notes: String
    }

    struct Symptom: Codable {
        var id: String
        var name: String
        var category: String
    }

    struct Medication: Codable {
        var id: UUID
        var name: String
        var detail: String
        var hour: Int
        var minute: Int
        var reminder: Bool
    }

    struct Dose: Codable {
        var medication: UUID
        var date: String
    }

    var days: [Day]
    var symptoms: [Symptom]
    var medications: [Medication]
    var doses: [Dose]
    var excludedCycles: [String]

    init(_ backup: Backup) {
        days = backup.entries.map { entry in
            Day(
                date: entry.day.isoString,
                flow: entry.flow.rawValue,
                pain: entry.pain,
                mood: entry.mood?.rawValue,
                energy: entry.energy?.rawValue,
                symptoms: entry.symptoms.sorted(),
                temperature: entry.temperature,
                cervicalFluid: entry.cervicalFluid?.rawValue,
                ovulationTest: entry.ovulationTest?.rawValue,
                intimacy: entry.intimacy?.rawValue,
                sleepHours: entry.sleepHours,
                notes: entry.notes
            )
        }
        symptoms = backup.customSymptoms.map {
            Symptom(id: $0.id, name: $0.name, category: $0.category.rawValue)
        }
        medications = backup.medications.map {
            Medication(
                id: $0.id,
                name: $0.name,
                detail: $0.detail,
                hour: $0.hour,
                minute: $0.minute,
                reminder: $0.isReminderOn
            )
        }
        doses = backup.doses.map { Dose(medication: $0.medication, date: $0.day.isoString) }
        excludedCycles = backup.excludedStarts.map(\.isoString)
    }

    var backup: Backup {
        Backup(
            entries: days.compactMap { stored in
                CalendarDay(isoString: stored.date).map { day in
                    DayEntry(
                        day: day,
                        flow: FlowLevel(rawValue: stored.flow) ?? .none,
                        pain: min(max(stored.pain, 0), 10),
                        mood: stored.mood.flatMap(Mood.init),
                        energy: stored.energy.flatMap(EnergyLevel.init),
                        symptoms: Set(stored.symptoms),
                        temperature: stored.temperature,
                        cervicalFluid: stored.cervicalFluid.flatMap(CervicalFluid.init),
                        ovulationTest: stored.ovulationTest.flatMap(OvulationTest.init),
                        intimacy: stored.intimacy.flatMap(Intimacy.init),
                        sleepHours: stored.sleepHours,
                        notes: stored.notes
                    )
                }
            },
            customSymptoms: symptoms.map {
                SymptomType(id: $0.id, name: $0.name, category: .stored($0.category), isCustom: true)
            },
            medications: medications.map {
                MedicationItem(
                    id: $0.id,
                    name: $0.name,
                    detail: $0.detail,
                    hour: min(max($0.hour, 0), 23),
                    minute: min(max($0.minute, 0), 59),
                    isReminderOn: $0.reminder
                )
            },
            doses: doses.compactMap { dose in
                CalendarDay(isoString: dose.date).map { Backup.Dose(medication: dose.medication, day: $0) }
            },
            excludedStarts: excludedCycles.compactMap(CalendarDay.init(isoString:))
        )
    }
}
