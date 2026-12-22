import SwiftUI

struct CardTrace: Equatable, Codable {
    private(set) var due: Date
    private(set) var run: Int
    private(set) var needsHelp: Bool

    init(now: Date) {
        due = now
        run = 0
        needsHelp = false
    }

    mutating func mark(correct: Bool, now: Date, calendar: Calendar) {
        if !correct {
            run = 0
            needsHelp = true
            due = now
            return
        }
        guard needsHelp || now >= due else { return }
        let schedule = [1, 3, 7, 14, 30]
        let index = min(max(run, 0), schedule.count - 1)
        run = index + 1
        let start = calendar.startOfDay(for: now)
        due = calendar.date(byAdding: .day, value: schedule[index], to: start)
            ?? start.addingTimeInterval(86400 * Double(schedule[index]))
        needsHelp = false
    }
}

enum ExtraSkill: String, Codable {
    case eastern, western, spelling
}

struct ReadingProgress: Codable, Equatable {
    private(set) var traces: [String: CardTrace] = [:]
    private(set) var completed: Set<Int> = []
    var accent = ReadingAccent.eastern
    var language = GlossLanguage.english

    // Optional for seamless decoding of saved v0.1 journals.
    private var lastPractised: [String: Date]?
    private var practiceErrors: [String: ExtraSkill]?
    private var savedIDs: [String]?
    private var pausedLessons: [LessonBookmark]?
    // A workshop answer never awards a lesson or reschedules an existing flashcard.
    private var passageLog: WorkshopLog?
    var workshop: WorkshopLog { passageLog ?? WorkshopLog() }

    mutating func notePassage(_ day: Int, correct: Bool) {
        var log = workshop
        log.record(day, correct: correct)
        passageLog = log
    }

    var savedCards: [ReadingCard] {
        let known = Dictionary(uniqueKeysWithValues: ReaderBook.all.map { ($0.id, $0) })
        return (savedIDs ?? []).compactMap { known[$0] }
    }

    func isSaved(_ card: ReadingCard) -> Bool {
        savedIDs?.contains(card.id) == true
    }

    mutating func toggleSaved(_ card: ReadingCard) {
        var ids = savedIDs ?? []
        if ids.contains(card.id) {
            ids.removeAll { $0 == card.id }
        } else {
            ids.insert(card.id, at: 0)
        }
        savedIDs = ids.isEmpty ? nil : ids
    }

    var nextDay: ReadingDay? { ReaderBook.days.first { !completed.contains($0.id) } }

    func bookmark(for day: ReadingDay) -> LessonBookmark? {
        guard !completed.contains(day.id),
              let mark = pausedLessons?.first(where: { $0.dayID == day.id }),
              mark.matches(day) else { return nil }
        return mark
    }

    mutating func save(_ mark: LessonBookmark) {
        var marks = pausedLessons ?? []
        marks.removeAll { $0.dayID == mark.dayID }
        marks.insert(mark, at: 0)
        pausedLessons = marks
    }

    var pausedDay: ReadingDay? {
        for mark in pausedLessons ?? [] {
            if let day = ReaderBook.days.first(where: { $0.id == mark.dayID }),
               bookmark(for: day) != nil { return day }
        }
        return nil
    }
    var missed: [ReadingCard] { ReaderBook.all.filter { traces[$0.id]?.needsHelp == true } }
    var formsRead: Int { ReaderBook.alphabet.filter { traces[$0.id] != nil }.count }

    func today(_ date: Date, calendar: Calendar = .current) -> Int {
        lastPractised?.values.filter { calendar.isDate($0, inSameDayAs: date) }.count ?? 0
    }

    func due(at now: Date) -> [ReadingCard] {
        ReaderBook.all.filter { card in
            guard let trace = traces[card.id] else { return false }
            return !trace.needsHelp && trace.due <= now
        }.sorted {
            let lhs = traces[$0.id]?.due ?? .distantFuture
            let rhs = traces[$1.id]?.due ?? .distantFuture
            return lhs == rhs ? $0.id < $1.id : lhs < rhs
        }
    }

