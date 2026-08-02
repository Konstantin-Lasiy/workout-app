import Foundation
import Testing

@testable import LudusCore

@Suite("CSV reader")
struct CSVReaderTests {

    @Test("Plain records split on commas")
    func plainRecords() {
        let rows = CSVReader.rows(from: "a,b,c\n1,2,3\n")
        #expect(rows.count == 2)
        #expect(rows[0].fields == ["a", "b", "c"])
        #expect(rows[1].fields == ["1", "2", "3"])
    }

    @Test("Quoted fields keep their commas")
    func quotedCommas() {
        let rows = CSVReader.rows(from: "name,note\n\"Row, Barbell\",\"heavy, but clean\"\n")
        #expect(rows[1].fields == ["Row, Barbell", "heavy, but clean"])
    }

    @Test("Doubled quotes decode to one quote")
    func escapedQuotes() {
        let rows = CSVReader.rows(from: "a\n\"he said \"\"go\"\"\"\n")
        #expect(rows[1].fields == ["he said \"go\""])
    }

    @Test("Newlines inside quotes stay inside the field")
    func embeddedNewlines() {
        let rows = CSVReader.rows(from: "a,b\n\"line one\nline two\",second\n")
        #expect(rows.count == 2)
        #expect(rows[1].fields == ["line one\nline two", "second"])
        // The record is reported at the line it opened on.
        #expect(rows[1].line == 2)
    }

    @Test("CRLF endings are handled, inside quotes and out")
    func carriageReturns() {
        let rows = CSVReader.rows(from: "a,b\r\n1,\"x\r\ny\"\r\n")
        #expect(rows.count == 2)
        #expect(rows[1].fields == ["1", "x\ny"])
    }

    @Test("A lone CR terminates a record")
    func loneCarriageReturn() {
        let rows = CSVReader.rows(from: "a,b\r1,2\r")
        #expect(rows.count == 2)
        #expect(rows[1].fields == ["1", "2"])
    }

    @Test("A final record without a newline is still read")
    func noTrailingNewline() {
        let rows = CSVReader.rows(from: "a,b\n1,2")
        #expect(rows.count == 2)
        #expect(rows[1].fields == ["1", "2"])
    }

    @Test("Blank lines are dropped without shifting later line numbers")
    func blankLines() {
        let rows = CSVReader.rows(from: "a,b\n\n\n1,2\n")
        #expect(rows.count == 2)
        #expect(rows[1].fields == ["1", "2"])
        #expect(rows[1].line == 4)
    }

    @Test("A UTF-8 BOM is stripped from the first header cell")
    func byteOrderMark() {
        let rows = CSVReader.rows(from: "\u{FEFF}Date,Reps\n2024-01-01,5\n")
        #expect(rows[0].fields[0] == "Date")
    }

    @Test("Empty fields are preserved, including trailing ones")
    func emptyFields() {
        let rows = CSVReader.rows(from: "a,b,c\n,,\n1,,3\n")
        #expect(rows[1].fields == ["", "", ""])
        #expect(rows[2].fields == ["1", "", "3"])
    }

    @Test("Unicode survives round-trip")
    func unicode() {
        let rows = CSVReader.rows(from: "name\n\"Übungen — 日本語 🏋️\"\n")
        #expect(rows[1].fields == ["Übungen — 日本語 🏋️"])
    }

    @Test("An unterminated quote consumes the rest of the file without crashing")
    func unterminatedQuote() {
        let rows = CSVReader.rows(from: "a,b\n\"never closed,still going\n1,2\n")
        #expect(rows.count == 2)
        #expect(rows[1].fields.first == "never closed,still going\n1,2\n")
    }

    @Test("A quote inside an unquoted field is kept verbatim")
    func strayQuote() {
        let rows = CSVReader.rows(from: "a\n5\" bar\n")
        #expect(rows[1].fields == ["5\" bar"])
    }

    @Test("Empty input yields no rows")
    func emptyInput() {
        #expect(CSVReader.rows(from: "").isEmpty)
        #expect(CSVReader.rows(from: "\n\n\n").isEmpty)
    }

    @Test("Row subscript is bounds-safe")
    func boundsSafeSubscript() {
        let row = CSVRow(line: 1, fields: ["a"])
        #expect(row[0] == "a")
        #expect(row[9] == "")
        #expect(row[-1] == "")
    }

    @Test("Latin-1 bytes decode when UTF-8 fails")
    func latin1Fallback() {
        let bytes = Data([0x44, 0x61, 0x74, 0x65, 0x0A, 0xE9])  // "Date\n" + é in Latin-1
        let decoded = CSVReader.decode(bytes)
        #expect(decoded != nil)
        #expect(decoded?.contains("Date") == true)
    }

    @Test("A large file reads in reasonable time")
    func largeFile() {
        var text = "Date,Workout Name,Exercise Name,Set Order,Weight,Reps\n"
        for index in 0..<5_000 {
            text += "2025-01-01 08:00:00,Session,\"Bench Press (Barbell)\",\(index % 5 + 1),135,5\n"
        }
        let rows = CSVReader.rows(from: text)
        #expect(rows.count == 5_001)
    }
}
