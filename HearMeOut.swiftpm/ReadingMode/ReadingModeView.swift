//  HearMeOut — Reading Mode
//

import SwiftUI

/// Read a passage aloud: words light up as they're read, skipped words are
/// flagged. Microphone only — no camera.
struct ReadingModeView<ViewModel: ReadingViewModelProtocol>: View {
    @StateObject var viewModel: ViewModel

    @Environment(\.dismiss) private var dismiss

    private var state: ReadingState { viewModel.state }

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
        .onAppear { viewModel.send(.appear) }
        .onDisappear { viewModel.send(.disappear) }
        .fullScreenCover(isPresented: .init(
            get: { state.isShowingSummary },
            set: { if !$0 { viewModel.send(.dismissSummary) } }
        )) {
            if let summary = state.summary {
                SessionSummaryView(
                    summary: summary,
                    trends: state.trends,
                    streak: state.streak,
                    onRateAfter: { viewModel.send(.rateAfter($0)) },
                    onDone: { viewModel.send(.dismissSummary) }
                )
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 12) {
            circleButton("chevron.left", label: "Back") { dismiss() }

            Menu {
                ForEach(ReadingPassage.all) { passage in
                    Button(passage.title) { viewModel.send(.selectPassage(passage)) }
                }
            } label: {
                Label(state.passage.title, systemImage: "book.closed.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .disabled(state.isRecording)

            Spacer()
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
    }

    /// The passage colored by reading progress.
    private var passageText: Text {
        state.tracker.words.indices.reduce(Text("")) { text, index in
            let word = Text(state.tracker.words[index] + " ")
            let styled: Text
            switch state.tracker.states[index] {
            case .read:
                styled = word.foregroundStyle(.white)
            case .skipped:
                styled = word.foregroundStyle(.orange).underline()
            case .upcoming where index == state.tracker.currentIndex && state.isRecording:
                styled = word.foregroundStyle(.yellow).bold()
            case .upcoming:
                styled = word.foregroundStyle(.white.opacity(0.5))
            }
            return Text("\(text)\(styled)")
        }
    }

    /// Live figures while reading. Pace is here rather than only in the
    /// summary because it's the one thing a reader can correct mid-passage.
    private var statistics: some View {
        HStack(spacing: 12) {
            statTile(title: "Words read", value: "\(state.tracker.readCount)/\(state.tracker.words.count)")
            statTile(title: "Accuracy", value: state.tracker.accuracy.formatted(.percent.precision(.fractionLength(0))))
            paceTile
        }
    }

    private var paceTile: some View {
        let wpm = state.speech.wordsPerMinute
        let hasPace = state.speech.wordCount >= 5
        return VStack(spacing: 4) {
            Text(hasPace ? "\(Int(wpm.rounded()))" : "—")
                .font(.title3.bold().monospacedDigit())
            Text("Pace (wpm)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
            Text(hasPace ? paceNote : "target 120–150")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassEffect(
            .clear.tint(hasPace ? paceColor.opacity(0.35) : .clear.opacity(0)),
            in: .rect(cornerRadius: 18)
        )
    }

    private var paceNote: String {
        switch state.speech.paceVerdict {
        case .tooSlow: "a little slow"
        case .good: "good pace"
        case .tooFast: "slow down"
        }
    }

    private var paceColor: Color {
        state.speech.paceVerdict == .good ? .green : .orange
    }

    private var recordButton: some View {
        Button { viewModel.send(.toggleRecording) } label: {
            Label(
                state.isRecording ? "Stop reading" : (state.tracker.isFinished ? "Read again" : "Start reading"),
                systemImage: state.isRecording ? "stop.circle.fill" : "mic.fill"
            )
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .glassEffect(.clear.tint((state.isRecording ? Color.red : .yellow).opacity(0.45)).interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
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

#Preview {
    ReadingModeView(viewModel: ReadingViewModel())
}
