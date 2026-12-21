import XCTest
@testable import AybRead

final class StudyRoundTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }

    func testScenesAndMeanings() throws {
        for day in ReaderBook.days {
            let scene = try XCTUnwrap(day.scene)
            XCTAssertFalse(scene.text.isEmpty)
            XCTAssertFalse(scene.translation.isEmpty)
            XCTAssertFalse(scene.question.isEmpty)
            XCTAssertFalse(scene.why.isEmpty)
            XCTAssertEqual(scene.options.count, 3)
            XCTAssertEqual(Set(scene.options).count, 3)
            XCTAssertTrue(scene.options.indices.contains(scene.answer))
            for word in day.words {
                for language in GlossLanguage.allCases {
                    XCTAssertFalse(word.response(language).isEmpty)
                }
            }
        }
    }

    func testEveryLessonCanBeCompleted() throws {
        var book = ReadingProgress()
        for day in ReaderBook.days {
            var round = StudyRound(StudyRoute(day: day))
            round.start(language: .turkish)
            XCTAssertEqual(round.originalCount, day.cards.count + 1)
            for _ in 0..<round.originalCount {
                let prompt = try XCTUnwrap(round.prompt)
                let key = try XCTUnwrap(prompt.key)
                XCTAssertEqual(Set(prompt.choices).count, 3)
                switch prompt.task {
                case .card(let item): XCTAssertEqual(prompt.choices[key], item.response(.turkish))
                case .scene(let scene): XCTAssertEqual(prompt.choices[key], scene.options[scene.answer])
                }
                round.submit(key, book: &book, now: date)
                round.advance(language: .turkish)
            }
            XCTAssertTrue(round.done)
            XCTAssertTrue(book.completed.contains(day.id))
        }
        XCTAssertNil(book.nextDay)
        XCTAssertEqual(book.today(date), ReaderBook.all.count)
    }

    func testOnlyMissedSceneReturns() throws {
        let day = ReaderBook.days[14]
        var round = StudyRound(StudyRoute(day: day))
        var book = ReadingProgress()
        round.start(language: .english)
        for _ in day.cards {
            let key = try XCTUnwrap(round.prompt?.key)
            round.submit(key, book: &book, now: date)
            round.advance(language: .english)
        }
        let answer = try XCTUnwrap(round.prompt?.key)
        round.submit((answer + 1) % 3, book: &book, now: date)
        XCTAssertTrue(book.completed.isEmpty)
        round.advance(language: .english)
        XCTAssertEqual(round.errors.count, 1)
        let before = book.traces
        round.retry(language: .english)
        XCTAssertEqual(round.tasks.count, 1)
        XCTAssertNil(round.prompt?.task.card)
        let key = try XCTUnwrap(round.prompt?.key)
        round.submit(key, book: &book, now: date)
        XCTAssertEqual(book.traces, before)
        XCTAssertTrue(book.completed.contains(day.id))
        XCTAssertEqual(round.rightOnFirstPass, day.cards.count)
    }

    func testRetryCardKeepsPassedSceneAndFirstScore() throws {
        let day = ReaderBook.days[0]
        var round = StudyRound(StudyRoute(day: day))
        var book = ReadingProgress()
        round.start(language: .english)
        for i in 0..<round.originalCount {
            let key = try XCTUnwrap(round.prompt?.key)
            round.submit(i == 0 ? (key + 1) % 3 : key, book: &book, now: date)
            round.advance(language: .english)
        }
        XCTAssertTrue(book.completed.isEmpty)
        XCTAssertTrue(round.scenePassed)
        round.retry(language: .english)
        XCTAssertEqual(round.tasks.count, 1)
        XCTAssertEqual(round.prompt?.task.card, day.cards[0])
        let key = try XCTUnwrap(round.prompt?.key)
        round.submit(key, book: &book, now: date)
        XCTAssertEqual(round.rightOnFirstPass, day.cards.count)
        XCTAssertTrue(book.completed.contains(day.id))
        book.submit(day.cards[0], correct: false, now: date)
        XCTAssertTrue(book.completed.contains(day.id))
        XCTAssertEqual(book.missed, [day.cards[0]])
    }

    func testInvalidAndRepeatedChoiceCannotChangeScore() throws {
        var round = StudyRound(StudyRoute(day: ReaderBook.days[0]))
        var book = ReadingProgress()
        round.start(language: .english)
        round.submit(nil, book: &book)
        round.submit(3, book: &book)
        round.advance(language: .english)
        XCTAssertEqual(round.cursor, 0)
        XCTAssertTrue(book.traces.isEmpty)
        let key = try XCTUnwrap(round.prompt?.key)
        round.submit(key, book: &book)
        round.submit((key + 1) % 3, book: &book)
        XCTAssertTrue(round.errors.isEmpty)
        XCTAssertEqual(round.rightOnFirstPass, 1)
        XCTAssertEqual(round.answered, 1)
        XCTAssertTrue(book.completed.isEmpty)
    }

    func testDailyUniqueCardsAndDueOrder() throws {
        var book = ReadingProgress()
        let first = ReaderBook.words[0], second = ReaderBook.words[1]
        let day2 = try XCTUnwrap(utc.date(byAdding: .day, value: 1, to: date))
        let day4 = try XCTUnwrap(utc.date(byAdding: .day, value: 3, to: date))
        book.submit(second, correct: false, now: date, calendar: utc)
        book.submit(second, correct: true, now: date, calendar: utc)
        XCTAssertEqual(book.today(date, calendar: utc), 1)
        XCTAssertEqual(book.today(day2, calendar: utc), 0)
        book.submit(first, correct: true, now: day2, calendar: utc)
        let cards = book.due(at: day4)
        XCTAssertEqual(cards, [second, first])
        XCTAssertEqual(StudyRoute(title: "Due", cards: cards).cards, cards)
        XCTAssertEqual(StudyRoute(title: "Review", cards: ReaderBook.all).cards.count, 12)
    }

    func testAllIntervalsAndCap() throws {
        var book = ReadingProgress()
        let card = ReaderBook.words[0]
        var time = date
        for interval in [1, 3, 7, 14, 30, 30] {
            book.submit(card, correct: true, now: time, calendar: utc)
            let expected = try XCTUnwrap(utc.date(byAdding: .day, value: interval, to: utc.startOfDay(for: time)))
            XCTAssertEqual(book.traces[card.id]?.due, expected)
            book.submit(card, correct: true, now: time, calendar: utc)
            XCTAssertEqual(book.traces[card.id]?.due, expected)
            time = expected
        }
        XCTAssertEqual(book.traces[card.id]?.run, 5)
    }

    func testDrillsCannotClearMissedOrDueReading() throws {
        var book = ReadingProgress()
        let card = ReaderBook.words[1]
        book.submit(card, correct: false, now: date, calendar: utc)
        book.practise(card, skill: .spelling, correct: true, now: date, calendar: utc)
        XCTAssertEqual(book.missed, [card])
        book.submit(card, correct: true, now: date, calendar: utc)
        let time = try XCTUnwrap(book.nextReview(after: date))
        book.practise(card, skill: .western, correct: true, now: time, calendar: utc)
        XCTAssertEqual(book.due(at: time), [card])
        XCTAssertEqual(book.today(time, calendar: utc), 1)
    }

    func testCorrectingDrillRequiresSameSkillOrNormalReview() throws {
        var book = ReadingProgress()
        let card = ReaderBook.words[1]
        book.practise(card, skill: .eastern, correct: false, now: date, calendar: utc)
        let saved = try JSONEncoder().encode(book)
        book = try JSONDecoder().decode(ReadingProgress.self, from: saved)
        book.practise(card, skill: .western, correct: true, now: date, calendar: utc)
        XCTAssertEqual(book.missed, [card])
        book.practise(card, skill: .eastern, correct: true, now: date, calendar: utc)
        XCTAssertTrue(book.missed.isEmpty)
        XCTAssertEqual(book.traces[card.id]?.run, 1)
    }

    func testSoundQuestionsUseDistinctCuesAndStayInChosenGuide() throws {
        for accent in ReadingAccent.allCases {
            var book = ReadingProgress()
            book.accent = accent == .western ? .eastern : .western
            var round = StudyRound(StudyRoute(sounds: accent))
            XCTAssertEqual(round.tasks.count, 10)
            round.start(language: .english)
            for _ in 0..<10 {
                let prompt = try XCTUnwrap(round.prompt)
                let card = try XCTUnwrap(prompt.task.card)
                let key = try XCTUnwrap(prompt.key)
                XCTAssertNotEqual(card.eastern, card.western)
                XCTAssertEqual(Set(prompt.choices).count, 3)
                XCTAssertEqual(prompt.choices[key], card.sound(accent))
                XCTAssertTrue(prompt.choices.contains(card.sound(book.accent)))
                round.submit(key, book: &book, now: date)
                round.advance(language: .english)
            }
            XCTAssertEqual(round.rightOnFirstPass, 10)
            XCTAssertTrue(book.completed.isEmpty)
        }
    }

    func testSpellingFiltersPoolAndNeverAwardsLesson() throws {
        let route = StudyRoute(build: ReaderBook.all + ReaderBook.all)
        XCTAssertEqual(route.cards.count, 8)
        XCTAssertEqual(Set(route.cards).count, 8)
        var round = StudyRound(route)
        var book = ReadingProgress()
        round.start(language: .french)
        for card in route.cards {
            XCTAssertFalse(card.isLetter || card.face.contains(" "))
            XCTAssertTrue((2...9).contains(card.tiles.count))
            round.submit(nil, book: &book)
            XCTAssertNil(round.correct)
            for id in card.tiles.indices { round.addTile(id) }
            round.submit(nil, book: &book, now: date)
            XCTAssertEqual(round.correct, true)
            round.advance(language: .french)
        }
        XCTAssertTrue(round.done)
        XCTAssertTrue(book.completed.isEmpty)
        XCTAssertEqual(book.today(date), 8)
    }

    func testDigraphAndRepeatedTiles() throws {
        let item = try XCTUnwrap(ReaderBook.words.first { $0.face == "ՄՈՒՏՔ" })
        XCTAssertEqual(item.tiles, ["Մ", "ՈՒ", "Տ", "Ք"])
        var tiles = WordTiles(["պ", "ա", "պ"])
        XCTAssertNotEqual(tiles.rack.map { tiles.units[$0] }, tiles.units)
        tiles.add(2)
        tiles.add(2)
        tiles.add(-1)
        XCTAssertEqual(tiles.selected, [2])
        tiles.undo()
        XCTAssertTrue(tiles.selected.isEmpty)
        for id in [2, 1, 0] { tiles.add(id) }
        XCTAssertTrue(tiles.correct)
        tiles.clear()
        XCTAssertFalse(tiles.full)
    }

    func testExistingJournalWithoutNewFieldsLoads() throws {
        let old = Data(#"{"traces":{"form.ե":{"run":1,"needsHelp":false,"due":42}},"completed":[1,2],"accent":"Western","language":"Русский"}"#.utf8)
        let loaded = try JSONDecoder().decode(ReadingProgress.self, from: old)
        XCTAssertEqual(loaded.completed, [1, 2])
        XCTAssertEqual(loaded.traces["form.ե"]?.run, 1)
        XCTAssertEqual(loaded.accent, .western)
        XCTAssertEqual(loaded.language, .russian)
        XCTAssertEqual(loaded.today(date), 0)
        XCTAssertEqual(loaded.nextDay?.id, 3)
        XCTAssertNil(loaded.pausedDay)
    }

    func testPauseBeforeNextRestoresMissesAndUsesTheCurrentLanguage() throws {
        let storageName = "aybread.tests.\(UUID().uuidString)"
        let storage = try XCTUnwrap(UserDefaults(suiteName: storageName))
        defer { storage.removePersistentDomain(forName: storageName) }
        let first = Journal(storage: storage)
        let day = ReaderBook.days[0]
        var round = StudyRound(StudyRoute(day: day))
        round.start(language: .english)
        for i in day.letters.indices {
            let key = try XCTUnwrap(round.prompt?.key)
            round.submit(i == 0 ? (key + 1) % 3 : key, book: &first.book, now: date)
            if i + 1 != day.letters.count { round.advance(language: .english) }
        }
        let restored = Journal(storage: storage)
        restored.book.language = .turkish
        guard case .resume(let lesson, let bookmark) = restored.book.nextStep(at: date) else {
            return XCTFail("An unfinished lesson takes precedence over its missed letter")
        }
        XCTAssertEqual(lesson.id, day.id)
        XCTAssertEqual(bookmark.remaining, 2)
        let resumed = StudyRound(StudyRoute(day: lesson), continuing: restored.book)
        XCTAssertTrue(resumed.started)
        XCTAssertEqual(resumed.currentNumber, 4)
        XCTAssertEqual(resumed.errors.first?.card, day.cards.first)
        XCTAssertEqual(resumed.rightOnFirstPass, 2)
        let prompt = try XCTUnwrap(resumed.prompt)
        let key = try XCTUnwrap(prompt.key)
        XCTAssertEqual(prompt.choices[key], "Çıkış")
        XCTAssertEqual(restored.book.traces, first.book.traces)
        XCTAssertEqual(restored.book.today(date), 3)
    }

    func testSceneRetrySurvivesClosingWithoutReplayingCards() throws {
        let day = ReaderBook.days[0]
        var book = ReadingProgress()
        var round = StudyRound(StudyRoute(day: day))
        round.start(language: .english)
        for _ in day.cards {
            let key = try XCTUnwrap(round.prompt?.key)
            round.submit(key, book: &book, now: date)
            round.advance(language: .english)
        }
        let key = try XCTUnwrap(round.prompt?.key)
        round.submit((key + 1) % 3, book: &book, now: date)
        let traces = book.traces
        book = try JSONDecoder().decode(ReadingProgress.self, from: JSONEncoder().encode(book))
        var resumed = StudyRound(StudyRoute(day: day), continuing: book)
        XCTAssertEqual(resumed.pass, 2)
        XCTAssertEqual(resumed.tasks.count, 1)
        XCTAssertNil(resumed.prompt?.task.card)
        XCTAssertEqual(resumed.rightOnFirstPass, day.cards.count)
        let answer = try XCTUnwrap(resumed.prompt?.key)
        resumed.submit(answer, book: &book, now: date)
        XCTAssertTrue(book.completed.contains(day.id))
        XCTAssertEqual(book.traces, traces)
        XCTAssertNil(book.pausedDay)
        XCTAssertFalse(StudyRound(StudyRoute(day: day), continuing: book).started)
    }

    func testPauseHalfwayThroughRetryPreservesFirstScoreAndPassedScene() throws {
        let day = ReaderBook.days[1]
        var book = ReadingProgress()
        var round = StudyRound(StudyRoute(day: day))
        round.start(language: .english)
        for i in 0..<round.originalCount {
            let key = try XCTUnwrap(round.prompt?.key)
            round.submit(i < 2 ? (key + 1) % 3 : key, book: &book, now: date)
            round.advance(language: .english)
        }
        round.retry(language: .english)
        let firstKey = try XCTUnwrap(round.prompt?.key)
        round.submit(firstKey, book: &book, now: date)
        var resumed = StudyRound(StudyRoute(day: day), continuing: book)
        XCTAssertTrue(resumed.scenePassed)
        XCTAssertEqual(resumed.pass, 2)
        XCTAssertTrue(resumed.last)
        XCTAssertEqual(resumed.prompt?.task.card, day.cards[1])
        let lastKey = try XCTUnwrap(resumed.prompt?.key)
        resumed.submit(lastKey, book: &book, now: date)
        XCTAssertEqual(resumed.rightOnFirstPass, round.originalCount - 2)
        XCTAssertTrue(book.completed.contains(day.id))
        XCTAssertNil(book.pausedDay)
    }

    func testDifferentDaysKeepTheirPlacesAndPracticeDoesNotReplaceThem() throws {
        var book = ReadingProgress()
        for day in ReaderBook.days.prefix(2) {
            var round = StudyRound(StudyRoute(day: day))
            round.start(language: .english)
            let key = try XCTUnwrap(round.prompt?.key)
            round.submit(key, book: &book, now: date)
        }
        let day = ReaderBook.days[0]
        var practice = StudyRound(StudyRoute(title: "Reading mix", cards: day.cards), continuing: book)
        practice.start(language: .english)
        let key = try XCTUnwrap(practice.prompt?.key)
        practice.submit((key + 1) % 3, book: &book, now: date)
        XCTAssertEqual(book.pausedDay?.id, 2)
        XCTAssertEqual(book.bookmark(for: day)?.next, 1)
        var lesson = StudyRound(StudyRoute(day: day), continuing: book)
        for _ in 1..<lesson.originalCount {
            let answer = try XCTUnwrap(lesson.prompt?.key)
            lesson.submit(answer, book: &book, now: date)
            lesson.advance(language: .english)
        }
        XCTAssertTrue(book.completed.isEmpty)
        XCTAssertEqual(lesson.errors.first?.card, day.cards.first)
        XCTAssertEqual(book.pausedDay?.id, 1)
        lesson.retry(language: .english)
        let retry = try XCTUnwrap(lesson.prompt?.key)
        lesson.submit(retry, book: &book, now: date)
        XCTAssertEqual(book.pausedDay?.id, 2)
        XCTAssertTrue(book.completed.contains(day.id))
    }
}
