//  HearMeOut — Reading Mode
//

import SwiftUI

/// Read a passage aloud. Speech recognition follows along word by word while
/// the Core ML gaze pipeline checks that your eyes stay on the text.
struct ReadingModeView: View {
    @State private var passage = ReadingPassage.all[0]
    @State private var tracker = ReadingTracker(passage: ReadingPassage.all[0])
    @State private var recognizer = SpeechRecognizer()
    @State private var gaze = GazeSession()
    @State private var isRecording = false
    @State private var isPersonalizing = false

    @Environment(\.dismiss) private var dismiss

    private var gazePresentation: GazeStatusPresentation {
        GazeStatusPresentation(status: gaze.status, onScreenMessage: "Eyes on the text")
    }

    var body: some View {
        ZStack {
            background

            VStack(spacing: 20) {
                header
                passageCard
                statistics
                recordButton
            }
            .padding(24)
            .frame(maxWidth: 640)
        }
        .navigationBarBackButtonHidden()
        .task { await gaze.start() }
        .onAppear {
            recognizer.onTranscriptChange = { transcript in
                tracker.update(transcript: transcript)
            }
        }
        .onDisappear {
            recognizer.onTranscriptChange = nil
            recognizer.stopTranscribing()
            gaze.stop()
        }
        .onChange(of: tracker.isFinished) { _, finished in
            if finished, isRecording { toggleRecording() }
        }
        .onChange(of: gaze.status) { _, status in
            if status == .needsPersonalization { isPersonalizing = true }
        }
        .fullScreenCover(isPresented: $isPersonalizing) {
            PersonalizationView(session: gaze) {
                isPersonalizing = false
                gaze.resetStatistics()
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 12) {
            circleButton("chevron.left", label: "Back") { dismiss() }

            Menu {
                Picker("Passage", selection: $passage) {
                    ForEach(ReadingPassage.all) { passage in
                        Text(passage.title).tag(passage)
                    }
                }
            } label: {
                Label(passage.title, systemImage: "book.closed.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .disabled(isRecording)
            .onChange(of: passage) { _, newPassage in
                tracker = ReadingTracker(passage: newPassage)
                recognizer.resetTranscript()
            }

            Spacer()

            // A small live preview so the user can see they're in frame.
            CameraPreview(session: gaze.camera.session)
                .frame(width: 56, height: 56)
                .clipShape(.circle)
                .overlay(Circle().strokeBorder(gazePresentation.color, lineWidth: 3))
                .accessibilityHidden(true)

            circleButton("eye", label: "Tune to my eyes") { isPersonalizing = true }
        }
    }

    private var passageCard: some View {
        ScrollView {
            passageText
                .font(.title2)
                .lineSpacing(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
        }
        .glassEffect(.clear, in: .rect(cornerRadius: 28))
        .overlay(alignment: .bottom) {
            GazeStatusBadge(presentation: gazePresentation)
                .padding(.bottom, 12)
                .opacity(isRecording ? 1 : 0.85)
        }
        .overlay {
            // Dim the page when the reader looks away mid-reading.
            if isRecording, case let .tracking(zone, _) = gaze.status, !zone.isOnScreen {
                RoundedRectangle(cornerRadius: 28)
                    .strokeBorder(.red.opacity(0.8), lineWidth: 4)
            }
        }
    }

    /// The passage colored by reading progress.
    private var passageText: Text {
        tracker.words.indices.reduce(Text("")) { text, index in
            let word = Text(tracker.words[index] + " ")
            let styled: Text
            switch tracker.states[index] {
            case .read:
                styled = word.foregroundStyle(.white)
            case .skipped:
                styled = word.foregroundStyle(.orange).underline()
            case .upcoming where index == tracker.currentIndex && isRecording:
                styled = word.foregroundStyle(.yellow).bold()
            case .upcoming:
                styled = word.foregroundStyle(.white.opacity(0.5))
            }
            return Text("\(text)\(styled)")
        }
    }

    private var statistics: some View {
        HStack(spacing: 12) {
            statTile(title: "Words read", value: "\(tracker.readCount)/\(tracker.words.count)")
            statTile(title: "Accuracy", value: tracker.accuracy.formatted(.percent.precision(.fractionLength(0))))
            statTile(title: "Eyes on text", value: gaze.trackedSeconds > 1
                ? gaze.eyesOnScreenRatio.formatted(.percent.precision(.fractionLength(0)))
                : "—")
        }
    }

    private var recordButton: some View {
        Button(action: toggleRecording) {
            Label(
                isRecording ? "Stop reading" : (tracker.isFinished ? "Read again" : "Start reading"),
                systemImage: isRecording ? "stop.circle.fill" : "mic.fill"
            )
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .glassEffect(.clear.tint((isRecording ? Color.red : .yellow).opacity(0.45)).interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func toggleRecording() {
        if isRecording {
            recognizer.stopTranscribing()
            isRecording = false
        } else {
            if tracker.isFinished || tracker.readCount > 0 {
                tracker.reset()
            }
            recognizer.resetTranscript()
            gaze.resetStatistics()
            recognizer.startTranscribing()
            isRecording = true
        }
    }

    // MARK: - Helpers

    private func statTile(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.bold().monospacedDigit())
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassEffect(.clear, in: .rect(cornerRadius: 18))
    }

    private func circleButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(label, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .glassEffect(.clear, in: .circle)
    }

    private var background: some View {
        LinearGradient(
            colors: [Color(hex: "#101B3A"), Color(hex: "#322B69"), Color(hex: "#135B75")],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
