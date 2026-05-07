// TimerService.swift
// IntervalTimer
//
// 核心调度服务：整合 AudioService 和 NotificationService
// 负责计时器启动/停止、倒计时计算、前台/后台切换处理

import Foundation
import Combine

// MARK: - TimerService

final class TimerService: ObservableObject {

    // MARK: - Published 状态

    /// 距下次触发的剩余秒数
    @Published private(set) var remainingSeconds: Int = 0

    /// 计时器是否正在运行
    @Published private(set) var isRunning: Bool = false

    /// 格式化的倒计时文本（HH:MM:SS）
    @Published private(set) var countdownText: String = "00:00:00"

    /// 下次触发的绝对时间
    @Published private(set) var nextTriggerTime: Date?

    // MARK: - 依赖服务

    let audioService: AudioService
    let notificationService: NotificationService

    // MARK: - 私有属性

    /// 当前激活的计时器配置
    private var config: TimerConfig?

    /// 前台倒计时 Timer
    private var countdownTimer: Timer?

    /// 监听 App 生命周期通知的取消令牌
    private var notificationObservers: [NSObjectProtocol] = []

    /// 用于在后台恢复时校正倒计时的时间戳
    private var backgroundEntryTime: Date?

    // MARK: - 初始化

    init(audioService: AudioService, notificationService: NotificationService) {
        self.audioService = audioService
        self.notificationService = notificationService
        setupObservers()
    }

    deinit {
        notificationObservers.forEach {
            NotificationCenter.default.removeObserver($0)
        }
    }

    // MARK: - 公开方法

    /// 启动计时器
    /// - Parameter config: 用户配置（X小时/Y分钟/Z秒/声音ID）
    func start(with config: TimerConfig) {
        guard config.isValidInterval else { return }

        stop()  // 先停止旧的

        self.config = config
        isRunning = true

        let intervalSeconds = config.totalIntervalSeconds
        remainingSeconds = intervalSeconds
        nextTriggerTime = Date().addingTimeInterval(TimeInterval(intervalSeconds))

        // 启动前台倒计时
        startCountdownTimer()

        // 注册本地通知（后台保障）
        notificationService.scheduleNext(
            afterSeconds: intervalSeconds,
            soundID: config.selectedSoundID,
            soundDuration: config.soundDuration
        )

        updateCountdownText()
        print("[TimerService] 计时器已启动，间隔: \(intervalSeconds) 秒")
    }

    /// 停止计时器
    func stop() {
        isRunning = false
        config = nil
        nextTriggerTime = nil
        remainingSeconds = 0
        countdownText = "00:00:00"

        stopCountdownTimer()
        notificationService.cancelAll()
        audioService.stopSound()

        print("[TimerService] 计时器已停止")
    }

    /// 仅停止声音，计时器继续运行
    func silenceSound() {
        audioService.stopSound()
    }

    // MARK: - 私有方法：倒计时

    /// 启动前台 Timer，每秒更新一次倒计时
    private func startCountdownTimer() {
        stopCountdownTimer()
        countdownTimer = Timer.scheduledTimer(
            withTimeInterval: 1.0,
            repeats: true
        ) { [weak self] _ in
            self?.handleCountdownTick()
        }
        RunLoop.main.add(countdownTimer!, forMode: .common)
    }

    /// 停止前台 Timer
    private func stopCountdownTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    /// 每秒触发：减少倒计时，判断是否到触发时间
    private func handleCountdownTick() {
        guard isRunning else { return }

        // 使用绝对时间校正（避免 Timer 误差累积）
        if let nextTime = nextTriggerTime {
            let now = Date()
            let remaining = nextTime.timeIntervalSince(now)
            if remaining <= 0 {
                // 触发！
                onTimerTrigger()
            } else {
                remainingSeconds = Int(remaining)
                updateCountdownText()
            }
        }
    }

    /// 计时器触发：播放声音 + 注册下一次
    private func onTimerTrigger() {
        guard let config = config else { return }

        print("[TimerService] 触发！播放声音 ID: \(config.selectedSoundID)")

        // 播放声音
        audioService.playSound(id: config.selectedSoundID, duration: config.soundDuration)

        // 重新设置下一次触发时间
        let intervalSeconds = config.totalIntervalSeconds
        nextTriggerTime = Date().addingTimeInterval(TimeInterval(intervalSeconds))
        remainingSeconds = intervalSeconds

        // 注册下一次本地通知
        notificationService.scheduleNext(
            afterSeconds: intervalSeconds,
            soundID: config.selectedSoundID,
            soundDuration: config.soundDuration
        )

        updateCountdownText()
    }

    /// 更新倒计时文本（HH:MM:SS）
    private func updateCountdownText() {
        let h = remainingSeconds / 3600
        let m = (remainingSeconds % 3600) / 60
        let s = remainingSeconds % 60
        countdownText = String(format: "%02d:%02d:%02d", h, m, s)
    }

    // MARK: - 私有方法：生命周期监听

    private func setupObservers() {
        // 监听 App 进入后台
        let bgObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleAppDidEnterBackground()
        }

        // 监听 App 回到前台
        let fgObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleAppWillEnterForeground()
        }

        // 监听通知点击触发的计时器事件（从后台点击通知唤醒）
        let timerObserver = NotificationCenter.default.addObserver(
            forName: .intervalTimerDidTrigger,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleNotificationTrigger(notification)
        }

        notificationObservers = [bgObserver, fgObserver, timerObserver]
    }

    /// App 进入后台：停止前台 Timer（节省电量，依靠本地通知）
    private func handleAppDidEnterBackground() {
        guard isRunning else { return }
        backgroundEntryTime = Date()
        stopCountdownTimer()
        print("[TimerService] App 进入后台，停止前台 Timer")
    }

    /// App 回到前台：恢复倒计时状态
    private func handleAppWillEnterForeground() {
        guard isRunning, let nextTime = nextTriggerTime else { return }

        let now = Date()
        let remaining = nextTime.timeIntervalSince(now)

        if remaining <= 0 {
            // 后台期间触发时间已过，立即触发
            onTimerTrigger()
        } else {
            remainingSeconds = Int(remaining)
            updateCountdownText()
        }

        // 重新启动前台 Timer
        startCountdownTimer()
        print("[TimerService] App 回到前台，恢复倒计时：\(countdownText)")
    }

    /// 处理从后台点击通知触发的事件
    private func handleNotificationTrigger(_ notification: Foundation.Notification) {
        guard let config = config else { return }

        let soundID = notification.userInfo?[NotificationKey.soundID] as? UInt32
            ?? config.selectedSoundID
        let duration = notification.userInfo?[NotificationKey.soundDuration] as? Int
            ?? config.soundDuration

        audioService.playSound(id: soundID, duration: duration)

        // 注册下一次通知
        let intervalSeconds = config.totalIntervalSeconds
        nextTriggerTime = Date().addingTimeInterval(TimeInterval(intervalSeconds))
        remainingSeconds = intervalSeconds
        notificationService.scheduleNext(
            afterSeconds: intervalSeconds,
            soundID: config.selectedSoundID,
            soundDuration: config.soundDuration
        )
        updateCountdownText()
    }
}

// MARK: - UIApplication 通知（需要 UIKit）
import UIKit
