//  HearMeOut — gaze personalization
//

import SwiftUI

/// Full-screen "Tune to my eyes" flow. Present it over a screen whose
/// `GazeSession` is already running.
struct PersonalizationView<ViewModel: PersonalizationViewModelProtocol>: View {
    @StateObject var viewModel: ViewModel
    var onFinish: () -> Void

    var body: some View {
        ZStack {
            Color(hex: "#101B3A").ignoresSafeArea()

            switch viewModel.state.phase {
            case .intro:
                card(
                    icon: "eye",
                    title: "Tune to your eyes",
                    message: "Follow the dot, then look where each arrow points. Hold each one until it buzzes.\n\nAbout 25 seconds, all on this device.",
                    buttonTitle: "Start"
                ) {
                    viewModel.send(.start)
                }

            case let .collecting(index, isRecording):
                collectingView(step: viewModel.steps[index], stepIndex: index, isRecording: isRecording)

            case .training:
                VStack(spacing: 16) {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                    Text("Training your personal gaze model…")
                        .font(.headline)
                        .foregroundStyle(.white)
                }

            case let .finished(accuracy):
                card(
                    icon: "checkmark.circle.fill",
                    title: "All set",
                    message: "Your personal model is ready. It got \(accuracy.formatted(.percent.precision(.fractionLength(0)))) of the test images right.",
                    buttonTitle: "Done",
                    action: onFinish
                )

            case let .failed(message):
                card(icon: "exclamationmark.triangle.fill", title: "Let's try again", message: message, buttonTitle: "Retry") {
                    viewModel.send(.start)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button("Close", systemImage: "xmark") {
                viewModel.send(.cancel)
                onFinish()
            }
            .labelStyle(.iconOnly)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .glassEffect(.clear, in: .circle)
            .padding()
        }
        .sensoryFeedback(.success, trigger: viewModel.state.stepChangeCount)
        .onDisappear { viewModel.send(.cancel) }
    }

    @ViewBuilder
    private func collectingView(step: PersonalizationStep, stepIndex: Int, isRecording: Bool) -> some View {
        GeometryReader { proxy in
            ZStack {
                if let dot = step.dot {
                    Circle()
                        .fill(isRecording ? Color.green : Color.white)
                        .frame(width: 28, height: 28)
                        .scaleEffect(isRecording ? 0.7 : 1)
                        .position(x: dot.x * proxy.size.width, y: dot.y * proxy.size.height)
                        .animation(.spring(duration: 0.4), value: dot)
                        .animation(.easeInOut(duration: 0.3), value: isRecording)
                } else {
                    Image(systemName: arrowName(for: step.zone))
                        .font(.system(size: 96, weight: .bold))
                        .foregroundStyle(isRecording ? .green : .white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: arrowAlignment(for: step.zone))
                        .padding(32)
                }

                instructions(step: step, stepIndex: stepIndex, isRecording: isRecording)
                    .frame(maxHeight: .infinity, alignment: step.dot == nil ? .center : .bottom)
                    .padding(.bottom, 80)
                    .padding(.horizontal, 24)
            }
        }
        .ignoresSafeArea()
    }

    /// Step counter, the one-line instruction, and whether to move or hold.
    private func instructions(step: PersonalizationStep, stepIndex: Int, isRecording: Bool) -> some View {
        VStack(spacing: 6) {
            Text("Step \(stepIndex + 1) of \(viewModel.steps.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))

            Text(step.instruction)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)

            Label(isRecording ? "Hold still" : "Get ready", systemImage: isRecording ? "record.circle" : "hourglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(isRecording ? .green : .white.opacity(0.7))
                .contentTransition(.symbolEffect(.replace))
        }
        .padding(20)
        .glassEffect(.clear, in: .rect(cornerRadius: 20))
        .animation(.easeInOut(duration: 0.2), value: isRecording)
    }

    private func card(icon: String, title: String, message: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.white)
            Text(title)
                .font(.title2.bold())
            Text(message)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.8))
            Button(action: action) {
                Text(buttonTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .glassEffect(.clear.tint(.purple.opacity(0.5)).interactive(), in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(28)
        .glassEffect(.clear, in: .rect(cornerRadius: 28))
        .padding(24)
        .frame(maxWidth: 480)
    }

    private func arrowName(for zone: GazeZone) -> String {
        switch zone {
        case .left: "arrow.left"
        case .right: "arrow.right"
        case .up: "arrow.up"
        case .down: "arrow.down"
        case .center: "circle"
        }
    }

    private func arrowAlignment(for zone: GazeZone) -> Alignment {
        switch zone {
        case .left: .leading
        case .right: .trailing
        case .up: .top
        case .down: .bottom
        case .center: .center
        }
    }
}
