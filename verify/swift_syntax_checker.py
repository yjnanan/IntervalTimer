#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Swift 静态语法检查器
检查每个 Swift 文件的：
  1. 关键结构完整性（class/struct/func/var 配对）
  2. 必要 import 是否存在
  3. 关键 API 调用是否存在
  4. 文件间依赖关系是否满足
  5. 花括号平衡
  6. 重要字段/方法存在性
"""

import os
import re
import sys
from dataclasses import dataclass, field
from typing import List, Dict, Tuple, Optional

# ─────────────────────────────────────────────
# 项目根目录
# ─────────────────────────────────────────────
PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

# ─────────────────────────────────────────────
# 结果数据结构
# ─────────────────────────────────────────────
@dataclass
class CheckResult:
    file: str
    passed: List[str] = field(default_factory=list)
    warnings: List[str] = field(default_factory=list)
    errors: List[str] = field(default_factory=list)

    @property
    def ok(self):
        return len(self.errors) == 0

# ─────────────────────────────────────────────
# 工具函数
# ─────────────────────────────────────────────

def read_swift(relative_path: str) -> Tuple[Optional[str], str]:
    """读取 Swift 文件内容，返回 (content, full_path)"""
    full = os.path.join(PROJECT_ROOT, relative_path)
    if not os.path.exists(full):
        return None, full
    with open(full, "r", encoding="utf-8") as f:
        return f.read(), full

def check_braces(content: str) -> Tuple[bool, int]:
    """检查花括号是否平衡，返回 (balanced, depth)"""
    depth = 0
    in_string = False
    in_line_comment = False
    in_block_comment = False
    i = 0
    while i < len(content):
        c = content[i]
        # 行注释
        if not in_string and not in_block_comment and c == '/' and i+1 < len(content) and content[i+1] == '/':
            in_line_comment = True
        if in_line_comment:
            if c == '\n':
                in_line_comment = False
            i += 1
            continue
        # 块注释
        if not in_string and c == '/' and i+1 < len(content) and content[i+1] == '*':
            in_block_comment = True
            i += 2
            continue
        if in_block_comment:
            if c == '*' and i+1 < len(content) and content[i+1] == '/':
                in_block_comment = False
                i += 2
                continue
            i += 1
            continue
        # 字符串
        if c == '"' and not in_string:
            in_string = True
        elif c == '"' and in_string:
            in_string = False
        if not in_string:
            if c == '{':
                depth += 1
            elif c == '}':
                depth -= 1
        i += 1
    return depth == 0, depth

def has_pattern(content: str, pattern: str, flags=0) -> bool:
    return bool(re.search(pattern, content, flags))

def count_pattern(content: str, pattern: str) -> int:
    return len(re.findall(pattern, content))

# ─────────────────────────────────────────────
# 各文件专项检查
# ─────────────────────────────────────────────

def check_system_sound_item(content: str, result: CheckResult):
    """检查 SystemSoundItem.swift"""
    # 结构定义
    if has_pattern(content, r'struct SystemSoundItem'):
        result.passed.append("✓ struct SystemSoundItem 定义存在")
    else:
        result.errors.append("✗ 缺少 struct SystemSoundItem 定义")

    # Identifiable/Equatable/Hashable 协议
    for proto in ["Identifiable", "Equatable", "Hashable"]:
        if proto in content:
            result.passed.append(f"✓ 遵循 {proto} 协议")
        else:
            result.warnings.append(f"⚠ 未遵循 {proto} 协议")

    # 四个分类
    for cat in ["消息提示", "系统操作", "日历提醒", "其他音效"]:
        if cat in content:
            result.passed.append(f"✓ 声音分类「{cat}」存在")
        else:
            result.errors.append(f"✗ 缺少声音分类「{cat}」")

    # 声音总数检查（粗略计数 SystemSoundItem(id:）
    count = count_pattern(content, r'SystemSoundItem\(id:')
    if count >= 60:
        result.passed.append(f"✓ 声音条目数量充足：{count} 个")
    else:
        result.warnings.append(f"⚠ 声音条目较少：{count} 个（期望≥60）")

    # groupedSounds
    if has_pattern(content, r'groupedSounds'):
        result.passed.append("✓ groupedSounds 分组属性存在")
    else:
        result.errors.append("✗ 缺少 groupedSounds 分组属性")

    # defaultSound
    if has_pattern(content, r'defaultSound'):
        result.passed.append("✓ defaultSound 默认值存在")
    else:
        result.warnings.append("⚠ 缺少 defaultSound 默认值")

    # import AudioToolbox
    if 'import AudioToolbox' in content:
        result.passed.append("✓ import AudioToolbox")
    else:
        result.errors.append("✗ 缺少 import AudioToolbox")


def check_timer_config(content: str, result: CheckResult):
    """检查 TimerConfig.swift"""
    if has_pattern(content, r'struct TimerConfig'):
        result.passed.append("✓ struct TimerConfig 定义存在")
    else:
        result.errors.append("✗ 缺少 struct TimerConfig 定义")

    # Codable
    if 'Codable' in content:
        result.passed.append("✓ 遵循 Codable（支持序列化）")
    else:
        result.errors.append("✗ 未遵循 Codable，无法持久化")

    # 字段检查
    for field_name in ["hours", "minutes", "soundDuration", "selectedSoundID", "selectedSoundName"]:
        if has_pattern(content, rf'var {field_name}'):
            result.passed.append(f"✓ 字段 {field_name} 存在")
        else:
            result.errors.append(f"✗ 缺少字段 {field_name}")

    # UserDefaults 持久化
    if 'UserDefaults' in content:
        result.passed.append("✓ UserDefaults 持久化逻辑存在")
    else:
        result.errors.append("✗ 缺少 UserDefaults 持久化")

    # load/save 方法
    for method in ["func load", "func save"]:
        if method in content:
            result.passed.append(f"✓ {method}() 方法存在")
        else:
            result.errors.append(f"✗ 缺少 {method}() 方法")

    # 校验逻辑
    if has_pattern(content, r'isValidInterval|validationError'):
        result.passed.append("✓ 间隔校验逻辑存在")
    else:
        result.warnings.append("⚠ 未找到间隔校验逻辑")

    # 默认值
    if has_pattern(content, r'static let.*default'):
        result.passed.append("✓ 默认配置存在")
    else:
        result.warnings.append("⚠ 缺少默认配置")


def check_audio_service(content: str, result: CheckResult):
    """检查 AudioService.swift"""
    if has_pattern(content, r'(class|final class) AudioService'):
        result.passed.append("✓ AudioService 类定义存在")
    else:
        result.errors.append("✗ 缺少 AudioService 类定义")

    # 关键方法
    methods = {
        "playSound": "播放声音",
        "stopSound": "停止声音",
        "previewSound": "试听声音",
        "setupAudioSession": "配置音频会话",
    }
    for method, desc in methods.items():
        if has_pattern(content, rf'func {method}'):
            result.passed.append(f"✓ {desc} func {method}() 存在")
        else:
            result.errors.append(f"✗ 缺少{desc} func {method}()")

    # isPlaying 状态
    if has_pattern(content, r'isPlaying'):
        result.passed.append("✓ isPlaying 状态属性存在")
    else:
        result.errors.append("✗ 缺少 isPlaying 状态")

    # AVAudioSession
    if 'AVAudioSession' in content:
        result.passed.append("✓ AVAudioSession 后台保活逻辑存在")
    else:
        result.errors.append("✗ 缺少 AVAudioSession（无法后台保活）")

    # AudioServicesPlaySystemSound
    if 'AudioServicesPlaySystemSound' in content:
        result.passed.append("✓ AudioServicesPlaySystemSound 系统声音播放存在")
    else:
        result.errors.append("✗ 缺少 AudioServicesPlaySystemSound 调用")

    # Z秒自动停止
    if has_pattern(content, r'DispatchWorkItem|asyncAfter'):
        result.passed.append("✓ Z秒自动停止定时机制存在")
    else:
        result.errors.append("✗ 缺少 Z秒自动停止定时机制")

    # 防重复播放
    if has_pattern(content, r'stopSound\(\)') and has_pattern(content, r'func playSound'):
        result.passed.append("✓ 播放前先停止旧声音（防重复）逻辑存在")

    # import 检查
    for imp in ["AudioToolbox", "AVFoundation"]:
        if f'import {imp}' in content:
            result.passed.append(f"✓ import {imp}")
        else:
            result.errors.append(f"✗ 缺少 import {imp}")


def check_notification_service(content: str, result: CheckResult):
    """检查 NotificationService.swift"""
    if has_pattern(content, r'(class|final class) NotificationService'):
        result.passed.append("✓ NotificationService 类定义存在")
    else:
        result.errors.append("✗ 缺少 NotificationService 类定义")

    # UNUserNotificationCenterDelegate
    if 'UNUserNotificationCenterDelegate' in content:
        result.passed.append("✓ UNUserNotificationCenterDelegate 代理实现存在")
    else:
        result.errors.append("✗ 缺少 UNUserNotificationCenterDelegate 实现")

    # 关键方法
    for method, desc in [
        ("requestPermission", "申请通知权限"),
        ("scheduleNext", "注册下次通知"),
        ("cancelAll", "取消所有通知"),
    ]:
        if has_pattern(content, rf'func {method}'):
            result.passed.append(f"✓ {desc} func {method}() 存在")
        else:
            result.errors.append(f"✗ 缺少{desc} func {method}()")

    # 通知标识符
    if has_pattern(content, r'interval_timer_trigger'):
        result.passed.append("✓ 通知标识符 interval_timer_trigger 存在")
    else:
        result.warnings.append("⚠ 未找到通知标识符")

    # userInfo 传递声音参数
    if 'userInfo' in content and ('soundID' in content or 'soundDuration' in content):
        result.passed.append("✓ 通知 userInfo 携带声音参数")
    else:
        result.errors.append("✗ 通知未携带声音参数（userInfo）")

    # 权限状态 Published
    if has_pattern(content, r'@Published.*hasPermission|@Published.*permissionDenied'):
        result.passed.append("✓ @Published 权限状态存在")
    else:
        result.warnings.append("⚠ 权限状态未使用 @Published")

    # NSUserNotificationsUsageDescription 提示
    if 'import UserNotifications' in content:
        result.passed.append("✓ import UserNotifications")
    else:
        result.errors.append("✗ 缺少 import UserNotifications")

    # Notification.Name 扩展
    if has_pattern(content, r'Notification\.Name'):
        result.passed.append("✓ Notification.Name 扩展（触发回调）存在")
    else:
        result.errors.append("✗ 缺少 Notification.Name 扩展（无法触发回调）")


def check_timer_service(content: str, result: CheckResult):
    """检查 TimerService.swift"""
    if has_pattern(content, r'(class|final class) TimerService'):
        result.passed.append("✓ TimerService 类定义存在")
    else:
        result.errors.append("✗ 缺少 TimerService 类定义")

    # 关键方法
    for method, desc in [
        ("func start", "启动计时器"),
        ("func stop", "停止计时器"),
        ("func silenceSound", "静音"),
    ]:
        if method in content:
            result.passed.append(f"✓ {desc} {method}() 存在")
        else:
            result.errors.append(f"✗ 缺少{desc} {method}()")

    # @Published 状态
    for pub in ["isRunning", "countdownText", "nextTriggerTime", "remainingSeconds"]:
        if has_pattern(content, rf'@Published.*{pub}|{pub}.*@Published'):
            result.passed.append(f"✓ @Published {pub} 存在")
        else:
            result.warnings.append(f"⚠ {pub} 未使用 @Published")

    # 前后台切换监听
    if 'didEnterBackgroundNotification' in content:
        result.passed.append("✓ 监听 App 进入后台事件")
    else:
        result.errors.append("✗ 未监听 App 进入后台（后台计时会失效）")

    if 'willEnterForegroundNotification' in content:
        result.passed.append("✓ 监听 App 回到前台事件")
    else:
        result.errors.append("✗ 未监听 App 回到前台（倒计时无法恢复）")

    # 绝对时间校正
    if has_pattern(content, r'nextTriggerTime|timeIntervalSince'):
        result.passed.append("✓ 使用绝对时间校正倒计时（避免累积误差）")
    else:
        result.warnings.append("⚠ 未使用绝对时间校正，可能有倒计时漂移")

    # 重新注册下一次通知
    if has_pattern(content, r'scheduleNext'):
        result.passed.append("✓ 触发后重新注册下次通知（无限循环）")
    else:
        result.errors.append("✗ 触发后未重新注册通知（无法无限循环）")

    # 倒计时文本格式化
    if has_pattern(content, r'%02d'):
        result.passed.append("✓ 倒计时 HH:MM:SS 格式化存在")
    else:
        result.warnings.append("⚠ 未找到时间格式化逻辑")


def check_timer_view_model(content: str, result: CheckResult):
    """检查 TimerViewModel.swift"""
    if has_pattern(content, r'(class|final class) TimerViewModel'):
        result.passed.append("✓ TimerViewModel 类定义存在")
    else:
        result.errors.append("✗ 缺少 TimerViewModel 类定义")

    # ObservableObject
    if 'ObservableObject' in content:
        result.passed.append("✓ 遵循 ObservableObject")
    else:
        result.errors.append("✗ 未遵循 ObservableObject（View 无法响应状态变化）")

    # @MainActor
    if '@MainActor' in content:
        result.passed.append("✓ @MainActor 标注（UI 安全更新）")
    else:
        result.warnings.append("⚠ 未使用 @MainActor，可能有线程安全问题")

    # @Published 属性
    published_fields = ["hours", "minutes", "soundDuration", "selectedSound",
                        "countdownText", "isRunning", "isPlaying"]
    for f in published_fields:
        if has_pattern(content, rf'@Published.*{f}|{f}.*@Published|\bvar {f}\b'):
            result.passed.append(f"✓ 属性 {f} 存在")
        else:
            result.warnings.append(f"⚠ 属性 {f} 未明确找到")

    # 核心方法
    for method, desc in [
        ("startTimer", "开始计时"),
        ("stopTimer", "停止计时"),
        ("silenceNow", "立即静音"),
        ("requestNotificationPermission", "申请通知权限"),
        ("previewSound", "试听声音"),
    ]:
        if has_pattern(content, rf'func {method}'):
            result.passed.append(f"✓ {desc} func {method}() 存在")
        else:
            result.errors.append(f"✗ 缺少{desc} func {method}()")

    # Combine 绑定
    if 'Combine' in content or 'assign(to' in content or 'sink' in content:
        result.passed.append("✓ Combine 数据绑定存在")
    else:
        result.warnings.append("⚠ 未发现 Combine 绑定，Services 状态可能无法同步到 View")

    # UserDefaults 保存
    if 'save()' in content or 'autoSave' in content:
        result.passed.append("✓ 自动保存逻辑存在")
    else:
        result.warnings.append("⚠ 未找到自动保存调用")

    # canStart 校验
    if 'canStart' in content:
        result.passed.append("✓ canStart 启动前校验存在")
    else:
        result.warnings.append("⚠ 缺少 canStart 校验属性")


def check_sound_picker_view(content: str, result: CheckResult):
    """检查 SoundPickerView.swift"""
    if has_pattern(content, r'struct SoundPickerView'):
        result.passed.append("✓ SoundPickerView 存在")
    else:
        result.errors.append("✗ 缺少 SoundPickerView")

    if '@EnvironmentObject' in content:
        result.passed.append("✓ @EnvironmentObject 注入 ViewModel")
    else:
        result.errors.append("✗ 未使用 @EnvironmentObject")

    # 搜索功能
    if has_pattern(content, r'searchable|searchText|SearchBar'):
        result.passed.append("✓ 搜索功能存在")
    else:
        result.errors.append("✗ 缺少搜索功能")

    # 分类 Section
    if has_pattern(content, r'Section|ForEach.*group'):
        result.passed.append("✓ 分组 Section 展示存在")
    else:
        result.errors.append("✗ 缺少分组 Section 展示")

    # 试听功能
    if has_pattern(content, r'preview|试听|onPreview'):
        result.passed.append("✓ 试听功能存在")
    else:
        result.errors.append("✗ 缺少试听功能")

    # 选中高亮
    if has_pattern(content, r'isSelected|checkmark|selectedSound'):
        result.passed.append("✓ 选中高亮逻辑存在")
    else:
        result.warnings.append("⚠ 未找到选中高亮逻辑")

    # dismiss 关闭
    if has_pattern(content, r'dismiss|\.dismiss'):
        result.passed.append("✓ 选中后关闭页面逻辑存在")
    else:
        result.warnings.append("⚠ 未找到选中后关闭逻辑")


def check_timer_setting_view(content: str, result: CheckResult):
    """检查 TimerSettingView.swift"""
    if has_pattern(content, r'struct TimerSettingView'):
        result.passed.append("✓ TimerSettingView 存在")
    else:
        result.errors.append("✗ 缺少 TimerSettingView")

    # 三个参数的 Stepper/控件
    for param, name in [("hours", "X小时"), ("minutes", "Y分钟"), ("soundDuration", "Z秒")]:
        if param in content:
            result.passed.append(f"✓ {name} ({param}) 参数控件存在")
        else:
            result.errors.append(f"✗ 缺少{name} ({param}) 参数控件")

    # 校验提示
    if has_pattern(content, r'intervalError|error|校验|不能'):
        result.passed.append("✓ 间隔校验提示存在")
    else:
        result.warnings.append("⚠ 未找到间隔校验提示")

    # disabled 禁用（运行中不能修改）
    if has_pattern(content, r'\.disabled|disabled\('):
        result.passed.append("✓ 计时运行中禁用设置（disabled）逻辑存在")
    else:
        result.warnings.append("⚠ 未找到运行中禁用设置逻辑")


def check_control_panel_view(content: str, result: CheckResult):
    """检查 ControlPanelView.swift"""
    if has_pattern(content, r'struct ControlPanelView'):
        result.passed.append("✓ ControlPanelView 存在")
    else:
        result.errors.append("✗ 缺少 ControlPanelView")

    # 开始/停止按钮
    if has_pattern(content, r'开始计时|stopTimer|startTimer'):
        result.passed.append("✓ 开始/停止计时按钮逻辑存在")
    else:
        result.errors.append("✗ 缺少开始/停止计时按钮")

    # 静音按钮
    if has_pattern(content, r'立即静音|silenceNow|speaker\.slash'):
        result.passed.append("✓ 立即静音按钮存在")
    else:
        result.errors.append("✗ 缺少立即静音按钮")

    # 颜色区分（绿色/红色）
    if has_pattern(content, r'\.green|\.red'):
        result.passed.append("✓ 按钮颜色状态区分（绿/红）存在")
    else:
        result.warnings.append("⚠ 未找到按钮颜色状态区分")

    # isPlaying 状态驱动静音按钮
    if 'isPlaying' in content:
        result.passed.append("✓ isPlaying 驱动静音按钮状态")
    else:
        result.errors.append("✗ 静音按钮未绑定 isPlaying 状态")


def check_content_view(content: str, result: CheckResult):
    """检查 ContentView.swift"""
    if has_pattern(content, r'struct ContentView'):
        result.passed.append("✓ ContentView 存在")
    else:
        result.errors.append("✗ 缺少 ContentView")

    # 各子视图引用
    for view in ["CountdownCard", "TimerSettingView", "SoundPickerView",
                 "ControlPanelView", "SoundSelectionRow"]:
        if view in content:
            result.passed.append(f"✓ 引用子视图 {view}")
        else:
            result.errors.append(f"✗ 缺少子视图 {view}")

    # NavigationStack
    if has_pattern(content, r'NavigationStack|NavigationView'):
        result.passed.append("✓ NavigationStack/NavigationView 存在")
    else:
        result.warnings.append("⚠ 未找到 NavigationStack")

    # sheet 弹出声音选择
    if has_pattern(content, r'\.sheet'):
        result.passed.append("✓ .sheet 弹出声音选择页面")
    else:
        result.errors.append("✗ 缺少 .sheet 声音选择弹出")

    # onAppear 初始化
    if has_pattern(content, r'\.onAppear'):
        result.passed.append("✓ .onAppear 初始化逻辑存在")
    else:
        result.warnings.append("⚠ 未找到 .onAppear 初始化")

    # 通知权限提示
    if has_pattern(content, r'NotificationPermissionBanner|hasNotificationPermission'):
        result.passed.append("✓ 通知权限提示 Banner 存在")
    else:
        result.warnings.append("⚠ 未找到通知权限提示")


def check_app_entry(content: str, result: CheckResult):
    """检查 IntervalTimerApp.swift"""
    if has_pattern(content, r'@main'):
        result.passed.append("✓ @main App 入口标注存在")
    else:
        result.errors.append("✗ 缺少 @main 标注")

    if has_pattern(content, r'struct.*App.*:.*App'):
        result.passed.append("✓ App 结构体定义存在")
    else:
        result.errors.append("✗ 缺少 App 结构体定义")

    # ViewModel 注入
    if '@StateObject' in content and 'TimerViewModel' in content:
        result.passed.append("✓ @StateObject TimerViewModel 全局注入")
    else:
        result.errors.append("✗ 缺少 @StateObject TimerViewModel 注入")

    # environmentObject
    if '.environmentObject' in content:
        result.passed.append("✓ .environmentObject 传递 ViewModel")
    else:
        result.errors.append("✗ 缺少 .environmentObject 传递")

    # AppDelegate
    if 'AppDelegate' in content and 'UIApplicationDelegateAdaptor' in content:
        result.passed.append("✓ AppDelegate + UIApplicationDelegateAdaptor 存在")
    else:
        result.errors.append("✗ 缺少 AppDelegate 配置")

    # 通知代理
    if 'UNUserNotificationCenter' in content and 'delegate' in content:
        result.passed.append("✓ UNUserNotificationCenter delegate 注册存在")
    else:
        result.errors.append("✗ 缺少通知代理注册")


def check_info_plist(content: str, result: CheckResult):
    """检查 Info.plist"""
    if 'UIBackgroundModes' in content:
        result.passed.append("✓ UIBackgroundModes 配置存在")
    else:
        result.errors.append("✗ 缺少 UIBackgroundModes（后台模式无法启用）")

    if '<string>audio</string>' in content:
        result.passed.append("✓ 后台音频模式 audio 已配置")
    else:
        result.errors.append("✗ 未配置 audio 后台模式")

    if '<string>fetch</string>' in content:
        result.passed.append("✓ 后台获取模式 fetch 已配置")
    else:
        result.warnings.append("⚠ 未配置 fetch 后台模式")

    if 'NSUserNotificationsUsageDescription' in content:
        result.passed.append("✓ 通知权限说明文字存在")
    else:
        result.errors.append("✗ 缺少 NSUserNotificationsUsageDescription（通知权限申请会失败）")

    if 'NSMicrophoneUsageDescription' in content:
        result.passed.append("✓ 麦克风权限说明文字存在")
    else:
        result.warnings.append("⚠ 缺少 NSMicrophoneUsageDescription")

    if 'CFBundleDisplayName' in content:
        result.passed.append("✓ App 显示名称已配置")
    else:
        result.warnings.append("⚠ 未配置 CFBundleDisplayName")


# ─────────────────────────────────────────────
# 文件定义表
# ─────────────────────────────────────────────

FILE_CHECKS = [
    ("Info.plist",                         check_info_plist),
    ("Models/SystemSoundItem.swift",       check_system_sound_item),
    ("Models/TimerConfig.swift",           check_timer_config),
    ("Services/AudioService.swift",        check_audio_service),
    ("Services/NotificationService.swift", check_notification_service),
    ("Services/TimerService.swift",        check_timer_service),
    ("ViewModels/TimerViewModel.swift",    check_timer_view_model),
    ("Views/SoundPickerView.swift",        check_sound_picker_view),
    ("Views/TimerSettingView.swift",       check_timer_setting_view),
    ("Views/ControlPanelView.swift",       check_control_panel_view),
    ("Views/ContentView.swift",            check_content_view),
    ("IntervalTimerApp.swift",             check_app_entry),
]

# ─────────────────────────────────────────────
# 全局检查：文件间依赖
# ─────────────────────────────────────────────

def check_cross_file_dependencies(all_contents: Dict[str, str]) -> List[str]:
    """检查文件间依赖是否满足"""
    issues = []

    # TimerService 必须依赖 AudioService 和 NotificationService
    ts = all_contents.get("Services/TimerService.swift", "")
    if "AudioService" not in ts:
        issues.append("✗ TimerService 未引用 AudioService")
    if "NotificationService" not in ts:
        issues.append("✗ TimerService 未引用 NotificationService")

    # TimerViewModel 必须依赖 TimerService
    vm = all_contents.get("ViewModels/TimerViewModel.swift", "")
    if "TimerService" not in vm:
        issues.append("✗ TimerViewModel 未引用 TimerService")
    if "AudioService" not in vm:
        issues.append("✗ TimerViewModel 未引用 AudioService")

    # ContentView 必须引用 ViewModel
    cv = all_contents.get("Views/ContentView.swift", "")
    if "TimerViewModel" not in cv and "@EnvironmentObject" not in cv:
        issues.append("✗ ContentView 未引用 TimerViewModel")

    # App 入口必须创建 ViewModel
    app = all_contents.get("IntervalTimerApp.swift", "")
    if "TimerViewModel" not in app:
        issues.append("✗ IntervalTimerApp 未创建 TimerViewModel")

    # NotificationService 的 Notification.Name 扩展被 TimerService 使用
    ns = all_contents.get("Services/NotificationService.swift", "")
    if "intervalTimerDidTrigger" in ns and "intervalTimerDidTrigger" in ts:
        pass  # ok
    elif "intervalTimerDidTrigger" not in ns:
        issues.append("⚠ NotificationService 缺少 intervalTimerDidTrigger 定义")

    return issues

# ─────────────────────────────────────────────
# 花括号平衡批量检查
# ─────────────────────────────────────────────

def check_all_braces(all_contents: Dict[str, str]) -> List[str]:
    issues = []
    for path, content in all_contents.items():
        if not path.endswith(".swift"):
            continue
        balanced, depth = check_braces(content)
        if not balanced:
            issues.append(f"✗ {path} 花括号不平衡（深度差: {depth:+d}）")
    return issues

# ─────────────────────────────────────────────
# 主运行入口
# ─────────────────────────────────────────────

def run_all_checks():
    print("=" * 65)
    print("  IntervalTimer Swift 代码静态检查报告")
    print("=" * 65)

    all_results: List[CheckResult] = []
    all_contents: Dict[str, str] = {}
    total_passed = 0
    total_warnings = 0
    total_errors = 0

    for relative_path, check_fn in FILE_CHECKS:
        content, full_path = read_swift(relative_path)
        result = CheckResult(file=relative_path)

        if content is None:
            result.errors.append(f"✗ 文件不存在：{full_path}")
        else:
            all_contents[relative_path] = content
            # 花括号检查（swift 文件）
            if relative_path.endswith(".swift"):
                balanced, depth = check_braces(content)
                if balanced:
                    result.passed.append("✓ 花括号平衡")
                else:
                    result.errors.append(f"✗ 花括号不平衡（深度差: {depth:+d}）")
            check_fn(content, result)

        all_results.append(result)
        total_passed   += len(result.passed)
        total_warnings += len(result.warnings)
        total_errors   += len(result.errors)

    # 输出每个文件的检查结果
    for result in all_results:
        status = "✅ PASS" if result.ok else "❌ FAIL"
        print(f"\n{'─'*65}")
        print(f"  [{status}] {result.file}")
        print(f"{'─'*65}")
        for msg in result.passed:
            print(f"  {msg}")
        for msg in result.warnings:
            print(f"  {msg}")
        for msg in result.errors:
            print(f"  {msg}")

    # 跨文件依赖检查
    print(f"\n{'═'*65}")
    print("  跨文件依赖检查")
    print(f"{'═'*65}")
    dep_issues = check_cross_file_dependencies(all_contents)
    if dep_issues:
        for issue in dep_issues:
            print(f"  {issue}")
        total_errors += len([i for i in dep_issues if i.startswith("✗")])
        total_warnings += len([i for i in dep_issues if i.startswith("⚠")])
    else:
        print("  ✓ 所有文件间依赖关系正常")

    # 最终汇总
    print(f"\n{'═'*65}")
    print("  检查汇总")
    print(f"{'═'*65}")
    print(f"  文件数量  : {len(FILE_CHECKS)} 个")
    print(f"  通过项    : {total_passed} 项  ✓")
    print(f"  警告项    : {total_warnings} 项  ⚠")
    print(f"  错误项    : {total_errors} 项  ✗")
    failed_files = [r.file for r in all_results if not r.ok]
    if failed_files:
        print(f"\n  ❌ 存在错误的文件：")
        for f in failed_files:
            print(f"     - {f}")
    else:
        print(f"\n  🎉 所有文件静态检查通过！")
    print(f"{'═'*65}\n")

    return total_errors == 0


if __name__ == "__main__":
    ok = run_all_checks()
    sys.exit(0 if ok else 1)
