import SwiftUI
import PhotosUI
import UIKit
import CoreGraphics

/// Clip context passed in when AI 仿色 is opened from the editor.
struct AIGradeSource {
    let videoURL: URL
    let stats: ClipStats
}

struct AIGradeView: View {
    let source: AIGradeSource?
    var onApply: ((FilmProfile) -> Void)?

    @EnvironmentObject private var store: ProfileStore
    @Environment(\.dismiss) private var dismiss

    // ① AI 读懂画面 · 智能推荐
    @State private var analyzingScene = false
    @State private var sceneDone = false
    @State private var sceneTags: [String] = []
    @State private var recommendations: [AIRecommendation] = []
    @State private var insightLine = ""

    // ② AI 参考仿色
    @State private var imageItem: PhotosPickerItem?
    @State private var videoItem: PhotosPickerItem?
    @State private var buildingRef = false
    @State private var refError: String?
    @State private var refProfile: FilmProfile?
    @State private var refSourceLabel = ""
    @State private var savedToStore = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if source != nil {
                        recommendSection
                    } else {
                        hintCard
                    }
                    referenceSection
                }
                .padding(18)
                .padding(.bottom, 44)
            }
        }
        .navigationTitle("AI 仿色")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar(.visible, for: .navigationBar)
        .task { await runSceneAnalysis() }
        .onChange(of: imageItem) { newItem in
            guard let newItem else { return }
            handleReferenceImage(newItem)
        }
        .onChange(of: videoItem) { newItem in
            guard let newItem else { return }
            handleReferenceVideo(newItem)
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundColor(Theme.accent)
                Text("AI 仿色")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
            }
            Text("AI 看懂你的视频，自动从 17 部经典影片里挑出最合拍的色调；或者给它 1 张参考图 / 1 段参考视频，它就能拆出专属 LUT。全部在手机本地完成，不上传任何画面。")
                .font(.subheadline)
                .foregroundColor(Theme.textSecondary)
                .lineSpacing(3)
        }
    }

    private var hintCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Theme.accent)
            Text("想看 AI 智能推荐？回到首页选一段视频，在调色台里点「AI 仿色」即可。这里可以先玩 AI 参考仿色。")
                .font(.caption)
                .foregroundColor(Theme.textSecondary)
                .lineSpacing(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardBorder, lineWidth: 1))
    }

    // MARK: - ① Scene-aware recommendation

    private var recommendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("① AI 看懂画面 · 智能推荐", icon: "eye")
            if analyzingScene {
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.accent)
                    Text("AI 正在看画面…")
                        .font(.subheadline)
                        .foregroundColor(Theme.textSecondary)
                }
                .padding(.vertical, 16)
            } else if sceneDone {
                if !sceneTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(sceneTags, id: \.self) { tag in
                                Text(tag)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Theme.accent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(Theme.accent.opacity(0.14)))
                            }
                        }
                    }
                }
                if !insightLine.isEmpty {
                    Text(insightLine)
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                        .lineSpacing(2)
                }
                ForEach(Array(recommendations.enumerated()), id: \.element.id) { index, rec in
                    recommendationRow(rec, rank: index + 1)
                }
                if onApply != nil && !recommendations.isEmpty {
                    Text("点一下任意推荐，立即套用到当前视频。")
                        .font(.caption2)
                        .foregroundColor(Theme.textSecondary.opacity(0.8))
                }
                Text("来源：Apple Vision 场景识别 + 画面 Lab 色彩统计，与本机 17 部影片的色彩档案比对打分。")
                    .font(.caption2)
                    .foregroundColor(Theme.textSecondary.opacity(0.7))
            } else {
                Text("暂时没有拿到推荐，返回重试一次。")
                    .font(.caption)
                    .foregroundColor(Theme.textSecondary)
            }
        }
    }

    private func recommendationRow(_ rec: AIRecommendation, rank: Int) -> some View {
        Button {
            applyRecommendation(rec.film)
        } label: {
            HStack(spacing: 12) {
                Text("#\(rank)")
                    .font(.system(size: 15, weight: .heavy, design: .monospaced))
                    .foregroundColor(rank == 1 ? Theme.accent : Theme.textSecondary)
                    .frame(width: 30)
                FilmSwatch(colors: rec.film.paletteColors)
                    .frame(width: 56, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(rec.film.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 6)
                        Text("匹配 \(Int((rec.match * 100).rounded()))%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(Theme.accent)
                    }
                    Text(rec.reason)
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(rank == 1 ? Theme.accent.opacity(0.6) : Theme.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - ② AI reference grading

    private var referenceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("② AI 参考仿色 · 一张图 / 一段视频", icon: "wand.and.stars")
            Text("选 1 张参考图（电影剧照、壁纸、别人的调色截图都行）或 1 段参考视频 → AI 自动提取它的明暗曲线、5 色主色板与色相极点，生成 33³ LUT 套到你的视频上。")
                .font(.caption)
                .foregroundColor(Theme.textSecondary)
                .lineSpacing(2)

            HStack(spacing: 10) {
                PhotosPicker(selection: $imageItem, matching: .images, photoLibrary: .shared()) {
                    refPickLabel(icon: "photo.on.rectangle", title: "选 1 张参考图")
                }
                .buttonStyle(.plain)
                PhotosPicker(selection: $videoItem, matching: .videos, photoLibrary: .shared()) {
                    refPickLabel(icon: "video", title: "选 1 段参考视频")
                }
                .buttonStyle(.plain)
            }
            .disabled(buildingRef)

            if buildingRef {
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.accent)
                    Text("AI 正在拆解参考画面的色彩…")
                        .font(.subheadline)
                        .foregroundColor(Theme.textSecondary)
                }
                .padding(.vertical, 8)
            }
            if let refError {
                Text(refError)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            if let p = refProfile {
                refResultCard(p)
            }
        }
    }

    private func refPickLabel(icon: String, title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardBorder, lineWidth: 1))
    }

    private func refResultCard(_ p: FilmProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(p.name)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                Text("来自\(refSourceLabel)")
                    .font(.caption)
                    .foregroundColor(Theme.textSecondary)
            }
            FilmSwatch(colors: p.paletteColors)
                .frame(height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 8) {
                ForEach(Array(p.paletteColors.enumerated()), id: \.offset) { _, color in
                    Circle()
                        .fill(color)
                        .frame(width: 22, height: 22)
                        .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
                }
                Spacer()
                Text("明暗曲线 · 5 色主色板 · 色相极点 → 33³ LUT")
                    .font(.caption2)
                    .foregroundColor(Theme.textSecondary)
            }
            if onApply != nil {
                Button {
                    applyCustom(p)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                        Text("套用到当前视频")
                            .font(.system(size: 16, weight: .bold))
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.accent))
                }
                .buttonStyle(.plain)
            }
            Button {
                saveCustom(p)
            } label: {
                Text(savedToStore ? "已保存到「我的风格」✓" : "保存到「我的风格」")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.accent.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(savedToStore)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.accent.opacity(0.45), lineWidth: 1))
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(Theme.accent)
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
        }
    }

    // MARK: - Actions

    @MainActor
    private func runSceneAnalysis() async {
        guard let source, !sceneDone, !analyzingScene else { return }
        analyzingScene = true
        let identifiers = await AISceneAnalyzer.classify(videoURL: source.videoURL)
        let tags = AISceneAnalyzer.tags(from: identifiers)
        let recs = AILookAdvisor.recommend(films: store.builtInFilms,
                                           videoStats: source.stats,
                                           identifiers: identifiers)
        sceneTags = tags
        recommendations = recs
        insightLine = AILookAdvisor.insightLine(stats: source.stats, tags: tags)
        analyzingScene = false
        sceneDone = true
    }

    private func handleReferenceImage(_ item: PhotosPickerItem) {
        buildingRef = true
        refError = nil
        refProfile = nil
        savedToStore = false
        Task { @MainActor in
            defer { buildingRef = false }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let cg = image.cgImage else {
                refError = "读不了这张图片，换一张试试"
                return
            }
            await buildReference(images: [cg], label: "参考图")
        }
    }

    private func handleReferenceVideo(_ item: PhotosPickerItem) {
        buildingRef = true
        refError = nil
        refProfile = nil
        savedToStore = false
        Task { @MainActor in
            defer { buildingRef = false }
            guard let movie = try? await item.loadTransferable(type: MovieFile.self) else {
                refError = "无法读取这段参考视频，换一个试试"
                return
            }
            let frames = await AISceneAnalyzer.frames(from: movie.url, count: 8)
            guard !frames.isEmpty else {
                refError = "无法从这段参考视频里抽帧"
                return
            }
            await buildReference(images: frames, label: "参考视频")
        }
    }

    @MainActor
    private func buildReference(images: [CGImage], label: String) async {
        let name = "AI仿色 · " + AIGradeView.dateStamp()
        do {
            let profile = try await Task.detached(priority: .userInitiated) {
                try ProfileBuilder.build(name: name, images: images, minCount: 1)
            }.value
            refProfile = profile
            refSourceLabel = label
        } catch {
            refError = errorMessage(error)
        }
    }

    private func applyRecommendation(_ film: FilmProfile) {
        if let onApply {
            onApply(film)
            dismiss()
        }
    }

    private func applyCustom(_ p: FilmProfile) {
        if !store.userFilms.contains(where: { $0.name == p.name }) {
            try? store.addUserFilm(p)
        }
        onApply?(p)
        dismiss()
    }

    private func saveCustom(_ p: FilmProfile) {
        if !store.userFilms.contains(where: { $0.name == p.name }) {
            try? store.addUserFilm(p)
        }
        savedToStore = true
    }

    static func dateStamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: Date())
    }
}