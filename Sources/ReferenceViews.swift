import SwiftUI

struct SaveReadingButton: View {
    @EnvironmentObject private var journal: Journal
    let card: ReadingCard

    var body: some View {
        let saved = journal.book.isSaved(card)
        Button { journal.book.toggleSaved(card) } label: {
            Image(systemName: saved ? "bookmark.fill" : "bookmark")
                .foregroundStyle(Dye.berry)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(saved ? "Unsave \(card.face)" : "Save \(card.face)")
    }
}

struct LetterIndex: View {
    @EnvironmentObject var journal: Journal
    @State private var info = false
    @State private var focused: ReadingCard?
    @State private var section = 0
    @State private var search = ""
    @State private var seenOnly = false

    private var words: [ReadingCard] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let pool = section == 2 ? journal.book.savedCards : ReaderBook.words
        return pool.filter { card in
            if section == 1 && seenOnly && journal.book.traces[card.id] == nil { return false }
            if query.isEmpty { return true }
            let terms = [card.pair, card.eastern, card.western] + card.meanings
            return terms.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                ReaderHeader(title: "Library")
                GuideSwitch()
                Picker("Library", selection: $section) {
                    Text("Letters").tag(0)
                    Text("Readings").tag(1)
                    Text("Saved").tag(2)
                }.pickerStyle(.segmented)
                .onChange(of: section) { _, _ in search = "" }
                if section != 0 {
                    let results = words
                    HStack {
                        Image(systemName: "magnifyingglass")
                        TextField("Word, sound or meaning", text: $search).autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        if !search.isEmpty {
                            Button("Clear") { search = "" }
                        }
                    }.padding(13).background(Dye.cream, in: RoundedRectangle(cornerRadius: 15))
                    if section == 1 {
                        Toggle("Only words I’ve tried", isOn: $seenOnly)
                            .font(.subheadline).tint(Dye.leaf)
                    }
                    if results.isEmpty {
                        if section == 2 && search.isEmpty {
                            Label("Tap the bookmark on a letter or word to practise it here.", systemImage: "bookmark")
                        } else {
                            Text(section == 1 && seenOnly ? "No matches in your practice history. Try all words." :
                                 "No readings found. Try a different word or meaning.")
                        }
                    } else {
                        Button("Practise \(min(12, results.count)) of \(results.count)") {
                            journal.session = StudyRoute(title: section == 2 ? "Saved" : "Reading mix", cards: results.shuffled())
                        }.buttonStyle(PageButton())
                        LazyVStack(spacing: 9) {
                            ForEach(results) { card in
                                HStack(spacing: 3) {
                                    wordRow(card)
                                    SaveReadingButton(card: card)
                                }
                            }
                        }
                    }
                } else {
                    Kicker("38 traditional letters")
                    tileGrid(Array(ReaderBook.alphabet.prefix(38)))
                    Kicker("Two more forms to recognise")
                    tileGrid(Array(ReaderBook.alphabet.suffix(2)))
                    Button("Practise 12 forms") {
                        journal.session = StudyRoute(title: "Letter mix", cards: ReaderBook.alphabet.shuffled())
                    }.buttonStyle(PageButton())
                }
                Button { info = true } label: {
                    Label("Pronunciation key and sources", systemImage: "questionmark.circle")
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: 650)
        }
        .frame(maxWidth: .infinity).foregroundStyle(Dye.ink)
        .background(Dye.paper.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $info) { ReadingNotes() }
        .sheet(item: $focused) { card in
            FormDetail(card: card).presentationDetents([.medium, .large])
        }
    }

    private func wordRow(_ card: ReadingCard) -> some View {
        Button { focused = card } label: {
            HStack(spacing: 9) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(card.face).font(.title3.weight(.medium))
                    Text(card.sound(journal.book.accent))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Dye.berry)
                }
                Spacer()
                Text(card.response(journal.book.language)).font(.callout)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(Dye.leaf)
            }
            .padding(15)
            .background(Dye.cream, in: RoundedRectangle(cornerRadius: 15))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityHint("Compare both readings and view all meanings")
    }

    private func tileGrid(_ cards: [ReadingCard]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
            ForEach(cards) { card in
                Button { focused = card } label: {
                    VStack(spacing: 7) {
                        Text(card.pair).font(.system(size: 26, weight: .medium))
                        Text(card.sound(journal.book.accent)).font(.subheadline.bold()).foregroundStyle(Dye.berry)
                    }
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .frame(maxWidth: .infinity, minHeight: 80)
                    .padding(.horizontal, 4)
                    .background(Dye.cream, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(alignment: .topTrailing) {
                        if let trace = journal.book.traces[card.id] {
                            Image(systemName: trace.needsHelp ? "arrow.counterclockwise" : "checkmark")
                                .font(.caption2.bold()).foregroundStyle(trace.needsHelp ? Dye.berry : Dye.leaf)
                                .padding(4)
                        }
                    }
                }.buttonStyle(.plain)
            }
        }
    }
}

