import SwiftUI
import AVFoundation
import UIKit

enum PracticeVoice {
    /// Do not ask iOS to find a "similar" voice in another language.
    static func accepts(_ tag: String, for accent: ReadingAccent) -> Bool {
        let key = tag.replacingOccurrences(of: "_", with: "-").lowercased()
        let parts = key.components(separatedBy: "-")
        guard let code = parts.first, !parts.contains("") else { return false }
        switch accent {
        case .eastern:
            // The older hy-arevmda tag denotes Western Armenian.
            return (code == "hy" || code == "hye") && !parts.contains("arevmda")
        case .western: return code == "hyw"
        }
    }

    static func matching(_ accent: ReadingAccent) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices().first {
            accepts($0.language, for: accent)
        }
    }
}

struct VoiceButton: View {
    let card: ReadingCard
    let accent: ReadingAccent
    @EnvironmentObject private var journal: Journal
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Practice", systemImage: "waveform")
                .font(.footnote.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: 104, minHeight: 44)
                .foregroundStyle(Dye.berry)
                .background(Dye.berry.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Practice \(card.face) with the \(accent.rawValue) guide")
        .sheet(isPresented: $showing) {
            VoicePracticeSheet(card: card, accent: accent, gloss: journal.book.language)
        }
    }
}

@MainActor
private final class PracticePlayer: ObservableObject {
    enum Mode { case idle, requesting, recording, playing, speaking }
    static let limit: TimeInterval = 8

    @Published private(set) var mode: Mode = .idle
    @Published private(set) var seconds: TimeInterval = 0
    @Published private(set) var take: Data?
    @Published private(set) var message: String?
    private let session = AVAudioSession.sharedInstance()
    private var activated = false
    private var file: URL?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var synth: AVSpeechSynthesizer?
    private var task: Task<Void, Never>?
    private var token = UUID()

    private func activate(record: Bool) throws {
        if record {
            try session.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
        } else {
            try session.setCategory(.playback, mode: .spokenAudio)
        }
        try session.setActive(true)
        activated = true
    }

    // Only the explicit Record button calls this. Cancelled requests cannot start a new take.
    func requestRecording() {
        guard mode == .idle, UIApplication.shared.applicationState == .active else { return }
        if file != nil {
            stop()
            guard file == nil else { return }
        }
        message = nil
        mode = .requesting
        let stamp = UUID()
        token = stamp
        task = Task { @MainActor [weak self] in
            let allowed = await AVAudioApplication.requestRecordPermission()
            guard !Task.isCancelled, let self, self.token == stamp else { return }
            guard allowed else {
                self.stop()
                self.message = "Microphone access is off. You can enable it for AybRead in Settings."
                return
            }
            guard UIApplication.shared.applicationState == .active else {
                self.stop()
                self.message = "Return to AybRead and tap Record again."
                return
            }
            self.beginRecording()
        }
    }

    private func beginRecording() {
        do {
            try activate(record: true)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("AybRead-practice-\(UUID().uuidString).wav")
            file = url
            let input = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 22_050.0,
                AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsFloatKey: false
            ])
            recorder = input
            guard input.prepareToRecord(), input.record(forDuration: Self.limit) else {
                stop()
                message = "Couldn’t start the microphone. Try again."
                return
            }
            seconds = 0
            mode = .recording
            monitor()
        } catch {
            stop()
            message = "Couldn’t record. Check your microphone and available space."
        }
    }

    func replay() {
        guard mode == .idle, let take else { return }
        message = nil
        do {
            try activate(record: false)
            let output = try AVAudioPlayer(data: take)
            player = output
            guard output.play() else {
                stop()
                message = "Couldn’t play your recording."
                return
            }
            mode = .playing
            monitor()
        } catch {
            stop()
            message = "Couldn’t play your recording."
        }
    }

    func speak(_ text: String, accent: ReadingAccent) {
        guard mode == .idle else { return }
        guard let voice = PracticeVoice.matching(accent) else {
            message = "No matching voice is available."
            return
        }
        message = nil
        do {
            try activate(record: false)
            let speech = AVSpeechSynthesizer()
            let request = AVSpeechUtterance(string: text.lowercased())
            request.voice = voice
            request.rate = AVSpeechUtteranceDefaultSpeechRate * 0.8
            synth = speech
            mode = .speaking
            speech.speak(request)
            monitor()
        } catch {
            stop()
            message = "Couldn’t play the device voice."
        }
    }

    private func monitor() {
        let stamp = token
        task = Task { @MainActor [weak self] in
            var ticks = 0
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard let self, self.token == stamp else { return }
                ticks += 1
                switch self.mode {
                case .recording:
                    if let input = self.recorder, input.isRecording, ticks < 85 {
                        self.seconds = min(Self.limit, input.currentTime)
                    } else {
                        self.stop(keepTake: true)
                        return
                    }
                case .playing:
                    if self.player?.isPlaying != true || ticks > 100 { self.stop(); return }
                case .speaking:
                    if (ticks > 5 && self.synth?.isSpeaking != true) || ticks > 300 { self.stop(); return }
                default: return
                }
            }
        }
    }

    func stop(keepTake: Bool = false) {
        token = UUID()
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
        synth?.stopSpeaking(at: .immediate)
        synth = nil
        recorder?.stop()
        recorder = nil
        if let url = file {
            if keepTake, mode == .recording {
                if let audio = try? Data(contentsOf: url), audio.count > 4_500 {
                    take = audio
                } else {
                    message = "That take was too short. Try again."
                }
            }
            do {
                if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.removeItem(at: url)
                }
                file = nil
            } catch {
                message = "The temporary file could not be removed. Close practice to retry."
            }
        }
        if activated {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            activated = false
        }
        mode = .idle
        seconds = 0
    }

    func clear() {
        message = nil
        stop()
        take = nil
    }
}

