// NotificationService.swift
// IntervalTimer
//
// 本地通知服务：申请权限、注册定时通知、清除通知
// 通知触发后回调 TimerService，实现后台播音

import Foundation
import UserNotifications

// MARK: - 通知 userInfo Key 常量

enum NotificationKey {
    static let soundID       = "soundID"         // 声音 ID（UInt32）
    static let soundDuration = "soundDuration"   // 持续秒数（Int）
    static let triggerType   = "triggerType"     // 触发类型标识
    static let triggerValue  = "intervalTimer"   // 触发类型值
}

// MARK: - NotificationService

final class NotificationService: NSObject, ObservableObject {

    // MARK: - Published 状态
    @Published private(set) var hasPermission: Bool = false
    @Published private(set) var permissionDenied: Bool = false

    // MARK: - 常量
    private let notificationIdentifier = "interval_timer_trigger"
    private let notificationCenter = UNUserNotificationCenter.current()

    // MARK: - 初始化

    override init() {
        super.init()
        notificationCenter.delegate = self
        checkCurrentPermission()
    }

    // MARK: - 权限管理

    /// 请求通知权限（首次启动调用）
    func requestPermission(completion: @escaping (Bool) -> Void = { _ in }) {
        notificationCenter.requestAuthorization(
            options: [.alert, .sound, .badge]
        ) { [weak self] granted, error in
            DispatchQueue.main.async {
                self?.hasPermission = granted
                self?.permissionDenied = !granted
                if let error = error {
                    print("[NotificationService] 权限请求失败: \(error.localizedDescription)")
                }
                completion(granted)
            }
        }
    }

    /// 检查当前通知权限状态
    func checkCurrentPermission() {
        notificationCenter.getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                switch settings.authorizationStatus {
                case .authorized, .provisional:
                    self?.hasPermission = true
                    self?.permissionDenied = false
                case .denied:
                    self?.hasPermission = false
                    self?.permissionDenied = true
                case .notDetermined:
                    self?.hasPermission = false
                    self?.permissionDenied = false
                @unknown default:
                    break
                }
            }
        }
    }

    // MARK: - 通知调度

    /// 注册下一次触发通知
    /// - Parameters:
    ///   - intervalSeconds: 距下次触发的秒数
    ///   - soundID: 触发时要播放的声音 ID
    ///   - soundDuration: 声音持续秒数
    func scheduleNext(
        afterSeconds intervalSeconds: Int,
        soundID: UInt32,
        soundDuration: Int
    ) {
        guard intervalSeconds > 0 else { return }

        // 先清除旧的通知
        cancelAll()

        // 构建通知内容
        let content = UNMutableNotificationContent()
        content.title = "间隔计时器"
        content.body = "提醒时间到了，点击打开 App 播放声音"
        content.sound = buildNotificationSound(for: soundID)
        content.userInfo = [
            NotificationKey.soundID:       soundID,
            NotificationKey.soundDuration: soundDuration,
            NotificationKey.triggerType:   NotificationKey.triggerValue
        ]
        content.badge = 1

        // 使用时间间隔触发器
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: TimeInterval(intervalSeconds),
            repeats: false  // 不使用系统重复，由 TimerService 手动注册下一次
        )

        let request = UNNotificationRequest(
            identifier: notificationIdentifier,
            content: content,
            trigger: trigger
        )

        notificationCenter.add(request) { error in
            if let error = error {
                print("[NotificationService] 注册通知失败: \(error.localizedDescription)")
            } else {
                let nextTime = Date().addingTimeInterval(TimeInterval(intervalSeconds))
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm:ss"
                print("[NotificationService] 通知已注册，下次触发时间: \(formatter.string(from: nextTime))")
            }
        }
    }

    /// 清除所有待发的间隔计时器通知
    func cancelAll() {
        notificationCenter.removePendingNotificationRequests(
            withIdentifiers: [notificationIdentifier]
        )
        notificationCenter.removeDeliveredNotifications(
            withIdentifiers: [notificationIdentifier]
        )
        // 清除 badge
        UNUserNotificationCenter.current().setBadgeCount(0) { error in
            if let error = error {
                print("[NotificationService] 清除 badge 失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - 私有辅助

    /// 根据声音 ID 构建通知声音（使用系统默认声音，实际播放由 AudioService 处理）
    private func buildNotificationSound(for soundID: UInt32) -> UNNotificationSound {
        // 通知声音使用系统默认，APP 进入前台后由 AudioService 精确播放
        return .default
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension NotificationService: UNUserNotificationCenterDelegate {

    /// App 在前台时收到通知（直接展示通知 banner）
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // 检查是否是我们的计时器通知
        guard isIntervalTimerNotification(notification.request.content.userInfo) else {
            completionHandler([])
            return
        }
        // 前台时展示 banner（App 内由 TimerService 直接触发播音，无需 banner 触发）
        completionHandler([.banner, .sound])
    }

    /// 用户点击通知（从后台唤醒 App 时）
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        guard isIntervalTimerNotification(userInfo) else {
            completionHandler()
            return
        }
        // 发送通知，让 TimerService 处理（传递声音参数）
        NotificationCenter.default.post(
            name: .intervalTimerDidTrigger,
            object: nil,
            userInfo: [
                NotificationKey.soundID:       userInfo[NotificationKey.soundID] ?? UInt32(1007),
                NotificationKey.soundDuration: userInfo[NotificationKey.soundDuration] ?? 10
            ]
        )
        completionHandler()
    }

    /// 判断是否是间隔计时器通知
    private func isIntervalTimerNotification(_ userInfo: [AnyHashable: Any]) -> Bool {
        return (userInfo[NotificationKey.triggerType] as? String) == NotificationKey.triggerValue
    }
}

// MARK: - Notification.Name 扩展

extension Notification.Name {
    /// 间隔计时器触发事件（通知点击后发出）
    static let intervalTimerDidTrigger = Notification.Name("intervalTimerDidTrigger")
}
