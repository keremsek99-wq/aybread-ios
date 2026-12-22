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
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let picker = Picker("Reading sounds", selection: $journal.book.accent) {
            ForEach(ReadingAccent.allCases) { guide in
                Text(guide.rawValue).tag(guide)
            }
        }
        Group {
            if size.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
        .frame(minHeight: 44)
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
    @StateObject private var journal = Journal.appSession()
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
    @State private var offerReady = false

    var body: some View {
        Group {
            if journal.needsFirstSign, let sign = FirstSign.example {
                FirstSignView(sign: sign)
            } else {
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
            }
        }
        .onChange(of: phase) { _, newValue in
            if newValue == .active { moment = Date() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in moment = Date() }
        .sheet(isPresented: $journal.offer) { ProPaywall() }
        .fullScreenCover(item: $journal.session, onDismiss: {
            moment = Date()
            if journal.practiceDismissed() { offerReady = true }
        }) { route in
            StudyView(route: route, book: journal.book).environmentObject(journal)
        }
        .proFirstOffer(ready: $offerReady, pitch: ProCatalog.firstLesson)
    }
}

private struct FirstSignView: View {
    private enum Focus: Hashable { case hint, meaning }
    @EnvironmentObject private var journal: Journal
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var readingFocus: Focus?
    @State private var sign: FirstSign

    init(sign: FirstSign) {
        _sign = State(initialValue: sign)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("AybRead").font(.system(.title2, design: .serif).bold())
                Spacer()
                Button(sign.solved ? "Explore" : "Skip") {
                    journal.leaveFirstSign(startLesson: false)
                }
                .font(.subheadline.bold())
                .frame(minWidth: 52, minHeight: 48)
                .accessibilityLabel(sign.solved ? "Explore the course" : "Skip to the course")
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 19) {
                        Color.clear.frame(height: 1).id("first")
                        if sign.solved { discovery } else { directions }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 20)
                }
                .onChange(of: sign.triedEntrance) { _, tried in
                    if tried {
                        scroll.scrollTo("hint", anchor: .bottom)
                        readingFocus = .hint
                    }
                }
                .onChange(of: sign.solved) { _, solved in
                    if solved {
                        scroll.scrollTo("first", anchor: .top)
                        readingFocus = .meaning
                    }
                }
            }
            if sign.solved {
                Button("Learn the three letters") {
                    journal.leaveFirstSign(startLesson: true)
                }.buttonStyle(PageButton()).padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .foregroundStyle(Dye.ink)
        .background(Dye.paper.ignoresSafeArea())
    }

    @ViewBuilder private var directions: some View {
        Kicker("Your first sign")
        Text("Which way is the exit?")
            .font(.system(.largeTitle, design: .serif).bold())
            .accessibilityAddTraits(.isHeader)
        Text("Read from left to right. Look for a three-letter word that starts with Ե, pronounced “ye”.")
            .fixedSize(horizontal: false, vertical: true)
        VStack(spacing: 12) {
            direction(sign.entrance, left: true)
            direction(sign.exit, left: false)
        }
        if sign.triedEntrance {
            Label("ՄՈՒՏՔ means entrance. Look for Ե at the start of the other sign.",
                  systemImage: "lightbulb")
                .font(.callout.weight(.medium))
                .foregroundStyle(Dye.berry)
                .accessibilityFocused($readingFocus, equals: .hint)
                .id("hint")
        } else {
            Text("Tap a sign to check your reading.").font(.subheadline)
        }
    }

    private func direction(_ card: ReadingCard, left: Bool) -> some View {
        Button {
            let read = withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                sign.choose(card)
            }
            if let read { journal.book.submit(read, correct: true) }
        } label: {
            HStack(spacing: 14) {
                if left { Image(systemName: "arrow.left") }
                Text(card.face).font(.system(size: 35, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.58)
                    .frame(maxWidth: .infinity, alignment: left ? .trailing : .leading)
                if !left { Image(systemName: "arrow.right") }
            }
            .font(.title.bold())
            .padding(21)
            .frame(minHeight: 94)
            .foregroundStyle(.white)
            .background(left && sign.triedEntrance ? Dye.ink : Dye.leaf, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.75), lineWidth: 1.5).padding(6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(left ? "Left" : "Right") sign, \(card.tiles.joined(separator: " "))")
    }

    @ViewBuilder private var discovery: some View {
        Label("You found the exit", systemImage: "checkmark.circle.fill")
            .font(.system(.title2, design: .serif).bold()).foregroundStyle(Dye.leaf)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($readingFocus, equals: .meaning)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(sign.exit.face).font(.system(size: 48, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.55)
                Spacer()
                Image(systemName: "arrow.right").font(.largeTitle.bold())
            }
            Text(sign.exit.sound(journal.book.accent)).font(.title3.bold()).foregroundStyle(Dye.apricot)
            Text(sign.exit.response(journal.book.language)).font(.headline)
        }
        .padding(21).foregroundStyle(.white)
        .background(Dye.ink, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Word meanings").font(.headline).fixedSize()
                    Spacer(minLength: 8)
                    GlossMenu().fixedSize()
                }
                VStack(alignment: .leading) { Text("Word meanings").font(.headline); GlossMenu() }
            }
        }
        .padding(16).background(Dye.cream, in: RoundedRectangle(cornerRadius: 18))
        Text("You can change this later.").font(.footnote)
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
    @EnvironmentObject private var store: ProAccess
    let now: Date
    @State private var info = false
    @State private var selectedPart: PathPart?
    @State private var reminderDenied = false
    @AppStorage(DailyReminder.key) private var reminder = -1

    private var activePart: PathPart {
        selectedPart ?? PathPart.part(for: journal.book.pausedDay?.id ?? journal.book.nextDay?.id ?? ReaderBook.days.count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ReaderHeader(title: "AybRead")
                switch journal.book.nextStep(at: now) {
                case .resume(let day, let mark): resumeLead(day, mark: mark)
                case .review(let cards): reviewLead(cards)
                case .lesson(let day): lead(day)
                case .mix: finished
                }
                dailyGoal
                path
                VStack(alignment: .leading, spacing: 7) {
                    Text("Pronunciation guide").font(.subheadline.weight(.medium))
                    GuideSwitch()
                }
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
        .onChange(of: journal.book.pausedDay?.id) { _, _ in selectedPart = nil }
        .sheet(isPresented: $info) { ReadingNotes() }
    }

    private func resumeLead(_ day: ReadingDay, mark: LessonBookmark) -> some View {
        let retry = mark.pass > 1
        let left = mark.remaining == 1 ? "1 check left" : "\(mark.remaining) checks left"
        return VStack(alignment: .leading, spacing: 15) {
            Label(retry ? "Day \(day.id) · Retry \(mark.pass - 1)" : "Day \(day.id) · In progress",
                  systemImage: "bookmark.fill")
                .font(.subheadline.bold()).foregroundStyle(Dye.apricot)
            Text(day.title).font(.system(.title, design: .serif).bold())
                .accessibilityAddTraits(.isHeader)
            Text(day.words.first?.face ?? "")
                .font(.system(size: 41, weight: .medium)).lineLimit(1).minimumScaleFactor(0.45)
                .frame(maxWidth: .infinity, minHeight: 76)
                .background(Dye.leaf, in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.7)).padding(5))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(mark.passKeys.indices, id: \.self) { i in
                        Capsule()
                            .fill(i < mark.next ? Dye.apricot : Color.white.opacity(i == mark.next ? 1 : 0.25))
                            .frame(height: i == mark.next ? 9 : 6)
                    }
                }.accessibilityHidden(true)
                Text(retry ? "Missed checks only · \(left)" : "\(mark.next) of \(mark.passKeys.count) answered · \(left)")
                    .font(.subheadline.weight(.medium)).monospacedDigit()
            }
            Button {
                journal.open(day, unlocked: store.rights.unlocked)
            } label: {
                Label(retry ? "Retry missed checks" : "Resume day \(day.id)", systemImage: "play.fill")
            }
            .buttonStyle(PageButton(fill: Dye.apricot, text: Dye.ink))
            .accessibilityIdentifier("journey.resume")
            DisclosureGroup("Refresh my memory") {
                Text(day.note).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6).lineSpacing(3)
            }
            .font(.subheadline).tint(Dye.apricot).frame(minHeight: 44)
        }
        .foregroundStyle(.white).padding(20)
        .background(Dye.ink, in: RoundedRectangle(cornerRadius: 23))
        .id(day.id)
    }

    private func reviewLead(_ cards: [ReadingCard]) -> some View {
        let missed = cards.filter { journal.book.traces[$0.id]?.needsHelp == true }.count
        let preview = cards.prefix(3).map(\.face).joined(separator: "  ·  ")
        return VStack(alignment: .leading, spacing: 14) {
            Kicker("Today’s review", Dye.apricot)
            Text(missed == 0 ? "Time to read these again" : "Revisit the tricky ones")
                .font(.system(.title2, design: .serif).bold())
            Text(preview).font(.system(size: 31, weight: .medium))
                .lineLimit(2).minimumScaleFactor(0.65)
                .accessibilityLabel("Review includes \(preview)")
            if missed > 0 {
                Text(missed == 1 ? "The card you missed comes first." : "The \(missed) cards you missed come first.")
                    .font(.subheadline)
            }
            Button {
                journal.session = StudyRoute(title: "Quick review", cards: cards)
            } label: {
                Label(cards.count == 1 ? "Review 1 card" : "Review \(cards.count) cards",
                      systemImage: "arrow.triangle.2.circlepath")
            }.buttonStyle(PageButton(fill: Dye.apricot, text: Dye.ink))
            if let day = journal.book.nextDay {
                Button {
                    journal.open(day, unlocked: store.rights.unlocked)
                } label: {
                    Text(day.isLocked(store.rights.unlocked) ? "Next, with Pro: day \(day.id) · \(day.title)"
                         : "Or start day \(day.id) · \(day.title)")
                        .font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                }.buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .padding(20).background(Dye.ink, in: RoundedRectangle(cornerRadius: 23))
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

    private var reminderMenu: some View {
        Menu {
            ForEach(DailyReminder.choices, id: \.self) { minutes in
                Button(DailyReminder.label(minutes)) { remind(at: minutes) }
            }
            if reminder >= 0 {
                Button("No reminder") {
                    reminder = -1
                    DailyReminder.set(nil)
                }
            }
        } label: {
            Label(reminder >= 0 ? "Daily reminder · \(DailyReminder.label(reminder))" : "Set a daily reminder",
                  systemImage: reminder >= 0 ? "bell.fill" : "bell")
                .font(.footnote.bold()).frame(minHeight: 44)
        }
        .alert("Notifications are off", isPresented: $reminderDenied) { Button("OK") {} } message: {
            Text("Allow notifications for AybRead in the Settings app, then set the reminder again.")
        }
    }

    private func remind(at minutes: Int) {
        Task { @MainActor in
            guard await DailyReminder.allowed() else { reminderDenied = true; return }
            reminder = minutes
            DailyReminder.set(minutes)
        }
    }

    private var dailyGoal: some View {
        let count = journal.book.today(now)
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label(count < 10 ? "Today’s practice" : "Daily goal reached",
                      systemImage: count < 10 ? "circle.dotted" : "checkmark.circle.fill")
                    .font(.subheadline.bold())
                Spacer()
                Text(count <= 10 ? "\(count) / 10" : "\(count) cards")
                    .font(.subheadline.bold()).monospacedDigit()
            }
            HStack(spacing: 4) {
                ForEach(0..<10, id: \.self) { number in
                    Capsule().fill(number < count ? Dye.leaf : Dye.ink.opacity(0.1)).frame(height: 6)
                }
            }.accessibilityHidden(true)
            Text("Each different card you try counts once a day.")
                .font(.footnote).foregroundStyle(Dye.ink.opacity(0.74))
            if !journal.book.completed.isEmpty { reminderMenu }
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
                journal.open(day, unlocked: store.rights.unlocked)
            } label: {
                HStack {
                    Text(day.id == 1 ? "Learn the three letters" :
                            (day.isLocked(store.rights.unlocked) ? "See lessons 15 to 30" : "Start day \(day.id)"))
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
        let paused = journal.book.bookmark(for: day) != nil
        let locked = day.isLocked(store.rights.unlocked)
        let preview = day.forms.isEmpty
            ? day.words.prefix(2).map(\.face).joined(separator: "  ·  ")
            : day.forms.joined(separator: "  ")
        return Button {
            journal.open(day, unlocked: store.rights.unlocked)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark" : (paused ? "bookmark.fill" : day.symbol))
                    .frame(width: 40, height: 40)
                    .foregroundStyle(done ? Dye.leaf : Dye.berry)
                    .background((done ? Dye.leaf : Dye.berry).opacity(0.09), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(day.id). \(day.title)").font(.headline)
                    Text(paused ? "Resume · \(preview)" : preview)
                        .font(.subheadline).lineLimit(2).foregroundStyle(paused ? Dye.berry : Dye.ink.opacity(0.74))
                }
                Spacer()
                if locked { Kicker("Pro") }
                Image(systemName: locked ? "lock.fill" : (here ? "play.fill" : "chevron.right"))
                    .font(.caption.bold()).foregroundStyle(here ? Dye.berry : Dye.ink.opacity(0.5))
            }
            .padding(13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(locked ? "Shows what Pro includes" : done ? "Replay completed lesson" : (paused ? "Resume lesson" : "Open lesson"))
    }
}
