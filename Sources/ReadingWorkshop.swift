import SwiftUI
import Combine

struct ReadingWorkshop: View {
    @EnvironmentObject private var journal: Journal
    @Environment(\.dismiss) private var dismiss
    @State private var scope = WorkshopScope.all
    @State private var round: PassageChallenge?
    @State private var attempt = ReadingAttempt()
    private var log: WorkshopLog { journal.book.workshop }

    init(startingWith sample: PassageChallenge? = nil) {
        _round = State(initialValue: sample)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Kicker("Reading workshop")
                Spacer()
                Button("Done") { dismiss() }.frame(minHeight: 44)
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Color.clear.frame(height: 1).id("start")
                        if let game = round, let gap = game.current {
                            challenge(game, gap)
                        } else if let game = round, game.finished {
                            results(game)
                        } else {
                            setup
                        }
                    }.padding(.bottom, 22)
                }
                .onChange(of: round?.index) { _, _ in scroll.scrollTo("start", anchor: .top) }
                .onChange(of: round?.picked) { _, selected in
                    if selected != nil { scroll.scrollTo("feedback", anchor: .bottom) }
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 10)
        .frame(maxWidth: 650)
        .frame(maxWidth: .infinity)
        .foregroundStyle(Dye.ink)
        .background(Dye.paper.ignoresSafeArea())
        .onAppear { ReviewMilestone.cancel.send(()) }
    }

    private var setup: some View {
        let days = log.deck(scope, completed: journal.book.completed)
        let count = min(5, days.count)
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 11) {
                Kicker("Your collection", Dye.apricot)
                Text("\(log.solved.count) of \(ReaderBook.days.count) texts solved")
                    .font(.system(.title, design: .serif).bold())
                ProgressView(value: Double(log.solved.count), total: Double(max(1, ReaderBook.days.count)))
                    .tint(Dye.apricot)
                Text("Read the text and pick the missing word. Check the full translation after each answer.")
                    .font(.subheadline)
            }
            .foregroundStyle(.white).padding(20)
            .background(Dye.ink, in: RoundedRectangle(cornerRadius: 21))
            ForEach(WorkshopScope.allCases) { item in
                let total = log.deck(item, completed: journal.book.completed).count
                Button { scope = item } label: {
                    HStack {
                        Image(systemName: scope == item ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Dye.leaf)
                        Text(item.rawValue).font(.headline)
                        Spacer()
                        Text("\(total)").monospacedDigit()
                    }
                    .padding(15).background(Dye.cream, in: RoundedRectangle(cornerRadius: 15))
                }.buttonStyle(.plain)
                .accessibilityAddTraits(scope == item ? .isSelected : [])
            }
            HStack {
                Text("Word hints").font(.subheadline.bold())
                Spacer()
                GlossMenu()
            }
            if count > 0 {
                Button(count == 1 ? "Read 1 text" : "Read \(count) texts") {
                    attempt = ReadingAttempt()
                    round = PassageChallenge(days: days, log: log)
                }.buttonStyle(PageButton())
                Text("Missed texts come first. Workshop scores are separate from lesson progress.")
                    .font(.footnote)
            } else {
                Text(scope == .completed ? "Finish a lesson in Journey or choose All texts." :
                        "No missed texts. Choose All texts to start a new round.")
                    .font(.subheadline)
            }
        }
    }

    @ViewBuilder
    private func challenge(_ game: PassageChallenge, _ gap: PassageGap) -> some View {
        let answered = game.picked != nil
        HStack {
            Text("Text \(game.index + 1) of \(game.prompts.count)").font(.headline)
            Spacer()
            Label("\(game.correctCount) correct", systemImage: "checkmark.circle")
                .font(.subheadline.bold()).foregroundStyle(Dye.leaf)
        }
        VStack(spacing: 14) {
            Kicker("Day \(gap.day)", Dye.apricot)
            Text(answered ? gap.scene.text : gap.masked)
                .font(.title2.weight(.medium)).lineSpacing(7).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(answered ? gap.scene.text : gap.masked.replacingOccurrences(of: "▰▰▰", with: "blank"))
        }
        .frame(maxWidth: .infinity, minHeight: 106).padding(19)
        .foregroundStyle(.white).background(Dye.ink, in: RoundedRectangle(cornerRadius: 21))
        VStack(alignment: .leading, spacing: 6) {
            Kicker("Find the word for")
            Text(gap.card.response(journal.book.language)).font(.title2.bold())
        }
        if let picked = game.picked {
            feedback(gap, picked: picked, last: game.index + 1 == game.prompts.count)
                .id("feedback")
        } else {
            ForEach(gap.choices, id: \.self) { option in
                Button {
                    round?.answer(option, book: &journal.book)
                } label: {
                    Text(option).font(.title3.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Dye.cream, in: RoundedRectangle(cornerRadius: 15))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private func feedback(_ gap: PassageGap, picked: String, last: Bool) -> some View {
        let success = picked == gap.printed
        return VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 9) {
                Label(success ? "Correct" : "You chose \(picked)", systemImage: success ? "checkmark.circle" : "arrow.counterclockwise")
                    .font(.headline).foregroundStyle(success ? Dye.leaf : Dye.berry)
                Text(gap.printed).font(.title2.bold())
                Text(gap.scene.translation)
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Kicker("Dictionary form")
                        Text(gap.card.face).font(.title3)
                        Text(gap.card.sound(journal.book.accent)).foregroundStyle(Dye.leaf)
                    }
                    Spacer()
                    SaveReadingButton(card: gap.card)
                }
            }
            .padding(16).background(Dye.cream, in: RoundedRectangle(cornerRadius: 18))
            Button(last ? "See score" : "Next text") {
                round?.next()
                if let game = round, attempt.claim(finished: game.finished, count: game.prompts.count) {
                    journal.completedAttempt()
                }
            }.buttonStyle(PageButton())
        }
    }

    @ViewBuilder
    private func results(_ game: PassageChallenge) -> some View {
        Text("Round complete").font(.system(.title, design: .serif).bold())
        Text("\(game.correctCount) / \(game.prompts.count)").font(.largeTitle.bold()).foregroundStyle(Dye.leaf)
        ForEach(game.prompts, id: \.day) { item in
            let missed = game.misses.contains(item.day)
            HStack {
                Image(systemName: missed ? "arrow.counterclockwise" : "checkmark.circle")
                    .foregroundStyle(missed ? Dye.berry : Dye.leaf)
                    .accessibilityLabel(missed ? "Missed" : "Correct")
                Text(item.printed).font(.headline)
                Spacer()
                Text(item.card.response(journal.book.language)).multilineTextAlignment(.trailing)
            }.padding(14).background(Dye.cream, in: RoundedRectangle(cornerRadius: 14))
        }
        if !game.misses.isEmpty {
            Button("Retry missed texts (\(game.misses.count))") {
                let retry = ReaderBook.days.filter { game.misses.contains($0.id) }
                round = PassageChallenge(days: retry, log: log)
            }.buttonStyle(PageButton())
        }
        Button("Choose another round") { round = nil; scope = .all }
            .buttonStyle(PageButton(fill: Dye.leaf))
    }
}
