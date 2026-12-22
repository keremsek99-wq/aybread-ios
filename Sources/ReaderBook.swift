import Foundation

enum ReadingAccent: String, CaseIterable, Identifiable, Codable {
    case eastern = "Eastern"
    case western = "Western"
    var id: String { rawValue }
}

enum GlossLanguage: String, CaseIterable, Identifiable, Codable {
    case english = "English"
    case french = "Français"
    case russian = "Русский"
    case turkish = "Türkçe"
    var id: String { rawValue }
}

struct ReadingCard: Identifiable, Hashable, Decodable {
    let id: String
    let face: String
    let small: String?
    let eastern: String
    let western: String
    let meanings: [String]
    var isLetter: Bool { small != nil }
    var pair: String { small.map { face + " " + $0 } ?? face }

    init(_ upper: String, _ lower: String, _ east: String, _ west: String? = nil) {
        id = "form." + lower
        face = upper
        small = lower
        eastern = east
        western = west ?? east
        meanings = []
    }

    init(word: String, _ en: String, _ fr: String, _ ru: String, _ east: String,
         _ west: String? = nil, tr: String? = nil) {
        id = "read." + word
        face = word
        small = nil
        eastern = east
        western = west ?? east
        meanings = [en, fr, ru, tr ?? en]
    }

    private enum Key: CodingKey { case face, small, east, west, en, fr, ru, tr }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: Key.self)
        let face = try data.decode(String.self, forKey: .face)
        let east = try data.decode(String.self, forKey: .east)
        let west = try data.decode(String.self, forKey: .west)
        if let lower = try data.decodeIfPresent(String.self, forKey: .small) {
            self.init(face, lower, east, west)
        } else {
            self.init(word: face, try data.decode(String.self, forKey: .en),
                      try data.decode(String.self, forKey: .fr), try data.decode(String.self, forKey: .ru),
                      east, west, tr: try data.decode(String.self, forKey: .tr))
        }
    }

    func sound(_ accent: ReadingAccent) -> String { accent == .eastern ? eastern : western }
    func response(_ language: GlossLanguage) -> String {
        if let small { return small }
        switch language {
        case .english: return meanings[0]
        case .french: return meanings[1]
        case .russian: return meanings[2]
        case .turkish: return meanings[3]
        }
    }

    // Keep the original spelling. Combining ո and ւ never changes an answer's casing.
    var tiles: [String] {
        let characters = Array(face)
        var pieces: [String] = []
        var i = 0
        while i < characters.count {
            if i + 1 < characters.count {
                let two = String(characters[i...(i + 1)])
                if two.lowercased() == "ու" {
                    pieces.append(two)
                    i += 2
                    continue
                }
            }
            pieces.append(String(characters[i]))
            i += 1
        }
        return pieces
    }
}

struct ReadingScene: Decodable, Hashable {
    let text: String
    let translation: String
    let question: String
    let options: [String]
    let answer: Int
    let why: String
    let sources: [String]
}

struct ReadingDay: Identifiable, Decodable {
    let id: Int
    let title: String
    let symbol: String
    let note: String
    let forms: [String]
    let words: [ReadingCard]
    let scene: ReadingScene?

    init(_ id: Int, _ title: String, _ symbol: String, _ forms: String, _ note: String,
         _ words: [ReadingCard], scene: ReadingScene? = nil) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.forms = forms.split(separator: " ").map(String.init)
        self.note = note
        self.words = words
        self.scene = scene
    }

    var letters: [ReadingCard] {
        forms.compactMap { symbol in ReaderBook.alphabet.first { $0.small == symbol } }
    }
    var cards: [ReadingCard] { letters + words }
}

struct CourseData: Decodable {
    let alphabet: [ReadingCard]
    let days: [ReadingDay]

    func isValid() -> Bool {
        let forms = alphabet.compactMap(\.small)
        let listed = days.flatMap(\.forms)
        let words = days.flatMap(\.words)
        let cards = alphabet + words
        guard days.map(\.id) == Array(1...30), forms.count == 40, alphabet.count == 40,
              Set(listed) == Set(forms), listed.count == forms.count, words.count == 103,
              Set(cards.map(\.id)).count == cards.count,
              cards.allSatisfy({ !$0.face.isEmpty && !$0.eastern.isEmpty && !$0.western.isEmpty }),
              words.allSatisfy({ !$0.isLetter && $0.meanings.count == 4 && !$0.meanings.contains("") })
        else { return false }
        return days.allSatisfy { day in
            guard !day.words.isEmpty, let scene = day.scene else { return false }
            return !scene.text.isEmpty && !scene.question.isEmpty && !scene.why.isEmpty &&
                scene.options.count == 3 && Set(scene.options).count == 3 &&
                scene.options.indices.contains(scene.answer)
        }
    }
}

// Two sound guides for one printed spelling. A day ID and card ID survive an upgrade.
enum ReaderBook {
    private static let course: CourseData? = {
        guard let url = Bundle.main.url(forResource: "course", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let material = try? JSONDecoder().decode(CourseData.self, from: data),
              material.isValid() else { return nil }
        return material
    }()
    static let alphabet: [ReadingCard] = course?.alphabet ?? []
    static let days: [ReadingDay] = course?.days ?? []
    /// Lessons 1 to 14 introduce all 40 letter forms. They are free.
    static let freeLessons = 14
    static let all = days.flatMap(\.cards)
    static let words = days.flatMap(\.words)

    static func choices(for card: ReadingCard, language: GlossLanguage) -> [ReadingCard] {
        let day = days.first { $0.cards.contains(card) }
        let primary: [ReadingCard] = card.isLetter ? (day?.letters ?? []) : (day?.words ?? [])
        let secondary = card.isLetter ? alphabet : words
        var seen: Set<String> = [card.response(language)]
        var options = [card]
        for candidate in primary.shuffled() + secondary.shuffled() {
            if seen.insert(candidate.response(language)).inserted { options.append(candidate) }
            if options.count == 3 { break }
        }
        return options.shuffled()
    }
}

extension ReadingDay {
    func isLocked(_ unlocked: Bool) -> Bool { !unlocked && id > ReaderBook.freeLessons }
}
