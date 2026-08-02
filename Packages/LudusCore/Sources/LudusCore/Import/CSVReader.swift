import Foundation

/// One physical record of a CSV document.
public struct CSVRow: Sendable, Equatable {
    /// 1-based line number the record *started* on, used for warning messages.
    /// A record spanning a quoted newline reports the line it opened on.
    public let line: Int
    public let fields: [String]

    public init(line: Int, fields: [String]) {
        self.line = line
        self.fields = fields
    }

    /// A line with nothing on it at all. `,,` is *not* blank — it is three
    /// empty fields, and dropping it would make the reader lossy.
    public var isBlank: Bool {
        fields.count <= 1 && (fields.first ?? "").trimmingCharacters(in: .whitespaces).isEmpty
    }

    public subscript(index: Int) -> String {
        index >= 0 && index < fields.count ? fields[index] : ""
    }
}

/// A minimal, allocation-conscious RFC 4180 reader.
///
/// Handles the parts of the spec that actually show up in Strong exports and in
/// hand-edited files: quoted fields, commas and newlines inside quotes, `""` as
/// an escaped quote, CRLF or LF line endings, a UTF-8 BOM, and a final record
/// with no trailing newline. Non-conforming input is read leniently rather than
/// rejected — a stray quote in the middle of an unquoted field is kept
/// verbatim — because refusing to read a 1,700-row export over one bad byte is
/// worse than importing it with a counted warning.
public enum CSVReader {
    /// Splits `text` into records. Fully blank lines are dropped.
    ///
    /// Scanning happens over unicode *scalars*, not `Character`s: Swift treats
    /// CRLF as a single grapheme cluster, so a `Character`-based scanner would
    /// silently fail to see the line break in a Windows-encoded export.
    public static func rows(from text: String) -> [CSVRow] {
        var scalars = Substring(text).unicodeScalars[...]
        // Strip a UTF-8 BOM if the file carries one.
        if scalars.first == "\u{FEFF}" { scalars = scalars.dropFirst() }

        var rows: [CSVRow] = []
        var fields: [String] = []
        var field = ""
        var inQuotes = false
        var line = 1
        var recordLine = 1
        var sawAnyContent = false

        func endField() {
            fields.append(field)
            field = ""
        }

        func endRecord() {
            endField()
            let row = CSVRow(line: recordLine, fields: fields)
            if !row.isBlank { rows.append(row) }
            fields = []
            sawAnyContent = false
            recordLine = line
        }

        var index = scalars.startIndex
        while index < scalars.endIndex {
            let scalar = scalars[index]
            if !sawAnyContent { recordLine = line }

            if inQuotes {
                if scalar == "\"" {
                    let next = scalars.index(after: index)
                    if next < scalars.endIndex, scalars[next] == "\"" {
                        field.unicodeScalars.append("\"")  // escaped quote
                        index = scalars.index(after: next)
                        continue
                    }
                    inQuotes = false
                } else if scalar == "\r" {
                    // Normalise CRLF inside a quoted field to a bare newline.
                    let next = scalars.index(after: index)
                    field.unicodeScalars.append("\n")
                    line += 1
                    if next < scalars.endIndex, scalars[next] == "\n" {
                        index = scalars.index(after: next)
                        continue
                    }
                } else {
                    if scalar == "\n" { line += 1 }
                    field.unicodeScalars.append(scalar)
                }
                sawAnyContent = true
                index = scalars.index(after: index)
                continue
            }

            switch scalar {
            case "\"":
                // A quote only opens a quoted field at the start of that field.
                if field.isEmpty {
                    inQuotes = true
                } else {
                    field.unicodeScalars.append(scalar)
                }
                sawAnyContent = true
            case ",":
                endField()
                sawAnyContent = true
            case "\r":
                let next = scalars.index(after: index)
                line += 1
                endRecord()
                recordLine = line
                if next < scalars.endIndex, scalars[next] == "\n" {
                    index = scalars.index(after: next)
                    continue
                }
            case "\n":
                line += 1
                endRecord()
                recordLine = line
            default:
                field.unicodeScalars.append(scalar)
                sawAnyContent = true
            }
            index = scalars.index(after: index)
        }

        // Trailing record with no newline terminator.
        if !field.isEmpty || !fields.isEmpty || sawAnyContent {
            endRecord()
        }
        return rows
    }

    /// Decodes CSV bytes, preferring UTF-8 and falling back to Latin-1 so a file
    /// exported on a non-Unicode locale still reads instead of failing outright.
    public static func decode(_ data: Data) -> String? {
        String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? String(data: data, encoding: .macOSRoman)
    }
}
