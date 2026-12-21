import SwiftUI

enum ProCatalog {
    static let app = "AybRead"
    static let id = "com.keremsekerci.aybread.pro"
    static let symbol = "text.book.closed.fill"
    static let title = "Reading workshop"
    static let headline = "Read beyond the word."
    static let lead = "Fill a gap in an Armenian sign, menu or short conversation."
    static let points = ["Practice up to five passages at a time.","Get a hint in your chosen language.","Revisit missed texts and save useful words."]
    static let nextStep = "Open Practice, then choose Reading workshop."
    static let free = "All 30 lessons, the dictionary, spelling, sound guides and regular review."
    static let data = "Progress and saved words stay on the device. Optional voice practice uses the microphone only after you ask to record. The app clears your take when you leave practice."
    static let spanishPoints = ["Work through up to five passages at a time.", "Get a meaning hint in your chosen language.", "Return to missed texts and save useful words."]
    static let ink = Dye.ink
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
