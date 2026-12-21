import Foundation

enum StudyTask {
    case card(ReadingCard)
    case scene(ReadingScene)

    var card: ReadingCard? {
        if case .card(let card) = self { return card }
        return nil
    }

    var lessonKey: String {
        switch self {
        case .card(let card): return card.id
        case .scene(let scene): return "scene." + scene.text + "|" + scene.question
        }
    }
}

/// Store the next unanswered check, never a shuffled answer index.
/// A revised lesson with a different card or scene starts fresh.
struct LessonBookmark: Codable, Equatable {
    let dayID: Int
    let lessonKeys: [String]
    let passKeys: [String]
    let next: Int
    let missedKeys: [String]
    let pass: Int
    let firstScore: Int
    let scenePassed: Bool

    var remaining: Int { passKeys.count - next }

    func matches(_ day: ReadingDay) -> Bool {
        let keys = StudyRound(StudyRoute(day: day)).tasks.map(\.lessonKey)
        let selected = Set(passKeys)
        let mistakes = Set(missedKeys)
        guard day.id == dayID, keys == lessonKeys, passKeys.indices.contains(next),
              selected.count == passKeys.count, selected.isSubset(of: keys),
              mistakes.count == missedKeys.count, mistakes.isSubset(of: passKeys.prefix(next)),
              pass > 0, pass < Int.max, (0...keys.count).contains(firstScore) else { return false }
        return pass > 1 || (passKeys == keys && firstScore == next - mistakes.count)
    }
}

struct StudyPrompt {
    let task: StudyTask
    let choices: [String]
    let key: Int?

    init(_ task: StudyTask, mode: StudyRoute.Mode, language: GlossLanguage) {
        self.task = task
        switch task {
        case .scene(let passage):
            let order = Array(passage.options.indices).shuffled()
            choices = order.map { passage.options[$0] }
            key = order.firstIndex(of: passage.answer)
        case .card(let card):
            switch mode {
            case .read:
                let options = ReaderBook.choices(for: card, language: language)
                choices = options.map { $0.response(language) }
                key = options.firstIndex(where: { $0.id == card.id })
            case .sounds(let accent):
                let target = card.sound(accent)
                let alternate = card.sound(accent == .eastern ? .western : .eastern)
                var list = [target]
                if target != alternate { list.append(alternate) }
                for option in ReaderBook.words.shuffled() {
                    if list.count >= 3 { break }
                    let sound = option.sound(accent)
                    if !list.contains(sound) { list.append(sound) }
                }
                list.shuffle()
                choices = list
                key = list.firstIndex(of: target)
            case .build:
                choices = []
                key = nil
            }
        }
    }
}

/// Answers are recorded immediately. Only the missed tasks are carried
/// forward, including a missed passage even when every card was correct.
struct StudyRound {
    let route: StudyRoute
    private(set) var tasks: [StudyTask]
    private(set) var cursor = 0
    private(set) var pass = 1
    private(set) var errors: [StudyTask] = []
    private(set) var prompt: StudyPrompt?
    private(set) var picked: Int?
    private(set) var correct: Bool?
    private(set) var scenePassed = false
    private(set) var started = false
    private(set) var rightOnFirstPass = 0
    private(set) var tiles = WordTiles([])

    init(_ route: StudyRoute) {
        self.route = route
        var list = route.cards.map(StudyTask.card)
        if let scene = route.lesson?.scene { list.append(.scene(scene)) }
        tasks = list
    }

    init(_ route: StudyRoute, continuing book: ReadingProgress) {
        self.init(route)
        guard let day = route.lesson, let mark = book.bookmark(for: day) else { return }
        let lookup = Dictionary(uniqueKeysWithValues: tasks.map { ($0.lessonKey, $0) })
        tasks = mark.passKeys.compactMap { lookup[$0] }
        errors = mark.missedKeys.compactMap { lookup[$0] }
        cursor = mark.next
        pass = mark.pass
        rightOnFirstPass = mark.firstScore
        scenePassed = mark.scenePassed
        start(language: book.language)
    }

    private func savePosition(in book: inout ReadingProgress) {
        guard let day = route.lesson, !book.completed.contains(day.id) else { return }
        let failed = errors.map(\.lessonKey)
        let mark = LessonBookmark(
            dayID: day.id, lessonKeys: StudyRound(route).tasks.map(\.lessonKey),
            passKeys: last ? failed : tasks.map(\.lessonKey), next: last ? 0 : answered,
            missedKeys: last ? [] : failed, pass: last ? pass + 1 : pass,
            firstScore: rightOnFirstPass, scenePassed: scenePassed
        )
        book.save(mark)
    }

    var originalCount: Int { route.cards.count + (route.lesson?.scene == nil ? 0 : 1) }
    var done: Bool { started && cursor >= tasks.count }
    var currentNumber: Int { cursor + 1 }
    var last: Bool { cursor + 1 == tasks.count }
    var answered: Int { cursor + (correct == nil ? 0 : 1) }

    mutating func start(language: GlossLanguage) {
        guard !started else { return }
        started = true
        prepare(language)
    }

    private mutating func prepare(_ language: GlossLanguage) {
        picked = nil
        correct = nil
        if tasks.indices.contains(cursor) {
            let task = tasks[cursor]
            prompt = StudyPrompt(task, mode: route.mode, language: language)
            if route.mode == .build, let card = task.card { tiles = WordTiles(card.tiles) }
        } else { prompt = nil }
    }

    mutating func addTile(_ id: Int) {
        guard prompt != nil, correct == nil, route.mode == .build else { return }
        tiles.add(id)
    }

    mutating func undoTile() {
        guard correct == nil else { return }
        tiles.undo()
    }

    mutating func clearTiles() {
        guard correct == nil else { return }
        tiles.clear()
    }

    mutating func submit(_ index: Int?, book: inout ReadingProgress, now: Date = Date()) {
        guard let prompt, correct == nil else { return }
        let success: Bool
        if route.mode == .build {
            guard index == nil && tiles.full else { return }
            success = tiles.correct
        } else {
            guard let index, let key = prompt.key, prompt.choices.indices.contains(index) else { return }
            picked = index
            success = index == key
        }
        correct = success
        if !success { errors.append(prompt.task) }
        else if pass == 1 { rightOnFirstPass += 1 }

        switch prompt.task {
        case .scene: scenePassed = success
        case .card(let card):
            if let skill = route.mode.skill {
                book.practise(card, skill: skill, correct: success, now: now)
            } else {
                book.submit(card, correct: success, now: now)
            }
        }
        if let lesson = route.lesson {
            if last && errors.isEmpty {
                // A separate drill may have flagged an earlier card while this lesson was paused.
                if !book.completed.contains(lesson.id) {
                    errors = lesson.cards.filter { book.traces[$0.id]?.needsHelp != false }.map(StudyTask.card)
                }
                if errors.isEmpty { book.complete(lesson, sceneCorrect: scenePassed) }
            }
            savePosition(in: &book)
        }
    }

    mutating func advance(language: GlossLanguage) {
        guard correct != nil, !done else { return }
        cursor += 1
        prepare(language)
    }

    mutating func retry(language: GlossLanguage) {
        guard done, !errors.isEmpty else { return }
        tasks = errors
        errors = []
        pass += 1
        cursor = 0
        prepare(language)
    }
}
