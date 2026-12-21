import SwiftUI
import Combine

enum Dye {
    static let paper = Color(red: 0.981, green: 0.961, blue: 0.916)
    static let cream = Color(red: 1.00, green: 0.991, blue: 0.958)
    static let ink = Color(red: 0.206, green: 0.149, blue: 0.26)
    static let berry = Color(red: 0.670, green: 0.161, blue: 0.302)
    static let leaf = Color(red: 0.188, green: 0.4, blue: 0.35)
    static let apricot = Color(red: 0.922, green: 0.679, blue: 0.425)
}

struct PageButton: ButtonStyle {
    var fill: Color = Dye.berry
    var text: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 30)
            .padding(.vertical, 11).padding(.horizontal, 10)
            .background(fill, in: RoundedRectangle(cornerRadius: 16))
            .foregroundStyle(text)
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

struct Kicker: View {
    var label: String
    var color: Color = Dye.berry
    init(_ label: String, _ color: Color = Dye.berry) { self.label = label; self.color = color }

    var body: some View {
        Text(label.uppercased()).font(.caption2.bold()).tracking(1.2).foregroundStyle(color)
    }
}

struct GuideSwitch: View {
    @EnvironmentObject var journal: Journal
    var body: some View {
        Picker("Reading sounds", selection: $journal.book.accent) {
            ForEach(ReadingAccent.allCases) { guide in
                Text(guide.rawValue).tag(guide)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityHint("Change how letters and words sound while keeping their spelling.")
    }
}

struct GlossMenu: View {
    @EnvironmentObject var journal: Journal
    var body: some View {
        Menu {
            Picker("Meanings", selection: $journal.book.language) {
                ForEach(GlossLanguage.allCases) { gloss in Text(gloss.rawValue).tag(gloss) }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                Text(journal.book.language.rawValue)
                Image(systemName: "chevron.down").imageScale(.small)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Word meanings in \(journal.book.language.rawValue)")
    }
}

struct PatternSeal: View {
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { n in
                Capsule()
                    .fill(Dye.apricot.opacity(n.isMultiple(of: 2) ? 0.94 : 0.65))
                    .frame(width: 13, height: 37)
                    .offset(y: -22)
                    .rotationEffect(.degrees(Double(n) * 45))
            }
            Circle().fill(Dye.berry).frame(width: 22, height: 22)
            Circle().fill(Dye.cream).frame(width: 8, height: 8)
        }.frame(width: 82, height: 82).accessibilityHidden(true)
    }
}

@main
@MainActor
struct AybReadApp: App {
    @StateObject private var journal = Journal()
    var body: some Scene {
        WindowGroup {
            ProHost {
                Group {
                    if ReaderBook.days.isEmpty {
                        ContentUnavailableView("Lessons unavailable", systemImage: "book.closed",
                                               description: Text("The reading pack could not be opened."))
                    } else {
                        ReaderTabs()
                    }
                }
                .environmentObject(journal)
                .preferredColorScheme(.light)
                .tint(Dye.berry)
            }
        }
    }
}

struct ReaderTabs: View {
    @EnvironmentObject var journal: Journal
    @Environment(\.scenePhase) private var phase
    @State private var moment = Date()

    var body: some View {
        TabView {
            LearningPath(now: moment)
                .tabItem { Label("Journey", systemImage: "book") }
            LetterIndex()
                .tabItem { Label("Library", systemImage: "square.grid.2x2") }
            ReadingPractice()
                .tabItem { Label("Practice", systemImage: "text.bubble") }
            ReviewQueue(now: moment)
                .tabItem { Label("Review", systemImage: "arrow.triangle.2.circlepath") }
                .badge(journal.book.missed.count + journal.book.due(at: moment).count)
        }
        .onChange(of: phase) { _, newValue in
            if newValue == .active { moment = Date() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in moment = Date() }
        .fullScreenCover(item: $journal.session, onDismiss: { moment = Date() }) { route in
            StudyView(route: route).environmentObject(journal)
        }
    }
}

struct ReaderHeader: View {
    let title: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title).font(.system(.largeTitle, design: .serif).bold()).fixedSize()
                Spacer(minLength: 12)
                GlossMenu().fixedSize()
            }
            VStack(alignment: .leading) {
                Text(title).font(.system(.largeTitle, design: .serif).bold())
                GlossMenu()
            }
        }
    }
}

private enum PathPart: Int, Identifiable, CaseIterable {
    case letters, aroundTown, daily
    var id: Int { rawValue }

    var label: String {
        switch self {
        case .letters: return "Letters"
        case .aroundTown: return "In town"
        case .daily: return "Daily life"
        }
    }

    static func part(for day: Int) -> Self {
        if day <= 14 { return .letters }
        return day <= 22 ? .aroundTown : .daily
    }

    var entries: [ReadingDay] {
        ReaderBook.days.filter { Self.part(for: $0.id) == self }
    }
}

struct LearningPath: View {
    @EnvironmentObject var journal: Journal
    let now: Date
    @State private var info = false
    @State private var selectedPart: PathPart?

