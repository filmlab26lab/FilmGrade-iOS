import Foundation
import CoreGraphics

/// Turns 3–12 film stills into a reusable FilmProfile ("剧照仿色").
/// Mirrors `cmd_profile()` in grade.py: luminance/chroma statistics from Lab,
/// a 5-colour palette from k-means on RGB, and 3 dominant hue poles.
enum ProfileBuilder {
    static func build(name: String, images: [CGImage], minCount: Int = 3) throws -> FilmProfile {
        guard images.count >= minCount else { throw GradeError.notEnoughStills }

        var allLabs: [LabColor] = []
        var rgbPoints: [Double] = []   // flat r,g,b triples, 0...255

        for cg in images {
            guard let raw = PixelSampler.rgbImage(from: cg, width: 480) else { continue }
            let img = PixelSampler.cropBars(raw)
            allLabs.append(contentsOf: PixelSampler.labSamples(from: img, maxSamples: 60000))
            rgbPoints.append(contentsOf: PixelSampler.rgbSamples(from: img, maxSamples: 40000))
        }
        guard allLabs.count > 500, rgbPoints.count >= 15 else { throw GradeError.unreadableImage }

        let stats = StatsBuilder.stats(labs: allLabs)

        // ---- 5-colour palette: k-means (k=5) on RGB, sorted from dark to light
        let rgbCapped = capFlat(rgbPoints, dim: 3, maxPoints: 40000)
        let paletteResult = KMeans.run(points: rgbCapped, dim: 3, k: 5, maxIter: 30, seed: 2)
        let pCount = paletteResult.centers.count / 3
        var order = Array(0..<pCount)
        order.sort { a, b in
            sum3(paletteResult.centers, a) < sum3(paletteResult.centers, b)
        }
        var palette: [String] = []
        for j in order {
            let r = clampByte(paletteResult.centers[j * 3])
            let g = clampByte(paletteResult.centers[j * 3 + 1])
            let b = clampByte(paletteResult.centers[j * 3 + 2])
            palette.append(String(format: "#%02x%02x%02x", r, g, b))
        }

        // ---- dominant hue poles: k-means (k=3) on Lab a/b of saturated pixels
        let labCap = capLabs(allLabs, maxCount: 40000)
        var abPoints: [Double] = []
        for lab in labCap {
            let chroma = (lab.a * lab.a + lab.b * lab.b).squareRoot()
            if chroma > 10 {
                abPoints.append(lab.a)
                abPoints.append(lab.b)
            }
        }
        let selCount = abPoints.count / 2
        var poles: [FilmPole] = []
        if selCount > 500 {
            let poleResult = KMeans.run(points: abPoints, dim: 2, k: 3, maxIter: 30, seed: 3)
            let poleCount = poleResult.centers.count / 2
            for j in 0..<poleCount {
                let a = poleResult.centers[j * 2]
                let b = poleResult.centers[j * 2 + 1]
                var hue = atan2(b, a) * 180.0 / .pi
                if hue < 0 { hue += 360.0 }
                let w = Double(poleResult.counts[j]) / Double(max(1, selCount))
                poles.append(FilmPole(hue: hue, C: (a * a + b * b).squareRoot(), w: w))
            }
        }

        return FilmProfile(name: name,
                           year: nil,
                           aliases: [name],
                           params: "funnel=0.7",
                           Lq: stats.Lq,
                           ma: stats.ma,
                           mb: stats.mb,
                           sd: stats.sd,
                           palette: palette,
                           poles: poles)
    }

    // MARK: helpers

    private static func sum3(_ arr: [Double], _ j: Int) -> Double {
        arr[j * 3] + arr[j * 3 + 1] + arr[j * 3 + 2]
    }

    private static func clampByte(_ v: Double) -> Int {
        min(max(Int(v.rounded()), 0), 255)
    }

    private static func capFlat(_ points: [Double], dim: Int, maxPoints: Int) -> [Double] {
        let n = points.count / dim
        guard n > maxPoints else { return points }
        let step = max(1, n / maxPoints)
        var out: [Double] = []
        out.reserveCapacity(maxPoints * dim)
        var i = 0
        while i < n && out.count < maxPoints * dim {
            for d in 0..<dim { out.append(points[i * dim + d]) }
            i += step
        }
        return out
    }

    private static func capLabs(_ labs: [LabColor], maxCount: Int) -> [LabColor] {
        guard labs.count > maxCount else { return labs }
        let step = max(1, labs.count / maxCount)
        var out: [LabColor] = []
        out.reserveCapacity(maxCount)
        var i = 0
        while i < labs.count && out.count < maxCount {
            out.append(labs[i])
            i += step
        }
        return out
    }
}