import SwiftUI
import PhotosUI
import UIKit

struct CustomLookView: View {
    @EnvironmentObject private var store: ProfileStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var items: [PhotosPickerItem] = []
    @State private var building = false
    @State private var errorText: String?
    @State private var done = false

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canBuild: Bool {
        !building && items.count >= 3 && !trimmedName.isEmpty
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("剧照仿色")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text("选 6–12 张同一部作品的剧照（截图，不要海报），尽量包含全景和不同明暗的场景，不要全是脸部特写。App 会提取它的明暗曲线、暗部与主色，生成一个可以反复使用的专属色调。")
                        .font(.subheadline)
                        .foregroundColor(Theme.textSecondary)
                        .lineSpacing(3)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("风格名称")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                        TextField("例如：重庆森林 / 新海诚", text: $name)
                            .textFieldStyle(.plain)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                            .foregroundColor(.white)
                            .autocorrectionDisabled()
                    }

                    PhotosPicker(selection: $items,
                                 maxSelectionCount: 12,
                                 selectionBehavior: .ordered,
                                 matching: .images,
                                 photoLibrary: .shared()) {
                        HStack(spacing: 12) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 20))
                                .foregroundColor(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(items.isEmpty ? "选择剧照（3–12 张）" : "已选 \(items.count) 张剧照")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                Text("建议 6–12 张，效果最稳")
                                    .font(.caption)
                                    .foregroundColor(Theme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(Theme.textSecondary)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardBorder, lineWidth: 1))
                    }

                    Button {
                        Task { await build() }
                    } label: {
                        HStack(spacing: 8) {
                            if building {
                                ProgressView().tint(.black)
                            }
                            Text(building ? "正在提取色调…" : "生成专属仿色")
                                .font(.system(size: 17, weight: .bold))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canBuild)
                    .opacity(canBuild ? 1 : 0.45)

                    if let errorText {
                        Text(errorText)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("剧照仿色")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar(.visible, for: .navigationBar)
        .alert("已生成专属风格", isPresented: $done) {
            Button("好") { dismiss() }
        } message: {
            Text("「\(trimmedName)」已加入首页“我的风格”，调色时可以像内置影片一样选用。")
        }
    }

    @MainActor
    private func build() async {
        building = true
        errorText = nil
        let lookName = trimmedName

        var cgs: [CGImage] = []
        for it in items {
            if let data = try? await it.loadTransferable(type: Data.self),
               let image = UIImage(data: data),
               let cg = image.cgImage {
                cgs.append(cg)
            }
        }
        guard cgs.count >= 3 else {
            errorText = "能读取的图片不足 3 张，请换几张试试"
            building = false
            return
        }

        let images = cgs
        do {
            let profile = try await Task.detached(priority: .userInitiated) {
                try ProfileBuilder.build(name: lookName, images: images)
            }.value
            try store.addUserFilm(profile)
            done = true
        } catch {
            errorText = errorMessage(error)
        }
        building = false
    }
}