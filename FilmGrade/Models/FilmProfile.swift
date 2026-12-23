import Foundation

/// A dominant colour accent of a film look (a pole in Lab a/b space).
struct FilmPole: Codable, Hashable, Sendable {
    var hue: Double   // degrees 0...360
    var C: Double     // chroma
    var w: Double     // weight (share of saturated pixels)
}

/// A film colour look. The field names match the JSON profiles shipped with
/// the movie-color-grade skill so the same files can be used by both.
struct FilmProfile: Codable, Identifiable, Hashable, Sendable {
    var name: String
    var year: Int?
    var aliases: [String]?
    var params: String?
    var Lq: [Double]
    var ma: [Double]
    var mb: [Double]
    var sd: [Double]
    var palette: [String]?
    var poles: [FilmPole]?

    var id: String { name }

    var stats: ClipStats {
        ClipStats(Lq: Lq, ma: ma, mb: mb, sd: sd)
    }

    /// Parses strings such as "funnel=0.6 satg=0.85".
    /// Falls back to "funnel=0.7" when the profile carries no params, like grade.py.
    var paramDict: [String: Double] {
        var out: [String: Double] = [:]
        let raw = params ?? "funnel=0.7"
        for token in raw.split(separator: " ") {
            let parts = token.split(separator: "=")
            if parts.count == 2, let v = Double(parts[1]) {
                out[String(parts[0])] = v
            }
        }
        return out
    }
}