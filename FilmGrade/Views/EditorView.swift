import SwiftUI
import AVFoundation
import Combine

struct EditorView: View {
    let videoURL: URL
    let initialFilm: FilmProfile?

    @EnvironmentObject private var store: ProfileStore
    @Environment(\.dismiss) private var dismiss

    @State private var player = AVPlayer()
    @State private var asset: AVURLAsset?
    @State private var playerItem: AVPlayerItem?
    @State private var stats: ClipStats?
    @State private var selectedFilm: FilmProfile?
    @State private var strength: Double = 1.0
    @State private var grain: Double = 3.0
    @State private var currentComposition: AVVideoComposition?
    @State private var holdingOriginal = false
    @State private var isPlaying = false
    @State private var isPreparing = true
    @State private var prepareError: String?
    @State private var exporting = false
    @State private var exportProgress: Double = 0
    @State private var exportedURL: URL?
    @State private var statusText: String?
    @State private var rebuildTask: Task<Void, Never>?
    @State private var showAI = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if isPreparing {
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(Theme.accent)
                        .scaleEffect(1.3)
                    Text("正在分析视频色彩…")
                        .font(.subheadline)
                        .foregroundColor(Theme.textSecondary)
                }
            } else if let err = prepareError {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundColor(Theme.accent)
                    Text(err)
                        .foregroundColor(.white)
                    Button("返回") { dismiss() }
                        .foregroundColor(Theme.accent)
                }
                .padding(24)
            } else {
                content
            }
        }
        .navigationTitle("调色台")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar(.visible, for: .navigationBar)
        .task { await prepare() }
        .onDisappear {
            rebuildTask?.cancel()
            player.pause()
        }
        .sheet(isPresented: $showAI) {
            if let stats {
                AIGradeView(source: AIGradeSource(videoURL: videoURL, stats: stats)) { film in
                    selectedFilm = film
                    scheduleRebuild()
                    statusText = "已套用 AI 风格「\(film.name)」"
                }
                .environmentObject(store)
            }
        }
    }

    // MARK: - Content

    private var content: some View {
        ScrollView {
            VStack(spacing: 18) {
                previewCard
                aiBar
                filmStrip
                controlsCard
                exportArea
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .onChange(of: strength) { _ in scheduleRebuild() }
        .onChange(of: grain) { _ in scheduleRebuild() }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let ended = note.object as? AVPlayerItem, ended === playerItem else { return }
            player.seek(to: .zero)
            player.play()
            isPlaying = true
        }
    }

    private var previewCard: some View {
        ZStack {
            Color.black
            PlayerLayerView(player: player)
        }
        .frame(height: 350)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.cardBorder, lineWidth: 1))
        .overlay(alignment: .topLeading) {
            HStack(spacing: 6) {
                Image(systemName: "film")
                    .font(.system(size: 11, weight: .semibold))
                Text(selectedFilm?.name ?? "—")
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundColor(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.accent))
            .padding(12)
        }
        .overlay(alignment: .bottom) {
            HStack {
                Button {
                    togglePlay()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.black.opacity(0.6)))
                }
                .buttonStyle(.plain)
                Spacer()
                holdCompareButton
            }
            .padding(12)
        }
    }

    private var holdCompareButton: some View {
        Text(holdingOriginal ? "原片中…" : "按住看原片")
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.6)))
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !holdingOriginal { setHold(true) }
                    }
                    .onEnded { _ in
                        if holdingOriginal { setHold(false) }
                    }
            )
    }

    private var aiBar: some View {
        Button {
            showAI = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.black.opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.black)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 仿色")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(.black)
                    Text("AI 看画面智能推荐 · 一张参考图/一段视频也能仿色")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color.black.opacity(0.68))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color.black.opacity(0.6))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(colors: [Theme.accent, Color(hex: "#F4C56A")],
                                     startPoint: .leading, endPoint: .trailing)))
        }
        .buttonStyle(.plain)
        .disabled(stats == nil)
    }

    private var filmStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("影片色调")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text("左右滑动切换 · 实时预览")
                    .font(.caption)
                    .foregroundColor(Theme.textSecondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(store.allFilms) { film in
                        filmChip(film)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func filmChip(_ film: FilmProfile) -> some View {
        let selected = selectedFilm?.name == film.name
        return Button {
            guard selectedFilm?.name != film.name else { return }
            selectedFilm = film
            scheduleRebuild()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                FilmSwatch(colors: film.paletteColors)
                    .frame(width: 92, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Text(film.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(selected ? Theme.accent : .white)
                    .lineLimit(1)
                    .frame(width: 92, alignment: .leading)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 16).fill(selected ? Theme.accent.opacity(0.16) : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(selected ? Theme.accent : Theme.cardBorder,
                        lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }

    private var controlsCard: some View {
        VStack(spacing: 18) {
            sliderRow(title: "调色强度",
                      value: $strength,
                      range: 0...1,
                      display: "\(Int((strength * 100).rounded()))%")
            sliderRow(title: "胶片颗粒",
                      value: $grain,
                      range: 0...10,
                      display: String(format: "%.0f", grain))
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.cardBorder, lineWidth: 1))
    }

    private func sliderRow(title: String,
                           value: Binding<Double>,
                           range: ClosedRange<Double>,
                           display: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Text(display)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.accent)
            }
            Slider(value: value, in: range)
                .tint(Theme.accent)
        }
    }

    private var exportArea: some View {
        VStack(spacing: 12) {
            if exporting {
                VStack(spacing: 8) {
                    ProgressView(value: exportProgress)
                        .tint(Theme.accent)
                    Text("正在导出 \(Int((exportProgress * 100).rounded()))% …")
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            } else {
                Button {
                    Task { await startExport() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text("导出成片")
                            .font(.system(size: 17, weight: .bold))
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Theme.accent))
                }
                .buttonStyle(.plain)
                .disabled(currentComposition == nil || stats == nil)
                .opacity(currentComposition == nil || stats == nil ? 0.5 : 1)
            }

            if let statusText {
                Text(statusText)
                    .font(.caption)
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            if let exportedURL {
                ShareLink(item: exportedURL) {
                    Label("分享 / 存到“文件”", systemImage: "square.and.arrow.up.on.square")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
            }
        }
    }

    // MARK: - Actions

    @MainActor
    private func prepare() async {
        guard stats == nil else { return }
        let a = AVURLAsset(url: videoURL)
        asset = a
        do {
            let measured = try await ClipAnalyzer.analyze(url: videoURL)
            stats = measured
        } catch {
            prepareError = errorMessage(error)
            isPreparing = false
            return
        }
        if selectedFilm == nil {
            if let initialFilm {
                selectedFilm = initialFilm
            } else if let joker = store.builtInFilms.first(where: { $0.name == "Joker" }) {
                selectedFilm = joker
            } else {
                selectedFilm = store.builtInFilms.first
            }
        }
        let item = AVPlayerItem(asset: a)
        playerItem = item
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .pause
        isPreparing = false
        await rebuildNow()
        player.play()
        isPlaying = true
    }

    private func togglePlay() {
        if isPlaying {
            player.pause()
        } else {
            player.play()
        }
        isPlaying.toggle()
    }

    private func setHold(_ on: Bool) {
        holdingOriginal = on
        playerItem?.videoComposition = on ? nil : currentComposition
    }

    private func scheduleRebuild() {
        rebuildTask?.cancel()
        rebuildTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 160_000_000)
            if Task.isCancelled { return }
            await rebuildNow()
        }
    }

    @MainActor
    private func rebuildNow() async {
        guard let stats, let film = selectedFilm, let a = asset else { return }
        let s = strength
        let g = grain
        let data = await Task.detached(priority: .userInitiated) { () -> Data in
            LUTBuilder.cubeData(stats: stats, profile: film, strength: s)
        }.value
        let comp = VideoGrader.makeComposition(asset: a, cubeData: data, grain: g)
        currentComposition = comp
        if !holdingOriginal {
            playerItem?.videoComposition = comp
        }
    }

    @MainActor
    private func startExport() async {
        guard let a = asset, let comp = currentComposition, let film = selectedFilm else { return }
        exporting = true
        exportProgress = 0
        exportedURL = nil
        statusText = nil
        let safeName = film.name
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: ":", with: "")
        let out = URL.documentsDirectory
            .appendingPathComponent("FilmGrade_\(safeName)_\(Int(Date().timeIntervalSince1970)).mp4")
        do {
            try await VideoGrader.export(asset: a, composition: comp, to: out) { p in
                self.exportProgress = p
            }
            exportedURL = out
            do {
                try await PhotoSaver.saveVideo(at: out)
                statusText = "已保存到相册 ✓"
            } catch {
                statusText = "已导出到“文件”（相册未保存：\(error.localizedDescription)）"
            }
        } catch {
            statusText = error.localizedDescription
        }
        exporting = false
    }
}