    func nextReview(after now: Date) -> Date? {
        traces.values.filter { !$0.needsHelp && $0.due > now }.map(\.due).min()
    }

    private mutating func count(_ card: ReadingCard, at now: Date) {
        if lastPractised == nil { lastPractised = [:] }
        lastPractised?[card.id] = now
    }

    mutating func submit(_ card: ReadingCard, correct: Bool, now: Date = Date(), calendar: Calendar = .current) {
        count(card, at: now)
        practiceErrors?[card.id] = nil
        var trace = traces[card.id] ?? CardTrace(now: now)
        trace.mark(correct: correct, now: now, calendar: calendar)
        traces[card.id] = trace
    }

    /// A sound or spelling success can repair that same drill, but must
    /// never skip a scheduled meaning test or clear a different mistake.
    mutating func practise(_ card: ReadingCard, skill: ExtraSkill, correct: Bool,
                           now: Date = Date(), calendar: Calendar = .current) {
        count(card, at: now)
        if let previous = traces[card.id] {
            if previous.needsHelp {
                guard practiceErrors?[card.id] == skill, correct else { return }
            } else if correct { return }
        }
        var trace = traces[card.id] ?? CardTrace(now: now)
        trace.mark(correct: correct, now: now, calendar: calendar)
        traces[card.id] = trace
        if !correct && practiceErrors == nil { practiceErrors = [:] }
        practiceErrors?[card.id] = correct ? nil : skill
    }

    mutating func complete(_ day: ReadingDay, sceneCorrect: Bool = false) {
        guard day.scene == nil || sceneCorrect,
              !day.cards.isEmpty, day.cards.allSatisfy({ traces[$0.id]?.needsHelp == false }) else { return }
        completed.insert(day.id)
        pausedLessons?.removeAll { $0.dayID == day.id }
        if pausedLessons?.isEmpty == true { pausedLessons = nil }
    }
}

struct StudyRoute: Identifiable {
    enum Mode: Equatable {
        case read, sounds(ReadingAccent), build

        var skill: ExtraSkill? {
            switch self {
            case .read: return nil
            case .sounds(let accent): return accent == .eastern ? .eastern : .western
            case .build: return .spelling
            }
        }
    }

    let id = UUID()
    let title: String
    let cards: [ReadingCard]
    let lesson: ReadingDay?
    let mode: Mode

    init(day: ReadingDay) {
        lesson = day
        title = "Day \(day.id)"
        cards = day.cards
        mode = .read
    }

    init(title: String, cards: [ReadingCard]) {
        self.title = title
        self.cards = Array(cards.prefix(12))
        lesson = nil
        mode = .read
    }

    init(sounds accent: ReadingAccent) {
        title = "\(accent.rawValue) sounds"
        let pool = ReaderBook.words.filter { $0.eastern != $0.western }
        cards = Array(pool.shuffled().prefix(10))
        lesson = nil
        mode = .sounds(accent)
    }

    init(build pool: [ReadingCard]) {
        title = "Build a word"
        var seen = Set<String>()
        let allowed = pool.filter {
            !$0.isLetter && (2...9).contains($0.tiles.count) &&
                !$0.face.contains(where: { $0.isWhitespace }) && seen.insert($0.id).inserted
        }
        cards = Array(allowed.shuffled().prefix(8))
        lesson = nil
        mode = .build
    }
}

/// The first sign is a real word match, separate from completing the first lesson.
struct FirstSign {
    let exit: ReadingCard
    let entrance: ReadingCard
    private(set) var triedEntrance = false
    private(set) var solved = false

    static let example: FirstSign? = {
        guard let exit = ReaderBook.words.first(where: { $0.face == "ԵԼՔ" }),
              let entrance = ReaderBook.words.first(where: { $0.face == "ՄՈՒՏՔ" }) else { return nil }
        return FirstSign(exit: exit, entrance: entrance)
    }()

    init(exit: ReadingCard, entrance: ReadingCard) {
        self.exit = exit
        self.entrance = entrance
    }

