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
    case invalidRepositoryName
    case repositoryExists(String)
    case verificationFailed
    case network(String)
    case sitePublishingFailed(String)
    case pagesSetupFailed(String)
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return "GitHub 账号未登录或登录已失效。"
        case .permissionDenied:
            return "当前 GitHub 账号没有访问、创建或修改该健康仓库的权限。"
        case .invalidRepositoryName:
            return "仓库名无效。请使用字母、数字、点、下划线或连字符。"
        case .repositoryExists(let name):
            return "\(name) 仓库已经存在，而且不是 Hadge 管理的健康仓库。为避免覆盖无关数据，请换一个仓库名。"
        case .verificationFailed:
            return "无法确认该仓库是否由 Hadge 管理。为避免写入无关仓库，本次同步已停止。"
        case .network(let message):
            return "GitHub 网络请求失败：\(message)"
        case .sitePublishingFailed(let message):
            return "静态健康页发布失败：\(message)"
        case .pagesSetupFailed(let message):
            return "GitHub Pages 配置失败：\(message)"
        case .requestFailed(let message):
            return "GitHub 操作失败：\(message)"
        }
    }
}
