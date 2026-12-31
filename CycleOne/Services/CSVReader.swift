//
//  CSVReader.swift
//  CycleOne
//

import Foundation

/// Splits comma-separated text into rows. Quoted cells can hold commas, line breaks and doubled quotes.
enum CSVReader {
    static func rows(in text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var cell = ""
        var isQuoted = false
        var isAfterQuote = false

        func endCell() {
            row.append(cell)
            cell = ""
            isAfterQuote = false
        }
        func endRow() {
            endCell()
            if row != [""] { rows.append(row) }
            row = []
        }

        for character in text.replacingOccurrences(of: "\u{FEFF}", with: "") {
            switch character {
            case "\"":
                // The second of two quotes in a quoted cell is a quote mark that belongs to the text.
                if !isQuoted, isAfterQuote { cell.append(character) }
                isAfterQuote = isQuoted
                isQuoted.toggle()
            case "," where !isQuoted: endCell()
            case "\n" where !isQuoted, "\r\n" where !isQuoted: endRow()
            default: cell.append(character)
            }
        }
        endRow()
        return rows
    }
}
