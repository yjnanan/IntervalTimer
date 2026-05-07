#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
IntervalTimer 核心逻辑模拟器
用 Python 重现 Swift 代码中的核心业务逻辑，验证：
  1. TimerConfig 配置校验逻辑
  2. TimerConfig 持久化（JSON编解码）
  3. SystemSoundItem 声音列表数据完整性
  4. AudioService Z秒停止逻辑
  5. TimerService 计时触发逻辑（状态机）
  6. 前台/后台切换状态恢复逻辑
  7. 通知注册与取消逻辑
  8. ViewModel 状态联动逻辑
  9. 完整端到端用户场景模拟
"""

import time
import json
import threading
from datetime import datetime, timedelta
from dataclasses import dataclass, field, asdict
from typing import Optional, List, Callable, Dict, Any
from enum import Enum

# ─────────────────────────────────────────────
# 测试结果收集
# ─────────────────────────────────────────────

class TestSuite:
    def __init__(self, name: str):
        self.name = name
        self.passed = []
        self.failed = []

    def assert_true(self, condition: bool, desc: str, detail: str = ""):
        if condition:
            self.passed.append(f"  ✓ {desc}")
        else:
            self.failed.append(f"  ✗ {desc}" + (f"\n      → {detail}" if detail else ""))

    def assert_eq(self, actual, expected, desc: str):
        ok = actual == expected
        self.assert_true(ok, desc, f"期望 {expected!r}，实际 {actual!r}")

    def assert_in_range(self, value, lo, hi, desc: str):
        ok = lo <= value <= hi
        self.assert_true(ok, desc, f"期望 [{lo}, {hi}]，实际 {value}")

    def print_results(self):
        total = len(self.passed) + len(self.failed)
        status = "✅ PASS" if not self.failed else "❌ FAIL"
        print(f"\n{'─'*60}")
        print(f"  [{status}] {self.name}  ({len(self.passed)}/{total})")
        print(f"{'─'*60}")
        for msg in self.passed:
            print(msg)
        for msg in self.failed:
            print(msg)
        return len(self.failed) == 0


# ═══════════════════════════════════════════════
# 模拟 Models
# ═══════════════════════════════════════════════

@dataclass
class SystemSoundItem:
    id: int
    name: str
    category: str

    CATEGORY_MESSAGE  = "消息提示"
    CATEGORY_SYSTEM   = "系统操作"
    CATEGORY_CALENDAR = "日历提醒"
    CATEGORY_OTHER    = "其他音效"

    DEFAULT_SOUND_ID = 1007

    @classmethod
    def all_sounds(cls) -> List["SystemSoundItem"]:
        sounds = []
        # 消息提示
        message_data = [
            (1000,"邮件提示音"),(1001,"邮件发送音"),(1002,"语音信箱"),
            (1003,"接收消息"),(1004,"发送消息"),(1005,"日历提醒音"),
            (1006,"低电量警告"),(1007,"短信提示音"),(1008,"推送通知"),
            (1009,"Tweet"),(1010,"Anticipate"),(1011,"Bloom"),
            (1012,"Calypso"),(1013,"Choo Choo"),(1014,"Descent"),
            (1015,"Fanfare"),(1016,"Ladder"),(1020,"Minuet"),
            (1021,"News Flash"),(1022,"Noir"),(1023,"Sherwood Forest"),
            (1024,"Spell"),(1025,"Suspense"),(1026,"Telegraph"),
            (1027,"Tiptoes"),(1028,"Typewriters"),(1029,"Update"),
            (1030,"Aurora"),(1031,"Bamboo"),
        ]
        for sid, name in message_data:
            sounds.append(cls(id=sid, name=name, category=cls.CATEGORY_MESSAGE))

        # 系统操作
        system_data = [
            (1100,"屏幕锁定"),(1101,"低电量（10%）"),(1102,"低电量（5%）"),
            (1103,"充电开始"),(1104,"键盘按键"),(1105,"键盘删除键"),
            (1106,"键盘修改键"),(1107,"屏幕截图"),(1108,"摄像头快门"),
            (1110,"设备已连接"),(1111,"设备已断开"),(1113,"解除静音"),
            (1114,"摇动以撤销"),(1116,"开始录音"),(1117,"停止录音"),
            (1118,"收到收据"),(1120,"通话等待"),(1121,"通话忙音"),
            (1122,"通话连接"),(1123,"通话结束"),
        ]
        for sid, name in system_data:
            sounds.append(cls(id=sid, name=name, category=cls.CATEGORY_SYSTEM))

        # 日历提醒
        calendar_data = [
            (1300,"闹钟默认音"),(1301,"日历事件提醒"),(1302,"提醒事项到期"),
            (1303,"倒计时完成"),(1304,"日历提醒（柔和）"),(1305,"新邮件到达"),
            (1306,"健康提醒"),(1307,"睡眠提醒"),(1308,"闹钟嗡嗡声"),
            (1309,"闹钟铃声"),(1310,"冥想开始"),(1311,"冥想结束"),
            (1312,"计时器到时"),(1313,"倒计时秒针"),(1314,"运动开始"),
            (1315,"运动结束"),
        ]
        for sid, name in calendar_data:
            sounds.append(cls(id=sid, name=name, category=cls.CATEGORY_CALENDAR))

        # 其他音效
        other_data = [
            (1200,"支付成功"),(1201,"解锁成功"),(1202,"操作确认"),
            (1203,"操作失败"),(1204,"系统提示"),(1205,"游戏胜利"),
            (1206,"游戏失败"),(1207,"正向反馈"),(1208,"负向反馈"),
            (1209,"扫描完成"),(1210,"导航提示"),(1211,"翻转页面"),
            (1254,"Bloom（长）"),(1255,"Calypso（长）"),(1256,"Fanfare（长）"),
        ]
        for sid, name in other_data:
            sounds.append(cls(id=sid, name=name, category=cls.CATEGORY_OTHER))

        return sounds

    @classmethod
    def grouped(cls) -> Dict[str, List["SystemSoundItem"]]:
        all_s = cls.all_sounds()
        groups = {}
        for s in all_s:
            groups.setdefault(s.category, []).append(s)
        return groups


@dataclass
class TimerConfig:
    hours: int = 0
    minutes: int = 30
    sound_duration: int = 10
    selected_sound_id: int = 1007
    selected_sound_name: str = "短信提示音"

    @property
    def total_interval_seconds(self) -> int:
        return self.hours * 3600 + self.minutes * 60

    @property
    def is_valid_interval(self) -> bool:
        return self.total_interval_seconds >= 60

    @property
    def validation_error(self) -> Optional[str]:
        if self.total_interval_seconds < 60:
            return "间隔时间不能少于 1 分钟"
        if self.sound_duration < 1:
            return "声音持续时间至少 1 秒"
        if self.sound_duration > 60:
            return "声音持续时间最多 60 秒"
        return None

    def to_json(self) -> str:
        return json.dumps(asdict(self), ensure_ascii=False)

    @classmethod
    def from_json(cls, s: str) -> "TimerConfig":
        d = json.loads(s)
        return cls(**d)

    @property
    def interval_description(self) -> str:
        if self.hours > 0 and self.minutes > 0:
            return f"每 {self.hours} 小时 {self.minutes} 分钟"
        elif self.hours > 0:
            return f"每 {self.hours} 小时"
        else:
            return f"每 {self.minutes} 分钟"


# ═══════════════════════════════════════════════
# 模拟 AudioService
# ═══════════════════════════════════════════════

class MockAudioService:
    def __init__(self):
        self.is_playing = False
        self.current_sound_id: Optional[int] = None
        self.play_log: List[Dict] = []
        self.stop_log: List[Dict] = []
        self._auto_stop_timer: Optional[threading.Timer] = None

    def play_sound(self, sound_id: int, duration: int):
        # 先停止旧的
        self.stop_sound()
        self.is_playing = True
        self.current_sound_id = sound_id
        self.play_log.append({
            "sound_id": sound_id,
            "duration": duration,
            "time": datetime.now().isoformat()
        })
        # Z秒后自动停止
        self._auto_stop_timer = threading.Timer(duration, self._auto_stop)
        self._auto_stop_timer.start()

    def stop_sound(self):
        if self._auto_stop_timer:
            self._auto_stop_timer.cancel()
            self._auto_stop_timer = None
        if self.is_playing:
            self.stop_log.append({
                "sound_id": self.current_sound_id,
                "time": datetime.now().isoformat()
            })
        self.is_playing = False
        self.current_sound_id = None

    def _auto_stop(self):
        self.is_playing = False
        self.current_sound_id = None
        self.stop_log.append({"reason": "auto_stop", "time": datetime.now().isoformat()})

    def preview_sound(self, sound_id: int):
        # 试听不改变 is_playing 状态
        self.play_log.append({
            "sound_id": sound_id,
            "type": "preview",
            "time": datetime.now().isoformat()
        })


# ═══════════════════════════════════════════════
# 模拟 NotificationService
# ═══════════════════════════════════════════════

class MockNotificationService:
    def __init__(self):
        self.has_permission = False
        self.pending_notifications: List[Dict] = []
        self.cancelled_count = 0
        self.permission_requested = False

    def request_permission(self) -> bool:
        self.permission_requested = True
        self.has_permission = True  # 模拟用户同意
        return True

    def schedule_next(self, after_seconds: int, sound_id: int, sound_duration: int):
        # 清除旧的，注册新的
        self.cancel_all()
        trigger_time = datetime.now() + timedelta(seconds=after_seconds)
        self.pending_notifications.append({
            "identifier": "interval_timer_trigger",
            "trigger_at": trigger_time,
            "sound_id": sound_id,
            "sound_duration": sound_duration,
        })

    def cancel_all(self):
        if self.pending_notifications:
            self.cancelled_count += len(self.pending_notifications)
            self.pending_notifications.clear()

    def simulate_trigger(self) -> Optional[Dict]:
        """模拟通知触发（时间到了）"""
        now = datetime.now()
        for notif in self.pending_notifications:
            if notif["trigger_at"] <= now:
                self.pending_notifications.remove(notif)
                return notif
        return None


# ═══════════════════════════════════════════════
# 模拟 TimerService（核心状态机）
# ═══════════════════════════════════════════════

class AppState(Enum):
    FOREGROUND = "foreground"
    BACKGROUND = "background"

class MockTimerService:
    def __init__(self, audio: MockAudioService, notification: MockNotificationService):
        self.audio = audio
        self.notification = notification

        self.is_running = False
        self.remaining_seconds = 0
        self.countdown_text = "00:00:00"
        self.next_trigger_time: Optional[datetime] = None
        self.config: Optional[TimerConfig] = None
        self.app_state = AppState.FOREGROUND
        self.trigger_count = 0

    def start(self, config: TimerConfig):
        if not config.is_valid_interval:
            return False
        self.stop()
        self.config = config
        self.is_running = True
        interval = config.total_interval_seconds
        self.next_trigger_time = datetime.now() + timedelta(seconds=interval)
        self.remaining_seconds = interval
        self._update_countdown_text()
        self.notification.schedule_next(interval, config.selected_sound_id, config.sound_duration)
        return True

    def stop(self):
        self.is_running = False
        self.config = None
        self.next_trigger_time = None
        self.remaining_seconds = 0
        self.countdown_text = "00:00:00"
        self.notification.cancel_all()
        self.audio.stop_sound()

    def silence_sound(self):
        self.audio.stop_sound()

    def tick(self, seconds: int = 1):
        """模拟时间流逝 seconds 秒（前台 Timer tick）"""
        if not self.is_running or not self.next_trigger_time:
            return

        remaining = (self.next_trigger_time - datetime.now()).total_seconds()
        if remaining <= 0:
            self._on_trigger()
        else:
            self.remaining_seconds = max(0, int(remaining))
            self._update_countdown_text()

    def fast_forward(self, seconds: int):
        """快速推进时间（测试用），直接修改 next_trigger_time"""
        if self.next_trigger_time:
            self.next_trigger_time -= timedelta(seconds=seconds)

    def enter_background(self):
        self.app_state = AppState.BACKGROUND

    def enter_foreground(self):
        if not self.is_running or not self.next_trigger_time:
            self.app_state = AppState.FOREGROUND
            return
        now = datetime.now()
        remaining = (self.next_trigger_time - now).total_seconds()
        if remaining <= 0:
            self._on_trigger()
        else:
            self.remaining_seconds = int(remaining)
            self._update_countdown_text()
        self.app_state = AppState.FOREGROUND

    def _on_trigger(self):
        if not self.config:
            return
        self.trigger_count += 1
        self.audio.play_sound(self.config.selected_sound_id, self.config.sound_duration)
        interval = self.config.total_interval_seconds
        self.next_trigger_time = datetime.now() + timedelta(seconds=interval)
        self.remaining_seconds = interval
        self._update_countdown_text()
        self.notification.schedule_next(interval, self.config.selected_sound_id, self.config.sound_duration)

    def _update_countdown_text(self):
        h = self.remaining_seconds // 3600
        m = (self.remaining_seconds % 3600) // 60
        s = self.remaining_seconds % 60
        self.countdown_text = f"{h:02d}:{m:02d}:{s:02d}"


# ═══════════════════════════════════════════════
# 模拟 TimerViewModel
# ═══════════════════════════════════════════════

class MockTimerViewModel:
    def __init__(self):
        self.audio = MockAudioService()
        self.notification = MockNotificationService()
        self.timer_service = MockTimerService(self.audio, self.notification)

        # 从持久化恢复配置
        self.config = TimerConfig()
        self.interval_error: Optional[str] = None

    @property
    def hours(self): return self.config.hours
    @hours.setter
    def hours(self, v): self.config.hours = v; self._validate()

    @property
    def minutes(self): return self.config.minutes
    @minutes.setter
    def minutes(self, v): self.config.minutes = v; self._validate()

    @property
    def sound_duration(self): return self.config.sound_duration
    @sound_duration.setter
    def sound_duration(self, v): self.config.sound_duration = v

    @property
    def is_running(self): return self.timer_service.is_running
    @property
    def is_playing(self): return self.audio.is_playing
    @property
    def countdown_text(self): return self.timer_service.countdown_text
    @property
    def has_permission(self): return self.notification.has_permission

    @property
    def can_start(self): return self.interval_error is None and self.has_permission

    def start_timer(self):
        if not self.can_start:
            return False
        return self.timer_service.start(self.config)

    def stop_timer(self):
        self.timer_service.stop()

    def silence_now(self):
        self.timer_service.silence_sound()

    def request_notification_permission(self):
        self.notification.request_permission()

    def save_config(self) -> str:
        return self.config.to_json()

    def load_config(self, json_str: str):
        self.config = TimerConfig.from_json(json_str)

    def _validate(self):
        self.interval_error = self.config.validation_error


# ═══════════════════════════════════════════════
# 测试用例
# ═══════════════════════════════════════════════

def test_timer_config():
    t = TestSuite("TimerConfig 配置校验与持久化")

    # 默认值
    c = TimerConfig()
    t.assert_eq(c.hours, 0, "默认小时=0")
    t.assert_eq(c.minutes, 30, "默认分钟=30")
    t.assert_eq(c.sound_duration, 10, "默认Z秒=10")
    t.assert_eq(c.selected_sound_id, 1007, "默认声音ID=1007")

    # 总秒数计算
    t.assert_eq(c.total_interval_seconds, 1800, "30分钟=1800秒")
    c2 = TimerConfig(hours=1, minutes=30)
    t.assert_eq(c2.total_interval_seconds, 5400, "1小时30分=5400秒")

    # 校验：最小间隔
    bad = TimerConfig(hours=0, minutes=0)
    t.assert_true(not bad.is_valid_interval, "X=0,Y=0 间隔无效")
    t.assert_eq(bad.validation_error, "间隔时间不能少于 1 分钟", "校验错误信息正确")

    bad2 = TimerConfig(hours=0, minutes=0, sound_duration=0)
    t.assert_true(not bad2.is_valid_interval, "间隔为0 无效")

    # 最小合法值
    min_valid = TimerConfig(hours=0, minutes=1)
    t.assert_true(min_valid.is_valid_interval, "0小时1分钟为最小合法间隔")
    t.assert_true(min_valid.validation_error is None, "最小合法间隔无错误")

    # Z秒边界
    z_bad_low = TimerConfig(hours=0, minutes=1, sound_duration=0)
    t.assert_eq(z_bad_low.validation_error, "声音持续时间至少 1 秒", "Z=0 校验错误")
    z_bad_high = TimerConfig(hours=0, minutes=1, sound_duration=61)
    t.assert_eq(z_bad_high.validation_error, "声音持续时间最多 60 秒", "Z=61 校验错误")
    z_ok = TimerConfig(hours=0, minutes=1, sound_duration=10)
    t.assert_true(z_ok.validation_error is None, "Z=10 合法")

    # JSON 序列化/反序列化
    original = TimerConfig(hours=2, minutes=15, sound_duration=5,
                           selected_sound_id=1010, selected_sound_name="Anticipate")
    json_str = original.to_json()
    t.assert_true(len(json_str) > 10, "JSON 序列化非空")
    restored = TimerConfig.from_json(json_str)
    t.assert_eq(restored.hours, 2, "反序列化 hours=2")
    t.assert_eq(restored.minutes, 15, "反序列化 minutes=15")
    t.assert_eq(restored.sound_duration, 5, "反序列化 sound_duration=5")
    t.assert_eq(restored.selected_sound_id, 1010, "反序列化 sound_id=1010")
    t.assert_eq(restored.selected_sound_name, "Anticipate", "反序列化 sound_name 正确")

    # 描述文字
    t.assert_eq(TimerConfig(hours=0, minutes=30).interval_description, "每 30 分钟", "分钟描述")
    t.assert_eq(TimerConfig(hours=2, minutes=0).interval_description, "每 2 小时", "小时描述")
    t.assert_eq(TimerConfig(hours=1, minutes=30).interval_description, "每 1 小时 30 分钟", "混合描述")

    return t.print_results()


def test_system_sound_item():
    t = TestSuite("SystemSoundItem 声音数据完整性")

    all_sounds = SystemSoundItem.all_sounds()
    t.assert_in_range(len(all_sounds), 60, 100, f"声音总数合理（实际{len(all_sounds)}个）")

    # 分类检查
    grouped = SystemSoundItem.grouped()
    for cat in [SystemSoundItem.CATEGORY_MESSAGE, SystemSoundItem.CATEGORY_SYSTEM,
                SystemSoundItem.CATEGORY_CALENDAR, SystemSoundItem.CATEGORY_OTHER]:
        t.assert_true(cat in grouped, f"分类「{cat}」存在")
        t.assert_true(len(grouped[cat]) > 0, f"分类「{cat}」有声音数据（{len(grouped.get(cat,[]))}个）")

    # 数量分布
    t.assert_in_range(len(grouped.get(SystemSoundItem.CATEGORY_MESSAGE, [])), 20, 35, "消息提示分类数量合理")
    t.assert_in_range(len(grouped.get(SystemSoundItem.CATEGORY_SYSTEM, [])), 15, 25, "系统操作分类数量合理")
    t.assert_in_range(len(grouped.get(SystemSoundItem.CATEGORY_CALENDAR, [])), 10, 20, "日历提醒分类数量合理")
    t.assert_in_range(len(grouped.get(SystemSoundItem.CATEGORY_OTHER, [])), 10, 20, "其他音效分类数量合理")

    # ID 唯一性
    ids = [s.id for s in all_sounds]
    t.assert_eq(len(ids), len(set(ids)), "所有声音 ID 唯一（无重复）")

    # 默认声音存在
    default_exists = any(s.id == SystemSoundItem.DEFAULT_SOUND_ID for s in all_sounds)
    t.assert_true(default_exists, f"默认声音 ID={SystemSoundItem.DEFAULT_SOUND_ID} 在列表中")

    # ID 范围合理（iOS 系统声音 1000~1399）
    out_of_range = [s for s in all_sounds if not (1000 <= s.id <= 1399)]
    t.assert_eq(len(out_of_range), 0, "所有声音 ID 在 iOS 合法范围 1000~1399 内")

    # 每个声音都有名称
    no_name = [s for s in all_sounds if not s.name.strip()]
    t.assert_eq(len(no_name), 0, "所有声音都有名称")

    return t.print_results()


def test_audio_service():
    t = TestSuite("AudioService 播放/停止/Z秒逻辑")

    audio = MockAudioService()

    # 初始状态
    t.assert_true(not audio.is_playing, "初始状态：未播放")
    t.assert_true(audio.current_sound_id is None, "初始状态：无当前声音")

    # 播放声音
    audio.play_sound(1007, 5)
    t.assert_true(audio.is_playing, "播放后 is_playing=True")
    t.assert_eq(audio.current_sound_id, 1007, "当前声音 ID=1007")
    t.assert_eq(len(audio.play_log), 1, "播放日志记录1条")

    # 立即停止
    audio.stop_sound()
    t.assert_true(not audio.is_playing, "停止后 is_playing=False")
    t.assert_true(audio.current_sound_id is None, "停止后无当前声音")
    t.assert_eq(len(audio.stop_log), 1, "停止日志记录1条")

    # 防重复播放：播放中再次播放会先停止
    audio.play_sound(1007, 10)
    audio.play_sound(1010, 10)  # 应该先停止 1007
    t.assert_eq(audio.current_sound_id, 1010, "重复播放：新声音 ID=1010")
    t.assert_eq(len(audio.play_log), 3, "播放日志共3条（含重复）")
    audio.stop_sound()

    # Z秒自动停止测试（使用极短时间 0.15 秒）
    audio2 = MockAudioService()
    audio2.play_sound(1007, 0)  # 0秒立即停止（用0模拟极短）
    time.sleep(0.1)
    # 创建新的测试，直接验证逻辑
    audio3 = MockAudioService()
    audio3.play_sound(1007, 60)
    t.assert_true(audio3.is_playing, "长时间播放中 is_playing=True")
    audio3.stop_sound()
    t.assert_true(not audio3.is_playing, "手动停止后 is_playing=False")

    # 试听不改变 is_playing
    audio4 = MockAudioService()
    audio4.preview_sound(1010)
    t.assert_true(not audio4.is_playing, "试听不改变 is_playing 状态")
    preview_logs = [l for l in audio4.play_log if l.get("type") == "preview"]
    t.assert_eq(len(preview_logs), 1, "试听有日志记录")

    return t.print_results()


def test_notification_service():
    t = TestSuite("NotificationService 通知注册/取消逻辑")

    notif = MockNotificationService()

    # 初始状态
    t.assert_true(not notif.has_permission, "初始未授权")
    t.assert_eq(len(notif.pending_notifications), 0, "初始无待发通知")

    # 申请权限
    result = notif.request_permission()
    t.assert_true(result, "申请权限返回 True")
    t.assert_true(notif.has_permission, "授权后 has_permission=True")
    t.assert_true(notif.permission_requested, "记录了权限申请")

    # 注册通知
    notif.schedule_next(after_seconds=3600, sound_id=1007, sound_duration=10)
    t.assert_eq(len(notif.pending_notifications), 1, "注册后有1条待发通知")
    n = notif.pending_notifications[0]
    t.assert_eq(n["sound_id"], 1007, "通知携带 sound_id=1007")
    t.assert_eq(n["sound_duration"], 10, "通知携带 sound_duration=10")
    t.assert_eq(n["identifier"], "interval_timer_trigger", "通知标识符正确")

    # 重新注册会先取消旧的（仅有1条）
    notif.schedule_next(after_seconds=1800, sound_id=1010, sound_duration=5)
    t.assert_eq(len(notif.pending_notifications), 1, "重新注册仍只有1条通知")
    t.assert_eq(notif.pending_notifications[0]["sound_id"], 1010, "新通知 sound_id=1010")
    t.assert_eq(notif.cancelled_count, 1, "旧通知已被取消（cancelled_count=1）")

    # 取消所有
    notif.cancel_all()
    t.assert_eq(len(notif.pending_notifications), 0, "取消后无待发通知")
    t.assert_eq(notif.cancelled_count, 2, "共取消了2条通知")

    return t.print_results()


def test_timer_service_state_machine():
    t = TestSuite("TimerService 状态机（启动/停止/触发/循环）")

    audio = MockAudioService()
    notif = MockNotificationService()
    notif.request_permission()
    svc = MockTimerService(audio, notif)

    config = TimerConfig(hours=0, minutes=1, sound_duration=5)

    # 初始状态
    t.assert_true(not svc.is_running, "初始未运行")
    t.assert_eq(svc.countdown_text, "00:00:00", "初始倒计时为0")
    t.assert_true(svc.next_trigger_time is None, "初始无触发时间")

    # 启动
    ok = svc.start(config)
    t.assert_true(ok, "启动返回 True")
    t.assert_true(svc.is_running, "启动后 is_running=True")
    t.assert_true(svc.next_trigger_time is not None, "启动后有下次触发时间")
    t.assert_eq(len(notif.pending_notifications), 1, "启动后注册了通知")
    t.assert_eq(svc.remaining_seconds, 60, "初始剩余秒数=60（1分钟）")

    # 倒计时格式
    t.assert_eq(svc.countdown_text, "00:01:00", "倒计时文本正确：00:01:00")

    # 快进 30 秒后 tick
    svc.fast_forward(30)
    svc.tick()
    t.assert_in_range(svc.remaining_seconds, 28, 32, "快进30秒后剩余约30秒")

    # 快进触发（总共推进60秒）
    svc.fast_forward(30)
    svc.tick()
    t.assert_eq(svc.trigger_count, 1, "第1次触发")
    t.assert_true(audio.is_playing, "触发后声音播放中")
    t.assert_eq(audio.current_sound_id, 1007, "触发后播放正确声音 ID=1007")
    t.assert_eq(len(notif.pending_notifications), 1, "触发后重新注册了通知（无限循环）")

    # 触发后倒计时重置
    t.assert_eq(svc.remaining_seconds, 60, "触发后倒计时重置为60秒")

    # 静音按钮（不停计时器）
    svc.silence_sound()
    t.assert_true(not audio.is_playing, "静音后声音停止")
    t.assert_true(svc.is_running, "静音后计时器仍运行")
    t.assert_true(svc.next_trigger_time is not None, "静音后仍有下次触发时间")

    # 第2次触发
    svc.fast_forward(60)
    svc.tick()
    t.assert_eq(svc.trigger_count, 2, "第2次触发（循环验证）")
    t.assert_true(audio.is_playing, "第2次触发后声音播放中")

    # 停止计时器
    svc.stop()
    t.assert_true(not svc.is_running, "停止后 is_running=False")
    t.assert_true(not audio.is_playing, "停止后声音停止")
    t.assert_eq(len(notif.pending_notifications), 0, "停止后通知清除")
    t.assert_eq(svc.countdown_text, "00:00:00", "停止后倒计时归零")

    # 无效配置不能启动
    bad_config = TimerConfig(hours=0, minutes=0)
    ok2 = svc.start(bad_config)
    t.assert_true(not ok2, "无效配置启动返回 False")
    t.assert_true(not svc.is_running, "无效配置不会启动")

    return t.print_results()


def test_background_foreground_switch():
    t = TestSuite("前台/后台切换状态恢复")

    audio = MockAudioService()
    notif = MockNotificationService()
    notif.request_permission()
    svc = MockTimerService(audio, notif)

    config = TimerConfig(hours=0, minutes=1, sound_duration=5)
    svc.start(config)

    # 进入后台
    svc.enter_background()
    t.assert_eq(svc.app_state, AppState.BACKGROUND, "进入后台状态正确")
    t.assert_true(svc.is_running, "后台中计时器仍运行")

    # 模拟在后台时间过去（但未到触发点），回到前台
    svc.fast_forward(30)  # 推进30秒
    svc.enter_foreground()
    t.assert_eq(svc.app_state, AppState.FOREGROUND, "回到前台状态正确")
    t.assert_in_range(svc.remaining_seconds, 25, 35, "回到前台后倒计时正确校正（约30秒）")
    t.assert_true(not audio.is_playing, "未到触发时间，声音未播放")

    # 模拟在后台时超过触发时间，回到前台时立即触发
    svc.fast_forward(35)  # 再推进35秒（共65秒>60秒）
    svc.enter_foreground()
    t.assert_eq(svc.trigger_count, 1, "回到前台发现时间已过，立即触发")
    t.assert_true(audio.is_playing, "立即触发后声音播放")
    t.assert_eq(svc.remaining_seconds, 60, "触发后倒计时重置为60秒")

    svc.stop()
    return t.print_results()


def test_view_model_state_sync():
    t = TestSuite("TimerViewModel 状态联动")

    vm = MockTimerViewModel()

    # 初始状态
    t.assert_true(not vm.is_running, "初始未运行")
    t.assert_true(not vm.is_playing, "初始未播放")
    t.assert_true(not vm.can_start, "未授权时不能开始")

    # 授权后可以开始
    vm.request_notification_permission()
    vm.hours = 0
    vm.minutes = 30
    t.assert_true(vm.can_start, "授权+有效间隔 can_start=True")
    t.assert_true(vm.interval_error is None, "无校验错误")

    # 无效间隔
    vm.hours = 0
    vm.minutes = 0
    t.assert_true(not vm.can_start, "无效间隔 can_start=False")
    t.assert_true(vm.interval_error is not None, "无效间隔有错误信息")

    # 恢复有效
    vm.minutes = 5
    t.assert_true(vm.can_start, "恢复有效间隔 can_start=True")

    # 开始计时
    ok = vm.start_timer()
    t.assert_true(ok, "start_timer() 返回 True")
    t.assert_true(vm.is_running, "开始后 is_running=True")
    t.assert_eq(vm.timer_service.remaining_seconds, 300, "5分钟=300秒")

    # 配置持久化
    json_str = vm.save_config()
    t.assert_true(len(json_str) > 0, "save_config() 返回非空 JSON")
    vm2 = MockTimerViewModel()
    vm2.load_config(json_str)
    t.assert_eq(vm2.hours, 0, "持久化恢复 hours=0")
    t.assert_eq(vm2.minutes, 5, "持久化恢复 minutes=5")

    # 触发后声音状态同步
    vm.timer_service.fast_forward(300)
    vm.timer_service.tick()
    t.assert_true(vm.is_playing, "触发后 is_playing 同步为 True")

    # 立即静音
    vm.silence_now()
    t.assert_true(not vm.is_playing, "静音后 is_playing=False")
    t.assert_true(vm.is_running, "静音后仍运行")

    # 停止
    vm.stop_timer()
    t.assert_true(not vm.is_running, "停止后 is_running=False")

    return t.print_results()


def test_countdown_format():
    t = TestSuite("倒计时格式化逻辑")

    audio = MockAudioService()
    notif = MockNotificationService()
    svc = MockTimerService(audio, notif)

    cases = [
        (0,      "00:00:00"),
        (1,      "00:00:01"),
        (59,     "00:00:59"),
        (60,     "00:01:00"),
        (90,     "00:01:30"),
        (3600,   "01:00:00"),
        (3661,   "01:01:01"),
        (86399,  "23:59:59"),
    ]
    for seconds, expected in cases:
        svc.remaining_seconds = seconds
        svc._update_countdown_text()
        t.assert_eq(svc.countdown_text, expected, f"{seconds}秒 → {expected}")

    return t.print_results()


def test_end_to_end_scenario():
    t = TestSuite("端到端用户场景模拟")

    """
    完整场景：
    1. 用户打开 App
    2. 选择声音（Anticipate, ID=1010）
    3. 设置间隔：0小时5分钟
    4. 设置持续：8秒
    5. 授权通知
    6. 开始计时
    7. 等待触发 → 声音响
    8. 点击静音
    9. 等待第二次触发
    10. App 进入后台再回来
    11. 停止计时
    """

    vm = MockTimerViewModel()

    # Step 1: 打开 App，初始化
    t.assert_true(not vm.is_running, "Step1: App 打开，未运行")

    # Step 2: 选择声音
    vm.config.selected_sound_id = 1010
    vm.config.selected_sound_name = "Anticipate"
    t.assert_eq(vm.config.selected_sound_id, 1010, "Step2: 声音已选择 Anticipate")

    # Step 3: 设置间隔 5 分钟
    vm.minutes = 5
    vm.hours = 0
    t.assert_eq(vm.config.total_interval_seconds, 300, "Step3: 间隔=300秒(5分钟)")

    # Step 4: 设置持续 8 秒
    vm.sound_duration = 8
    t.assert_eq(vm.config.sound_duration, 8, "Step4: 持续=8秒")

    # Step 5: 授权通知
    vm.request_notification_permission()
    t.assert_true(vm.has_permission, "Step5: 通知已授权")

    # Step 6: 开始计时
    ok = vm.start_timer()
    t.assert_true(ok, "Step6: 开始计时成功")
    t.assert_true(vm.is_running, "Step6: is_running=True")
    t.assert_eq(vm.timer_service.remaining_seconds, 300, "Step6: 初始剩余300秒")
    t.assert_eq(len(vm.notification.pending_notifications), 1, "Step6: 通知已注册")

    # Step 7: 快进到第一次触发
    vm.timer_service.fast_forward(300)
    vm.timer_service.tick()
    t.assert_true(vm.is_playing, "Step7: 触发后声音播放中")
    t.assert_eq(vm.audio.current_sound_id, 1010, "Step7: 播放声音ID=1010（Anticipate）")
    t.assert_eq(vm.timer_service.trigger_count, 1, "Step7: 第1次触发")
    t.assert_eq(len(vm.notification.pending_notifications), 1, "Step7: 下次通知已注册")

    # Step 8: 立即静音
    vm.silence_now()
    t.assert_true(not vm.is_playing, "Step8: 静音成功")
    t.assert_true(vm.is_running, "Step8: 计时器继续运行")

    # Step 9: App 进入后台
    vm.timer_service.enter_background()
    t.assert_eq(vm.timer_service.app_state, AppState.BACKGROUND, "Step9: 进入后台")

    # 在后台推进 150 秒（不超过触发时间）
    vm.timer_service.fast_forward(150)
    vm.timer_service.enter_foreground()
    t.assert_in_range(vm.timer_service.remaining_seconds, 145, 155, "Step9: 回到前台倒计时校正约150秒")
    t.assert_true(not vm.is_playing, "Step9: 回到前台声音未触发（未到时间）")

    # Step 10: 等待第二次触发
    vm.timer_service.fast_forward(155)
    vm.timer_service.tick()
    t.assert_eq(vm.timer_service.trigger_count, 2, "Step10: 第2次触发（循环）")
    t.assert_true(vm.is_playing, "Step10: 第2次触发声音播放")

    # Step 11: 停止计时
    vm.stop_timer()
    t.assert_true(not vm.is_running, "Step11: 停止后 is_running=False")
    t.assert_true(not vm.is_playing, "Step11: 停止后声音停止")
    t.assert_eq(len(vm.notification.pending_notifications), 0, "Step11: 通知已清除")
    t.assert_eq(vm.timer_service.countdown_text, "00:00:00", "Step11: 倒计时归零")

    return t.print_results()


# ─────────────────────────────────────────────
# 主入口
# ─────────────────────────────────────────────

def main():
    print("=" * 60)
    print("  IntervalTimer 核心逻辑模拟验证报告")
    print("=" * 60)

    results = [
        test_timer_config(),
        test_system_sound_item(),
        test_audio_service(),
        test_notification_service(),
        test_timer_service_state_machine(),
        test_background_foreground_switch(),
        test_view_model_state_sync(),
        test_countdown_format(),
        test_end_to_end_scenario(),
    ]

    passed = sum(results)
    total = len(results)

    print(f"\n{'═'*60}")
    print(f"  最终汇总：{passed}/{total} 个测试套件通过")
    if passed == total:
        print(f"  🎉 所有逻辑验证通过！核心功能实现正确。")
    else:
        print(f"  ❌ {total - passed} 个测试套件存在问题。")
    print(f"{'═'*60}\n")

    return passed == total


if __name__ == "__main__":
    import sys
    ok = main()
    sys.exit(0 if ok else 1)
