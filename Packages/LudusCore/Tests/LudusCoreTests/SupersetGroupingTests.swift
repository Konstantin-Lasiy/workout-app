import Foundation
import Testing
@testable import LudusCore

@Suite("Superset grouping")
struct SupersetGroupingTests {
    @Test("Items with no group each get their own run")
    func noGrouping() {
        let items = [1, 2, 3]
        let runs = SupersetGrouping.group(items) { _ in nil }
        #expect(runs == [[1], [2], [3]])
    }

    @Test("Consecutive items sharing a group id are merged")
    func consecutiveMerge() {
        struct Row { let id: Int; let group: Int? }
        let rows = [
            Row(id: 0, group: 1),
            Row(id: 1, group: 1),
            Row(id: 2, group: nil),
            Row(id: 3, group: 2),
            Row(id: 4, group: 2),
            Row(id: 5, group: 2),
        ]
        let runs = SupersetGrouping.group(rows) { $0.group }.map { $0.map(\.id) }
        #expect(runs == [[0, 1], [2], [3, 4, 5]])
    }

    @Test("Non-adjacent items sharing a group id are not merged")
    func nonAdjacentSameGroup() {
        struct Row { let id: Int; let group: Int? }
        let rows = [
            Row(id: 0, group: 1),
            Row(id: 1, group: 2),
            Row(id: 2, group: 1),
        ]
        let runs = SupersetGrouping.group(rows) { $0.group }.map { $0.map(\.id) }
        #expect(runs == [[0], [1], [2]])
    }

    @Test("Adjacent nil-group items never merge with each other")
    func adjacentNilsStaySeparate() {
        struct Row { let id: Int; let group: Int? }
        let rows = [Row(id: 0, group: nil), Row(id: 1, group: nil)]
        let runs = SupersetGrouping.group(rows) { $0.group }.map { $0.map(\.id) }
        #expect(runs == [[0], [1]])
    }

    @Test("Empty input produces no runs")
    func empty() {
        let runs = SupersetGrouping.group([Int]()) { value in value }
        #expect(runs.isEmpty)
    }
}
