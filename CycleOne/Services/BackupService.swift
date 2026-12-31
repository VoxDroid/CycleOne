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
    var confirmedStarts: [CalendarDay] = []
    var stages: [LifeStageItem] = []
    var birthControl: [BirthControlPlan] = []
    var settings: SettingsSnapshot?
}

nonisolated enum BackupError: Error, Equatable {
    case notABackup
    case newerVersion
    case wrongPassword

    @MainActor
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
    static let minimumPasswordLength = 8
    static let fileExtension = "cycleone"
    /// A whole life of logs stays far below this.
    static let largestFile = 50_000_000
    /// The count OWASP recommends for PBKDF2 with HMAC-SHA256.
    nonisolated static let defaultIterations = 600_000

    static func seal(
        _ backup: Backup,
        password: String,
        iterations: Int = defaultIterations
    ) async throws -> Data {
        let plain = try JSONEncoder().encode(BackupPayload(backup))
        return try await sealOffMain(plain, password: password, iterations: iterations)
    }

    /// Turning a password into a key takes a noticeable moment, so it stays off the main thread.
    static func sealOffMain(_ plain: Data, password: String, iterations: Int) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try BackupEnvelope(sealing: plain, password: password, iterations: iterations).encoded
        }.value
    }

    static func open(_ data: Data, password: String) async throws -> Backup {
        guard data.count <= largestFile else { throw BackupError.notABackup }
        let plain = try await Task.detached(priority: .userInitiated) {
            try BackupEnvelope(data).opened(with: password)
        }.value
        guard let payload = try? JSONDecoder().decode(BackupPayload.self, from: plain) else {
            throw BackupError.notABackup
        }
        return payload.backup
    }

    /// Writes a sealed backup to a temporary file that can be shared.
    static func write(_ backup: Backup, password: String, today: CalendarDay = .today) async throws -> URL {
        let data = try await seal(backup, password: password)
        return try TemporaryFiles.write(data, name: "CycleOne \(today.isoString).\(fileExtension)")
    }
}

/// The outside of a backup file: how the key was made, and the sealed contents.
private nonisolated struct BackupEnvelope: Codable {
    private static let currentVersion = 1
    private static let currentFormat = "cycleone-backup"

    var format = BackupEnvelope.currentFormat
    var version = BackupEnvelope.currentVersion
    var iterations: Int
    var salt: Data
    var sealed: Data

    init(sealing plain: Data, password: String, iterations: Int) throws {
        self.iterations = iterations
        salt = Data((0 ..< 16).map { _ in UInt8.random(in: .min ... .max) })
        let key = Self.key(password: password, salt: salt, iterations: iterations)
        // `combined` is only missing for nonces of an unusual size, and this one is the default.
        sealed = try AES.GCM.seal(plain, using: key).combined ?? Data()
    }

    init(_ data: Data) throws {
        // The upper limit keeps a made-up file from holding the phone up for minutes.
        guard let envelope = try? JSONDecoder().decode(Self.self, from: data),
              envelope.format == Self.currentFormat,
              (1 ... 2_000_000).contains(envelope.iterations)
        else { throw BackupError.notABackup }
        guard envelope.version <= Self.currentVersion else { throw BackupError.newerVersion }
        self = envelope
    }

    var encoded: Data {
        get throws { try JSONEncoder().encode(self) }
    }

    func opened(with password: String) throws -> Data {
        let key = Self.key(password: password, salt: salt, iterations: iterations)
        guard let box = try? AES.GCM.SealedBox(combined: sealed), let plain = try? AES.GCM.open(box, using: key) else {
            throw BackupError.wrongPassword
        }
        return plain
    }

    private static func key(password: String, salt: Data, iterations: Int) -> SymmetricKey {
        var key = [UInt8](repeating: 0, count: 32)
        let passwordBytes = Array(password.precomposedStringWithCanonicalMapping.utf8CString)
        let status = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            passwordBytes, passwordBytes.count - 1,
            Array(salt), salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
            UInt32(iterations),
            &key, key.count
        )
        // Without this a failure would seal the file with a key of zeros, which anyone could open.
        precondition(status == kCCSuccess, "The key couldn't be made")
        return SymmetricKey(data: key)
    }
}

/// The stored form of a backup. Plain numbers and strings, so later versions can still read it.
private struct BackupPayload: Codable {
    struct Day: Codable {
        var date: String
        var flow: Int16
        var noFlow: Bool
        var pain: Int?
        var mood: Int16?
        var energy: Int16?
        var symptoms: [String]
        var temperature: Double?
        var ignoresTemperature: Bool
        var cervicalFluid: Int16?
        var ovulationTest: Int16?
        var pregnancyTest: Int16?
        var intimacy: Int16?
        var birthControlDone: Bool
        var sleepHours: Double?
        var notes: String
    }

    struct Symptom: Codable {
        var id: String
        var name: String
        var category: String
        var archived: Bool
    }

    struct Medication: Codable {
        var id: UUID
        var name: String
        var detail: String
        var hour: Int
        var minute: Int
        var reminder: Bool
        var archived: Bool
    }

    struct Dose: Codable {
        var medication: UUID
        var date: String
    }

    struct Stage: Codable {
        var situation: String
        var start: String
        var isDateKnown: Bool
    }

    struct Method: Codable {
        var method: String
        var start: String
        var end: String?
        var rhythm: Int
        var replaceOn: String?
        var minutes: Int
        var reminder: Bool
    }

    var days: [Day]
    var symptoms: [Symptom]
    var medications: [Medication]
    var doses: [Dose]
    var excludedCycles: [String]
    var confirmedCycles: [String]
    var stages: [Stage]
    var birthControl: [Method]
    var settings: SettingsSnapshot?

