import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import Vision

/// Compact description of a clip's tone, derived from its Lab statistics.
struct ToneFeature: Sendable {
    var brightness: Double   // median lightness (L*, 0...100)
    var contrast: Double     // L95 − L5
    var warmth: Double       // mean b* (> 0 yellow / < 0 blue)
    var chroma: Double       // mean chroma √(a² + b²)
    var axisA: Double        // mean a* (< 0 green, > 0 magenta)
}

/// One AI-recommended film look for the current clip.
struct AIRecommendation: Identifiable {
    let film: FilmProfile
    let match: Double        // 0...1, displayed as a percentage
    let reason: String
    var id: String { film.name }
}

/// On-device scene recognition for "AI 仿色".
/// Uses Apple's Vision image classifier (VNClassifyImageRequest) on a few frames
/// of the clip — everything runs locally, nothing leaves the phone.
enum AISceneAnalyzer {

    /// Grabs `count` evenly-spaced frames from a video (used for reference-video looks).
    static func frames(from url: URL, count: Int = 8) async -> [CGImage] {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration) else { return [] }
        let seconds = CMTimeGetSeconds(duration)
        guard seconds.isFinite, seconds > 0 else { return [] }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: 480, height: 4000)

        var out: [CGImage] = []
        for k in 0..<count {
            let t = CMTime(seconds: seconds * (Double(k) + 0.5) / Double(count), preferredTimescale: 600)
            if let result = try? await generator.image(at: t) {
                out.append(result.image)
            }
        }
        return out
    }

    /// Classifies 4 evenly-spaced frames with Apple's Vision image classifier.
    /// Returns lowercased Vision identifiers sorted by confidence (highest first).
    static func classify(videoURL: URL) async -> [String] {
        let asset = AVURLAsset(url: videoURL)
        guard let duration = try? await asset.load(.duration) else { return [] }
        let seconds = CMTimeGetSeconds(duration)
        guard seconds.isFinite, seconds > 0 else { return [] }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: 640, height: 640)

        var best: [String: Float] = [:]
        let frameCount = 4
        for k in 0..<frameCount {
            let t = CMTime(seconds: seconds * (Double(k) + 0.5) / Double(frameCount), preferredTimescale: 600)
            guard let result = try? await generator.image(at: t) else { continue }
            let request = VNClassifyImageRequest()
            let handler = VNImageRequestHandler(cgImage: result.image, orientation: .up, options: [:])
            do { try handler.perform([request]) } catch { continue }
            for obs in request.results ?? [] {
                guard obs.confidence >= 0.15 else { continue }
                let key = obs.identifier.lowercased()
                if let old = best[key] {
                    if obs.confidence > old { best[key] = obs.confidence }
                } else {
                    best[key] = obs.confidence
                }
            }
        }
        let sorted = best.sorted { $0.value > $1.value }
        return sorted.prefix(30).map { $0.key }
    }

    private static let tagRules: [(keys: [String], tag: String)] = [
        (["night", "nightlife", "midnight"], "夜景"),
        (["sunset", "sunrise", "dusk", "dawn", "golden"], "黄昏/日出"),
        (["city", "street", "urban", "downtown", "skyline", "skyscraper", "building"], "城市"),
        (["beach", "ocean", "sea", "coast", "lake", "river", "water"], "水景"),
        (["snow", "ice", "winter"], "雪景"),
        (["desert", "dune", "sand"], "沙漠"),
        (["forest", "tree", "wood", "jungle", "grass", "field", "garden", "plant", "leaf"], "自然/植被"),
        (["mountain", "hill", "cliff", "valley"], "山景"),
        (["fog", "mist", "rain", "storm"], "雾雨"),
        (["sky", "cloud"], "天空"),
        (["fire", "flame", "candle", "campfire"], "火光"),
        (["indoor", "room", "interior", "kitchen", "restaurant", "cafe", "office"], "室内"),
        (["food", "drink", "coffee", "meal", "dessert"], "美食"),
        (["person", "people", "portrait", "face", "selfie", "crowd"], "人物"),
        (["car", "vehicle", "road", "highway", "traffic", "motorcycle", "bus", "train"], "车/路"),
        (["neon", "light", "lamp"], "灯光"),
        (["flower", "wedding", "party", "concert", "sport"], "活动"),
    ]

    /// Turns raw Vision identifiers into a few friendly Chinese scene tags.
    static func tags(from identifiers: [String]) -> [String] {
        let text = identifiers.joined(separator: " ")
        var out: [String] = []
        for rule in tagRules {
            if out.count >= 4 { break }
            if rule.keys.contains(where: { text.contains($0) }) && !out.contains(rule.tag) {
                out.append(rule.tag)
            }
        }
        return out
    }
}

