import XCTest
@testable import AybRead

final class WorkshopTests: XCTestCase {
    func testEveryGapRestoresItsCoursePassageExactly() throws {
        XCTAssertEqual(ReaderBook.days.count, 30)
        var total = 0
        for day in ReaderBook.days {
            let targets = PassageGap.targets(day)
            XCTAssertFalse(targets.isEmpty)
            for n in targets.indices {
                let gap = try XCTUnwrap(PassageGap(day, rotation: n))
                XCTAssertTrue(gap.masked.contains("▰▰▰"))
                XCTAssertEqual(gap.masked.replacingOccurrences(of: "▰▰▰", with: gap.printed), gap.scene.text)
                XCTAssertEqual(Set(gap.choices.map { $0.lowercased() }).count, 3)
                XCTAssertTrue(gap.choices.contains(gap.printed))
                for lang in GlossLanguage.allCases { XCTAssertFalse(gap.card.response(lang).isEmpty) }
                total += 1
            }
        }
        XCTAssertEqual(total, 76)
    }

    func testWholeWordMaskDoesNotChangeOtherWordsAndHidesAllOccurrences() throws {
        let market = try XCTUnwrap(ReaderBook.days.first { $0.id == 10 })
        let salt = try XCTUnwrap(PassageGap(market, rotation: 1))
        XCTAssertEqual(salt.printed, "աղ")
        XCTAssertTrue(salt.masked.contains("խաղող"))
        let prices = try XCTUnwrap(ReaderBook.days.first { $0.id == 19 })
        let currency = try XCTUnwrap(PassageGap(prices, rotation: 1))
        XCTAssertFalse(currency.masked.contains("դրամ"))
        XCTAssertEqual(currency.masked.components(separatedBy: "▰▰▰").count, 3)
    }

    func testNewAndCompletedPoolsRespectProgress() throws {
        let log = WorkshopLog()
        XCTAssertTrue(log.deck(.completed, completed: []).isEmpty)
        XCTAssertTrue(log.deck(.missed, completed: [1]).isEmpty)
        XCTAssertEqual(log.deck(.completed, completed: [8, 4, 100]).map(\.id), [4, 8])
        let days = log.deck(.all, completed: [])
        let game = PassageChallenge(days: days + days, log: log)
        XCTAssertEqual(game.prompts.map(\.day), [1, 2, 3, 4, 5])
        let day = try XCTUnwrap(days.first)
        XCTAssertEqual(PassageChallenge(days: [day, day], log: log).prompts.count, 1)
    }

    func testRejectsRepeatInvalidAndEarlyActions() throws {
        var book = ReadingProgress()
        var game = PassageChallenge(days: ReaderBook.days, log: book.workshop)
        let first = try XCTUnwrap(game.current)
        game.next()
        game.answer("invalid", book: &book)
        XCTAssertNil(game.picked)
        XCTAssertEqual(book, ReadingProgress())
        game.answer(first.printed, book: &book)
        game.answer(first.printed, book: &book)
        game.next()
        game.next()
        XCTAssertEqual(game.index, 1)
        XCTAssertEqual(game.correctCount, 1)
        XCTAssertEqual(book.workshop.solved[first.day], 1)
        XCTAssertTrue(book.completed.isEmpty)
        XCTAssertTrue(book.traces.isEmpty)
    }

    func testScoreAndPersistentRetryRespectExactMisses() throws {
        var book = ReadingProgress()
        var game = PassageChallenge(days: ReaderBook.days, log: book.workshop)
        for index in 0..<5 {
            let gap = try XCTUnwrap(game.current)
            let wrong = try XCTUnwrap(gap.choices.first { $0 != gap.printed })
            game.answer(index.isMultiple(of: 2) ? gap.printed : wrong, book: &book)
            game.next()
        }
        XCTAssertTrue(game.finished)
        XCTAssertEqual(game.correctCount, 3)
        XCTAssertEqual(game.misses, [2, 4])
        let saved = try JSONEncoder().encode(book)
        var restored = try JSONDecoder().decode(ReadingProgress.self, from: saved)
        XCTAssertEqual(restored, book)
        let retry = restored.workshop.deck(.missed, completed: [])
        XCTAssertEqual(retry.map(\.id), [2, 4])
        var second = PassageChallenge(days: retry, log: restored.workshop)
        let first = try XCTUnwrap(second.current)
        second.answer(first.printed, book: &restored)
        XCTAssertEqual(restored.workshop.misses, [4])
        XCTAssertEqual(restored.workshop.solved.count, 4)
    }

    func testRotationStaysOnErrorThenChangesAfterSuccess() throws {
        let day = try XCTUnwrap(ReaderBook.days.first { $0.id == 17 })
        var book = ReadingProgress()
        let gap = try XCTUnwrap(PassageChallenge(days: [day], log: book.workshop).current)
        XCTAssertEqual(gap.printed, "Թանգարանը")
        XCTAssertEqual(gap.card.face, "թանգարան")
        book.notePassage(day.id, correct: false)
        XCTAssertEqual(PassageChallenge(days: [day], log: book.workshop).current?.printed, gap.printed)
        book.notePassage(day.id, correct: true)
        XCTAssertEqual(PassageChallenge(days: [day], log: book.workshop).current?.printed, "Այգին")
    }

    func testMissedThenUnseenThenLeastRecentlyAnswered() {
        var log = WorkshopLog()
        log.record(1, correct: true)
        log.record(7, correct: false)
        log.record(3, correct: true)
        XCTAssertEqual(log.deck(.completed, completed: [1, 2, 3, 7]).map(\.id), [7, 2, 1, 3])
        log.record(7, correct: true)
        XCTAssertEqual(log.deck(.completed, completed: [1, 2, 3, 7]).map(\.id), [2, 1, 3, 7])
    }
}
