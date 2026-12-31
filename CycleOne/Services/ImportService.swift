//
//  ImportService.swift
//  CycleOne
//

import Foundation

/// A log read from another app's export, before any of it is saved.
struct ImportedLog: Equatable {
    enum Source: String {
        case clue
        case flo
        case drip
        case appleHealth = "apple_health"

        var title: String {
            L10n.string("import.source.\(rawValue)")
        }
    }

    let source: Source
    var entries: [CalendarDay: DayEntry] = [:]
    /// How many records had no place in CycleOne, by the name the other app gives them.
    var skipped: [String: Int] = [:]

    var days: ClosedRange<CalendarDay>? {
        guard let first = entries.keys.min(), let last = entries.keys.max() else { return nil }
        return first ... last
    }

    fileprivate mutating func edit(_ day: CalendarDay, _ change: (inout DayEntry) -> Void) {
        var entry = entries[day] ?? DayEntry(day: day)
        change(&entry)
        entries[day] = entry.isEmpty ? nil : entry
    }

    fileprivate mutating func skip(_ name: String) {
        skipped[name, default: 0] += 1
    }
}

nonisolated enum ImportError: Error, Equatable {
    case zipped
    case unknownFormat
    case empty

    @MainActor
    var message: String {
        switch self {
        case .zipped: L10n.string("import.error.zipped")
        case .unknownFormat: L10n.string("import.error.unknown")
        case .empty: L10n.string("import.error.empty")
        }
    }
}

/// Reads the files other apps hand out when someone asks for their data. Everything happens on the phone.
///
/// The formats aren't documented by the apps, so anything unknown is counted and shown instead of guessed at.
enum ImportService {
    /// Clue, Flo and drip files are far smaller. Apple Health exports aren't, and are read as a stream.
    private static let largestPlainFile = 20_000_000

