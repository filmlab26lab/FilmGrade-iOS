import Foundation

/// Tiny deterministic SplitMix64 generator (k-means++ seeding must be reproducible).
struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Minimal k-means (k-means++ seeding, Lloyd iterations) on flat double arrays.
enum KMeans {
    /// - Parameters:
    ///   - points: flat array, `n * dim` values
    ///   - dim: dimensionality (2 for a/b poles, 3 for RGB palette)
    ///   - k: number of clusters
    /// - Returns: flat centres (`k * dim`) and the final count of each cluster
    static func run(points: [Double], dim: Int, k: Int, maxIter: Int = 30, seed: UInt64 = 7) -> (centers: [Double], counts: [Int]) {
        guard dim > 0, k > 0 else { return ([], []) }
        let n = points.count / dim
        guard n > 0 else { return ([], []) }
        let kk = min(k, n)
        var rng = SplitMix64(seed: seed)

        // ---- k-means++ seeding
        var centers = [Double](repeating: 0, count: kk * dim)
        let firstIdx = Int(rng.next() % UInt64(n))
        for d in 0..<dim { centers[d] = points[firstIdx * dim + d] }

        var dist2 = [Double](repeating: 0, count: n)
        if kk > 1 {
            for c in 1..<kk {
                var total = 0.0
                for i in 0..<n {
                    var best = Double.infinity
                    for j in 0..<c {
                        var s = 0.0
                        for d in 0..<dim {
                            let diff = points[i * dim + d] - centers[j * dim + d]
                            s += diff * diff
                        }
                        if s < best { best = s }
                    }
                    dist2[i] = best
                    total += best
                }
                var pick = Int(rng.next() % UInt64(n))
                if total > 0 {
                    var r = Double(rng.next() % 1_000_000) / 1_000_000.0 * total
                    for i in 0..<n {
                        r -= dist2[i]
                        if r <= 0 {
                            pick = i
                            break
                        }
                    }
                }
                for d in 0..<dim { centers[c * dim + d] = points[pick * dim + d] }
            }
        }

        // ---- Lloyd iterations
        var labels = [Int](repeating: 0, count: n)
        var sums = [Double](repeating: 0, count: kk * dim)
        var counts = [Int](repeating: 0, count: kk)

        for _ in 0..<maxIter {
            var changed = false
            for i in 0..<n {
                var bestJ = 0
                var best = Double.infinity
                for j in 0..<kk {
                    var s = 0.0
                    for d in 0..<dim {
                        let diff = points[i * dim + d] - centers[j * dim + d]
                        s += diff * diff
                    }
                    if s < best {
                        best = s
                        bestJ = j
                    }
                }
                if labels[i] != bestJ {
                    labels[i] = bestJ
                    changed = true
                }
            }
            if !changed { break }

            for i in 0..<(kk * dim) { sums[i] = 0 }
            for i in 0..<kk { counts[i] = 0 }
            for i in 0..<n {
                let j = labels[i]
                counts[j] += 1
                for d in 0..<dim { sums[j * dim + d] += points[i * dim + d] }
            }
            for j in 0..<kk where counts[j] > 0 {
                let c = Double(counts[j])
                for d in 0..<dim { centers[j * dim + d] = sums[j * dim + d] / c }
            }
        }

        // final counts consistent with the labels
        for i in 0..<kk { counts[i] = 0 }
        for i in 0..<n { counts[labels[i]] += 1 }
        return (centers, counts)
    }
}