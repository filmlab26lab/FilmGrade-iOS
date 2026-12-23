import Foundation
import AVFoundation
import CoreImage

/// Applies the 3D LUT to video through AVVideoComposition + Core Image,
/// and exports the graded clip with the original audio kept.
enum VideoGrader {

    /// Builds a video composition that maps every frame through the colour cube.
    /// Attach it to an AVPlayerItem (preview) or an AVAssetExportSession (export).
    static func makeComposition(asset: AVAsset, cubeData: Data, grain: Double) -> AVVideoComposition {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)
        return AVVideoComposition(asset: asset) { request in
            let extent = request.sourceImage.extent
            var output = request.sourceImage

            if let filter = CIFilter(name: "CIColorCubeWithColorSpace") {
                filter.setValue(request.sourceImage.clampedToExtent(), forKey: kCIInputImageKey)
                filter.setValue(LUTBuilder.dimension, forKey: "inputCubeDimension")
                filter.setValue(cubeData, forKey: "inputCubeData")
                if let srgb = srgb {
                    filter.setValue(srgb, forKey: "inputColorSpace")
                }
                if let graded = filter.outputImage?.cropped(to: extent) {
                    output = graded
                }
            }

            if grain > 0, let grained = addGrain(to: output, amount: grain) {
                output = grained
            }
            request.finish(with: output, context: nil)
        }
    }

    /// Light film grain: monochrome random noise composited at a very low alpha
    /// (grain 3 ≈ 3 % opacity, grain 10 ≈ 10 %).
    private static func addGrain(to image: CIImage, amount: Double) -> CIImage? {
        let extent = image.extent
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: extent),
              let mono = CIFilter(name: "CIColorControls",
                                  parameters: [kCIInputImageKey: noise,
                                               kCIInputSaturationKey: 0.0])?.outputImage else {
            return nil
        }
        let alpha = min(max(amount / 100.0, 0.0), 0.25)
        guard alpha > 0,
              let veil = CIFilter(name: "CIColorMatrix",
                                  parameters: [kCIInputImageKey: mono,
                                               "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(alpha))])?.outputImage?.cropped(to: extent) else {
            return nil
        }
        return veil.composited(over: image).cropped(to: extent)
    }

    /// Exports the graded video to `url` (H.264 .mp4, audio copied when possible).
    @MainActor
    static func export(asset: AVAsset,
                       composition: AVVideoComposition,
                       to url: URL,
                       progress: @escaping @MainActor (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw GradeError.exportFailed("无法创建导出任务")
        }
        session.videoComposition = composition
        session.outputURL = url
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true

        let poller = Task { @MainActor in
            while !Task.isCancelled {
                progress(Double(session.progress))
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        defer { poller.cancel() }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                switch session.status {
                case .completed:
                    continuation.resume(returning: ())
                case .cancelled:
                    continuation.resume(throwing: GradeError.exportFailed("已取消"))
                default:
                    let msg = session.error?.localizedDescription ?? "未知错误"
                    continuation.resume(throwing: GradeError.exportFailed(msg))
                }
            }
        }
        progress(1.0)
    }
}