    static func read(_ url: URL) async throws -> ImportedLog {
        let start = try FileHandle(forReadingFrom: url).read(upToCount: 4096) ?? Data()
        if start.starts(with: Data("PK".utf8)) {
            throw ImportError.zipped
        }
        // Read as Latin-1, which has a letter for every byte, because the piece may end in the middle of one.
        let mark = Data([0xEF, 0xBB, 0xBF])
        let opening = (String(bytes: start.starts(with: mark) ? start.dropFirst(3) : start, encoding: .isoLatin1) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let log: ImportedLog
        if opening.hasPrefix("<") {
            log = try await appleHealth(HealthExportReader.records(in: url))
        } else {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            // Looking at the first line first saves reading a large file that is something else.
            let isKnown = opening.hasPrefix("[") || opening.hasPrefix("{") || opening.contains("bleeding.value")
            guard isKnown, size <= largestPlainFile else { throw ImportError.unknownFormat }
            log = try plain(Data(contentsOf: url))
        }
        guard !log.entries.isEmpty else { throw ImportError.empty }
        return log
    }

    static func plain(_ data: Data) throws -> ImportedLog {
        let json = try? JSONSerialization.jsonObject(with: data)
        if let list = json as? [[String: Any]] {
            return clue(list)
        }
        if let object = json as? [String: Any] {
            if let days = object["data"] as? [[String: Any]] {
                return oldClue(days)
            }
            if let data = object["operationalData"] as? [String: Any] {
                return flo(data)
            }
        }
        if json == nil, let text = String(data: data, encoding: .utf8) {
            return try drip(text)
        }
        throw ImportError.unknownFormat
    }

    private static func date(from value: Any?) -> CalendarDay? {
        (value as? String).flatMap { CalendarDay(loggedOn: String($0.prefix(10))) }
    }

    // MARK: - Clue

    private static func clue(_ measurements: [[String: Any]]) -> ImportedLog {
        var log = ImportedLog(source: .clue)
        for item in measurements {
            guard let day = date(from: item["date"]), let type = item["type"] as? String else { continue }
            add(type, item["value"], on: day, to: &log)
        }
        return log
    }

    /// The backup file of older versions: one object a day, with a key for each category.
    private static func oldClue(_ days: [[String: Any]]) -> ImportedLog {
        var log = ImportedLog(source: .clue)
        for item in days {
            guard let day = date(from: item["day"]) else { continue }
            for (type, value) in item.sorted(by: { $0.key < $1.key }) where type != "day" {
                add(type, value, on: day, to: &log)
            }
        }
        return log
    }

    private static func add(_ type: String, _ value: Any?, on day: CalendarDay, to log: inout ImportedLog) {
        if type == "bbt", let reading = value as? [String: Any], let celsius = reading["celsius"] as? Double {
            log.edit(day) {
                $0.temperature = TemperatureUnit.plausibleCelsius.contains(celsius) ? celsius : nil
                $0.ignoresTemperature = $0.temperature != nil && reading["excluded"] as? Bool == true
            }
            return
        }
        if type == "spotting" {
            log.edit(day) { $0.flow = $0.flow.isBleeding ? $0.flow : .spotting }
            return
        }
        for option in options(in: value) {
            if let edit = clueEdits["\(type).\(option)"] {
                log.edit(day, edit)
            } else {
                log.skip("\(type): \(option)")
            }
        }
    }

    /// One choice, a list of choices, or plain words, depending on the category and the version of the app.
    private static func options(in value: Any?) -> [String] {
        switch value {
        case let text as String: [text]
        case let choice as [String: Any]: (choice["option"] as? String).map { [$0] } ?? []
        case let list as [Any]: list.flatMap { options(in: $0) }
        default: []
        }
    }

    private typealias Edit = (inout DayEntry) -> Void

    private static func symptom(_ id: String) -> Edit {
        { $0.symptoms.insert(id) }
    }

    private static let clueEdits: [String: Edit] = [
        "period.light": { $0.flow = .light },
        "period.medium": { $0.flow = .medium },
        "period.heavy": { $0.flow = .heavy },
        "period.very_heavy": { $0.flow = .heavy },
        "period.spotting": { $0.flow = .spotting },
        "pain.period_cramps": symptom("cramps"),
        "pain.cramps": symptom("cramps"),
        "pain.lower_back": symptom("back_pain"),
        "pain.breast_tenderness": symptom("breast_tenderness"),
        "pain.tender_breasts": symptom("breast_tenderness"),
        "pain.headache": symptom("headache"),
        "pain.migraine": symptom("migraine"),
        "pain.leg": symptom("leg_pain"),
        "pain.joint": symptom("joint_pain"),
        "feelings.happy": { $0.mood = .happy },
        "feelings.sad": { $0.mood = .sad },
        "feelings.angry": { $0.mood = .angry },
        "feelings.anxious": { $0.mood = .anxious },
        "feelings.indifferent": { $0.mood = .neutral },
        "feelings.mood_swings": symptom("mood_swings"),
        "energy.energetic": { $0.energy = .high },
        "energy.tired": { $0.energy = .low },
        "energy.exhausted": { $0.energy = .low },
        "sex_life.protected": { $0.intimacy = .protected },
        "sex_life.unprotected": { $0.intimacy = .unprotected },
        "sex_life.masturbation": { $0.intimacy = $0.intimacy ?? .solo },
        "sex_life.high_sex_drive": symptom("sex_drive"),
        "discharge.none": { $0.cervicalFluid = .dry },
        "discharge.sticky": { $0.cervicalFluid = .sticky },
        "discharge.creamy": { $0.cervicalFluid = .creamy },
        "discharge.egg_white": { $0.cervicalFluid = .eggWhite },
        "digestion.nauseous": symptom("nausea"),
        "digestion.bloated": symptom("bloating"),
        "skin.acne": symptom("acne"),
        "tests.ovulation_positive": { $0.ovulationTest = .positive },
        "tests.ovulation_negative": { $0.ovulationTest = .negative },
        "tests.pregnancy_positive": { $0.pregnancyTest = .positive },
        "tests.pregnancy_negative": { $0.pregnancyTest = .negative },
        "birth_control_pill.taken": { $0.birthControlDone = true },
    ]

    // MARK: - Flo

    private static func flo(_ data: [String: Any]) -> ImportedLog {
        var log = ImportedLog(source: .flo)
        for cycle in data["cycles"] as? [[String: Any]] ?? [] {
            guard let first = date(from: cycle["period_start_date"]) else { continue }
            let last = date(from: cycle["period_end_date"]) ?? first
            // Flo's file doesn't say how heavy a day was. The limit is there for ends that were never set.
            for offset in 0 ... (last - first).limited(to: 0 ... 14) {
                log.edit(first + offset) { $0.flow = .medium }
            }
        }
        for event in data["point_events_manual_v2"] as? [[String: Any]] ?? [] {
            guard let day = date(from: event["date"]), let category = event["category"] as? String else { continue }
            let name = [category, event["subcategory"] as? String].compactMap { $0 }.joined(separator: ": ")
            switch name {
            case "OvulationTest: Positive": log.edit(day) { $0.ovulationTest = .positive }
            case "OvulationTest: Negative": log.edit(day) { $0.ovulationTest = .negative }
            default: log.skip(name)
            }
        }
        return log
    }

    // MARK: - drip

    private static func drip(_ text: String) throws -> ImportedLog {
        var rows = CSVReader.rows(in: text)
        guard let header = rows.first, header.contains("date"), header.contains("bleeding.value") else {
            throw ImportError.unknownFormat
        }
        rows.removeFirst()

        var log = ImportedLog(source: .drip)
        for row in rows {
            let cells = Dictionary(zip(header, row), uniquingKeysWith: { first, _ in first })
                .filter { !$0.value.isEmpty }
            guard let day = date(from: cells["date"]) else { continue }
            func isOn(_ column: String) -> Bool {
                cells[column]?.lowercased() == "true"
            }
            // Whether there was protection is what this app asks about, and nothing here says so.
            if isOn("sex.partner"), !isOn("sex.none"), !dripProtection.contains(where: isOn) {
                log.skip("sex: partner")
            }
            log.edit(day) { entry in
                if let value = cells["bleeding.value"].flatMap(Int.init) {
                    entry.flow = isOn("bleeding.exclude") ? .spotting : dripFlows[value] ?? FlowLevel.none
                }
                entry.temperature = cells["temperature.value"].flatMap(TemperatureUnit.celsius.parse)
                entry.ignoresTemperature = entry.temperature != nil && isOn("temperature.exclude")
                entry.cervicalFluid = cells["mucus.texture"].flatMap(Int.init).flatMap { dripFluids[$0] }
                if isOn("sex.none") {
                    entry.intimacy = .unprotected
                } else if dripProtection.contains(where: isOn) {
                    entry.intimacy = .protected
                } else if isOn("sex.solo") {
                    entry.intimacy = .solo
                }
                for (column, mood) in dripMoods where isOn(column) {
                    entry.mood = mood
                }
                if isOn("mood.energetic") { entry.energy = .high }
                entry.symptoms = Set(dripSymptoms.filter { isOn($0.key) }.values)
                let notes = ["note.value", "temperature.note", "pain.note", "mood.note", "sex.note"]
                    .compactMap { cells[$0] }.filter { !$0.isEmpty }
                entry.notes = String(notes.joined(separator: "\n").prefix(DayEntry.notesLimit))
            }
        }
        return log
    }

    private static let dripProtection = [
        "sex.condom", "sex.pill", "sex.iud", "sex.patch", "sex.ring", "sex.implant", "sex.diaphragm", "sex.other",
    ]
    private static let dripFlows: [Int: FlowLevel] = [0: .spotting, 1: .light, 2: .medium, 3: .heavy]
    private static let dripFluids: [Int: CervicalFluid] = [0: .dry, 1: .creamy, 2: .eggWhite]
    private static let dripMoods: [(String, Mood)] = [
        ("mood.balanced", .calm), ("mood.fine", .neutral), ("mood.happy", .happy),
        ("mood.stressed", .anxious), ("mood.anxious", .anxious), ("mood.sad", .sad), ("mood.angry", .angry),
    ]

    private static let dripSymptoms = [
        "pain.cramps": "cramps", "pain.headache": "headache", "pain.backache": "back_pain",
        "pain.nausea": "nausea", "pain.tenderBreasts": "breast_tenderness", "pain.migraine": "migraine",
        "mood.fatigue": "fatigue",
    ]
}

// MARK: - Apple Health

extension ImportService {
    static func appleHealth(_ records: [HealthRecord]) -> ImportedLog {
        var log = ImportedLog(source: .appleHealth)
        for record in records {
            guard let day = date(from: record.start) else { continue }
            let value = record.value
            log.edit(day) { entry in
                switch record.type {
                case "MenstrualFlow":
                    entry.flow = flow(value).map { $0.intensity > entry.flow.intensity ? $0 : entry.flow } ?? entry.flow
                case "IntermenstrualBleeding":
                    entry.flow = entry.flow.isBleeding ? entry.flow : .spotting
                case "BasalBodyTemperature":
                    let unit: TemperatureUnit = record.unit == "degF" ? .fahrenheit : .celsius
                    entry.temperature = unit.parse(value)
                case "OvulationTestResult":
                    let isPositive = value.hasSuffix("Positive") || value.hasSuffix("LuteinizingHormoneSurge")
                    entry.ovulationTest = isPositive ? .positive : value.hasSuffix("Negative") ? .negative : nil
                case "PregnancyTestResult":
                    entry.pregnancyTest = value.hasSuffix("Positive") ? .positive
                        : value.hasSuffix("Negative") ? .negative : nil
                case "CervicalMucusQuality":
                    entry.cervicalFluid = healthFluids.first { value.hasSuffix($0.key) }?.value
                case "SexualActivity":
                    entry.intimacy = record.isProtected.map { $0 ? .protected : .unprotected } ?? entry.intimacy
                default:
                    if let id = HealthExportReader.symptoms[record.type], !value.hasSuffix("NotPresent") {
                        entry.symptoms.insert(id)
                    }
                }
            }
        }
        return log
    }

    private static let healthFluids: [String: CervicalFluid] = [
        "Dry": .dry, "Sticky": .sticky, "Creamy": .creamy, "Watery": .watery, "EggWhite": .eggWhite,
    ]

    private static func flow(_ value: String) -> FlowLevel? {
        if value.hasSuffix("Light") { return .light }
        if value.hasSuffix("Heavy") { return .heavy }
        // "Unspecified" is what Health stores when only the day was marked.
        return value.hasSuffix("Medium") || value.hasSuffix("Unspecified") ? .medium : nil
    }
}
