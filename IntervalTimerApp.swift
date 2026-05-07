// IntervalTimerApp.swift
// IntervalTimer
//
// App 入口：注册全局 ViewModel，配置通知代理
// 处理从通知唤醒 App 时的状态恢复

import SwiftUI
import UserNotifications

// MARK: - App 入口

@main
struct IntervalTimerApp: App {

    // MARK: - 全局 ViewModel（注入到所有 View）
    @StateObject private var viewModel = TimerViewModel()

    // MARK: - App 代理
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .onAppear {
                    // 将 ViewModel 传递给 AppDelegate（供通知回调使用）
                    appDelegate.viewModel = viewModel
                }
        }
    }
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, UIApplicationDelegate {

    /// 弱引用 ViewModel（避免循环引用）
    weak var viewModel: TimerViewModel?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // 注册通知代理
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// App 在后台收到远程通知（Background fetch）
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        completionHandler(.noData)
    }
}

// MARK: - UNUserNotificationCenterDelegate（通知代理）

extension AppDelegate: UNUserNotificationCenterDelegate {

    /// App 在前台时收到通知
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo

        // 判断是否是计时器通知
        guard (userInfo[NotificationKey.triggerType] as? String) == NotificationKey.triggerValue else {
            completionHandler([])
            return
        }

        // App 前台时，不展示 banner（由 TimerService 的 Timer 直接触发播音）
        // 但如果 Timer 因某种原因未触发，这里作为兜底
        completionHandler([])
    }

    /// 用户点击通知（从后台/终止状态唤醒 App）
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo

        // 判断是否是计时器通知
        guard (userInfo[NotificationKey.triggerType] as? String) == NotificationKey.triggerValue else {
            completionHandler()
            return
        }

        // 发送内部通知，让 TimerService 处理播音和重新调度
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NotificationCenter.default.post(
                name: .intervalTimerDidTrigger,
                object: nil,
                userInfo: [
                    NotificationKey.soundID:       userInfo[NotificationKey.soundID] ?? UInt32(1007),
                    NotificationKey.soundDuration: userInfo[NotificationKey.soundDuration] ?? 10
                ]
            )
        }

        completionHandler()
    }
}