@MainActor
private struct VoicePracticeSheet: View {
    let card: ReadingCard
    let accent: ReadingAccent
    let gloss: GlossLanguage
    @StateObject private var sound = PracticePlayer()
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var available = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 10) {
                        Text(card.face)
                            .font(.system(size: 43, weight: .medium))
                            .lineLimit(2).minimumScaleFactor(0.54)
                        Text(card.sound(accent)).font(.title2.bold()).foregroundStyle(Dye.berry)
                        if !card.isLetter {
                            Text(card.response(gloss)).font(.headline)
                            if gloss != .english {
                                Text(card.response(.english)).font(.subheadline)
                            }
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(20).frame(maxWidth: .infinity)
                    .background(Dye.cream, in: RoundedRectangle(cornerRadius: 22))
                    VStack(alignment: .leading, spacing: 9) {
                        Text("\(accent.rawValue) reading guide").font(.headline)
                        if available {
                            Button {
                                if sound.mode == .speaking { sound.stop() }
                                else { sound.speak(card.face, accent: accent) }
                            } label: {
                                Label(sound.mode == .speaking ? "Stop voice" : "Hear device voice",
                                      systemImage: sound.mode == .speaking ? "stop.fill" : "speaker.wave.2")
                            }
                            .buttonStyle(PageButton(fill: Dye.leaf))
                            .disabled(sound.mode != .idle && sound.mode != .speaking)
                        }
                        Text(voiceNote).font(.footnote)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Read it aloud").font(.headline)
                        Text("Record up to 8 seconds. Listen back and compare your take with the written guide. No scoring or uploading.")
                            .font(.subheadline)
                        if sound.mode == .recording {
                            ProgressView(value: sound.seconds, total: PracticePlayer.limit)
                                .tint(Dye.berry)
                            Text("\(sound.seconds, specifier: "%.1f") / 8 s").monospacedDigit()
                        }
                        Button {
                            switch sound.mode {
                            case .recording: sound.stop(keepTake: true)
                            case .requesting: sound.stop()
                            case .idle: sound.requestRecording()
                            default: break
                            }
                        } label: {
                            Label(recordTitle, systemImage: sound.mode == .recording ? "stop.fill" : "mic.fill")
                        }
                        .buttonStyle(PageButton())
                        .disabled(sound.mode == .playing || sound.mode == .speaking)
                        if sound.take != nil {
                            HStack {
                                Button {
                                    if sound.mode == .playing { sound.stop() } else { sound.replay() }
                                } label: {
                                    Label(sound.mode == .playing ? "Stop" : "Replay", systemImage: sound.mode == .playing ? "stop.fill" : "play.fill")
                                }.buttonStyle(PageButton(fill: Dye.ink))
                                Button { sound.clear() } label: {
                                    Label("Delete", systemImage: "trash")
                                }.buttonStyle(PageButton(fill: Dye.cream, text: Dye.berry))
                            }.disabled(sound.mode != .idle && sound.mode != .playing)
                        }
                        if let message = sound.message {
                            Text(message).font(.footnote.bold()).foregroundStyle(Dye.berry)
                        }
                        Text("The take is temporary. Closing practice or leaving the app clears it.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .foregroundStyle(Dye.ink)
                .padding(20)
                .frame(maxWidth: 600)
            }
            .background(Dye.paper.ignoresSafeArea())
            .navigationTitle("Pronunciation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { sound.clear(); dismiss() }
                }
            }
        }
        .onAppear { available = PracticeVoice.matching(accent) != nil }
        .onDisappear { sound.clear() }
        .onChange(of: phase) { _, current in
            if current == .background { sound.clear() }
            if current == .active { available = PracticeVoice.matching(accent) != nil }
        }
    }

    private var recordTitle: String {
        switch sound.mode {
        case .requesting: return "Cancel request"
        case .recording: return "Stop recording"
        default: return sound.take == nil ? "Record" : "Record again"
        }
    }

    private var voiceNote: String {
        if available {
            return accent == .western
                ? "The Western Armenian device voice is synthetic. The written guide is approximate."
                : "This is a general Armenian device voice. Its pronunciation can differ from the Eastern guide."
        }
        return accent == .western
            ? "No Western Armenian voice was found on this device. Use the written guide and record your own reading."
            : "No Armenian voice was found on this device. Use the written guide and record your own reading."
    }
}
