//  HearMeOut — Interview Mode
//

import SwiftUI

/// Practice eye contact against an audience that gets harder as you go. The
/// camera runs for the gaze pipeline but is never shown: the user looks at
/// faces that react to them instead of at themselves.
struct InterviewModeView<ViewModel: InterviewViewModelProtocol>: View {
    @StateObject var viewModel: ViewModel

    @Environment(\.dismiss) private var dismiss

    private var state: InterviewState { viewModel.state }

    private var presentation: GazeStatusPresentation {
        GazeStatusPresentation(state: state.gaze, onScreenMessage: "Holding eye contact")
    }

    var body: some View {
        ZStack {
            background

            switch state.phase {
            case .setup:
                setup
            case .answering:
                answering
            case .summary:
                summary
            }
        }
        .navigationBarBackButtonHidden()
        .onAppear { viewModel.send(.appear) }
        .onDisappear { viewModel.send(.disappear) }
        .fullScreenCover(isPresented: .init(
            get: { state.isPersonalizing },
            set: { if !$0 { viewModel.send(.personalizationFinished) } }
        )) {
            PersonalizationView(viewModel: viewModel.makePersonalizationViewModel()) {
                viewModel.send(.personalizationFinished)
            }
        }
    }

    // MARK: - Setup

    private var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    circleButton("chevron.left", label: "Back") { dismiss() }
                    Spacer()
                    circleButton("eye", label: "Tune to my eyes") { viewModel.send(.personalizeTapped) }
                }

                Text("Who's listening?")
                    .font(.title2.bold())
                    .foregroundStyle(.white)

                ForEach(ExposureLevel.allCases) { level in
                    levelRow(level)
                }

                promptCard

                NervousnessRatingView(
                    title: "How nervous do you feel right now?",
                    rating: state.nervousnessBefore,
                    onSelect: { viewModel.send(.rateBefore($0)) }
                )

                Button { viewModel.send(.start) } label: {
                    Label("Start — one minute", systemImage: "mic.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .glassEffect(
                            .clear.tint(.green.opacity(state.canStart ? 0.45 : 0.15)).interactive(),
                            in: .capsule
                        )
                }
                .buttonStyle(.plain)
                .disabled(!state.canStart)

                if !state.canStart {
                    Text("Rate how you feel first — it's how you'll see this getting easier.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    private func levelRow(_ level: ExposureLevel) -> some View {
        let isUnlocked = state.isUnlocked(level)
        let isSelected = state.level == level

        return Button { viewModel.send(.selectLevel(level)) } label: {
            HStack(spacing: 14) {
                Image(systemName: isUnlocked ? (isSelected ? "checkmark.circle.fill" : "circle") : "lock.fill")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(level.title)
                        .font(.headline)
                    Text(isUnlocked ? level.subtitle : "Finish the level before this one to open it.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white.opacity(isUnlocked ? 1 : 0.45))
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(
                .clear.tint(.green.opacity(isSelected ? 0.35 : 0.06)).interactive(),
                in: .rect(cornerRadius: 20)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isUnlocked)
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("YOUR PROMPT")
                    .font(.caption.weight(.bold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button("Another", systemImage: "shuffle") { viewModel.send(.shuffleScenario) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
            }
            Text(state.scenario.prompt)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            Text(state.scenario.hint)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.clear, in: .rect(cornerRadius: 22))
    }

    // MARK: - Answering

    private var answering: some View {
        VStack(spacing: 20) {
            HStack {
                Text(state.scenario.prompt)
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer(minLength: 12)
                Text(timeText)
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect(.clear, in: .capsule)
            }

            Spacer(minLength: 0)

            AudienceView(level: state.level, tint: presentation.color)

            GazeStatusBadge(presentation: presentation)

            Spacer(minLength: 0)

            Button { viewModel.send(.finish) } label: {
                Label("Finish", systemImage: "stop.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .glassEffect(.clear.tint(.red.opacity(0.45)).interactive(), in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: 640)
    }

    private var timeText: String {
        let seconds = Int(state.remainingSeconds.rounded())
        return String(format: "0:%02d", seconds)
    }

    // MARK: - Summary

    @ViewBuilder
    private var summary: some View {
        if let summary = state.summary {
            VStack(spacing: 0) {
                if let unlocked = state.justUnlocked {
                    Label("You opened \(unlocked.title)", systemImage: "lock.open")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.clear.tint(.green.opacity(0.45)), in: .capsule)
                        .padding(.top, 12)
                }

                SessionSummaryView(
                    summary: summary,
                    trends: state.trends,
                    streak: state.streak,
                    onRateAfter: { viewModel.send(.rateAfter($0)) },
                    onDone: { viewModel.send(.done) }
                )
            }
        }
    }

    // MARK: - Helpers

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
    InterviewModeView(viewModel: InterviewViewModel())
}
