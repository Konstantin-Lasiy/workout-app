import Foundation

/// Search + filter state shared by the exercises tab and `ExercisePickerView`.
///
/// Kept as a plain value type (not `@Observable`) so it can be handed to
/// `ExerciseListContent`'s initializer by value — that is what lets the
/// `@Query` predicate inside rebuild on every change. See that file for why.
struct ExerciseFilterState: Equatable {
    var searchText: String = ""
    var bodyParts: Set<String> = []
    var equipment: Set<String> = []
    var includeArchived: Bool = false

    var hasActiveFilters: Bool {
        !bodyParts.isEmpty || !equipment.isEmpty || includeArchived
    }

    /// Dismissible chips for the currently active filters, in a stable order.
    var chips: [FilterChip] {
        var result: [FilterChip] = []
        result += bodyParts.sorted().map { FilterChip(kind: .bodyPart, value: $0) }
        result += equipment.sorted().map { FilterChip(kind: .equipment, value: $0) }
        if includeArchived {
            result.append(FilterChip(kind: .archived, value: "archived"))
        }
        return result
    }

    mutating func remove(_ chip: FilterChip) {
        switch chip.kind {
        case .bodyPart: bodyParts.remove(chip.value)
        case .equipment: equipment.remove(chip.value)
        case .archived: includeArchived = false
        }
    }

    mutating func clearAll() {
        bodyParts.removeAll()
        equipment.removeAll()
        includeArchived = false
    }
}

/// One removable chip representing an active filter.
struct FilterChip: Identifiable, Equatable {
    enum Kind {
        case bodyPart
        case equipment
        case archived
    }

    let kind: Kind
    let value: String

    var id: String { "\(kind)-\(value)" }

    var label: String {
        switch kind {
        case .bodyPart, .equipment: value.capitalized
        case .archived: "Archived"
        }
    }
}
