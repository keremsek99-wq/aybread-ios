import Foundation

/// Uses the exact spelling printed in the course. Inflected words still open their dictionary form.
struct PassageGap {
    let day: Int
    let scene: ReadingScene
    let card: ReadingCard
    let printed: String
    let masked: String
    let choices: [String]

    private static let forms = [
        "թանգարան": "Թանգարանը", "այգի": "Այգին",
        "առավոտ": "Առավոտյան", "կեսօր": "Կեսօրին", "երեկո": "Երեկոյան",
        "դուռ": "Դուռը", "բանալի": "Բանալին", "գիրք": "Գիրքը",
        "գրիչ": "Գրիչը", "տետր": "տետրի", "քույր": "քույրն"
    ]

    static func targets(_ day: ReadingDay) -> [(card: ReadingCard, printed: String)] {
        guard let text = day.scene?.text else { return [] }
        return day.words.compactMap { card in
            let form = forms[card.face] ?? card.face
            guard let range = matchingRange(form, in: text) else { return nil }
            return (card, String(text[range]))
        }
    }

    private static func matchingRange(_ form: String, in text: String) -> Range<String.Index>? {
        guard !form.isEmpty else { return nil }
        var cursor = text.startIndex
        while cursor < text.endIndex,
              let range = text.range(of: form, options: .caseInsensitive, range: cursor..<text.endIndex) {
            if text[..<range.lowerBound].last?.isLetter != true,
               text[range.upperBound...].first?.isLetter != true { return range }
            cursor = range.upperBound
        }
        return nil
    }

    init?(_ day: ReadingDay, rotation: Int) {
        guard let passage = day.scene else { return nil }
        let words = Self.targets(day)
        guard !words.isEmpty else { return nil }
        let target = words[max(0, rotation) % words.count]
        var prompt = passage.text
        while let range = Self.matchingRange(target.printed, in: prompt) {
            prompt.replaceSubrange(range, with: "▰▰▰")
        }
        self.day = day.id
        scene = passage
        card = target.card
        printed = target.printed
        masked = prompt
        // Prefer different words that already occur in this text. For very short signs
        // use vocabulary from the same lesson first, then nearby lessons.
        var candidates = [target.printed]
        var seen: Set<String> = [target.card.id]
        let neighbours = ReaderBook.days.sorted { abs($0.id - day.id) < abs($1.id - day.id) }
        for other in neighbours.flatMap(\.words) {
            guard seen.insert(other.id).inserted else { continue }
            let option = words.first(where: { $0.card.id == other.id })?.printed ?? other.face
            guard !candidates.contains(where: { $0.lowercased() == option.lowercased() }) else { continue }
            candidates.append(option)
            if candidates.count == 3 { break }
        }
        guard candidates.count == 3 else { return nil }
        choices = candidates.shuffled()
    }
}

enum WorkshopScope: String, CaseIterable, Identifiable {
    case all = "All texts"
    case completed = "Finished lessons"
    case missed = "Missed texts"
    var id: Self { self }
}

struct WorkshopLog: Equatable, Codable {
    private(set) var misses = Set<Int>()
    private(set) var solved = [Int: Int]()
    private var recent = [Int]()

    mutating func record(_ day: Int, correct: Bool) {
        if correct {
            misses.remove(day)
            solved[day, default: 0] += 1
        } else {
            misses.insert(day)
        }
        recent.removeAll { $0 == day }
        recent.append(day)
    }

    func deck(_ scope: WorkshopScope, completed: Set<Int>) -> [ReadingDay] {
        let days = ReaderBook.days.filter { day in
            switch scope {
            case .all: return true
            case .completed: return completed.contains(day.id)
            case .missed: return misses.contains(day.id)
            }
        }
        return days.sorted { a, b in
            // Show missed texts first. Start new readers with the easiest unseen texts.
            let lhs = (misses.contains(a.id) ? 0 : 1, recent.firstIndex(of: a.id) ?? -1, a.id)
            let rhs = (misses.contains(b.id) ? 0 : 1, recent.firstIndex(of: b.id) ?? -1, b.id)
            return lhs < rhs
        }
    }
}

struct PassageChallenge {
    let prompts: [PassageGap]
    private(set) var index = 0
    private(set) var picked: String?
    private(set) var misses: [Int] = []
    var current: PassageGap? { prompts.indices.contains(index) ? prompts[index] : nil }
    var finished: Bool { !prompts.isEmpty && index == prompts.count }
    var correctCount: Int { index + (picked == nil ? 0 : 1) - misses.count }

    init(days: [ReadingDay], log: WorkshopLog) {
        var seen = Set<Int>()
        prompts = Array(days.filter { seen.insert($0.id).inserted }.compactMap {
            PassageGap($0, rotation: log.solved[$0.id] ?? 0)
        }.prefix(5))
    }

    mutating func answer(_ option: String, book: inout ReadingProgress) {
        guard let question = current, picked == nil, question.choices.contains(option) else { return }
        picked = option
        let correct = option == question.printed
        if !correct { misses.append(question.day) }
        book.notePassage(question.day, correct: correct)
    }

    mutating func next() {
        guard picked != nil, current != nil else { return }
        index += 1
        picked = nil
    }
}
