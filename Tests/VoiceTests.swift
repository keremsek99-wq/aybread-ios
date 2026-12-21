import XCTest
@testable import AybRead

final class VoiceTests: XCTestCase {
    func testGeneralArmenianOnlyForEasternGuide() {
        for tag in ["hy", "hy-AM", "hye", "HYE_am", "hy-Armn-AM"] {
            XCTAssertTrue(PracticeVoice.accepts(tag, for: .eastern))
            XCTAssertFalse(PracticeVoice.accepts(tag, for: .western))
        }
    }

    func testWesternRequiresExplicitVoiceLanguage() {
        for tag in ["hyw", "hyw-AM", "HYW_LB"] {
            XCTAssertFalse(PracticeVoice.accepts(tag, for: .eastern))
            XCTAssertTrue(PracticeVoice.accepts(tag, for: .western))
        }
    }

    func testNoFallbackToPartialMatchesOrOtherLanguages() {
        for tag in ["", "tr-TR", "en-US", "hyeX", "hyw2", "fr-hy", "arm", "ru-RU", "hy-arevmda", "hy-"] {
            for accent in ReadingAccent.allCases {
                XCTAssertFalse(PracticeVoice.accepts(tag, for: accent))
            }
        }
    }
}