    private var activePart: PathPart {
        selectedPart ?? PathPart.part(for: journal.book.nextDay?.id ?? ReaderBook.days.count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ReaderHeader(title: "AybRead")
                GuideSwitch()
                if let current = journal.book.nextDay {
                    lead(current)
                } else {
                    finished
                }
                dailyGoal
                path
                Button { info = true } label: {
                    Label("How the sound guides work", systemImage: "questionmark.circle")
                        .frame(minHeight: 44)
                }
                ProInfoButton()
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: 650)
            .foregroundStyle(Dye.ink)
        }
        .background(Dye.paper.ignoresSafeArea())
        .onChange(of: journal.book.nextDay?.id) { _, _ in selectedPart = nil }
        .sheet(isPresented: $info) { ReadingNotes() }
    }

    private var finished: some View {
        VStack(alignment: .leading, spacing: 14) {
            Kicker("\(ReaderBook.days.count) lessons complete", Dye.apricot)
            Text("Keep reading").font(.system(.largeTitle, design: .serif).bold())
            Text("Replay a short text below or test your spelling on the Practice tab.")
            Button("Mix 12 readings") {
                journal.session = StudyRoute(title: "Reading mix", cards: ReaderBook.words.shuffled())
            }.buttonStyle(PageButton(fill: Dye.apricot, text: Dye.ink))
        }
        .padding(22).foregroundStyle(.white)
        .background(Dye.ink, in: RoundedRectangle(cornerRadius: 26))
    }

    private var dailyGoal: some View {
        let count = journal.book.today(now)
        let missed = journal.book.missed
        let due = journal.book.due(at: now)
        let queue = missed + due
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label(count < 10 ? "Today’s practice" : "Daily goal reached",
                      systemImage: count < 10 ? "circle.dotted" : "checkmark.circle.fill")
                    .font(.subheadline.bold())
                Spacer()
                Text("\(count) / 10").font(.subheadline.bold()).monospacedDigit()
            }
            HStack(spacing: 4) {
                ForEach(0..<10, id: \.self) { number in
                    Capsule().fill(number < count ? Dye.leaf : Dye.ink.opacity(0.1)).frame(height: 6)
                }
            }.accessibilityHidden(true)
            if queue.isEmpty {
                Text("Each different card you try counts once a day.")
                    .font(.footnote).foregroundStyle(Dye.ink.opacity(0.74))
            } else {
                Button {
                    journal.session = StudyRoute(title: "Quick review", cards: queue)
                } label: {
                    HStack {
                        Text("Review \(min(12, queue.count)) now").fontWeight(.semibold)
                        Spacer()
                        Image(systemName: "arrow.right")
                    }
                    .frame(minHeight: 44)
                    .foregroundStyle(Dye.berry)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(Dye.leaf)
        .padding(16)
        .background(Dye.cream, in: RoundedRectangle(cornerRadius: 18))
    }

    private var path: some View {
        let entries = activePart.entries
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Your path").font(.title3.bold())
                Spacer()
                Text("\(journal.book.completed.count) / \(ReaderBook.days.count) lessons")
                    .monospacedDigit().font(.subheadline.weight(.medium))
            }
            Picker("Course section", selection: Binding(
                get: { activePart }, set: { selectedPart = $0 }
            )) {
                ForEach(PathPart.allCases) { part in Text(part.label).tag(part) }
            }.pickerStyle(.segmented)
            VStack(spacing: 0) {
                ForEach(entries) { day in
                    dayRow(day)
                    if day.id != entries.last?.id { Divider().padding(.leading, 65) }
                }
            }.background(Dye.cream, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private func lead(_ day: ReadingDay) -> some View {
        let checks = day.cards.count + (day.scene == nil ? 0 : 1)
        return VStack(alignment: .leading, spacing: 15) {
            HStack {
                Kicker("Day \(day.id) of \(ReaderBook.days.count)", Dye.apricot)
                Spacer()
                Label("\(checks) checks", systemImage: "square.stack")
                    .font(.caption.weight(.medium))
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(day.title).font(.system(.title2, design: .serif).bold())
                    Text(day.words.first?.face ?? "")
                        .font(.system(size: 41, weight: .medium))
                        .minimumScaleFactor(0.47).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PatternSeal()
            }
            HStack(spacing: 3) {
                ForEach(ReaderBook.days) { step in
                    Capsule()
                        .fill(journal.book.completed.contains(step.id) ? Dye.apricot :
                                Color.white.opacity(day.id == step.id ? 1 : 0.23))
                        .frame(height: day.id == step.id ? 8 : 4)
                }
            }.accessibilityHidden(true)
            Button {
                journal.session = StudyRoute(day: day)
            } label: {
                HStack {
                    Text(day.id == 1 ? "Read your first sign" : "Start day \(day.id)")
                    Spacer()
                    Image(systemName: "arrow.right")
                }.padding(.horizontal, 6)
            }
            .buttonStyle(PageButton(fill: Dye.apricot, text: Dye.ink))
        }
        .foregroundStyle(.white)
        .padding(21)
        .background(Dye.ink, in: RoundedRectangle(cornerRadius: 26))
    }

    private func dayRow(_ day: ReadingDay) -> some View {
        let done = journal.book.completed.contains(day.id)
        let here = journal.book.nextDay?.id == day.id
        let preview = day.forms.isEmpty
            ? day.words.prefix(2).map(\.face).joined(separator: "  ·  ")
            : day.forms.joined(separator: "  ")
        return Button {
            journal.session = StudyRoute(day: day)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark" : day.symbol)
                    .frame(width: 40, height: 40)
                    .foregroundStyle(done ? Dye.leaf : Dye.berry)
                    .background((done ? Dye.leaf : Dye.berry).opacity(0.09), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(day.id). \(day.title)").font(.headline)
                    Text(preview).font(.subheadline).lineLimit(2).foregroundStyle(Dye.ink.opacity(0.74))
                }
                Spacer()
                Image(systemName: here ? "play.fill" : "chevron.right")
                    .font(.caption.bold()).foregroundStyle(here ? Dye.berry : Dye.ink.opacity(0.5))
            }
            .padding(13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(done ? "Replay completed lesson" : "Open lesson")
    }
}
