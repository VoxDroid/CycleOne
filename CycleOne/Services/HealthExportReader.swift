//
//  HealthExportReader.swift
//  CycleOne
//

import Foundation

/// One line of an Apple Health export that says something about a cycle.
nonisolated struct HealthRecord: Equatable, Sendable {
    /// Without the "HKCategoryTypeIdentifier" in front.
    let type: String
    let value: String
    let unit: String
    /// `2026-12-31 07:30:00 +0800`, in the time zone the phone was in.
    let start: String
    var isProtected: Bool?
}

/// Goes through `export.xml` piece by piece. After a few years with a watch the file can be larger than the
/// phone's memory, and almost none of it is about cycles.
private final nonisolated class HealthExportReader: NSObject, XMLParserDelegate {
    static let symptoms = [
        "AbdominalCramps": "cramps", "Acne": "acne", "Bloating": "bloating", "BreastPain": "breast_tenderness",
        "Constipation": "constipation", "Diarrhea": "diarrhea", "Dizziness": "dizziness", "Fatigue": "fatigue",
        "Headache": "headache", "HotFlashes": "hot_flashes", "LowerBackPain": "back_pain",
        "MemoryLapse": "brain_fog", "MoodChanges": "mood_swings", "Nausea": "nausea", "NightSweats": "night_sweats",
        "PelvicPain": "pelvic_pain", "RapidPoundingOrFlutteringHeartbeat": "heart_racing",
        "VaginalDryness": "vaginal_dryness",
    ]

    private static let others: Set<String> = [
        "MenstrualFlow", "IntermenstrualBleeding", "BasalBodyTemperature", "OvulationTestResult",
        "PregnancyTestResult", "CervicalMucusQuality", "SexualActivity",
    ]

    private var records: [HealthRecord] = []
    private var isInsideRecord = false

    static func records(in url: URL) async throws -> [HealthRecord] {
        try await Task.detached(priority: .userInitiated) {
            guard let parser = InputStream(url: url).map(XMLParser.init(stream:))
            else { throw ImportError.unknownFormat }
            let reader = HealthExportReader()
            parser.delegate = reader
            guard parser.parse() || !reader.records.isEmpty else { throw ImportError.unknownFormat }
            return reader.records
        }.value
    }

    func parser(
        _ parser: XMLParser,
        didStartElement name: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String]
    ) {
        if name == "Record" {
            let type = (attributes["type"] ?? "")
                .replacingOccurrences(of: "HKCategoryTypeIdentifier", with: "")
                .replacingOccurrences(of: "HKQuantityTypeIdentifier", with: "")
            isInsideRecord = Self.others.contains(type) || Self.symptoms[type] != nil
            if isInsideRecord {
                records.append(HealthRecord(
                    type: type,
                    value: attributes["value"] ?? "",
                    unit: attributes["unit"] ?? "",
                    start: attributes["startDate"] ?? ""
                ))
            }
        } else if isInsideRecord, attributes["key"] == "HKSexualActivityProtectionUsed" {
            records[records.count - 1].isProtected = attributes["value"] == "1"
        }
    }
}