/// "AI 仿色" recommendation brain:
/// matches the clip's Lab tone features (brightness, contrast, warmth, chroma, green–magenta axis)
/// plus the recognised scene against the 17 built-in film profiles.
enum AILookAdvisor {

    // MARK: Tone features

    static func tone(of stats: ClipStats) -> ToneFeature {
        let n = StatsBuilder.binCount
        var warmth = 0.0
        var chroma = 0.0
        var axisA = 0.0
        for i in 0..<n {
            warmth += stats.mb[i]
            axisA += stats.ma[i]
            chroma += (stats.ma[i] * stats.ma[i] + stats.mb[i] * stats.mb[i]).squareRoot()
        }
        warmth /= Double(n)
        axisA /= Double(n)
        chroma /= Double(n)
        return ToneFeature(brightness: stats.Lq[50],
                           contrast: stats.Lq[95] - stats.Lq[5],
                           warmth: warmth,
                           chroma: chroma,
                           axisA: axisA)
    }

    /// e.g. "暗调 · 高反差 · 冷色主调 · 低饱和"
    static func toneSummary(_ f: ToneFeature) -> String {
        let light = f.brightness < 38 ? "暗调" : (f.brightness > 56 ? "明亮高调" : "中间调")
        let con = f.contrast > 46 ? "高反差" : (f.contrast < 30 ? "柔反差" : "适中反差")
        let temp = f.warmth > 2.2 ? "暖色主调" : (f.warmth < -1.2 ? "冷色主调" : "中性色温")
        let sat = f.chroma > 13 ? "色彩浓烈" : (f.chroma < 6 ? "低饱和" : "色彩克制")
        return "\(light) · \(con) · \(temp) · \(sat)"
    }

    /// One-line diagnosis shown above the recommendations.
    static func insightLine(stats: ClipStats, tags: [String]) -> String {
        let t = tone(of: stats)
        let temp = t.warmth > 2.2 ? "偏暖" : (t.warmth < -1.2 ? "偏冷" : "中性")
        var line = String(format: "AI 读到：亮度 %.0f/100 · 反差 %.0f · 色温%@ · 平均色度 %.1f",
                          t.brightness, t.contrast, temp, t.chroma)
        if !tags.isEmpty {
            line += " · 场景：" + tags.joined(separator: " / ")
        }
        return line
    }

    // MARK: Recommendation

    private struct Scored {
        let film: FilmProfile
        let score: Double
        let ft: ToneFeature
    }

    static func recommend(films: [FilmProfile],
                          videoStats: ClipStats,
                          identifiers: [String]) -> [AIRecommendation] {
        let builtIn = films.filter { $0.year != nil }
        guard !builtIn.isEmpty else { return [] }
        let v = tone(of: videoStats)
        let text = identifiers.joined(separator: " ")

        func has(_ keys: [String]) -> Bool {
            keys.contains { text.contains($0) }
        }
        func mean(_ xs: [Double]) -> Double {
            xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count)
        }
        func std(_ xs: [Double]) -> Double {
            let m = mean(xs)
            let a = xs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(max(1, xs.count))
            return a.squareRoot()
        }
        func clampZ(_ x: Double) -> Double { min(2.6, max(-2.6, x)) }

        // Normalise tone features over the built-in catalogue (z-scores).
        let fts = builtIn.map { tone(of: $0.stats) }
        let sL = max(std(fts.map { $0.brightness }), 10)
        let sC = max(std(fts.map { $0.contrast }), 8)
        let sW = max(std(fts.map { $0.warmth }), 6)
        let sS = max(std(fts.map { $0.chroma }), 6)
        let sA = max(std(fts.map { $0.axisA }), 4)
        let mL = mean(fts.map { $0.brightness })
        let mW = mean(fts.map { $0.warmth })

