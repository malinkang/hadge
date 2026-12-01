import Foundation

enum GitHubRepositoryOwnership {
    static let markerPath = ".hadge-repository.json"
    static let markerContents = """
    {
      "schemaVersion": 1,
      "managedBy": "Hadge",
      "format": "health-data"
    }
    """

    static func isManagedMarker(_ contents: String?) -> Bool {
        guard
            let data = contents?.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            let dictionary = object as? [String: Any],
            dictionary["schemaVersion"] as? Int == 1,
            dictionary["managedBy"] as? String == "Hadge",
            dictionary["format"] as? String == "health-data"
        else {
            return false
        }
        return true
    }

    static func isLegacyHadgeReadme(_ contents: String?) -> Bool {
        guard let contents = contents?.lowercased() else {
            return false
        }
        let normalized = contents
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return normalized.contains("this repo is automatically updated by hadge") ||
            normalized.contains("this repo is managed by hadge")
    }
}

enum GitHubRepositorySetupError: LocalizedError {
    case notSignedIn
    case permissionDenied
    case unsafeExistingRepository
    case verificationFailed
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return "GitHub 账号未登录或登录已失效。"
        case .permissionDenied:
            return "当前 GitHub 账号没有访问或创建 health 仓库的权限。"
        case .unsafeExistingRepository:
            return "当前账号下已经有名为 health 的仓库，但它不是 Hadge 创建的。为避免覆盖无关数据，本次同步已停止。请先重命名或删除该仓库，再重新同步。"
        case .verificationFailed:
            return "无法确认 health 仓库是否由 Hadge 管理。为避免写入无关仓库，本次同步已停止。"
        case .requestFailed(let message):
            return "GitHub 操作失败：\(message)"
        }
    }
}
