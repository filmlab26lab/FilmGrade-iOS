import Foundation

/// One colour sample in CIE Lab (L 0...100, a/b roughly -127...127).
struct LabColor: Equatable, Sendable {
    var l: Double
    var a: Double
    var b: Double
}

/// Colour statistics of a clip (or of a set of film stills).
/// Mirrors the JSON "profile" format used by movie-color-grade.
struct ClipStats: Codable, Equatable, Sendable {
    var Lq: [Double]   // 101 luminance percentiles (0...100)
    var ma: [Double]   // mean a in each of 12 luminance bins
    var mb: [Double]   // mean b in each of 12 luminance bins
    var sd: [Double]   // sqrt(var a + var b) in each bin
}

enum StatsBuilder {
    static let binCount = 12

    /// Bin centres, identical to numpy `CENT = (arange(12) + .5) * 100 / 12`.
    static let centers: [Double] = (0..<binCount).map { (Double($0) + 0.5) * 100.0 / Double(binCount) }

    static func stats(labs: [LabColor]) -> ClipStats {
        let n = labs.count
        guard n > 0 else {
            return ClipStats(Lq: [Double](repeating: 0, count: 101),
                             ma: [Double](repeating: 0, count: binCount),
                             mb: [Double](repeating: 0, count: binCount),
                             sd: [Double](repeating: 0, count: binCount))
        }

        // L percentiles 0...100 (linear interpolation, same as numpy.percentile)
        let sortedL = labs.map { $0.l }.sorted()
        var Lq = [Double](repeating: 0, count: 101)
        for p in 0...100 {
            let pos = Double(p) / 100.0 * Double(n - 1)
            let lo = Int(pos.rounded(.down))
            let hi = min(lo + 1, n - 1)
            let frac = pos - Double(lo)
            Lq[p] = sortedL[lo] * (1.0 - frac) + sortedL[hi] * frac
        }

        // Per-bin chroma statistics
        var counts = [Int](repeating: 0, count: binCount)
        var sumA = [Double](repeating: 0, count: binCount)
        var sumB = [Double](repeating: 0, count: binCount)
        var sumA2 = [Double](repeating: 0, count: binCount)
        var sumB2 = [Double](repeating: 0, count: binCount)

        for lab in labs {
            let bin = Int((lab.l * Double(binCount) / 100.0).rounded(.down))
            if bin < 0 || bin >= binCount { continue } // L == 100 is excluded, like the Python mask
            counts[bin] += 1
            sumA[bin] += lab.a
            sumB[bin] += lab.b
            sumA2[bin] += lab.a * lab.a
            sumB2[bin] += lab.b * lab.b
        }

        var ma = [Double?](repeating: nil, count: binCount)
        var mb = [Double?](repeating: nil, count: binCount)
        var sd = [Double?](repeating: nil, count: binCount)
        for i in 0..<binCount where counts[i] > 200 {
            let c = Double(counts[i])
            let meanA = sumA[i] / c
            let meanB = sumB[i] / c
            let varA = max(0.0, sumA2[i] / c - meanA * meanA)
            let varB = max(0.0, sumB2[i] / c - meanB * meanB)
            ma[i] = meanA
            mb[i] = meanB
            sd[i] = (varA + varB).squareRoot()
        }

        return ClipStats(Lq: Lq, ma: fill(ma), mb: fill(mb), sd: fill(sd))
    }

    /// Linear interpolation over the valid bins, clamping at the edges (numpy.interp).
    private static func fill(_ values: [Double?]) -> [Double] {
        var xs: [Double] = []
        var ys: [Double] = []
        for (i, v) in values.enumerated() {
            if let v = v {
                xs.append(Double(i))
                ys.append(v)
            }
        }
        if xs.isEmpty { return [Double](repeating: 0, count: values.count) }
        return (0..<values.count).map { i in ColorMath.interp(Double(i), xs, ys) }
    }
}