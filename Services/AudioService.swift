// AudioService.swift
// IntervalTimer
//
// 音频服务：播放系统声音 + Z秒后自动停止 + 后台音频保活
// 使用 AudioToolbox 播放系统声音 ID
// 使用 AVFoundation 的 AVAudioSession 保持后台音频会话

import AudioToolbox
import AVFoundation
import Foundation

// MARK: - AudioService

final class AudioService: ObservableObject {

    // MARK: - Published 状态
    @Published private(set) var isPlaying: Bool = false

    // MARK: - 私有属性

    /// 用于可取消的 Z 秒自动停止定时器
    private var autoStopWorkItem: DispatchWorkItem?

    /// AVAudioPlayer 用于后台保活（播放静音文件保持 AudioSession 激活）
    private var silentPlayer: AVAudioPlayer?

    /// 当前正在播放的声音 ID
    private var currentSoundID: SystemSoundID?

    // MARK: - 初始化

    init() {
        setupAudioSession()
    }

    // MARK: - 公开方法

    /// 播放指定系统声音，并在 duration 秒后自动停止
    /// - Parameters:
    ///   - soundID: 系统声音 ID
    ///   - duration: 持续秒数（Z 秒）
    func playSound(id soundID: SystemSoundID, duration: Int) {
        // 若当前正在播放，先停止旧的
        stopSound()

        currentSoundID = soundID
        isPlaying = true

        // 激活音频会话（保证后台可以发声）
        activateAudioSession()

        // 播放系统声音
        playSoundLoop(id: soundID, duration: duration)

        // 启动 Z 秒后自动停止
        scheduleAutoStop(after: duration)
    }

    /// 立即停止声音（用户点击"立即静音"时调用）
    func stopSound() {
        // 取消自动停止定时器
        autoStopWorkItem?.cancel()
        autoStopWorkItem = nil

        // 停止静音保活播放器
        silentPlayer?.stop()

        // 更新状态
        isPlaying = false
        currentSoundID = nil

        // 停用音频会话
        deactivateAudioSession()
    }

    /// 试听声音（预览用，播放约 2 秒）
    func previewSound(id soundID: SystemSoundID) {
        // 试听不影响主计时器的播放状态
        // 单独触发系统声音，不改变 isPlaying
        AudioServicesPlaySystemSound(soundID)
    }

    // MARK: - 私有方法

    /// 配置 AVAudioSession，设置为后台播放模式
    private func setupAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playback,
                mode: .default,
                options: [.mixWithOthers]
            )
        } catch {
            print("[AudioService] 配置 AudioSession 失败: \(error.localizedDescription)")
        }
    }

    /// 激活音频会话
    private func activateAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            // 启动静音保活播放器，防止后台被杀死
            startSilentPlayer()
        } catch {
            print("[AudioService] 激活 AudioSession 失败: \(error.localizedDescription)")
        }
    }

    /// 停用音频会话
    private func deactivateAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            print("[AudioService] 停用 AudioSession 失败: \(error.localizedDescription)")
        }
    }

    /// 启动静音音频保活（循环播放一个极短的静音文件，维持 AVAudioSession 激活）
    private func startSilentPlayer() {
        // 动态生成静音 PCM 数据（16位，44100Hz，0.1秒）
        guard let silentData = generateSilentAudioData() else { return }
        do {
            silentPlayer = try AVAudioPlayer(data: silentData)
            silentPlayer?.numberOfLoops = -1   // 无限循环
            silentPlayer?.volume = 0.0          // 音量为0
            silentPlayer?.play()
        } catch {
            print("[AudioService] 静音保活播放器创建失败: \(error.localizedDescription)")
        }
    }

    /// 生成一段静音的 WAV 音频数据（用于后台保活）
    private func generateSilentAudioData() -> Data? {
        let sampleRate: UInt32 = 44100
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let numSamples: UInt32 = sampleRate / 10  // 0.1 秒

        let dataSize = numSamples * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let fileSize = 44 + dataSize  // WAV header(44字节) + 数据

        var wav = Data()

        // RIFF header
        wav.append(contentsOf: "RIFF".utf8)
        wav.append(contentsOf: withUnsafeBytes(of: (fileSize - 8).littleEndian) { Array($0) })
        wav.append(contentsOf: "WAVE".utf8)

        // fmt chunk
        wav.append(contentsOf: "fmt ".utf8)
        wav.append(contentsOf: withUnsafeBytes(of: UInt32(16).littleEndian) { Array($0) })   // chunk size
        wav.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) })    // PCM
        wav.append(contentsOf: withUnsafeBytes(of: numChannels.littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: sampleRate.littleEndian) { Array($0) })
        let byteRate = sampleRate * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        wav.append(contentsOf: withUnsafeBytes(of: byteRate.littleEndian) { Array($0) })
        let blockAlign = numChannels * (bitsPerSample / 8)
        wav.append(contentsOf: withUnsafeBytes(of: blockAlign.littleEndian) { Array($0) })
        wav.append(contentsOf: withUnsafeBytes(of: bitsPerSample.littleEndian) { Array($0) })

        // data chunk
        wav.append(contentsOf: "data".utf8)
        wav.append(contentsOf: withUnsafeBytes(of: dataSize.littleEndian) { Array($0) })
        wav.append(contentsOf: Data(count: Int(dataSize)))  // 静音数据全0

        return wav
    }

    /// 循环播放系统声音直到超时（系统声音本身较短，需要在 duration 内持续播放）
    private func playSoundLoop(id soundID: SystemSoundID, duration: Int) {
        AudioServicesPlaySystemSound(soundID)

        // 若 duration > 3 秒，则每隔 2.5 秒重复播放（模拟持续提醒）
        if duration > 3 {
            let repeatCount = max(0, (duration - 1) / 3)
            for i in 1...repeatCount {
                let delay = Double(i) * 2.5
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self = self, self.isPlaying, self.currentSoundID == soundID else { return }
                    AudioServicesPlaySystemSound(soundID)
                }
            }
        }
    }

    /// 调度 Z 秒后自动停止
    private func scheduleAutoStop(after seconds: Int) {
        let workItem = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async {
                self?.stopSound()
            }
        }
        autoStopWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + .seconds(seconds),
            execute: workItem
        )
    }
}
