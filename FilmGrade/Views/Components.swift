import SwiftUI
import Foundation

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        _ = Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

enum Theme {
    static let bg = Color(hex: "#0A0B0D")
    static let card = Color(hex: "#15171B")
    static let cardBorder = Color.white.opacity(0.08)
    static let accent = Color(hex: "#E8A33D")
    static let textSecondary = Color.white.opacity(0.55)
}

extension FilmProfile {
    var paletteColors: [Color] {
        let hexes = palette ?? []
        if hexes.isEmpty {
            return [Color(hex: "#333333"), Color(hex: "#555555"), Color(hex: "#777777"), Color(hex: "#999999"), Color(hex: "#BBBBBB")]
        }
        return hexes.map { Color(hex: $0) }
    }

    /// One plain sentence about the look, shown on the film info sheet.
    var tagline: String {
        switch name {
        case "Amélie": return "复古绿与暖金，巴黎式的童话暖调"
        case "Barbie": return "糖果粉与亮青，高饱和的梦幻塑料感"
        case "The Batman": return "漆黑底加血红点缀，冷峻的黑色电影"
        case "Blade Runner 2049": return "橙沙尘与青灰雾，雾霾废土的双色对撞"
        case "The Grand Budapest Hotel": return "粉紫糖果色，韦斯·安德森的对称童话"
        case "Drive": return "霓虹冷蓝撞暖橙，八十年代复古夜行"
        case "Dune": return "沙金与石灰，极简史诗的荒漠质感"
        case "Her": return "蜜桃暖棕，柔和朦胧的治愈系暖调"
        case "Interstellar": return "灰蓝与奶白，克制而辽阔的冷灰调"
        case "John Wick": return "深蓝黑加霓虹青，高反差的都市夜战"
        case "Joker": return "墨绿与病态暖黄，阴郁压抑的哥谭"
        case "La La Land": return "宝石蓝与暖红，浪漫复古的歌舞片色"
        case "Mad Max: Fury Road": return "橙红沙暴加青蓝天空，高对比的废土"
        case "Moonlight": return "蓝青夜色与暖棕肤色，诗意而忧郁"
        case "Se7en": return "脏绿与旧黄，潮湿阴暗的犯罪片质感"
        case "The Matrix": return "冷绿单色，数字世界的代码雨"
        case "The Revenant": return "冰蓝灰与冷白，苍凉凛冽的自然光"
        default: return "由你的剧照提取出的专属色调"
        }
    }
}