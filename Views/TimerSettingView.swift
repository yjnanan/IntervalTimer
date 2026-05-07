// TimerSettingView.swift
// IntervalTimer
//
// 参数设置视图：X小时 / Y分钟 / Z秒（声音持续）的 Stepper 设置组件

import SwiftUI

// MARK: - TimerSettingView

struct TimerSettingView: View {

    @EnvironmentObject var viewModel: TimerViewModel

    var body: some View {
        VStack(spacing: 0) {
            // 标题行
            HStack {
                Label("间隔设置", systemImage: "slider.horizontal.3")
                    .font(.headline)
                    .foregroundColor(.primary)
                Spacer()
                // 实时预览文字
                Text(viewModel.intervalDescription)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)

            Divider()
                .padding(.horizontal, 16)

            // 小时设置
            SettingStepperRow(
                icon: "clock",
                iconColor: .blue,
                label: "小时",
                value: $viewModel.hours,
                range: 0...23,
                unit: "小时",
                hint: "X"
            )
            .disabled(viewModel.isRunning)

            Divider()
                .padding(.leading, 52)

            // 分钟设置
            SettingStepperRow(
                icon: "timer",
                iconColor: .indigo,
                label: "分钟",
                value: $viewModel.minutes,
                range: 0...59,
                unit: "分钟",
                hint: "Y"
            )
            .disabled(viewModel.isRunning)

            Divider()
                .padding(.leading, 52)

            // 声音持续时长（Z 秒）
            SettingStepperRow(
                icon: "speaker.wave.2",
                iconColor: .orange,
                label: "持续时长",
                value: $viewModel.soundDuration,
                range: 1...60,
                unit: "秒",
                hint: "Z"
            )
            .disabled(viewModel.isRunning)

            // 校验错误提示
            if let error = viewModel.intervalError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                        .font(.caption)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.06))
            }

            // 计时器运行中提示
            if viewModel.isRunning {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .foregroundColor(.blue)
                        .font(.caption)
                    Text("计时器运行中，停止后可修改设置")
                        .font(.caption)
                        .foregroundColor(.blue)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.blue.opacity(0.06))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 2)
        )
    }
}

// MARK: - 单行 Stepper 组件

private struct SettingStepperRow: View {

    let icon: String
    let iconColor: Color
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let unit: String
    let hint: String  // "X" / "Y" / "Z" 标识

    var body: some View {
        HStack(spacing: 12) {
            // 左侧图标
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(iconColor.opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(iconColor)
            }

            // 标签
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.body)
                Text("参数 \(hint)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // 数值 + Stepper
            HStack(spacing: 8) {
                // 减少按钮
                Button(action: {
                    if value > range.lowerBound {
                        value -= 1
                    }
                }) {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .foregroundColor(value > range.lowerBound ? iconColor : .secondary.opacity(0.4))
                }
                .disabled(value <= range.lowerBound)

                // 数值显示
                Text("\(value)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(iconColor)
                    .frame(minWidth: 36)
                    .monospacedDigit()

                // 增加按钮
                Button(action: {
                    if value < range.upperBound {
                        value += 1
                    }
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundColor(value < range.upperBound ? iconColor : .secondary.opacity(0.4))
                }
                .disabled(value >= range.upperBound)
            }

            // 单位文字
            Text(unit)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .frame(width: 30, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Preview

#Preview {
    TimerSettingView()
        .environmentObject(TimerViewModel())
        .padding()
        .background(Color(.systemGroupedBackground))
}
