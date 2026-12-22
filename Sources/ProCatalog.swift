import SwiftUI

enum ProCatalog {
    static let app = "AybRead"
    static let id = "com.keremsekerci.aybread.pro"
    static let symbol = "text.book.closed.fill"
    static let title = "Full course"
    static let headline = "Go from letters to real texts."
    static let lead = "The whole alphabet is free. Pro adds 16 lessons with town and daily texts."
    static let points = ["Lessons 15 to 30: signs, prices, trains and notes.", "Reading workshop with a gap to fill in every text.", "Separate retries for the texts you missed."]
    static let nextStep = "Open lesson 15 in Journey, or Practice for the reading workshop."
    static let free = "Lessons 1 to 14 with every letter, the dictionary, sounds and review."
    static let data = "Progress and saved words stay on the device. Optional voice practice uses the microphone only after you ask to record. The app clears your take when you leave practice."
    static let spanishPoints = points
    static let spanishTitle = title
    static let spanishHeadline = headline
    static let spanishLead = lead
    static let spanishNextStep = nextStep
    static let spanishFree = free
    static let spanishData = data
    static let privacyURL = "https://keremsek99-wq.github.io/privacy/aybread.html"
    static let ink = Dye.ink

    static let workshop = ProPitch(headline: "Fill the gap in a real text.",
                                   lead: "The reading workshop hides one word in each short text. Pro also adds lessons 15 to 30.")
    static let firstLesson = ProPitch(headline: "Your first lesson is done.",
                                      lead: "The whole alphabet stays free. Pro adds 16 lessons with signs, prices and daily texts.")
    static let accent = Dye.apricot
}

private struct ExampleLabel: View {
    let caption: String
    var body: some View {
        Text(caption.uppercased()).font(.caption.bold()).tracking(0.6)
            .foregroundStyle(.white.opacity(0.86)).fixedSize(horizontal: false, vertical: true)
    }
}

struct ProExample: View {
    let es: Bool
    @State private var answer: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ExampleLabel(caption: "Sample · Pick the missing word")
            Text(answer == "ԲԱՑ" ? "ՄՈՒՏՔ  ·  ԲԱՑ Է" : "ՄՈՒՏՔ  ·  ___ Է")
                .font(.title2.bold())
            Text("The entrance is open.").font(.subheadline)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { choices }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) { choices }
            }
            if let answer {
                Text(answer == "ԲԱՑ" ? "ԲԱՑ means open." : "ՓԱԿ means closed. Try the other word.")
                    .font(.subheadline.weight(.medium))
            }
        }
    }
    @ViewBuilder private var choices: some View {
        ForEach(["ՓԱԿ", "ԲԱՑ"], id: \.self) { word in
            Button {
                answer = word
            } label: {
                Text(word).font(.headline).padding(.horizontal, 16).frame(minHeight: 44)
                    .foregroundStyle(ProCatalog.ink)
                    .background(answer == word ? ProCatalog.accent : Color.white, in: Capsule())
            }.buttonStyle(.plain)
        }
    }
}