struct FormDetail: View {
    @EnvironmentObject var journal: Journal
    @Environment(\.dismiss) private var dismiss
    let card: ReadingCard
    var examples: [ReadingCard] {
        guard let small = card.small else { return [] }
        return Array(ReaderBook.words.filter { $0.face.lowercased().contains(small) }.prefix(3))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Kicker(card.isLetter ? "Letter guide" : "Reading guide")
                    Spacer()
                    SaveReadingButton(card: card)
                    Button("Done") { dismiss() }.frame(minHeight: 44)
                }
                Text(card.pair).font(.system(size: card.isLetter ? 64 : 42, weight: .medium))
                    .minimumScaleFactor(0.5).lineLimit(2)
                if !card.isLetter {
                    Text(card.response(journal.book.language)).font(.title3.weight(.medium))
                        .foregroundStyle(Dye.leaf)
                }
                SoundColumns(card: card)
                if !card.isLetter {
                    ForEach(GlossLanguage.allCases) { lang in
                        LabeledContent(lang.rawValue, value: card.response(lang))
                    }
                }
                if card.small == "ւ" || card.small == "ո" {
                    Text("Watch for ու in these readings. Together the two letters often make one u sound.")
                }
                GuideSwitch()
                if let source = ReaderBook.days.first(where: { $0.cards.contains(card) }) {
                    Label("Day \(source.id) · \(source.title)", systemImage: "book")
                        .font(.subheadline.weight(.medium))
                }
                if let trace = journal.book.traces[card.id] {
                    if trace.needsHelp {
                        Label("In your retry list", systemImage: "arrow.counterclockwise")
                    } else if trace.due <= Date() {
                        Label("Ready to review", systemImage: "calendar")
                    } else {
                        Label("Next check · \(trace.due.formatted(date: .abbreviated, time: .omitted))", systemImage: "calendar")
                    }
                }
                ForEach(examples) { sample in ReadingLine(card: sample) }
            }.padding(20)
        }
        .foregroundStyle(Dye.ink)
        .background(Dye.paper.ignoresSafeArea())
    }
}

struct ReviewQueue: View {
    @EnvironmentObject var journal: Journal
    @EnvironmentObject private var store: ProAccess
    let now: Date

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ReaderHeader(title: "Review")
                GuideSwitch()
                let missed = journal.book.missed
                let due = journal.book.due(at: now)
                HStack(spacing: 8) {
                    statistic("Forms seen", "\(journal.book.formsRead)/\(ReaderBook.alphabet.count)")
                    statistic("Missed", "\(missed.count)")
                    statistic("Due", "\(due.count)")
                }
                if missed.isEmpty && due.isEmpty {
                    emptyQueue
                } else {
                    if !missed.isEmpty {
                        pack("Try again", missed, Dye.berry)
                    }
                    if !due.isEmpty {
                        pack("Due today", due, Dye.leaf)
                    }
                    if let next = journal.book.nextReview(after: now) {
                        Label("Next batch · \(next.formatted(date: .abbreviated, time: .omitted))",
                              systemImage: "calendar")
                            .font(.subheadline.weight(.medium))
                    }
                }
                Text("A correct answer schedules the next check after 1, 3, 7, 14, then 30 days. Mistakes come back immediately. Early practice keeps the same review date.")
                    .font(.footnote).foregroundStyle(Dye.ink.opacity(0.76))
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: 650)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(Dye.ink)
        .background(Dye.paper.ignoresSafeArea())
    }

    private var emptyQueue: some View {
        VStack(alignment: .leading, spacing: 15) {
            Image(systemName: "calendar.badge.checkmark").font(.largeTitle).foregroundStyle(Dye.leaf)
            if let next = journal.book.nextReview(after: now) {
                Text("All caught up").font(.title2.bold())
                Text("Your next review is on \(next.formatted(date: .abbreviated, time: .omitted)).")
            } else {
                Text("Start with a sign").font(.title2.bold())
                Text("Your first lesson adds cards to this page. You can practise any time.")
            }
            if let day = journal.book.nextDay {
                let resume = journal.book.bookmark(for: day) != nil
                Button(day.isLocked(store.rights.unlocked) ? "See lessons 15 to 30" :
                        (resume ? "Resume day \(day.id)" : "Start day \(day.id)")) { journal.open(day, unlocked: store.rights.unlocked) }
                    .buttonStyle(PageButton())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(19)
        .background(Dye.cream, in: RoundedRectangle(cornerRadius: 21))
    }

    private func statistic(_ label: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(value).font(.title2.bold()).monospacedDigit()
            Text(label).font(.caption)
        }
        .frame(maxWidth: .infinity, minHeight: 74)
        .background(Dye.cream, in: RoundedRectangle(cornerRadius: 16))
    }

    private func pack(_ title: String, _ cards: [ReadingCard], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Kicker(title, color)
            Button("Practise \(min(12, cards.count)) of \(cards.count)") {
                journal.session = StudyRoute(title: title, cards: cards)
            }.buttonStyle(PageButton(fill: color))
            DisclosureGroup("Show answers for this batch") {
                ForEach(Array(cards.prefix(12))) { card in ReadingLine(card: card) }
            }.font(.subheadline.weight(.medium))
        }
    }
}

