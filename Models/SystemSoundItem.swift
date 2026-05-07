// SystemSoundItem.swift
// IntervalTimer
//
// 系统声音数据模型，包含约80个 iOS 系统声音，分4个分类

import AudioToolbox
import Foundation

// MARK: - 系统声音数据模型

struct SystemSoundItem: Identifiable, Equatable, Hashable {
    let id: SystemSoundID   // iOS 系统声音 ID（UInt32）
    let name: String        // 显示名称（中文）
    let category: String    // 分类名称

    static func == (lhs: SystemSoundItem, rhs: SystemSoundItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - 声音分类常量

extension SystemSoundItem {
    static let categoryMessage   = "消息提示"
    static let categorySystem    = "系统操作"
    static let categoryCalendar  = "日历提醒"
    static let categoryOther     = "其他音效"

    /// 默认声音（短信提示音）
    static let defaultSound = SystemSoundItem(id: 1007, name: "短信提示音", category: categoryMessage)
}

// MARK: - 完整系统声音列表（约80个）

extension SystemSoundItem {
    static let allSounds: [SystemSoundItem] = {
        var sounds: [SystemSoundItem] = []
        sounds.append(contentsOf: messageSounds)
        sounds.append(contentsOf: systemSounds)
        sounds.append(contentsOf: calendarSounds)
        sounds.append(contentsOf: otherSounds)
        return sounds
    }()

    /// 按分类分组（用于 SoundPickerView 的 Section 展示）
    static var groupedSounds: [(category: String, items: [SystemSoundItem])] {
        [
            (category: categoryMessage,  items: messageSounds),
            (category: categorySystem,   items: systemSounds),
            (category: categoryCalendar, items: calendarSounds),
            (category: categoryOther,    items: otherSounds),
        ]
    }

    // MARK: 消息提示（29个）
    static let messageSounds: [SystemSoundItem] = [
        SystemSoundItem(id: 1000, name: "邮件提示音",       category: categoryMessage),
        SystemSoundItem(id: 1001, name: "邮件发送音",       category: categoryMessage),
        SystemSoundItem(id: 1002, name: "语音信箱",         category: categoryMessage),
        SystemSoundItem(id: 1003, name: "接收消息",         category: categoryMessage),
        SystemSoundItem(id: 1004, name: "发送消息",         category: categoryMessage),
        SystemSoundItem(id: 1005, name: "日历提醒音",       category: categoryMessage),
        SystemSoundItem(id: 1006, name: "低电量警告",       category: categoryMessage),
        SystemSoundItem(id: 1007, name: "短信提示音",       category: categoryMessage),
        SystemSoundItem(id: 1008, name: "推送通知",         category: categoryMessage),
        SystemSoundItem(id: 1009, name: "Tweet",           category: categoryMessage),
        SystemSoundItem(id: 1010, name: "Anticipate",      category: categoryMessage),
        SystemSoundItem(id: 1011, name: "Bloom",           category: categoryMessage),
        SystemSoundItem(id: 1012, name: "Calypso",         category: categoryMessage),
        SystemSoundItem(id: 1013, name: "Choo Choo",       category: categoryMessage),
        SystemSoundItem(id: 1014, name: "Descent",         category: categoryMessage),
        SystemSoundItem(id: 1015, name: "Fanfare",         category: categoryMessage),
        SystemSoundItem(id: 1016, name: "Ladder",          category: categoryMessage),
        SystemSoundItem(id: 1020, name: "Minuet",          category: categoryMessage),
        SystemSoundItem(id: 1021, name: "News Flash",      category: categoryMessage),
        SystemSoundItem(id: 1022, name: "Noir",            category: categoryMessage),
        SystemSoundItem(id: 1023, name: "Sherwood Forest", category: categoryMessage),
        SystemSoundItem(id: 1024, name: "Spell",           category: categoryMessage),
        SystemSoundItem(id: 1025, name: "Suspense",        category: categoryMessage),
        SystemSoundItem(id: 1026, name: "Telegraph",       category: categoryMessage),
        SystemSoundItem(id: 1027, name: "Tiptoes",         category: categoryMessage),
        SystemSoundItem(id: 1028, name: "Typewriters",     category: categoryMessage),
        SystemSoundItem(id: 1029, name: "Update",          category: categoryMessage),
        SystemSoundItem(id: 1030, name: "Aurora",          category: categoryMessage),
        SystemSoundItem(id: 1031, name: "Bamboo",          category: categoryMessage),
    ]

    // MARK: 系统操作（20个）
    static let systemSounds: [SystemSoundItem] = [
        SystemSoundItem(id: 1100, name: "屏幕锁定",         category: categorySystem),
        SystemSoundItem(id: 1101, name: "低电量（10%）",    category: categorySystem),
        SystemSoundItem(id: 1102, name: "低电量（5%）",     category: categorySystem),
        SystemSoundItem(id: 1103, name: "充电开始",         category: categorySystem),
        SystemSoundItem(id: 1104, name: "键盘按键",         category: categorySystem),
        SystemSoundItem(id: 1105, name: "键盘删除键",       category: categorySystem),
        SystemSoundItem(id: 1106, name: "键盘修改键",       category: categorySystem),
        SystemSoundItem(id: 1107, name: "屏幕截图",         category: categorySystem),
        SystemSoundItem(id: 1108, name: "摄像头快门",       category: categorySystem),
        SystemSoundItem(id: 1110, name: "设备已连接",       category: categorySystem),
        SystemSoundItem(id: 1111, name: "设备已断开",       category: categorySystem),
        SystemSoundItem(id: 1113, name: "解除静音",         category: categorySystem),
        SystemSoundItem(id: 1114, name: "摇动以撤销",       category: categorySystem),
        SystemSoundItem(id: 1116, name: "开始录音",         category: categorySystem),
        SystemSoundItem(id: 1117, name: "停止录音",         category: categorySystem),
        SystemSoundItem(id: 1118, name: "收到收据",         category: categorySystem),
        SystemSoundItem(id: 1120, name: "通话等待",         category: categorySystem),
        SystemSoundItem(id: 1121, name: "通话忙音",         category: categorySystem),
        SystemSoundItem(id: 1122, name: "通话连接",         category: categorySystem),
        SystemSoundItem(id: 1123, name: "通话结束",         category: categorySystem),
    ]

    // MARK: 日历提醒（16个）
    static let calendarSounds: [SystemSoundItem] = [
        SystemSoundItem(id: 1300, name: "闹钟默认音",       category: categoryCalendar),
        SystemSoundItem(id: 1301, name: "日历事件提醒",     category: categoryCalendar),
        SystemSoundItem(id: 1302, name: "提醒事项到期",     category: categoryCalendar),
        SystemSoundItem(id: 1303, name: "倒计时完成",       category: categoryCalendar),
        SystemSoundItem(id: 1304, name: "日历提醒（柔和）", category: categoryCalendar),
        SystemSoundItem(id: 1305, name: "新邮件到达",       category: categoryCalendar),
        SystemSoundItem(id: 1306, name: "健康提醒",         category: categoryCalendar),
        SystemSoundItem(id: 1307, name: "睡眠提醒",         category: categoryCalendar),
        SystemSoundItem(id: 1308, name: "闹钟嗡嗡声",       category: categoryCalendar),
        SystemSoundItem(id: 1309, name: "闹钟铃声",         category: categoryCalendar),
        SystemSoundItem(id: 1310, name: "冥想开始",         category: categoryCalendar),
        SystemSoundItem(id: 1311, name: "冥想结束",         category: categoryCalendar),
        SystemSoundItem(id: 1312, name: "计时器到时",       category: categoryCalendar),
        SystemSoundItem(id: 1313, name: "倒计时秒针",       category: categoryCalendar),
        SystemSoundItem(id: 1314, name: "运动开始",         category: categoryCalendar),
        SystemSoundItem(id: 1315, name: "运动结束",         category: categoryCalendar),
    ]

    // MARK: 其他音效（15个）
    static let otherSounds: [SystemSoundItem] = [
        SystemSoundItem(id: 1200, name: "支付成功",         category: categoryOther),
        SystemSoundItem(id: 1201, name: "解锁成功",         category: categoryOther),
        SystemSoundItem(id: 1202, name: "操作确认",         category: categoryOther),
        SystemSoundItem(id: 1203, name: "操作失败",         category: categoryOther),
        SystemSoundItem(id: 1204, name: "系统提示",         category: categoryOther),
        SystemSoundItem(id: 1205, name: "游戏胜利",         category: categoryOther),
        SystemSoundItem(id: 1206, name: "游戏失败",         category: categoryOther),
        SystemSoundItem(id: 1207, name: "正向反馈",         category: categoryOther),
        SystemSoundItem(id: 1208, name: "负向反馈",         category: categoryOther),
        SystemSoundItem(id: 1209, name: "扫描完成",         category: categoryOther),
        SystemSoundItem(id: 1210, name: "导航提示",         category: categoryOther),
        SystemSoundItem(id: 1211, name: "翻转页面",         category: categoryOther),
        SystemSoundItem(id: 1254, name: "Bloom（长）",      category: categoryOther),
        SystemSoundItem(id: 1255, name: "Calypso（长）",    category: categoryOther),
        SystemSoundItem(id: 1256, name: "Fanfare（长）",    category: categoryOther),
    ]
}
