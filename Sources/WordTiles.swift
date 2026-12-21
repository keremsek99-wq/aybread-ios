import Foundation

/// Indices keep two copies of the same letter separately selectable.
/// ReadingCard supplies units such as ու that should move as one tile.
struct WordTiles: Equatable {
    let units: [String]
    let rack: [Int]
    private(set) var selected: [Int] = []

    init(_ units: [String]) {
        self.units = units
        var order = Array(units.indices).shuffled()
        if units.count > 1, order.map({ units[$0] }) == units,
           let different = order.firstIndex(where: { units[$0] != units[0] }) {
            order.swapAt(0, different)
        }
        rack = order
    }

    var answer: String { selected.map { units[$0] }.joined() }
    var full: Bool { !units.isEmpty && selected.count == units.count }
    var correct: Bool { full && answer == units.joined() }

    mutating func add(_ id: Int) {
        guard units.indices.contains(id), !selected.contains(id) else { return }
        selected.append(id)
    }

    mutating func undo() { _ = selected.popLast() }
    mutating func clear() { selected.removeAll() }
}
