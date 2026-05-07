// TimerConfig.swift
// IntervalTimer
//
// 用户配置数据模型：存储 X小时/Y分钟/Z秒 以及声音选择
// 支持 Codable 序列化，通过 UserDefaults 持久化

import Foundation

// MARK: - 用户配置模型

struct TimerConfig: Codable, Equatable {

    /// X 小时（0~23）
    var hours: Int

    /// Y 分钟（0~59，当 hours=0 时最小为 1）
    var minutes: Int

    /// Z 秒 - 声音持续时长（1~60，默认 10）
    var soundDuration: Int

    /// 选中的系统声音 ID（UInt32）
    var selectedSoundID: UInt32

    /// 选中的声音显示名称
    var selectedSoundName: String

    // MARK: - 默认配置
    static let `default` = TimerConfig(
        hours: 0,
        minutes: 30,
        soundDuration: 10,
        selectedSoundID: 1007,
        selectedSoundName: "短信提示音"
    )

    // MARK: - 校验

    /// 总间隔秒数
    var totalIntervalSeconds: Int {
        hours * 3600 + minutes * 60
    }

    /// 是否为有效间隔（至少1分钟）
    var isValidInterval: Bool {
        totalIntervalSeconds >= 60
    }

    /// 校验错误信息（为 nil 表示配置合法）
    var validationError: String? {
        if totalIntervalSeconds < 60 {
            return "间隔时间不能少于 1 分钟"
        }
        if soundDuration < 1 {
            return "声音持续时间至少 1 秒"
        }
        if soundDuration > 60 {
            return "声音持续时间最多 60 秒"
        }
        return nil
    }
}

// MARK: - UserDefaults 持久化扩展

extension TimerConfig {

    private static let userDefaultsKey = "IntervalTimer_Config"

    /// 从 UserDefaults 读取保存的配置，若无则返回默认值
    static func load() -> TimerConfig {
        guard
            let data = UserDefaults.standard.data(forKey: userDefaultsKey),
            let config = try? JSONDecoder().decode(TimerConfig.self, from: data)
        else {
            return .default
        }
        return config
    }

    /// 将当前配置保存到 UserDefaults
    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: TimerConfig.userDefaultsKey)
        }
    }
}

// MARK: - 格式化辅助

extension TimerConfig {

    /// 格式化间隔显示，如 "每 2 小时 30 分钟"
    var intervalDescription: String {
        if hours > 0 && minutes > 0 {
            return "每 \(hours) 小时 \(minutes) 分钟"
        } else if hours > 0 {
            return "每 \(hours) 小时"
        } else {
            return "每 \(minutes) 分钟"
        }
    }
}
