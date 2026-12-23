import SwiftUI
import PhotosUI

struct HomeView: View {
    @EnvironmentObject private var store: ProfileStore

    @State private var videoItem: PhotosPickerItem?
    @State private var loadedURL: URL?
    @State private var pendingFilm: FilmProfile?
    @State private var goEditor = false
    @State private var goCustom = false
    @State private var goAI = false
    @State private var loadingVideo = false
    @State private var pickError: String?
    @State private var infoFilm: FilmProfile?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        header
                        pickerCard
                        aiCard
                        filmSection
                        myLooksSection
                        footerNote
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 48)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $goEditor) {
                if let url = loadedURL {
                    EditorView(videoURL: url, initialFilm: pendingFilm)
                }
            }
            .navigationDestination(isPresented: $goCustom) {
                CustomLookView()
            }
            .navigationDestination(isPresented: $goAI) {
                AIGradeView(source: nil, onApply: nil)
            }
            .sheet(item: $infoFilm) { film in
                FilmInfoSheet(film: film) { url in
                    infoFilm = nil
                    pendingFilm = film
                    loadedURL = url
                    goEditor = true
                }
            }
            .onChange(of: videoItem) { newItem in
                guard let newItem else { return }
                loadVideo(newItem)
            }
            .alert("出错了", isPresented: Binding(get: { pickError != nil },
                                               set: { if !$0 { pickError = nil } })) {
                Button("好", role: .cancel) { pickError = nil }
            } message: {
                Text(pickError ?? "")
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "camera.filters")
                    .foregroundColor(Theme.accent)
                Text("FILMGRADE")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .tracking(3)
                    .foregroundColor(Theme.accent)
            }
            Text("仿色")
                .font(.system(size: 46, weight: .black, design: .rounded))
                .foregroundColor(.white)
            Text("把手机里的视频，调成经典电影的胶片色调。\n本地运算 · 无需联网 · 原声音轨保留")
                .font(.subheadline)
                .foregroundColor(Theme.textSecondary)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pickerCard: some View {
        PhotosPicker(selection: $videoItem, matching: .videos, photoLibrary: .shared()) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Theme.accent.opacity(0.18))
                        .frame(width: 52, height: 52)
                    if loadingVideo {
                        ProgressView().tint(Theme.accent)
                    } else {
                        Image(systemName: "video.badge.plus")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(Theme.accent)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("选一段视频开始仿色")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                    Text("支持相册里的 MOV / MP4，原片不会被改动")
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(Theme.textSecondary)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.accent.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(loadingVideo)
    }

    private var aiCard: some View {
        Button {
            goAI = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Theme.accent.opacity(0.18))
                        .frame(width: 52, height: 52)
                    Image(systemName: "sparkles")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("AI 仿色")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                    Text("AI 看懂画面自动挑色调 · 1 张参考图 / 1 段参考视频一键仿色")
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(Theme.textSecondary)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.accent.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var filmSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("影片色调")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text("\(store.builtInFilms.count) 部经典电影")
                    .font(.caption)
                    .foregroundColor(Theme.textSecondary)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(store.builtInFilms) { film in
                    Button {
                        infoFilm = film
                    } label: {
                        FilmCard(film: film)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var myLooksSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("我的风格")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    goCustom = true
                } label: {
                    Label("剧照仿色", systemImage: "plus.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
            }

            if store.userFilms.isEmpty {
                Button {
                    goCustom = true
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("用 6–12 张剧照，生成你自己的专属仿色")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                        Text("选几张喜欢的电影截图，App 会提取它的明暗曲线、暗部与主色，做成可以反复使用的色调。王家卫、新海诚，或者任何一部你爱的片子都行。")
                            .font(.caption)
                            .foregroundColor(Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .lineSpacing(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            } else {
                ForEach(store.userFilms) { film in
                    HStack(spacing: 12) {
                        FilmSwatch(colors: film.paletteColors)
                            .frame(width: 54, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(film.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                            Text("自建风格 · 由剧照提取")
                                .font(.caption)
                                .foregroundColor(Theme.textSecondary)
                        }
                        Spacer()
                        Button {
                            store.deleteUserFilm(film)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundColor(Theme.textSecondary)
                                .padding(8)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardBorder, lineWidth: 1))
                }
            }
        }
    }

    private var footerNote: some View {
        Text("色调来自对电影剧照色彩统计的近似匹配（Lab 分布迁移 + 3D LUT），并非片方官方 LUT；所有影片名称归其版权方所有。")
            .font(.caption2)
            .foregroundColor(Theme.textSecondary.opacity(0.75))
            .lineSpacing(2)
    }

    // MARK: - Actions

    private func loadVideo(_ item: PhotosPickerItem) {
        loadingVideo = true
        Task { @MainActor in
            defer { loadingVideo = false }
            do {
                guard let movie = try await item.loadTransferable(type: MovieFile.self) else {
                    pickError = "无法读取这段视频，换一个试试"
                    return
                }
                loadedURL = movie.url
                pendingFilm = nil
                goEditor = true
            } catch {
                pickError = error.localizedDescription
            }
        }
    }
}