import SwiftUI
import Combine

struct StudyView: View {
    @EnvironmentObject var journal: Journal
    @Environment(\.dismiss) private var dismiss
    @State private var round: StudyRound
    @State private var attempt = ReadingAttempt()
    @State private var exitPrompt = false
    @EnvironmentObject private var store: ProAccess
    @State private var offer = false

    init(route: StudyRoute, book: ReadingProgress) {
        _round = State(initialValue: StudyRound(route, continuing: book))
    }

    private var canPause: Bool {
        guard let lesson = round.route.lesson else { return false }
        return journal.book.bookmark(for: lesson) != nil
    }
    private var language: GlossLanguage { journal.book.language }
    private var accent: ReadingAccent {
        if case .sounds(let locked) = round.route.mode { return locked }
        return journal.book.accent
    }

    var body: some View {
        VStack(spacing: 12) {
            toolbar
            if round.started && !round.done {
                ProgressView(value: Double(round.answered), total: Double(max(1, round.tasks.count)))
                    .tint(Dye.leaf)
            }
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 15) {
                        Color.clear.frame(height: 1).id("top")
                        if let day = round.route.lesson, !round.started {
                            introduction(day)
                        } else if let prompt = round.prompt {
                            question(prompt)
                        } else if round.done {
                            summary
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 10)
                }
                .onChange(of: round.cursor) { _, _ in reader.scrollTo("top", anchor: .top) }
                .onChange(of: round.started) { _, _ in reader.scrollTo("top", anchor: .top) }
                .onChange(of: round.correct) { _, answer in
                    if answer != nil { reader.scrollTo("outcome", anchor: .bottom) }
                }
            }
            footer
        }
        .frame(maxWidth: 650)
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .foregroundStyle(Dye.ink)
        .background(Dye.paper.ignoresSafeArea())
        .onAppear {
            ReviewMilestone.cancel.send(())
            if round.route.lesson == nil { round.start(language: language) }
        }
        .confirmationDialog("Leave this practice?", isPresented: $exitPrompt, titleVisibility: .visible) {
            Button("Leave session") { dismiss() }
            Button("Continue", role: .cancel) {}
        } message: {
            Text("Your card progress is saved. Leaving ends this practice round.")
        }
    }

    @ViewBuilder private var toolbar: some View {
        HStack(spacing: 12) {
            Button {
                if !canPause && !round.done && (round.answered > 0 || round.pass > 1) &&
                    !(round.last && round.correct != nil && round.errors.isEmpty) {
                    exitPrompt = true
                } else { dismiss() }
            } label: {
                Image(systemName: canPause ? "pause.fill" : "xmark").font(.headline)
                    .frame(width: 44, height: 44).background(Dye.cream, in: Circle())
            }.accessibilityLabel(canPause ? "Pause lesson and save your place" : "Close lesson")
            VStack(alignment: .leading, spacing: 2) {
                Text(round.route.title).font(.headline)
                if round.pass > 1 { Text("Retry \(round.pass - 1)").font(.caption).foregroundStyle(Dye.berry) }
            }
            Spacer()
            if round.started && !round.done {
                if let card = round.prompt?.task.card { SaveReadingButton(card: card) }
                Text("\(round.currentNumber) / \(round.tasks.count)").monospacedDigit().font(.subheadline)
            } else { GlossMenu() }
        }
        if case .sounds = round.route.mode {
            Text("Match the written guide. The mark ’ signals an extra puff of air.")
                .font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
        } else { GuideSwitch() }
    }

    @ViewBuilder private var footer: some View {
        if !round.started && round.route.lesson != nil {
            Button("Start · \(round.originalCount) checks") {
                round.start(language: language)
            }.buttonStyle(PageButton())
        } else if round.done {
            if !round.errors.isEmpty {
                Button("Retry missed · \(round.errors.count)") {
                    round.retry(language: language)
                }.buttonStyle(PageButton())
                Button("Finish for now") { dismiss() }.frame(minHeight: 44)
            } else if let day = round.route.lesson, journal.book.completed.contains(day.id),
                      let next = journal.book.nextDay {
                let resume = journal.book.bookmark(for: next) != nil
                let locked = next.isLocked(store.rights.unlocked)
                Button(locked ? "See lessons 15 to 30" : (resume ? "Resume day \(next.id)" : "Start day \(next.id)")) {
                    guard !locked else { offer = true; return }
                    round = StudyRound(StudyRoute(day: next), continuing: journal.book)
                    attempt = ReadingAttempt()
                }.buttonStyle(PageButton())
                    .sheet(isPresented: $offer) { ProPaywall() }
                Button("Done") { dismiss() }.frame(minWidth: 64, minHeight: 44)
            } else {
                Button("Done") { dismiss() }.buttonStyle(PageButton())
            }
        } else if round.correct != nil {
            Button(round.last ? "See results" : "Next") {
                round.advance(language: language)
                if attempt.claim(finished: round.done && round.pass == 1, count: round.originalCount) {
                    journal.completedAttempt()
                }
            }.buttonStyle(PageButton())
        } else if round.route.mode == .build {
            Button("Check spelling") {
                round.submit(nil, book: &journal.book)
            }.buttonStyle(PageButton()).disabled(!round.tiles.full)
                .opacity(round.tiles.full ? 1 : 0.5)
        }
    }

    @ViewBuilder private func introduction(_ day: ReadingDay) -> some View {
        Text(day.title).font(.system(.largeTitle, design: .serif).bold())
        Text(day.note).lineSpacing(3)
        if !day.letters.isEmpty {
            Kicker("Match the shapes")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 9)], spacing: 9) {
                ForEach(day.letters) { card in
                    VStack(spacing: 9) {
                        Text(card.pair).font(.system(size: 32, weight: .medium)).lineLimit(1).minimumScaleFactor(0.55)
                        Text(card.sound(accent)).foregroundStyle(Dye.berry).font(.headline)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, 5).frame(maxWidth: .infinity, minHeight: 95)
                    .background(Dye.cream, in: RoundedRectangle(cornerRadius: 15))
                }
            }
        }
        Kicker("Read these aloud")
        ForEach(day.words) { card in ReadingLine(card: card) }
        Text("Finish the reading check, then retry any misses to complete this lesson.")
            .font(.footnote).foregroundStyle(Dye.ink.opacity(0.8))
    }

    @ViewBuilder private func question(_ prompt: StudyPrompt) -> some View {
        switch prompt.task {
        case .card(let card):
            switch round.route.mode {
            case .read:
                heading(card.isLetter ? "Find the lowercase form" : "What does this mean?")
                display(card.face, caption: nil, size: card.isLetter ? 76 : 46)
            case .sounds:
                heading("Which guide matches this word?")
                display(card.face, caption: accent.rawValue, size: 43)
            case .build:
                heading("Build the word")
                display(card.response(language), caption: card.sound(accent), size: 30)
                builder
            }
        case .scene(let scene):
            Kicker("Read in context")
            display(scene.text, caption: nil, size: 29)
            heading(scene.question)
        }
        ForEach(prompt.choices.indices, id: \.self) { index in
            answer(index, prompt: prompt)
        }
        if let correct = round.correct {
            VStack(alignment: .leading, spacing: 9) {
                Label(correct ? "Correct" : "Try this again at the end",
                      systemImage: correct ? "checkmark.circle.fill" : "arrow.counterclockwise")
                    .font(.headline).foregroundStyle(correct ? Dye.leaf : Dye.berry)
                switch prompt.task {
                case .card(let card):
                    ReadingLine(card: card)
                    if !correct, let index = round.picked, prompt.choices.indices.contains(index) {
                        Text("Your choice · \(prompt.choices[index])")
                            .font(.footnote).foregroundStyle(Dye.berry)
                    }
                case .scene(let scene):
                    Text(scene.translation).font(.headline)
                    Text(scene.why).lineSpacing(3)
                }
            }.id("outcome")
        }
    }

    private func heading(_ value: String) -> some View {
        Text(value).font(.system(.title2, design: .serif).bold())
    }

    private func display(_ text: String, caption: String?, size: CGFloat) -> some View {
        VStack(spacing: 10) {
            Text(text).font(.system(size: size, weight: .medium)).multilineTextAlignment(.center)
                .lineLimit(5).minimumScaleFactor(0.5)
            if let caption { Text(caption).font(.headline).foregroundStyle(Dye.apricot) }
        }
        .frame(maxWidth: .infinity, minHeight: 102)
        .padding(14)
        .background(Dye.ink, in: RoundedRectangle(cornerRadius: 22))
        .foregroundStyle(.white)
    }

    private var builder: some View {
        VStack(spacing: 12) {
            HStack {
                Text(round.tiles.selected.isEmpty ? "Tap the letters" : round.tiles.answer)
                    .font(round.tiles.selected.isEmpty ? .body : .title.bold())
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Text("\(round.tiles.selected.count) / \(round.tiles.units.count)")
                    .font(.caption.monospacedDigit())
            }.padding(14)
                .background(Dye.cream, in: RoundedRectangle(cornerRadius: 15))
            if round.correct == nil {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 51), spacing: 9)], spacing: 9) {
                    ForEach(round.tiles.rack, id: \.self) { id in
                        let used = round.tiles.selected.contains(id)
                        Button { round.addTile(id) } label: {
                            Text(round.tiles.units[id]).font(.title2.bold())
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity, minHeight: 53)
                                .background(Dye.apricot.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain).disabled(used).opacity(used ? 0.20 : 1)
                    }
                }
                HStack(spacing: 24) {
                    Button { round.undoTile() } label: { Label("Undo", systemImage: "delete.left") }
                    Button { round.clearTiles() } label: { Label("Clear", systemImage: "arrow.counterclockwise") }
                }.disabled(round.tiles.selected.isEmpty).frame(minHeight: 44)
            }
        }
    }

    private func answer(_ index: Int, prompt: StudyPrompt) -> some View {
        let right = round.correct != nil && prompt.key == index
        let wrong = round.picked == index && !right
        let tone = right ? Dye.leaf : (wrong ? Dye.berry : Dye.ink)
        let letter = prompt.task.card?.isLetter == true
        return Button { round.submit(index, book: &journal.book) } label: {
            HStack {
                Text(prompt.choices[index])
                    .font(letter ? .system(size: 29, weight: .medium) : .headline)
                    .multilineTextAlignment(.leading)
                Spacer()
                if right || wrong {
                    Image(systemName: right ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .accessibilityLabel(right ? "Correct" : "Try again")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 7)
            .frame(minHeight: 53)
            .foregroundStyle(tone)
            .background(right || wrong ? tone.opacity(0.10) : Dye.cream, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(tone.opacity(right || wrong ? 0.6 : 0.12)))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).allowsHitTesting(round.correct == nil)
    }

    @ViewBuilder private var summary: some View {
        PatternSeal()
        if round.originalCount == 0 {
            heading("No matching cards")
            Text("Choose more words from the library.")
        } else {
            let remaining = round.errors.count
            Kicker(remaining == 0 ? "Practice complete" : "One more pass")
            heading("\(round.rightOnFirstPass) / \(round.originalCount) on the first try")
            if remaining > 0 {
                Text(canPause ? "Your place is saved. Retry now or resume from Journey." :
                        "Try only the checks you missed. The other answers are saved for this session.")
                ForEach(round.errors.indices, id: \.self) { index in
                    switch round.errors[index] {
                    case .card(let card): ReadingLine(card: card)
                    case .scene(let scene): Text(scene.text).font(.title3)
                    }
                }
            } else if let lesson = round.route.lesson {
                Text("Day \(lesson.id) complete. Review dates are on the Review tab.")
                LessonWorkshopLink(sample: PassageChallenge(days: [lesson], log: journal.book.workshop))
            } else {
                Text("Check the Review tab for cards due next.")
            }
        }
    }
}

private struct LessonWorkshopLink: View {
    let sample: PassageChallenge
    @State private var presented = false

    var body: some View {
        if let gap = sample.current {
            Button { presented = true } label: {
                VStack(alignment: .leading, spacing: 9) {
                    Kicker("Reading workshop · Pro", Dye.leaf)
                    Text(gap.masked)
                        .font(.title3.weight(.medium))
                        .accessibilityLabel(gap.masked.replacingOccurrences(of: "▰▰▰", with: "blank"))
                    HStack {
                        Text("Find the missing word").font(.subheadline.bold())
                        Spacer()
                        Image(systemName: "chevron.right").imageScale(.small)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(16)
                .background(Dye.cream, in: RoundedRectangle(cornerRadius: 18))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $presented) {
                ProGate(pitch: ProCatalog.workshop) { ReadingWorkshop(startingWith: sample) }
            }
        }
    }
}

struct ReadingLine: View {
    @EnvironmentObject var journal: Journal
    let card: ReadingCard

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(card.pair).font(.title2.weight(.medium))
            if card.isLetter {
                Text(card.sound(journal.book.accent)).font(.headline).foregroundStyle(Dye.berry)
            } else {
                Text(card.response(journal.book.language)).font(.callout.weight(.medium))
                SoundColumns(card: card)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Dye.cream, in: RoundedRectangle(cornerRadius: 15))
    }
}