    /// Return the just-read card once. A hint or a double tap earns no extra review.
    mutating func choose(_ card: ReadingCard) -> ReadingCard? {
        guard !solved else { return nil }
        if card.id == entrance.id { triedEntrance = true }
        guard card.id == exit.id else { return nil }
        solved = true
        return exit
    }
}

enum JourneyStep {
    case resume(ReadingDay, LessonBookmark)
    case review([ReadingCard])
    case lesson(ReadingDay)
    case mix
}

extension ReadingProgress {
    func nextStep(at date: Date) -> JourneyStep {
        if let day = pausedDay, let mark = bookmark(for: day) { return .resume(day, mark) }
        let queue = missed + due(at: date)
        if !queue.isEmpty { return .review(Array(queue.prefix(12))) }
        if let day = nextDay { return .lesson(day) }
        return .mix
    }
}

/// A complete first pass counts once, regardless of answers or subsequent retries.
struct ReadingAttempt {
    private var recorded = false

    mutating func claim(finished: Bool, count: Int) -> Bool {
        guard finished, count > 0, !recorded else { return false }
        recorded = true
        return true
    }
}

final class Journal: ObservableObject {
    private let storage: UserDefaults?
    private static let key = "aybread.progress.1"
    private static let firstSignKey = "aybread.firstSign.closed"
    private var pendingCompletions: [Date] = []

    @Published private(set) var needsFirstSign: Bool
    @Published var session: StudyRoute?
    @Published var offer = false
    @Published var book: ReadingProgress {
        didSet {
            if let storage, let data = try? JSONEncoder().encode(book) {
                storage.set(data, forKey: Self.key)
            }
        }
    }

    init(storage: UserDefaults = .standard) {
        self.storage = storage
        // Even a journal with just a language choice belongs to a returning reader.
        needsFirstSign = storage.object(forKey: Self.key) == nil && !storage.bool(forKey: Self.firstSignKey)
        if let saved = storage.data(forKey: Self.key),
           let restored = try? JSONDecoder().decode(ReadingProgress.self, from: saved) {
            book = restored
        } else {
            book = ReadingProgress()
        }
    }

    static func appSession() -> Journal {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains(where: { $0 == "--preview-return" || $0 == "--preview-limit" }) {
            return Journal(previewAt: Date())
        }
        #endif
        return Journal()
    }

    #if DEBUG && targetEnvironment(simulator)
    private init(previewAt now: Date) {
        storage = nil
        needsFirstSign = false
        var preview = ReadingProgress()
        let alphabet = ProcessInfo.processInfo.arguments.contains("--preview-limit")
        for day in ReaderBook.days.prefix(alphabet ? ReaderBook.freeLessons : 2) {
            var round = StudyRound(StudyRoute(day: day))
            round.start(language: .english)
            let checks = alphabet || day.id == 1 ? round.originalCount : 4
            for _ in 0..<checks {
                guard let key = round.prompt?.key else { break }
                round.submit(key, book: &preview, now: now)
                round.advance(language: .english)
            }
        }
        book = preview
    }
    #endif

    // A lesson can lead straight to another lesson or a nested workshop.
    // Keep each completion time but wait until the outer presentation closes.
    @MainActor func completedAttempt() {
        pendingCompletions.append(.now)
    }

    @discardableResult
    @MainActor func practiceDismissed() -> Bool {
        guard !pendingCompletions.isEmpty else { return false }
        let completed = pendingCompletions
        pendingCompletions.removeAll()
        ReviewMilestone.record(completions: completed)
        return true
    }

    /// Lessons past the alphabet belong to Pro. Every lesson button goes through here.
    func open(_ day: ReadingDay, unlocked: Bool) {
        if day.isLocked(unlocked) { offer = true } else { session = StudyRoute(day: day) }
    }

    func leaveFirstSign(startLesson: Bool) {
        guard needsFirstSign else { return }
        storage?.set(true, forKey: Self.firstSignKey)
        needsFirstSign = false
        if startLesson, let day = book.nextDay { session = StudyRoute(day: day) }
    }
}
