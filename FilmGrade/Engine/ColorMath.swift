import Foundation

/// sRGB (D65) ⇄ CIE Lab colour maths.
/// Uses the same constants as OpenCV's RGB2Lab / Lab2RGB so the results match
/// the Python reference implementation (movie-color-grade/scripts/grade.py).
enum ColorMath {

    // MARK: sRGB -> Lab

    static func srgbToLab(r: Double, g: Double, b: Double) -> LabColor {
        let rl = linearize(r)
        let gl = linearize(g)
        let bl = linearize(b)
        // sRGB -> XYZ (D65)
        let x = (0.412453 * rl + 0.357580 * gl + 0.180423 * bl) / 0.950456
        let y = (0.212671 * rl + 0.715160 * gl + 0.072169 * bl)
        let z = (0.019334 * rl + 0.119193 * gl + 0.950227 * bl) / 1.088754
        let fx = labF(x)
        let fy = labF(y)
        let fz = labF(z)
        return LabColor(l: 116.0 * fy - 16.0,
                        a: 500.0 * (fx - fy),
                        b: 200.0 * (fy - fz))
    }

    // MARK: Lab -> sRGB

    static func labToSrgb(l: Double, a: Double, b: Double) -> (r: Double, g: Double, b: Double) {
        let fy = (l + 16.0) / 116.0
        let fx = fy + a / 500.0
        let fz = fy - b / 200.0
        let x = 0.950456 * labFinv(fx)
        let y = labFinv(fy)
        let z = 1.088754 * labFinv(fz)
        // XYZ -> linear sRGB
        let rl = 3.240479 * x - 1.537150 * y - 0.498535 * z
        let gl = -0.969256 * x + 1.875992 * y + 0.041556 * z
        let bl = 0.055648 * x - 0.204043 * y + 1.057311 * z
        return (clamp01(delinearize(rl)),
                clamp01(delinearize(gl)),
                clamp01(delinearize(bl)))
    }

    static func linearize(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    static func delinearize(_ c: Double) -> Double {
        c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1.0 / 2.4) - 0.055
    }

    static func labF(_ t: Double) -> Double {
        t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0
    }

    static func labFinv(_ t: Double) -> Double {
        let t3 = t * t * t
        return t3 > 0.008856 ? t3 : (t - 16.0 / 116.0) / 7.787
    }

    static func clamp01(_ v: Double) -> Double {
        min(max(v, 0.0), 1.0)
    }

    // MARK: Piecewise-linear interpolation (same as numpy.interp with left/right clamp)

    static func interp(_ x: Double, _ xs: [Double], _ ys: [Double]) -> Double {
        guard !xs.isEmpty, xs.count == ys.count else { return 0.0 }
        if x <= xs[0] { return ys[0] }
        let last = xs.count - 1
        if x >= xs[last] { return ys[last] }
        var lo = 0
        var hi = last
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if xs[mid] <= x { lo = mid } else { hi = mid }
        }
        let span = xs[hi] - xs[lo]
        if span <= 0 { return ys[hi] }
        let t = (x - xs[lo]) / span
        return ys[lo] + t * (ys[hi] - ys[lo])
    }
}