struct ReadingNotes: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 19) {
                    Kicker("Eastern and Western")
                    Text("Switch guides to compare approximate sounds for the same printed text. Examples use spellings found in modern Armenia. Western Armenian often uses different spelling and vocabulary, and family accents vary.")
                    Text("The meaning menu changes word translations. Lesson notes and questions about short texts are in English.")
                    Kicker("The alphabet")
                    Text("The first 38 pairs show the traditional alphabet. The last two tiles highlight ու and և. The alphabet is grouped differently in modern reformed spelling. In traditional spelling, initial յ can be h and a final յ may be silent.")
                    Kicker("Read the hints")
                    Text("a like father, e like met, i like feet, u like food and ə like the first vowel in about. An apostrophe ’ marks an extra puff of air. In Eastern Armenian, compare p as in spin with p’ as in pin.")
                    Text("Use j in jet, g in go and zh in measure. Try kh as in Scottish loch and gh as a voiced sound further back in the throat. Tap r lightly and roll rr. In these readings, y sounds like y in yes.")
                    Text("Ե often starts a word as ye, and ո as vo. Inside a word they often become e and o. The Latin letters are a reading aid. Pronunciation in natural speech may change with nearby sounds.")
                    Kicker("Further reading")
                    reference("A.R.A.K. · Eastern chart", "https://arak29.org/gotoroot/wp-content/uploads/sites/9/2020/04/EastAlphabetChart.pdf")
                    reference("A.R.A.K. · Western chart", "https://arak29.org/gotoroot/wp-content/uploads/sites/9/2020/04/WestAlphabetChart.pdf")
                    reference("UK PCGN · Armenian romanization", "https://assets.publishing.service.gov.uk/media/636cd40ad3bf7f164de3c9f3/ROMANIZATION_OF_ARMENIAN_2022_final.pdf")
                    reference("Haylingua · Signs in Armenia", "https://www.haylingua.am/armenian-for-travelers/signs")
                    reference("Haylingua · Armenian food words", "https://blog.haylingua.am/armenian-food-words/")
                    DisclosureGroup("Lesson references") {
                        ForEach(ReaderBook.days) { day in
                            if let scene = day.scene, !scene.sources.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Day \(day.id) · \(day.title)").font(.subheadline.bold())
                                    ForEach(scene.sources.indices, id: \.self) { offset in
                                        let address = scene.sources[offset]
                                        if let url = URL(string: address), url.scheme == "https", let host = url.host {
                                            Link("\(offset + 1). \(host)", destination: url)
                                                .font(.callout)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 8)
                            }
                        }
                    }
                    Text("Your progress stays on this device. Reference links need an internet connection.").font(.footnote)
                }.lineSpacing(3).padding(22)
            }
            .navigationTitle("Reading notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    @ViewBuilder
    private func reference(_ title: String, _ address: String) -> some View {
        if let url = URL(string: address) {
            Link(title, destination: url)
        }
    }
}
