import XCTest
@testable import AybRead

final class AybReadTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    func testFirstSignGivesAHintThenCreditsJustOneWord() throws {
        let suite = "test.aybread.\(UUID().uuidString)"
        let storage = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { storage.removePersistentDomain(forName: suite) }
        let journal = Journal(storage: storage)
        XCTAssertTrue(journal.needsFirstSign)
        var sign = try XCTUnwrap(FirstSign.example)
        XCTAssertEqual(sign.exit.response(.english), "Exit")
        XCTAssertEqual(sign.entrance.response(.english), "Entrance")
        XCTAssertNotEqual(sign.entrance.eastern, sign.entrance.western)
        XCTAssertNil(sign.choose(sign.entrance))
        XCTAssertTrue(sign.triedEntrance)
        XCTAssertFalse(sign.solved)
        let read = try XCTUnwrap(sign.choose(sign.exit))
        XCTAssertTrue(sign.solved)
        XCTAssertNil(sign.choose(sign.exit))
        journal.book.submit(read, correct: true, now: now, calendar: calendar)
        journal.book.accent = .western
        journal.book.language = .turkish
        journal.leaveFirstSign(startLesson: true)
        XCTAssertEqual(journal.session?.lesson?.id, 1)
        XCTAssertEqual(journal.book.today(now, calendar: calendar), 1)
        XCTAssertTrue(journal.book.completed.isEmpty)
        XCTAssertTrue(journal.book.missed.isEmpty)
        let restored = Journal(storage: storage)
        XCTAssertFalse(restored.needsFirstSign)
        XCTAssertEqual(restored.book, journal.book)
        XCTAssertNil(restored.session)
    }

    func testSkipIsPersistentAndDoesNotStartOrScoreALesson() throws {
        let suite = "test.aybread.\(UUID().uuidString)"
        let storage = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { storage.removePersistentDomain(forName: suite) }
        let journal = Journal(storage: storage)
        journal.leaveFirstSign(startLesson: false)
        journal.leaveFirstSign(startLesson: true)
        XCTAssertFalse(journal.needsFirstSign)
        XCTAssertNil(journal.session)
        XCTAssertFalse(Journal(storage: storage).needsFirstSign)
        XCTAssertNil(storage.object(forKey: "aybread.progress.1"))
    }

    func testExistingPreferencesBypassFirstSignEvenWithoutScores() throws {
        let suite = "test.aybread.\(UUID().uuidString)"
        let storage = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { storage.removePersistentDomain(forName: suite) }
        var book = ReadingProgress()
        book.accent = .western
        book.language = .french
        storage.set(try JSONEncoder().encode(book), forKey: "aybread.progress.1")
        let journal = Journal(storage: storage)
        XCTAssertFalse(journal.needsFirstSign)
        XCTAssertEqual(journal.book, book)
        XCTAssertNil(journal.session)
    }

    func testJourneyLeadsWithMissesThenDueCardsAndCapsReview() throws {
        var book = ReadingProgress()
        guard case .lesson(let first) = book.nextStep(at: now) else { return XCTFail("Expected lesson") }
        XCTAssertEqual(first.id, 1)
        let past = now.addingTimeInterval(-2 * 86400)
        for card in ReaderBook.all.prefix(15) {
            book.submit(card, correct: true, now: past, calendar: calendar)
        }
        let missed = try XCTUnwrap(ReaderBook.all.last)
        book.submit(missed, correct: false, now: now, calendar: calendar)
        guard case .review(let cards) = book.nextStep(at: now) else { return XCTFail("Expected review") }
        XCTAssertEqual(cards, [missed] + Array(book.due(at: now).prefix(11)))
        XCTAssertEqual(Set(cards).count, 12)
        for card in book.missed + book.due(at: now) {
            book.submit(card, correct: true, now: now, calendar: calendar)
        }
        guard case .lesson(let day) = book.nextStep(at: now) else { return XCTFail("Expected lesson") }
        XCTAssertEqual(day.id, 1)
    }

    func testCompletedJourneyOffersMixUntilReviewIsDue() throws {
        var book = ReadingProgress()
        for day in ReaderBook.days {
            for card in day.cards { book.submit(card, correct: true, now: now, calendar: calendar) }
            book.complete(day, sceneCorrect: true)
        }
        guard case .mix = book.nextStep(at: now) else { return XCTFail("Expected reading mix") }
        let due = try XCTUnwrap(book.nextReview(after: now))
        guard case .review(let cards) = book.nextStep(at: due) else { return XCTFail("Expected review") }
        XCTAssertEqual(cards.count, 12)
    }

    func testFinishedAttemptCountsOnceEvenWithAZeroScoreAndRetry() throws {
        var attempt = ReadingAttempt()
        var book = ReadingProgress()
        let card = try XCTUnwrap(ReaderBook.words.first)
        var round = StudyRound(StudyRoute(title: "Review", cards: [card]))
        XCTAssertFalse(attempt.claim(finished: true, count: 0))
        round.start(language: .english)
        let key = try XCTUnwrap(round.prompt?.key)
        round.submit((key + 1) % 3, book: &book, now: now)
        XCTAssertFalse(attempt.claim(finished: round.done, count: round.originalCount))
        round.advance(language: .english)
        XCTAssertEqual(round.rightOnFirstPass, 0)
        XCTAssertTrue(attempt.claim(finished: round.done, count: round.originalCount))
        XCTAssertFalse(attempt.claim(finished: round.done, count: round.originalCount))
        round.retry(language: .english)
        let retryAnswer = try XCTUnwrap(round.prompt?.key)
        round.submit(retryAnswer, book: &book, now: now)
        round.advance(language: .english)
        XCTAssertTrue(round.done)
        XCTAssertTrue(round.errors.isEmpty)
        XCTAssertFalse(attempt.claim(finished: round.done, count: round.originalCount))
    }

    func testAllTraditionalLettersCoveredOnceWithTwoCombinations() {
        XCTAssertEqual(ReaderBook.days.map(\.id), Array(1...30))
        XCTAssertEqual(ReaderBook.words.count, 103)
        XCTAssertEqual(ReaderBook.days.prefix(14).flatMap(\.words).count, 39)
        XCTAssertTrue(ReaderBook.days.dropFirst(14).allSatisfy { $0.letters.isEmpty && $0.words.count == 4 })
        XCTAssertEqual(ReaderBook.alphabet.count, 40)
        XCTAssertEqual(ReaderBook.alphabet.prefix(38).compactMap(\.small).joined(), "աբգդեզէըթժիլխծկհձղճմյնշոչպջռսվտրցւփքօֆ")
        XCTAssertEqual(ReaderBook.alphabet.suffix(2).compactMap(\.small), ["ու","և"])
        XCTAssertEqual(ReaderBook.days.flatMap(\.letters).count, 40)
        XCTAssertEqual(Set(ReaderBook.days.flatMap(\.letters)), Set(ReaderBook.alphabet))
        XCTAssertEqual(ReaderBook.all.count, Set(ReaderBook.all.map(\.id)).count)
        XCTAssertEqual(ReaderBook.days[0].words[0].face, "ԵԼՔ")
        XCTAssertEqual(ReaderBook.days[0].forms.count, 3)
    }

    func testEveryReadingUsesOnlyLettersTaughtSoFar() {
        var known: Set<Character> = [" "]
        for day in ReaderBook.days {
            known.formUnion(day.forms.joined())
            for word in day.words {
                let letters = Set(word.face.lowercased().filter(\.isLetter))
                XCTAssertTrue(letters.isSubset(of: known), "Unexpected letter in \(word.face)")
                XCTAssertEqual(word.tiles.joined(), word.face)
            }
        }
    }

    func testSavedListRestoresWordAndLetterWithoutScoringThem() throws {
        var progress = ReadingProgress()
        let word = try XCTUnwrap(ReaderBook.words.first)
        let letter = try XCTUnwrap(ReaderBook.alphabet.first)
        progress.toggleSaved(word)
        progress.toggleSaved(letter)
        let data = try JSONEncoder().encode(progress)
        var loaded = try JSONDecoder().decode(ReadingProgress.self, from: data)
        XCTAssertEqual(loaded.savedCards, [letter, word])
        XCTAssertTrue(loaded.isSaved(word))
        loaded.toggleSaved(word)
        XCTAssertEqual(loaded.savedCards, [letter])
        XCTAssertFalse(loaded.isSaved(word))
        loaded.toggleSaved(letter)
        XCTAssertEqual(loaded, ReadingProgress())
    }

    func testGuideSwitchAndOptions() {
        let input = ReaderBook.days[1].words[0]
        XCTAssertEqual(input.sound(.eastern), "mutk’")
        XCTAssertEqual(input.sound(.western), "mudk’")
        XCTAssertEqual(input.response(.french), "Entrée")
        XCTAssertEqual(input.response(.russian), "Вход")
        for card in ReaderBook.all {
            for language in GlossLanguage.allCases {
                let choices = ReaderBook.choices(for: card, language: language)
                XCTAssertEqual(choices.count, 3)
                XCTAssertTrue(choices.contains(card))
                XCTAssertEqual(Set(choices.map { $0.response(language) }).count, 3)
                XCTAssertTrue(choices.allSatisfy { $0.isLetter == card.isLetter })
            }
        }
    }

    func testMistakesAndSpacedReview() throws {
        let card = ReaderBook.all[0]
        var book = ReadingProgress()
        book.submit(card, correct: false, now: now, calendar: calendar)
        XCTAssertEqual(book.missed, [card])
        XCTAssertTrue(book.due(at: now).isEmpty)
        book.submit(card, correct: true, now: now, calendar: calendar)
        XCTAssertTrue(book.missed.isEmpty)
        let next = try XCTUnwrap(book.nextReview(after: now))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
        XCTAssertEqual(next, tomorrow)
        book.submit(card, correct: true, now: now, calendar: calendar)
        XCTAssertEqual(book.nextReview(after: now), next)
        XCTAssertEqual(book.due(at: next), [card])
        book.submit(card, correct: true, now: next, calendar: calendar)
        let later = try XCTUnwrap(calendar.date(byAdding: .day, value: 3, to: next))
        XCTAssertEqual(book.nextReview(after: next), later)
        book.submit(card, correct: false, now: next, calendar: calendar)
        XCTAssertEqual(book.missed, [card])
        XCTAssertEqual(book.traces[card.id]?.run, 0)
    }

    func testFinishingAndRestoring() throws {
        let suiteName = "test.aybread.\(UUID().uuidString)"
        let storage = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { storage.removePersistentDomain(forName: suiteName) }
        let journal = Journal(storage: storage)
        let first = ReaderBook.days[0]
        journal.book.complete(first)
        XCTAssertTrue(journal.book.completed.isEmpty)
        for card in first.cards {
            journal.book.submit(card, correct: card.isLetter, now: now, calendar: calendar)
        }
        journal.book.complete(first)
        journal.book.accent = .western
        journal.book.language = .russian
        let restored = Journal(storage: storage)
        XCTAssertEqual(restored.book, journal.book)
        XCTAssertEqual(restored.book.nextDay?.id, 1)
        XCTAssertEqual(restored.book.missed, first.words)
        XCTAssertEqual(restored.book.formsRead, 3)
        restored.book.complete(first, sceneCorrect: true)
        XCTAssertTrue(restored.book.completed.isEmpty)
        restored.book.submit(first.words[0], correct: true, now: now, calendar: calendar)
        restored.book.complete(first)
        XCTAssertTrue(restored.book.completed.isEmpty)
        restored.book.complete(first, sceneCorrect: true)
        XCTAssertEqual(Journal(storage: storage).book.nextDay?.id, 2)
    }

    func testFreeLessonsTeachEveryLetterAndProStartsAfterThem() throws {
        let free = ReaderBook.days.filter { !$0.isLocked(false) }
        XCTAssertEqual(free.count, ReaderBook.freeLessons)
        XCTAssertEqual(Set(free.flatMap(\.forms)).count, 40)
        XCTAssertTrue(ReaderBook.days.allSatisfy { !$0.isLocked(true) })
        let journal = Journal(storage: try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString)))
        journal.open(ReaderBook.days[14], unlocked: false)
        XCTAssertNil(journal.session)
        XCTAssertTrue(journal.offer)
        journal.open(ReaderBook.days[13], unlocked: false)
        XCTAssertNotNil(journal.session)
    }
}
