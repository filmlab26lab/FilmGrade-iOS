import Foundation

/// Tunable parameters of a look. Defaults mirror `transfer_fn()` in grade.py.
struct LookParams: Sendable {
    var strength: Double = 1.0
    var wL: Double = 0.85
    var funnel: Double = 0.6
    var castg: Double = 1.0
    var satg: Double = 1.0
    var beta: Double = 0.8
    var lift: Double = 0.0
    var dark: Double = 0.0

    init(strength: Double, dict: [String: Double]) {
        self.strength = strength
        if let v = dict["wL"] { wL = v }
        if let v = dict["funnel"] { funnel = v }
        if let v = dict["castg"] { castg = v }
        if let v = dict["satg"] { satg = v }
        if let v = dict["beta"] { beta = v }
        if let v = dict["lift"] { lift = v }
        if let v = dict["dark"] { dark = v }
    }
}

/// Moves a clip's Lab colour distribution toward a film's profile.
/// Direct port of `transfer_fn()` from movie-color-grade/scripts/grade.py.
struct LookTransform: Sendable {
    let xs: [Double]      // source luminance percentiles (monotonic)
    let ys: [Double]      // matching film luminance percentiles
    let src: ClipStats
    let film: ClipStats
    let params: LookParams
    let poles: [FilmPole]

    init(src: ClipStats, profile: FilmProfile, strength: Double) {
        self.src = src
        let filmStats = profile.stats
        self.film = filmStats
        self.params = LookParams(strength: strength, dict: profile.paramDict)
        self.poles = (profile.poles ?? []).filter { $0.w > 0.08 }

        // Build the luminance transfer curve from the percentile pairs.
        var xs: [Double] = [0.0]
        var ys: [Double] = [filmStats.Lq[0] * 0.5]
        for i in 0...100 {
            if src.Lq[i] > xs[xs.count - 1] + 1e-3 {
                xs.append(src.Lq[i])
                ys.append(filmStats.Lq[i])
            }
        }
        xs.append(100.0)
        let tail = min(100.0, filmStats.Lq[100] + (100.0 - src.Lq[100]))
        ys.append(max(ys[ys.count - 1], tail))
        for i in 1..<ys.count where ys[i] < ys[i - 1] {
            ys[i] = ys[i - 1]
        }
        self.xs = xs
        self.ys = ys
    }

    func apply(_ lab: LabColor) -> LabColor {
        let l = lab.l
        let a = lab.a
        let b = lab.b
        let p = params
        let centers = StatsBuilder.centers

        // 1. luminance curve (blended by wL), optional contrast + lifted blacks
        let lm = ColorMath.interp(l, xs, ys)
        var l2 = (1.0 - p.wL) * l + p.wL * lm
        let clampedL = min(max(l2, 0.0), 100.0)
        l2 = 100.0 * pow(clampedL / 100.0, 1.0 + p.dark)
        l2 = p.lift + l2 * (1.0 - p.lift / 100.0)

        // 2. chroma: remove this clip's own cast, scale saturation, add the film's cast
        let sma = ColorMath.interp(l, centers, src.ma)
        let smb = ColorMath.interp(l, centers, src.mb)
        let ssd = ColorMath.interp(l, centers, src.sd)
        let fma = ColorMath.interp(l2, centers, film.ma)
        let fmb = ColorMath.interp(l2, centers, film.mb)
        let fsd = ColorMath.interp(l2, centers, film.sd)

        let k = min(max(fsd / max(ssd, 1e-3), 0.35), 1.8) * p.satg
        let a0 = a - p.beta * sma
        let b0 = b - p.beta * smb
        var a2 = a0 * k + fma * p.castg
        var b2 = b0 * k + fmb * p.castg

        // 3. funnel saturated colours toward the film's dominant hue poles
        if p.funnel > 0 && !poles.isEmpty {
            let chroma = (a2 * a2 + b2 * b2).squareRoot()
            var hue = atan2(b2, a2)
            var bestDelta = 0.0
            var bestScore = Double.infinity
            var found = false
            for pole in poles {
                let target = pole.hue * .pi / 180.0
                var delta = target - hue
                while delta > .pi { delta -= 2.0 * .pi }
                while delta < -.pi { delta += 2.0 * .pi }
                let score = abs(delta) / (0.5 + pole.w)
                if !found || score < bestScore {
                    found = true
                    bestScore = score
                    bestDelta = delta
                }
            }
            if found {
                hue += p.funnel * min(max(chroma / 6.0, 0.0), 1.0) * bestDelta
                a2 = chroma * cos(hue)
                b2 = chroma * sin(hue)
            }
        }

        // 4. blend with the original by strength
        return LabColor(l: l + (l2 - l) * p.strength,
                        a: a + (a2 - a) * p.strength,
                        b: b + (b2 - b) * p.strength)
    }
}