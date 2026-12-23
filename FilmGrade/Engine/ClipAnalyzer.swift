import Foundation
import AVFoundation

/// Measures a clip's colour statistics from 8 evenly-spaced frames,
/// the same way `clip_frames()` + `stats()` do in grade.py.
enum ClipAnalyzer {
    static func analyze(url: URL) async throws -> ClipStats {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        let seconds = CMTimeGetSeconds(duration)
        guard seconds.isFinite, seconds > 0 else { throw GradeError.unreadableVideo }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: 480, height: 4000)

        var labs: [LabColor] = []
        let frameCount = 8
        for k in 0..<frameCount {
            let t = CMTime(seconds: seconds * (Double(k) + 0.5) / Double(frameCount),
                           preferredTimescale: 600)
            if let result = try? await generator.image(at: t),
               let rgb = PixelSampler.rgbImage(from: result.image, width: 480) {
                labs.append(contentsOf: PixelSampler.labSamples(from: rgb, maxSamples: 60000))
            }
        }
        guard labs.count > 200 else { throw GradeError.unreadableVideo }
        return StatsBuilder.stats(labs: labs)
    }
}