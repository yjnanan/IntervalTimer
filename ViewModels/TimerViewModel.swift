// TimerViewModel.swift
// IntervalTimer
//
// ViewModel 连接层：连接 Services 与 Views
// 持有用户配置状态，驱动所有 UI 更新

import Foundation
import Combine
import SwiftUI

// MARK: - TimerViewModel

@MainActor
final class TimerViewModel: ObservableObject {

    // MARK: - 用户配置（双向绑定到 UI）

    /// X 小时
    @Published var hours: Int {
        didSet { validateInterval(); autoSave() }
    }

    /// Y 分钟
    @Published var minutes: Int {
        didSet { validateInterval(); autoSave() }
    }

    /// Z 秒（声音持续时长）
    @Published var soundDuration: Int {
        didSet { autoSave() }
    }

    /// 当前选中的声音
    @Published var selectedSound: SystemSoundItem {
        didSet { autoSave() }
    }

    // MARK: - UI 状态（从 Services 同步）

    /// 倒计时显示文本
    @Published private(set) var countdownText: String = "00:00:00"

    /// 计时器是否运行中
    @Published private(set) var isRunning: Bool = false

    /// 声音是否正在播放
    @Published private(set) var isPlaying: Bool = false

    /// 是否有通知权限
    @Published private(set) var hasNotificationPermission: Bool = false

    /// 通知权限是否被拒绝
    @Published private(set) var permissionDenied: Bool = false

    /// 间隔校验错误信息（nil 表示合法）
    @Published private(set) var intervalError: String?

    /// 下次触发时间（格式化显示）
    @Published private(set) var nextTriggerDescription: String = ""

    // MARK: - 服务层

    private let timerService: TimerService
    private let audioService: AudioService
    private let notificationService: NotificationService

    // MARK: - Combine 订阅

    private var cancellables = Set<AnyCancellable>()

    // MARK: - 初始化

    init() {
        // 初始化服务
        let audio = AudioService()
        let notification = NotificationService()
        let timer = TimerService(audioService: audio, notificationService: notification)

        self.audioService = audio
        self.notificationService = notification
        self.timerService = timer

        // 从 UserDefaults 恢复配置
        let saved = TimerConfig.load()
        self.hours = saved.hours
        self.minutes = saved.minutes
        self.soundDuration = saved.soundDuration

        // 恢复声音选择
        if let sound = SystemSoundItem.allSounds.first(where: { $0.id == saved.selectedSoundID }) {
            self.selectedSound = sound
        } else {
            self.selectedSound = SystemSoundItem.defaultSound
        }

        // 绑定服务状态到 ViewModel
        bindServices()

        // 检查通知权限
        Task {
            notificationService.checkCurrentPermission()
        }
    }

    // MARK: - 公开方法

    /// 开始计时
    func startTimer() {
        guard intervalError == nil else { return }

        let config = buildConfig()
        timerService.start(with: config)
    }

    /// 停止计时
    func stopTimer() {
        timerService.stop()
    }

    /// 立即静音（仅停止声音，计时器继续）
    func silenceNow() {
        timerService.silenceSound()
    }

    /// 请求通知权限
    func requestNotificationPermission() {
        notificationService.requestPermission { [weak self] granted in
            Task { @MainActor in
                self?.hasNotificationPermission = granted
                self?.permissionDenied = !granted
            }
        }
    }

    /// 试听声音
    func previewSound(_ sound: SystemSoundItem) {
        audioService.previewSound(id: sound.id)
    }

    // MARK: - 私有方法

    /// 从当前 ViewModel 状态构建 TimerConfig
    private func buildConfig() -> TimerConfig {
        TimerConfig(
            hours: hours,
            minutes: minutes,
            soundDuration: soundDuration,
            selectedSoundID: selectedSound.id,
            selectedSoundName: selectedSound.name
        )
    }

    /// 校验间隔是否合法
    private func validateInterval() {
        let total = hours * 3600 + minutes * 60
        if total < 60 {
            intervalError = "间隔时间不能少于 1 分钟"
        } else {
            intervalError = nil
        }
    }

    /// 自动保存到 UserDefaults
    private func autoSave() {
        buildConfig().save()
    }

    /// 绑定 Services 的 @Published 属性到 ViewModel
    private func bindServices() {
        // 倒计时文本
        timerService.$countdownText
            .receive(on: DispatchQueue.main)
            .assign(to: &$countdownText)

        // 计时器运行状态
        timerService.$isRunning
            .receive(on: DispatchQueue.main)
            .assign(to: &$isRunning)

        // 声音播放状态
        audioService.$isPlaying
            .receive(on: DispatchQueue.main)
            .assign(to: &$isPlaying)

        // 通知权限状态
        notificationService.$hasPermission
            .receive(on: DispatchQueue.main)
            .assign(to: &$hasNotificationPermission)

        notificationService.$permissionDenied
            .receive(on: DispatchQueue.main)
            .assign(to: &$permissionDenied)

        // 下次触发时间描述
        timerService.$nextTriggerTime
            .receive(on: DispatchQueue.main)
            .map { date -> String in
                guard let date = date else { return "" }
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm:ss"
                return "下次响铃：\(formatter.string(from: date))"
            }
            .assign(to: &$nextTriggerDescription)
    }
}

// MARK: - 便捷计算属性（供 UI 使用）

extension TimerViewModel {

    /// 当前间隔描述
    var intervalDescription: String {
        if hours > 0 && minutes > 0 {
            return "每 \(hours) 小时 \(minutes) 分钟提醒一次"
        } else if hours > 0 {
            return "每 \(hours) 小时提醒一次"
        } else if minutes > 0 {
            return "每 \(minutes) 分钟提醒一次"
        } else {
            return "请设置间隔时间"
        }
    }

    /// 声音持续描述
    var soundDurationDescription: String {
        "持续 \(soundDuration) 秒"
    }

    /// 是否可以开始计时（校验通过 + 有通知权限）
    var canStart: Bool {
        intervalError == nil && hasNotificationPermission
    }

    /// 状态栏提示文字
    var statusMessage: String {
        if !hasNotificationPermission {
            return "⚠️ 请先授予通知权限"
        }
        if isRunning {
            return isPlaying ? "🔊 正在播放提醒音..." : "⏱ 计时中"
        }
        return "点击开始计时"
    }
}
