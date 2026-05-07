// ControlPanelView.swift
// IntervalTimer
//
// 控制面板：开始/停止计时主按钮 + 立即静音按钮

import SwiftUI

// MARK: - ControlPanelView

struct ControlPanelView: View {

    @EnvironmentObject var viewModel: TimerViewModel

    /// 按钮按下动画状态
    @State private var startButtonScale: CGFloat = 1.0
    @State private var silenceButtonScale: CGFloat = 1.0

    var body: some View {
        VStack(spacing: 12) {
            // MARK: 主操作按钮（开始 / 停止）
            MainActionButton(
                isRunning: viewModel.isRunning,
                isEnabled: viewModel.canStart || viewModel.isRunning,
                scale: $startButtonScale,
                action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        startButtonScale = 0.94
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            startButtonScale = 1.0
                        }
                        if viewModel.isRunning {
                            viewModel.stopTimer()
                        } else {
                            viewModel.startTimer()
                        }
                    }
                }
            )

            // MARK: 立即静音按钮
            SilenceButton(
                isPlaying: viewModel.isPlaying,
                scale: $silenceButtonScale,
                action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        silenceButtonScale = 0.94
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            silenceButtonScale = 1.0
                        }
                        viewModel.silenceNow()
                    }
                }
            )

            // MARK: 状态提示文字
            StatusLabel(
                isRunning: viewModel.isRunning,
                isPlaying: viewModel.isPlaying,
                nextTriggerDescription: viewModel.nextTriggerDescription,
                intervalDescription: viewModel.intervalDescription
            )
        }
    }
}

// MARK: - 主操作按钮

private struct MainActionButton: View {

    let isRunning: Bool
    let isEnabled: Bool
    @Binding var scale: CGFloat
    let action: () -> Void

    var buttonColor: Color {
        if !isEnabled { return .secondary }
        return isRunning ? .red : .green
    }

    var buttonIcon: String {
        isRunning ? "stop.circle.fill" : "play.circle.fill"
    }

    var buttonTitle: String {
        isRunning ? "停止计时" : "开始计时"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: buttonIcon)
                    .font(.system(size: 22, weight: .semibold))
                Text(buttonTitle)
                    .font(.system(size: 18, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(buttonColor)
                    .shadow(
                        color: buttonColor.opacity(0.4),
                        radius: isRunning ? 6 : 8,
                        x: 0, y: 4
                    )
            )
        }
        .scaleEffect(scale)
        .disabled(!isEnabled)
        .animation(.easeInOut(duration: 0.2), value: isRunning)
    }
}

// MARK: - 立即静音按钮

private struct SilenceButton: View {

    let isPlaying: Bool
    @Binding var scale: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isPlaying ? "speaker.slash.fill" : "speaker.slash")
                    .font(.system(size: 20, weight: .semibold))
                    .symbolEffect(.bounce, value: isPlaying)
                Text("立即静音")
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundColor(isPlaying ? .white : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        isPlaying
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [.orange, .red.opacity(0.85)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                              )
                            : AnyShapeStyle(Color(.systemGray5))
                    )
                    .shadow(
                        color: isPlaying ? Color.orange.opacity(0.4) : Color.clear,
                        radius: 8, x: 0, y: 4
                    )
            )
        }
        .scaleEffect(scale)
        .disabled(!isPlaying)
        .animation(.easeInOut(duration: 0.25), value: isPlaying)
    }
}

// MARK: - 状态提示文字

private struct StatusLabel: View {

    let isRunning: Bool
    let isPlaying: Bool
    let nextTriggerDescription: String
    let intervalDescription: String

    var body: some View {
        HStack(spacing: 6) {
            // 状态指示点
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)
                .scaleEffect(isPlaying ? 1.3 : 1.0)
                .animation(
                    isPlaying
                        ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true)
                        : .default,
                    value: isPlaying
                )

            Text(statusText)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }

    var statusColor: Color {
        if isPlaying { return .orange }
        if isRunning { return .green }
        return .secondary.opacity(0.5)
    }

    var statusText: String {
        if isPlaying {
            return "🔊 正在播放提醒音..."
        }
        if isRunning {
            return nextTriggerDescription.isEmpty ? intervalDescription : nextTriggerDescription
        }
        return "计时器未启动"
    }
}

// MARK: - Preview

#Preview {
    ControlPanelView()
        .environmentObject(TimerViewModel())
        .padding()
        .background(Color(.systemGroupedBackground))
}