        let night = has(["night", "dark", "dusk", "nightlife", "neon"])
        let golden = has(["sunset", "sunrise", "dusk", "dawn", "golden"])
        let coolEnv = has(["snow", "ice", "water", "ocean", "sea", "beach", "lake", "river", "rain", "fog", "sky"])
        let city = has(["city", "street", "urban", "building", "skyscraper", "downtown", "road", "car", "traffic", "neon", "highway"])
        let nature = has(["forest", "tree", "wood", "grass", "field", "plant", "garden", "mountain", "jungle", "leaf"])
        let desert = has(["desert", "sand", "dune"])
        let indoor = has(["indoor", "room", "interior", "kitchen", "restaurant", "cafe", "office", "food", "coffee"])
        let snow = has(["snow", "ice", "winter"])
        let people = has(["person", "people", "portrait", "face", "crowd", "selfie"])
        let brightDay = !night && has(["daytime", "sunny", "daylight", "outdoor"])
        let green = v.axisA < -2.0 || (nature && v.axisA < 1.0)

        var scored: [Scored] = []
        for (i, f) in builtIn.enumerated() {
            let ft = fts[i]
            let zL = clampZ((ft.brightness - v.brightness) / sL)
            let zC = clampZ((ft.contrast - v.contrast) / sC)
            let zW = clampZ((ft.warmth - v.warmth) / sW)
            let zS = clampZ((ft.chroma - v.chroma) / sS)
            let zA = clampZ((ft.axisA - v.axisA) / sA)
            let dist2 = 0.42 * zL * zL + 0.20 * zC * zC + 1.00 * zW * zW + 0.20 * zS * zS + 0.30 * zA * zA
            var s = exp(-0.5 * dist2)

            let dark = (ft.brightness - mL) / sL < -0.35
            let warm = (ft.warmth - mW) / sW > 0.3
            let cool = (ft.warmth - mW) / sW < -0.3
            if night { s += dark ? 0.20 : -0.10 }
            if golden && warm { s += 0.16 }
            if coolEnv && cool { s += 0.12 }
            if snow {
                if ["The Revenant", "Interstellar", "Blade Runner 2049"].contains(f.name) {
                    s += 0.18
                } else if ["Barbie", "The Grand Budapest Hotel", "Amélie", "Mad Max: Fury Road", "Her", "Dune"].contains(f.name) {
                    s -= 0.10
                }
            }
            if city && ["The Batman", "Drive", "John Wick", "The Matrix", "Joker", "Blade Runner 2049", "La La Land"].contains(f.name) { s += 0.13 }
            if nature {
                if ["Joker", "Moonlight", "The Revenant", "Interstellar", "The Matrix"].contains(f.name) {
                    s += 0.20
                } else if ["La La Land", "Barbie", "The Grand Budapest Hotel"].contains(f.name) {
                    s -= 0.08
                }
            }
            if green && ["Joker", "The Matrix", "Moonlight"].contains(f.name) { s += 0.10 }
            if desert && ["Dune", "Mad Max: Fury Road"].contains(f.name) { s += 0.26 }
            if indoor && ["Her", "Amélie", "The Grand Budapest Hotel", "La La Land"].contains(f.name) { s += 0.11 }
            if people && ["Moonlight", "Her", "Amélie"].contains(f.name) { s += 0.05 }
            if brightDay { s += dark ? -0.08 : 0.05 }

            scored.append(Scored(film: f, score: max(0.01, s), ft: ft))
        }
        scored.sort { $0.score > $1.score }
        guard let best = scored.first else { return [] }

        let tags = AISceneAnalyzer.tags(from: identifiers)
        var out: [AIRecommendation] = []
        for (idx, item) in scored.prefix(3).enumerated() {
            var match = 0.58 + 0.40 * (item.score / max(best.score, 1e-6))
            match = min(0.98, match) - Double(idx) * 0.03
            var reason = toneSummary(item.ft)
            if !tags.isEmpty {
                reason += "，契合「" + tags.prefix(2).joined(separator: "、") + "」场景"
            }
            out.append(AIRecommendation(film: item.film, match: max(0.5, match), reason: reason))
        }
        return out
    }
}