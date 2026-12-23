import SwiftUI
import PhotosUI

struct FilmSwatch: View {
    let colors: [Color]

    var body: some View {
        LinearGradient(colors: colors.isEmpty ? [Color.gray, Color.black] : colors,
                       startPoint: .topLeading,
                       endPoint: .bottomTrailing)
    }
}

struct FilmCard: View {
    let film: FilmProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .bottom) {
                FilmSwatch(colors: film.paletteColors)
                    .frame(height: 96)
                HStack(spacing: 3) {
                    ForEach(Array(film.paletteColors.enumerated()), id: \.offset) { _, color in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(color)
                            .frame(height: 8)
                    }
                }
                .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.06), lineWidth: 1))

            VStack(alignment: .leading, spacing: 2) {
                Text(film.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(film.year.map { String($0) } ?? "自定义")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
            }
        }
    }
}

struct FilmInfoSheet: View {
    let film: FilmProfile
    var onPick: (URL) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var item: PhotosPickerItem?
    @State private var loading = false
    @State private var errorText: String?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    FilmSwatch(colors: film.paletteColors)
                        .frame(height: 170)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 24))

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(film.name)
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        if let year = film.year {
                            Text(String(year))
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                        }
                    }

                    Text(film.tagline)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.85))
                        .lineSpacing(3)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            ForEach(Array(film.paletteColors.enumerated()), id: \.offset) { _, color in
                                Circle()
                                    .fill(color)
                                    .frame(width: 34, height: 34)
                                    .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
                            }
                        }
                        Text("主色 · 由剧照色彩聚类得到")
                            .font(.caption)
                            .foregroundColor(Theme.textSecondary)
                    }

                    PhotosPicker(selection: $item, matching: .videos, photoLibrary: .shared()) {
                        HStack(spacing: 8) {
                            if loading {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "wand.and.stars")
                            }
                            Text("选视频 · 用这个色调")
                                .font(.system(size: 16, weight: .bold))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.accent))
                    }
                    .disabled(loading)

                    if let errorText {
                        Text(errorText)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    Button("关闭") { dismiss() }
                        .foregroundColor(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
                .padding(20)
            }
        }
        .onChange(of: item) { newItem in
            guard let newItem else { return }
            loading = true
            errorText = nil
            Task { @MainActor in
                defer { loading = false }
                do {
                    guard let movie = try await newItem.loadTransferable(type: MovieFile.self) else {
                        errorText = "无法读取这段视频，换一个试试"
                        return
                    }
                    onPick(movie.url)
                } catch {
                    errorText = error.localizedDescription
                }
            }
        }
    }
}