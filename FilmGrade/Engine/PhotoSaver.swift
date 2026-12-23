import Foundation
import Photos

/// Saves an exported video into the system Photos library.
enum PhotoSaver {
    static func saveVideo(at url: URL) async throws {
        let status = await requestAddOnly()
        guard status == .authorized || status == .limited else {
            throw GradeError.saveFailed("没有相册写入权限，请到 设置 → 仿色 → 照片 中允许")
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }, completionHandler: { success, error in
                if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(throwing: error ?? GradeError.saveFailed("未知错误"))
                }
            })
        }
    }

    private static func requestAddOnly() async -> PHAuthorizationStatus {
        await withCheckedContinuation { (continuation: CheckedContinuation<PHAuthorizationStatus, Never>) in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                continuation.resume(returning: status)
            }
        }
    }
}