    init(_ backup: Backup) {
        days = backup.entries.map { Day($0) }
        symptoms = backup.customSymptoms.map {
            Symptom(id: $0.id, name: $0.name, category: $0.category.rawValue, archived: $0.isArchived)
        }
        medications = backup.medications.map {
            Medication(
                id: $0.id,
                name: $0.name,
                detail: $0.detail,
                hour: $0.hour,
                minute: $0.minute,
                reminder: $0.isReminderOn,
                archived: $0.isArchived
            )
        }
        doses = backup.doses.map { Dose(medication: $0.medication, date: $0.day.isoString) }
        excludedCycles = backup.excludedStarts.map(\.isoString)
        confirmedCycles = backup.confirmedStarts.map(\.isoString)
        stages = backup.stages.map {
            Stage(situation: $0.situation.rawValue, start: $0.start.isoString, isDateKnown: $0.isDateKnown)
        }
        birthControl = backup.birthControl.map {
            Method(
                method: $0.method.rawValue,
                start: $0.start.isoString,
                end: $0.end?.isoString,
                rhythm: $0.rhythm,
                replaceOn: $0.replaceOn?.isoString,
                minutes: $0.minutes,
                reminder: $0.isReminderOn
            )
        }
        settings = backup.settings
    }

    var backup: Backup {
        Backup(
            entries: days.compactMap(\.entry),
            customSymptoms: symptoms.map {
                SymptomType(
                    id: $0.id,
                    name: $0.name,
                    category: .stored($0.category),
                    isCustom: true,
                    isArchived: $0.archived
                )
            },
            medications: medications.map {
                MedicationItem(
                    id: $0.id,
                    name: $0.name,
                    detail: $0.detail,
                    hour: $0.hour.limited(to: 0 ... 23),
                    minute: $0.minute.limited(to: 0 ... 59),
                    isReminderOn: $0.reminder,
                    isArchived: $0.archived
                )
            },
            doses: doses.compactMap { dose in
                CalendarDay(loggedOn: dose.date).map { Backup.Dose(medication: dose.medication, day: $0) }
            },
            excludedStarts: excludedCycles.compactMap { CalendarDay(loggedOn: $0) },
            confirmedStarts: confirmedCycles.compactMap { CalendarDay(loggedOn: $0) },
            stages: stages.compactMap { stage in
                guard let situation = LifeSituation(rawValue: stage.situation),
                      let start = CalendarDay(loggedOn: stage.start)
                else { return nil }
                return LifeStageItem(situation: situation, start: start, isDateKnown: stage.isDateKnown)
            },
            birthControl: birthControl.compactMap(\.plan),
            settings: settings
        )
    }
}

private extension BackupPayload.Day {
    init(_ entry: DayEntry) {
        self.init(
            date: entry.day.isoString,
            flow: entry.flow.rawValue,
            noFlow: entry.saidNoFlow,
            pain: entry.pain,
            mood: entry.mood?.rawValue,
            energy: entry.energy?.rawValue,
            symptoms: entry.symptoms.sorted(),
            temperature: entry.temperature,
            ignoresTemperature: entry.ignoresTemperature,
            cervicalFluid: entry.cervicalFluid?.rawValue,
            ovulationTest: entry.ovulationTest?.rawValue,
            pregnancyTest: entry.pregnancyTest?.rawValue,
            intimacy: entry.intimacy?.rawValue,
            birthControlDone: entry.birthControlDone,
            sleepHours: entry.sleepHours,
            notes: entry.notes
        )
    }

    var entry: DayEntry? {
        CalendarDay(loggedOn: date).map { day in
            DayEntry(
                day: day,
                flow: FlowLevel(rawValue: flow) ?? .none,
                saidNoFlow: noFlow,
                pain: pain?.limited(to: 0 ... 10),
                mood: mood.flatMap(Mood.init),
                energy: energy.flatMap(EnergyLevel.init),
                symptoms: Set(symptoms),
                temperature: temperature.flatMap { TemperatureUnit.plausibleCelsius.contains($0) ? $0 : nil },
                ignoresTemperature: ignoresTemperature,
                cervicalFluid: cervicalFluid.flatMap(CervicalFluid.init),
                ovulationTest: ovulationTest.flatMap(OvulationTest.init),
                pregnancyTest: pregnancyTest.flatMap(PregnancyTest.init),
                intimacy: intimacy.flatMap(Intimacy.init),
                birthControlDone: birthControlDone,
                sleepHours: sleepHours?.limited(to: 0 ... 24),
                notes: String(notes.prefix(DayEntry.notesLimit))
            )
        }
    }
}

private extension BackupPayload.Method {
    var plan: BirthControlPlan? {
        guard let method = BirthControlMethod(rawValue: method), let start = CalendarDay(loggedOn: start) else {
            return nil
        }
        var plan = BirthControlPlan(method: method, start: start)
        plan.end = end.flatMap { CalendarDay(loggedOn: $0) }
        plan.rhythm = method.rhythms.contains(rhythm) ? rhythm : plan.rhythm
        plan.replaceOn = replaceOn.flatMap { CalendarDay(loggedOn: $0) }
        plan.minutes = minutes.limited(to: 0 ... 24 * 60 - 1)
        plan.isReminderOn = reminder
        return plan
    }
}

extension CalendarDay {
    /// A day from a file. Years no log can hold are mistakes, and are left out.
    init?(loggedOn text: String) {
        guard let day = CalendarDay(isoString: text), (1950 ... 2150).contains(day.components.year) else { return nil }
        self = day
    }
}
