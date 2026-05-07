// ContentView.swift
// IntervalTimer
//
// 主页面：整合所有子视图
// 布局：标题栏 → 倒计时卡片 → 设置区域 → 声音选择 → 控制按钮

import SwiftUI

// MARK: - ContentView

struct ContentView: View {

    @EnvironmentObject var viewModel: TimerViewModel

    /// 声音选择页面是否展示
    @State private var showSoundPicker = false

    /// 通知权限弹窗
    @State private var showPermissionAlert = false

    var body: some View {
        NavigationStack {
            ZStack {
                // 背景渐变
                backgroundGradient
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {

                        // MARK: 1. 倒计时卡片
                        CountdownCard()

                        // MARK: 2. 间隔参数设置
                        TimerSettingView()
                            .padding(.horizontal, 16)

                        // MARK: 3. 声音选择行
                        SoundSelectionRow(showPicker: $showSoundPicker)
                            .padding(.horizontal, 16)

                        // MARK: 4. 通知权限警告（未授权时显示）
                        if !viewModel.hasNotificationPermission {
                            NotificationPermissionBanner(
                                onRequestPermission: {
                                    viewModel.requestNotificationPermission()
                                },
                                onOpenSettings: {
                                    openAppSettings()
                                }
                            )
                            .padding(.horizontal, 16)
                        }

                        // MARK: 5. 控制按钮面板
                        ControlPanelView()
                            .padding(.horizontal, 16)

                        // 底部留白
                        Spacer(minLength: 32)
                    }
                    .padding(.top, 8)
                }
            }
            .navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    AppTitleView(isRunning: viewModel.isRunning)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    StatusIndicator(isRunning: viewModel.isRunning, isPlaying: viewModel.isPlaying)
                }
            }
            .sheet(isPresented: $showSoundPicker) {
                SoundPickerView()
                    .environmentObject(viewModel)
            }
            .onAppear {
                // App 启动时检查通知权限
                if !viewModel.hasNotificationPermission && !viewModel.permissionDenied {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        viewModel.requestNotificationPermission()
                    }
                }
            }
        }
    }

    // MARK: - 背景渐变

    @ViewBuilder
    var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color(.systemBackground),
                Color(.systemGroupedBackground)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - 辅助方法

    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - App 标题视图

private struct AppTitleView: View {
    let isRunning: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "timer")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(isRunning ? .green : .primary)
            Text("间隔计时器")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.primary)
        }
    }
}

// MARK: - 状态指示器（导航栏右侧）

private struct StatusIndicator: View {
    let isRunning: Bool
    let isPlaying: Bool

    var indicatorColor: Color {
        if isPlaying { return .orange }
        if isRunning { return .green }
        return .secondary.opacity(0.3)
    }

    var statusText: String {
        if isPlaying { return "播放中" }
        if isRunning { return "运行中" }
        return "已停止"
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(indicatorColor)
                .frame(width: 8, height: 8)
                .scaleEffect(isPlaying ? 1.2 : 1.0)
                .animation(
                    isPlaying
                        ? .easeInOut(duration: 0.5).repeatForever(autoreverses: true)
                        : .default,
                    value: isPlaying
                )
            Text(statusText)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - 倒计时卡片

private struct CountdownCard: View {

    @EnvironmentObject var viewModel: TimerViewModel

    var body: some View {
        ZStack {
            // 卡片背景
            RoundedRectangle(cornerRadius: 24)
                .fill(
                    LinearGradient(
                        colors: cardGradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(
                    color: cardShadowColor.opacity(0.25),
                    radius: 16, x: 0, y: 8
                )

            VStack(spacing: 10) {
                // 提示文字
                Text(viewModel.isRunning ? "距下次响铃" : "设置间隔后开始计时")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.85))

                // 倒计时大字
                Text(viewModel.countdownText)
                    .font(.system(size: 58, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeInOut(duration: 0.3), value: viewModel.countdownText)

                // 间隔描述
                if viewModel.isRunning {
                    Text(viewModel.intervalDescription)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.75))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(.white.opacity(0.15))
                        )
                }

                // 正在播放提示
                if viewModel.isPlaying {
                    HStack(spacing: 6) {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption)
                        Text("正在播放：\(viewModel.selectedSound.name)")
                            .font(.caption)
                    }
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(.white.opacity(0.2))
                    )
                }
            }
            .padding(.vertical, 28)
            .padding(.horizontal, 20)
        }
        .padding(.horizontal, 16)
        .animation(.easeInOut(duration: 0.4), value: viewModel.isRunning)
        .animation(.easeInOut(duration: 0.4), value: viewModel.isPlaying)
    }

    var cardGradientColors: [Color] {
        if viewModel.isPlaying {
            return [.orange, .red.opacity(0.8)]
        }
        if viewModel.isRunning {
            return [Color(red: 0.18, green: 0.65, blue: 0.42), Color(red: 0.06, green: 0.45, blue: 0.58)]
        }
        return [Color(.systemGray3), Color(.systemGray4)]
    }

    var cardShadowColor: Color {
        if viewModel.isPlaying { return .orange }
        if viewModel.isRunning { return .green }
        return .gray
    }
}

// MARK: - 声音选择行

private struct SoundSelectionRow: View {

    @EnvironmentObject var viewModel: TimerViewModel
    @Binding var showPicker: Bool

    var body: some View {
        Button(action: { showPicker = true }) {
            HStack(spacing: 14) {
                // 图标
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.blue.opacity(0.12))
                        .frame(width: 40, height: 40)
                    Image(systemName: "music.note.list")
                        .font(.system(size: 18))
                        .foregroundColor(.blue)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("系统声音")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Text(viewModel.selectedSound.name)
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Text(viewModel.selectedSound.category)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemBackground))
                    .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 2)
            )
        }
        .disabled(viewModel.isRunning)
        .opacity(viewModel.isRunning ? 0.6 : 1.0)
    }
}

// MARK: - 通知权限警告横幅

private struct NotificationPermissionBanner: View {

    let onRequestPermission: () -> Void
    let onOpenSettings: () -> Void

    @State private var isDenied: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.slash.fill")
                .foregroundColor(.orange)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text("需要通知权限")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text("后台计时需要通知权限支持")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button("授权") {
                onRequestPermission()
            }
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(Color.orange)
            )
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.orange.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.orange.opacity(0.25), lineWidth: 1)
                )
        )
    }
}

// MARK: - Preview

#Preview {
    ContentView()
        .environmentObject(TimerViewModel())
}
