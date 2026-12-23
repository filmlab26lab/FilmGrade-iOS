import Foundation

enum GradeError: LocalizedError {
    case unreadableVideo
    case unreadableImage
    case notEnoughStills
    case exportFailed(String)
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .unreadableVideo:
            return "无法读取这段视频，换一个试试"
        case .unreadableImage:
            return "无法读取这些图片"
        case .notEnoughStills:
            return "至少需要 3 张能读取的剧照（6–12 张效果最好）"
        case .exportFailed(let msg):
            return "导出失败：\(msg)"
        case .saveFailed(let msg):
            return "保存到相册失败：\(msg)"
        }
    }
}

/// Returns a friendly message from any error (LocalizedError first).
func errorMessage(_ error: Error) -> String {
    if let localized = error as? LocalizedError,
       let message = localized.errorDescription,
       !message.isEmpty {
        return message
    }
    return error.localizedDescription
}
