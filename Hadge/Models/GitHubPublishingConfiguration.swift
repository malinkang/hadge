import Foundation

enum StaticSiteProvider: String, CaseIterable {
    case githubPages = "github-pages"
    case vercel
    case cloudflarePages = "cloudflare-pages"

    var title: String {
        switch self {
        case .githubPages:
            return "GitHub Pages"
        case .vercel:
            return "Vercel"
        case .cloudflarePages:
            return "Cloudflare"
        }
    }

    var detail: String {
        switch self {
        case .githubPages:
            return "同一数据仓库自动发布"
        case .vercel:
            return "同步后连接同一仓库部署"
        case .cloudflarePages:
            return "同步后连接同一仓库部署"
        }
    }

    var requiresPublicRepository: Bool {
        self == .githubPages
    }
}

struct GitHubPublishingOptions {
    let repositoryName: String
    let publishesStaticSite: Bool
    let siteProvider: StaticSiteProvider

    static var current: GitHubPublishingOptions {
        GitHubPublishingOptions(
            repositoryName: GitHubPublishingPreferences.repositoryName,
            publishesStaticSite: GitHubPublishingPreferences.publishesStaticSite,
            siteProvider: GitHubPublishingPreferences.siteProvider
        )
    }
}

enum GitHubPublishingPreferences {
    static let defaultRepositoryName = "health"

    private static let publishesStaticSiteKey = "github.publishing.publishesStaticSite"
    private static let repositoryNameKey = "github.publishing.repositoryName"
    private static let siteProviderKey = "github.publishing.siteProvider"

    static var publishesStaticSite: Bool {
        get {
            if UserDefaults.standard.object(forKey: publishesStaticSiteKey) == nil {
                return false
            }
            return UserDefaults.standard.bool(forKey: publishesStaticSiteKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: publishesStaticSiteKey)
        }
    }

    static var repositoryName: String {
        get {
            guard
                let stored = UserDefaults.standard.string(forKey: repositoryNameKey),
                let normalized = normalizedRepositoryName(stored)
            else {
                return defaultRepositoryName
            }
            return normalized
        }
        set {
            guard let normalized = normalizedRepositoryName(newValue) else { return }
            UserDefaults.standard.set(normalized, forKey: repositoryNameKey)
        }
    }

    static var siteProvider: StaticSiteProvider {
        get {
            guard
                let stored = UserDefaults.standard.string(forKey: siteProviderKey),
                let provider = StaticSiteProvider(rawValue: stored)
            else {
                return .githubPages
            }
            return provider
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: siteProviderKey)
        }
    }

    static func normalizedRepositoryName(_ value: String) -> String? {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized != ".", normalized != ".." else { return nil }
        let allowed = CharacterSet.alphanumerics
            .union(CharacterSet(charactersIn: "._-"))
        guard
            !normalized.isEmpty,
            normalized.count <= 100,
            normalized.unicodeScalars.allSatisfy(allowed.contains)
        else {
            return nil
        }
        return normalized
    }
}
