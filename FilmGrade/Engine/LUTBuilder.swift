import Foundation

/// Builds a 33×33×33 colour cube (3D LUT) by evaluating the Lab transfer
/// function on every node. Layout: RGBA float32, red varying fastest —
/// exactly what CIColorCube / CIColorCubeWithColorSpace expects.
enum LUTBuilder {
    static let dimension = 33

    static func cubeData(stats: ClipStats, profile: FilmProfile, strength: Double) -> Data {
        let transform = LookTransform(src: stats, profile: profile, strength: strength)
        return cubeData(transform: transform)
    }

    static func cubeData(transform: LookTransform) -> Data {
        let n = dimension
        let denom = Double(n - 1)
        var values = [Float](repeating: 0, count: n * n * n * 4)
        var idx = 0
        for bi in 0..<n {
            let bv = Double(bi) / denom
            for gi in 0..<n {
                let gv = Double(gi) / denom
                for ri in 0..<n {
                    let rv = Double(ri) / denom
                    let lab = ColorMath.srgbToLab(r: rv, g: gv, b: bv)
                    let out = transform.apply(lab)
                    let rgb = ColorMath.labToSrgb(l: out.l, a: out.a, b: out.b)
                    values[idx] = Float(rgb.r)
                    values[idx + 1] = Float(rgb.g)
                    values[idx + 2] = Float(rgb.b)
                    values[idx + 3] = 1.0
                    idx += 4
                }
            }
        }
        return values.withUnsafeBufferPointer { buf in
            Data(buffer: buf)
        }
    }
}