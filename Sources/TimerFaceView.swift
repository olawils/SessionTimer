import AppKit
import SwiftUI

struct TimerFaceView: View {
    @ObservedObject var model: TimerModel
    var onControlsVisibilityChange: (Bool) -> Void = { _ in }

    @State private var controlsVisible = false
    @State private var overControls = false
    @State private var hideWork: DispatchWorkItem?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black

                clock
                    .font(.system(size: fontSize(for: geo.size), weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()

                if controlsVisible {
                    VStack {
                        HStack {
                            Text("Today \(TimerModel.format(model.todaySeconds))")
                            if model.isHeld { Text("· held while locked / asleep") }
                            Spacer()
                        }
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.35))
                        .padding(.top, 14)
                        .padding(.leading, 84)

                        Spacer()

                        ControlsView(model: model)
                            .onHover { overControls = $0 }
                            .padding(.bottom, max(22, geo.size.height * 0.06))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .transaction { $0.animation = nil }
        .onContinuousHover { phase in
            switch phase {
            case .active: mouseMoved()
            case .ended: setControls(false)
            }
        }
    }

    private var clock: Text {
        let parts = model.timeString.split(separator: ":").map(String.init)
        let colon = Text(":").foregroundStyle(.white.opacity(model.colonOn ? 1 : 0.18))
        return Text(parts[0]) + colon + Text(parts[1]) + colon + Text(parts[2])
    }

    private func fontSize(for size: CGSize) -> CGFloat {
        // 8 monospaced glyphs at ~0.6 em each.
        max(24, min(size.width * 0.86 / 4.85, size.height * 0.5))
    }

    private func mouseMoved() {
        setControls(true)
        hideWork?.cancel()
        let work = DispatchWorkItem {
            if overControls {
                mouseMoved()
            } else {
                setControls(false)
                if NSApp.isActive { NSCursor.setHiddenUntilMouseMoves(true) }
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }

    private func setControls(_ visible: Bool) {
        if !visible { hideWork?.cancel() }
        guard visible != controlsVisible else { return }
        controlsVisible = visible
        onControlsVisibilityChange(visible)
    }
}

private struct ControlsView: View {
    @ObservedObject var model: TimerModel

    var body: some View {
        VStack(spacing: 12) {
            if model.mode == .countdown {
                HStack(spacing: 14) {
                    ForEach([1, 2, 4, 6], id: \.self) { h in
                        FaintButton(title: "\(h)h",
                                    selected: model.countdownHours == h && model.countdownMinutes == 0) {
                            model.setCountdown(hours: h, minutes: 0)
                        }
                    }
                    Divider().frame(height: 12).overlay(Color.white.opacity(0.2))
                    Stepper(value: Binding(get: { model.countdownHours },
                                           set: { model.setCountdown(hours: $0, minutes: model.countdownMinutes) }),
                            in: 0...23) {
                        Text("\(model.countdownHours) h")
                    }
                    Stepper(value: Binding(get: { model.countdownMinutes },
                                           set: { model.setCountdown(hours: model.countdownHours, minutes: $0) }),
                            in: 0...55, step: 5) {
                        Text("\(model.countdownMinutes) m")
                    }
                }
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.4))
                .controlSize(.small)
            }

            HStack(spacing: 22) {
                FaintButton(title: model.isRunning ? "Pause" : "Start") { model.toggleRun() }
                FaintButton(title: "Reset") { model.reset() }
                Divider().frame(height: 12).overlay(Color.white.opacity(0.2))
                FaintButton(title: "Count up", selected: model.mode == .countUp) { model.setMode(.countUp) }
                FaintButton(title: "Countdown", selected: model.mode == .countdown) { model.setMode(.countdown) }
            }
        }
    }
}

private struct FaintButton: View {
    let title: String
    var selected = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(hovering ? 0.85 : (selected ? 0.6 : 0.35)))
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
    }
}
