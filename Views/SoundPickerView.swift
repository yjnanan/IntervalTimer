// SoundPickerView.swift
// IntervalTimer
//
// 系统声音选择列表页面
// 支持：按分类分组展示、搜索过滤、试听、选中高亮

import SwiftUI
import AudioToolbox

// MARK: - SoundPickerView

struct SoundPickerView: View {

    // MARK: - 环境与绑定

    @EnvironmentObject var viewModel: TimerViewModel
    @Environment(\.dismiss) private var dismiss

    // MARK: - 本地状态

    /// 搜索关键词
    @State private var searchText: String = ""

    /// 当前正在试听的声音 ID（高亮试听按钮）
    @State private var previewingID: SystemSoundID? = nil

    // MARK: - 计算属性

    /// 根据搜索词过滤后的分组数据
    var filteredGroups: [(category: String, items: [SystemSoundItem])] {
        if searchText.isEmpty {
            return SystemSoundItem.groupedSounds
        }
        return SystemSoundItem.groupedSounds.compactMap { group in
            let filtered = group.items.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
            }
            return filtered.isEmpty ? nil : (category: group.category, items: filtered)
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            List {
                // 无结果提示
                if filteredGroups.isEmpty {
                    Section {
                        HStack {
                            Spacer()
                            VStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .font(.largeTitle)
                                    .foregroundColor(.secondary)
                                Text("未找到相关声音")
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 20)
                            Spacer()
                        }
                    }
                }

                // 按分类展示
                ForEach(filteredGroups, id: \.category) { group in
                    Section {
                        ForEach(group.items) { sound in
                            SoundRow(
                                sound: sound,
                                isSelected: viewModel.selectedSound.id == sound.id,
                                isPreviewing: previewingID == sound.id,
                                onSelect: {
                                    viewModel.selectedSound = sound
                                    // 选中后短暂延迟关闭页面
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                        dismiss()
                                    }
                                },
                                onPreview: {
                                    handlePreview(sound)
                                }
                            )
                        }
                    } header: {
                        SectionHeaderView(
                            category: group.category,
                            count: group.items.count
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("选择系统声音")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "搜索声音名称..."
            )
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    // 当前选中声音提示
                    Text("已选：\(viewModel.selectedSound.name)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - 试听逻辑

    private func handlePreview(_ sound: SystemSoundItem) {
        previewingID = sound.id
        viewModel.previewSound(sound)

        // 2 秒后恢复试听按钮状态
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if previewingID == sound.id {
                previewingID = nil
            }
        }
    }
}

// MARK: - 声音列表行

private struct SoundRow: View {

    let sound: SystemSoundItem
    let isSelected: Bool
    let isPreviewing: Bool
    let onSelect: () -> Void
    let onPreview: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // 选中状态图标
            ZStack {
                Circle()
                    .fill(isSelected ? Color.accentColor : Color.clear)
                    .frame(width: 24, height: 24)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                }
            }

            // 声音名称
            VStack(alignment: .leading, spacing: 2) {
                Text(sound.name)
                    .font(.body)
                    .foregroundColor(isSelected ? .accentColor : .primary)
                    .fontWeight(isSelected ? .semibold : .regular)

                Text("ID: \(sound.id)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // 试听按钮
            Button(action: onPreview) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isPreviewing ? Color.orange.opacity(0.15) : Color.secondary.opacity(0.1))
                        .frame(width: 44, height: 32)
                    Image(systemName: isPreviewing ? "speaker.wave.2.fill" : "play.fill")
                        .font(.system(size: 13))
                        .foregroundColor(isPreviewing ? .orange : .secondary)
                        .symbolEffect(.bounce, value: isPreviewing)
                }
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 分类标题栏

private struct SectionHeaderView: View {

    let category: String
    let count: Int

    var categoryIcon: String {
        switch category {
        case SystemSoundItem.categoryMessage:  return "message.fill"
        case SystemSoundItem.categorySystem:   return "gear"
        case SystemSoundItem.categoryCalendar: return "calendar"
        case SystemSoundItem.categoryOther:    return "music.note"
        default: return "speaker.wave.2"
        }
    }

    var categoryColor: Color {
        switch category {
        case SystemSoundItem.categoryMessage:  return .blue
        case SystemSoundItem.categorySystem:   return .gray
        case SystemSoundItem.categoryCalendar: return .orange
        case SystemSoundItem.categoryOther:    return .purple
        default: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: categoryIcon)
                .foregroundColor(categoryColor)
                .font(.system(size: 13, weight: .semibold))
            Text(category)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.primary)
            Spacer()
            Text("\(count) 个")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - Preview

#Preview {
    SoundPickerView()
        .environmentObject(TimerViewModel())
}
