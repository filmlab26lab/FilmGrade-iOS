import Foundation
import CoreGraphics

/// A small RGBA8 bitmap (4 bytes per pixel, R first) used for colour analysis.
struct RGBImage {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    var count: Int { width * height }
}

enum PixelSampler {

    /// Rasterises any CGImage into an sRGB RGBA8 bitmap, downscaled to `width`.
    static func rgbImage(from image: CGImage, width targetWidth: Int = 480) -> RGBImage? {
        let srcW = image.width
        let srcH = image.height
        guard srcW > 0, srcH > 0 else { return nil }
        let w = min(targetWidth, srcW)
        let h = max(1, Int((Double(w) * Double(srcH) / Double(srcW)).rounded()))
        var data = [UInt8](repeating: 0, count: w * h * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue
        let drawn: Bool = data.withUnsafeMutableBytes { raw -> Bool in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(data: base,
                                      width: w,
                                      height: h,
                                      bitsPerComponent: 8,
                                      bytesPerRow: w * 4,
                                      space: space,
                                      bitmapInfo: bitmapInfo) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        return RGBImage(width: w, height: h, pixels: data)
    }

    /// Drops black letterbox rows, like crop_bars() in grade.py.
    static func cropBars(_ img: RGBImage) -> RGBImage {
        var first = -1
        var last = -1
        for row in 0..<img.height {
            var sum = 0
            let base = row * img.width * 4
            for x in 0..<img.width {
                let p = base + x * 4
                sum += Int(img.pixels[p]) + Int(img.pixels[p + 1]) + Int(img.pixels[p + 2])
            }
            let mean = Double(sum) / Double(img.width * 3)
            if mean > 6 {
                if first < 0 { first = row }
                last = row
            }
        }
        guard first >= 0, last - first >= 10 else { return img }
        let start = first + 2
        let end = last - 2 // exclusive, matches Python slice [first+2 : last-2]
        guard end > start else { return img }
        let startByte = start * img.width * 4
        let endByte = end * img.width * 4
        return RGBImage(width: img.width,
                        height: end - start,
                        pixels: Array(img.pixels[startByte..<endByte]))
    }

    /// Evenly-strided Lab samples (an unbiased stand-in for random sampling).
    static func labSamples(from img: RGBImage, maxSamples: Int = 60000) -> [LabColor] {
        let n = img.count
        guard n > 0 else { return [] }
        let step = max(1, n / max(1, maxSamples))
        let scale = 1.0 / 255.0
        var out: [LabColor] = []
        out.reserveCapacity(n / step + 1)
        var i = 0
        while i < n {
            let p = i * 4
            out.append(ColorMath.srgbToLab(r: Double(img.pixels[p]) * scale,
                                           g: Double(img.pixels[p + 1]) * scale,
                                           b: Double(img.pixels[p + 2]) * scale))
            i += step
        }
        return out
    }

    /// Evenly-strided RGB samples in 0...255, flattened as r,g,b triples.
    static func rgbSamples(from img: RGBImage, maxSamples: Int = 40000) -> [Double] {
        let n = img.count
        guard n > 0 else { return [] }
        let step = max(1, n / max(1, maxSamples))
        var out: [Double] = []
        out.reserveCapacity((n / step + 1) * 3)
        var i = 0
        while i < n {
            let p = i * 4
            out.append(Double(img.pixels[p]))
            out.append(Double(img.pixels[p + 1]))
            out.append(Double(img.pixels[p + 2]))
            i += step
        }
        return out
    }
}