import SwiftUI

struct ReadingPractice: View {
    @EnvironmentObject var journal: Journal
    @State private var selection = 0
    @State private var information = false
    @State private var workshopPresented = false

    private static let contrasts = ReaderBook.words.filter { $0.eastern != $0.western }
    private static let builders = ReaderBook.words.filter {
        !$0.face.contains(where: { $0.isWhitespace }) && (2...9).contains($0.tiles.count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                ReaderHeader(title: "Practice")
                GuideSwitch()
                workshopEntry
                if Self.contrasts.indices.contains(selection) {
                    compare(Self.contrasts[selection])
                    Button {
                        journal.session = StudyRoute(sounds: journal.book.accent)
                    } label: {
                        Label("Match \(journal.book.accent.rawValue) sounds", systemImage: "text.bubble")
                    }.buttonStyle(PageButton())
                    Text("Match the word to a written hint. Tap Practice under either hint above to record your reading. Voice playback depends on the voices installed on your device.")
                        .font(.footnote).foregroundStyle(Dye.ink.opacity(0.72))
                }
                if !Self.builders.isEmpty { spelling }
                Button { information = true } label: {
                    Label("Pronunciation key and sources", systemImage: "questionmark.circle")
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: 650)
            .foregroundStyle(Dye.ink)
        }
        .frame(maxWidth: .infinity)
        .background(Dye.paper.ignoresSafeArea())
        .sheet(isPresented: $information) { ReadingNotes() }
        .sheet(isPresented: $workshopPresented, onDismiss: { journal.practiceDismissed() }) {
            ProGate(pitch: ProCatalog.workshop) { ReadingWorkshop() }
        }
    }

    private var workshopEntry: some View {
        let retryCount = journal.book.workshop.deck(.missed, completed: journal.book.completed).count
        return Button { workshopPresented = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "book.pages").font(.title2).foregroundStyle(Dye.leaf)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Reading workshop").font(.headline)
                    Text(retryCount == 0 ? "Fill the gaps in five short texts." :
                            "\(retryCount) to retry in your workshop")
                        .font(.footnote).foregroundStyle(Dye.ink.opacity(0.8))
                }
                Spacer(minLength: 0)
                Kicker("Pro")
                Image(systemName: "chevron.right").imageScale(.small)
            }
            .padding(15)
            .background(Dye.cream, in: RoundedRectangle(cornerRadius: 17))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func compare(_ card: ReadingCard) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Kicker("One word, two readings", Dye.apricot)
                Spacer()
                Text("\(selection + 1) / \(Self.contrasts.count)")
                    .font(.caption.monospacedDigit())
            }.foregroundStyle(.white)
            VStack(spacing: 5) {
                Text(card.face).font(.system(size: 43, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.45)
                Text(card.response(journal.book.language)).font(.headline).foregroundStyle(Dye.apricot)
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
            SoundColumns(card: card).id(card.id)
            HStack {
                Button {
                    selection = (selection + Self.contrasts.count - 1) % Self.contrasts.count
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .frame(minHeight: 44)
                }
                Spacer()
                Button {
                    selection = (selection + 1) % Self.contrasts.count
                } label: {
                    HStack(spacing: 7) {
                        Text("Next word")
                        Image(systemName: "chevron.right")
                    }.frame(minHeight: 44)
                }
            }
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 15).padding(.top, 18).padding(.bottom, 8)
        .background(Dye.ink, in: RoundedRectangle(cornerRadius: 23))
    }

    private var spelling: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Build a word").font(.system(.title2, design: .serif).bold())
            Text("Use the meaning and the sound hint to put the tiles in order. The pair ու stays on one tile.")
                .font(.subheadline)
            HStack(spacing: 7) {
                ForEach(["տ", "ու", "ն"], id: \.self) { tile in
                    Text(tile).font(.system(size: 28, weight: .medium))
                        .frame(minWidth: 44, minHeight: 48)
                        .background(Dye.leaf.opacity(0.11), in: RoundedRectangle(cornerRadius: 11))
                        .foregroundStyle(Dye.leaf)
                }
                Spacer()
                if let house = Self.builders.first(where: { $0.face == "տուն" }) {
                    Text(house.response(journal.book.language))
                        .font(.subheadline.weight(.medium)).multilineTextAlignment(.trailing)
                }
            }
            Button {
                journal.session = StudyRoute(build: Self.builders)
            } label: {
                Label("Spell \(min(Self.builders.count, 8)) words", systemImage: "square.grid.3x3")
            }.buttonStyle(PageButton(fill: Dye.leaf))
        }
        .padding(17)
        .background(Dye.cream, in: RoundedRectangle(cornerRadius: 19))
    }
}

struct SoundColumns: View {
    @EnvironmentObject var journal: Journal
    @Environment(\.dynamicTypeSize) private var textSize
    let card: ReadingCard

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 9))
        layout {
            ForEach(ReadingAccent.allCases) { accent in
                VStack(alignment: .leading, spacing: 6) {
                    Text(accent.rawValue).font(.caption.bold())
                    Text(card.sound(accent))
                        .font(.title3.weight(.bold)).lineLimit(2).minimumScaleFactor(0.67)
                    if !card.isLetter {
                        VoiceButton(card: card, accent: accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Dye.ink)
                .padding(.horizontal, 10).padding(.vertical, 12)
                .background(journal.book.accent == accent ? Color(red: 1.0, green: 0.9, blue: 0.76) : Dye.cream,
                            in: RoundedRectangle(cornerRadius: 15))
            }
        }
    }
}
