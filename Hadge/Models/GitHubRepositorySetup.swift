// swiftlint:disable file_length
import Foundation
import OctoKit
import SwiftyJSON
import os.log

enum GitHubRepositoryAvailability: Equatable {
    case available
    case managed
    case conflict
}

extension GitHub {
    private enum RepositoryFileReadResult {
        case found(String)
        case missing
        case failed(GitHubRepositorySetupError)
    }

    private enum RepositoryVerificationResult {
        case managed
        case legacyManaged
        case conflict
    }

    func checkRepositoryAvailability(
        name: String,
        completionHandler: @escaping (
            Result<GitHubRepositoryAvailability, GitHubRepositorySetupError>
        ) -> Void
    ) {
        guard let config = self.config, let username = username() else {
            completionHandler(.failure(.notSignedIn))
            return
        }
        guard let repositoryName = GitHubPublishingPreferences.normalizedRepositoryName(name) else {
            completionHandler(.failure(.invalidRepositoryName))
            return
        }

        Octokit(config).repository(owner: username, name: repositoryName) { response in
            switch response {
            case .success(let repository):
                self.verifyExistingRepository(
                    name: repositoryName,
                    id: "\(repository.id)",
                    migrateLegacyMarker: false
                ) { result in
                    switch result {
                    case .success:
                        completionHandler(.success(.managed))
                    case .failure(.repositoryExists):
                        completionHandler(.success(.conflict))
                    case .failure(let error):
                        completionHandler(.failure(error))
                    }
                }
            case .failure(let error as NSError):
                if error.code == 404 {
                    completionHandler(.success(.available))
                } else {
                    completionHandler(.failure(self.setupError(from: error)))
                }
            }
        }
    }

    func getRepository(
        options: GitHubPublishingOptions,
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        guard let config = self.config, let username = username() else {
            completionHandler(.failure(.notSignedIn))
            return
        }
        guard
            let repositoryName = GitHubPublishingPreferences.normalizedRepositoryName(
                options.repositoryName
            )
        else {
            completionHandler(.failure(.invalidRepositoryName))
            return
        }
        GitHubPublishingPreferences.repositoryName = repositoryName

        Octokit(config).repository(owner: username, name: repositoryName) { response in
            switch response {
            case .success(let repository):
                os_log("Repository ID: %d", type: .debug, repository.id)
                self.verifyExistingRepository(
                    name: repositoryName,
                    id: "\(repository.id)",
                    migrateLegacyMarker: true
                ) { result in
                    switch result {
                    case .success(let repositoryID):
                        self.applyPublishingOptions(
                            options,
                            repositoryID: repositoryID,
                            isPrivate: repository.isPrivate,
                            completionHandler: completionHandler
                        )
                    case .failure(let error):
                        completionHandler(.failure(error))
                    }
                }
            case .failure(let error as NSError):
                if error.code == 404 {
                    self.createRepository(
                        name: repositoryName,
                        options: options,
                        completionHandler: completionHandler
                    )
                } else {
                    completionHandler(.failure(self.setupError(from: error)))
                }
            }
        }
    }

    private func verifyExistingRepository(
        name: String,
        id: String,
        migrateLegacyMarker: Bool,
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        verifyRepositoryContents(name: name) { state in
            switch state {
            case .success(.managed):
                completionHandler(.success(id))
            case .success(.legacyManaged):
                guard migrateLegacyMarker else {
                    completionHandler(.success(id))
                    return
                }
                self.writeRepositoryMarker(
                    name: name,
                    completionHandler: completionHandler,
                    id: id
                )
            case .success(.conflict):
                completionHandler(.failure(.repositoryExists(name)))
            case .failure(let error):
                completionHandler(.failure(error))
            }
        }
    }

    private func verifyRepositoryContents(
        name: String,
        completionHandler: @escaping (Result<RepositoryVerificationResult, GitHubRepositorySetupError>) -> Void
    ) {
        readRepositoryFile(name: name, path: GitHubRepositoryOwnership.markerPath) { result in
            switch result {
            case .found(let contents):
                completionHandler(.success(
                    GitHubRepositoryOwnership.isManagedMarker(contents)
                        ? .managed
                        : .conflict
                ))
            case .missing:
                self.readRepositoryFile(name: name, path: "README.md") { readmeResult in
                    switch readmeResult {
                    case .found(let contents)
                        where GitHubRepositoryOwnership.isLegacyHadgeReadme(contents):
                        completionHandler(.success(.legacyManaged))
                    case .found, .missing:
                        completionHandler(.success(.conflict))
                    case .failed(let error):
                        completionHandler(.failure(error))
                    }
                }
            case .failed(let error):
                completionHandler(.failure(error))
            }
        }
    }

    private func createRepository(
        name: String,
        options: GitHubPublishingOptions,
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        let wantsPublicRepository = options.publishesStaticSite &&
            options.siteProvider.requiresPublicRepository
        let url = URL(string: "https://api.github.com/user/repos")!
        var request = createRequest(url: url, httpMethod: "POST")
        let parameters: [String: Any] = [
            "name": name,
            "private": !wantsPublicRepository,
            "auto_init": true
        ]

        do {
            request.httpBody = try JSON(parameters).rawData()
            handleRequest(request) { json, status, error in
                if let error = error {
                    completionHandler(.failure(.requestFailed(error.localizedDescription)))
                    return
                }
                guard status == 200 || status == 201 else {
                    if status == 422 {
                        completionHandler(.failure(.repositoryExists(name)))
                    } else if status == 401 || status == 403 {
                        completionHandler(.failure(.permissionDenied))
                    } else {
                        completionHandler(.failure(.requestFailed("HTTP \(status)")))
                    }
                    return
                }
                guard let repositoryID = json?["id"].int else {
                    completionHandler(.failure(.verificationFailed))
                    return
                }
                self.writeRepositoryMarker(
                    name: name,
                    completionHandler: { markerResult in
                        switch markerResult {
                        case .success(let id):
                            self.applyPublishingOptions(
                                options,
                                repositoryID: id,
                                isPrivate: !wantsPublicRepository,
                                completionHandler: completionHandler
                            )
                        case .failure(let error):
                            completionHandler(.failure(error))
                        }
                    },
                    id: String(repositoryID)
                )
            }
        } catch {
            completionHandler(.failure(.requestFailed(error.localizedDescription)))
        }
    }

    private func applyPublishingOptions(
        _ options: GitHubPublishingOptions,
        repositoryID: String,
        isPrivate: Bool,
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        let wantsGitHubPages = options.publishesStaticSite &&
            options.siteProvider == .githubPages
        let wantsPrivateRepository = !wantsGitHubPages
        updateRepositoryVisibility(private: wantsPrivateRepository, current: isPrivate) { result in
            switch result {
            case .failure(let error):
                completionHandler(.failure(error))
            case .success:
                guard options.publishesStaticSite else {
                    self.disablePagesIfNeeded {
                        completionHandler(.success(repositoryID))
                    }
                    return
                }
                self.publishStaticSite { error in
                    if let error = error {
                        completionHandler(.failure(error))
                    } else if options.siteProvider == .githubPages {
                        self.fetchDefaultBranch { result in
                            switch result {
                            case .success(let branch):
                                self.enableGitHubPages(branch: branch) { error in
                                    if let error = error {
                                        completionHandler(.failure(error))
                                    } else {
                                        completionHandler(.success(repositoryID))
                                    }
                                }
                            case .failure(let error):
                                completionHandler(.failure(error))
                            }
                        }
                    } else {
                        completionHandler(.success(repositoryID))
                    }
                }
            }
        }
    }

    private func updateRepositoryVisibility(
        private shouldBePrivate: Bool,
        current isPrivate: Bool,
        completionHandler: @escaping (Result<Void, GitHubRepositorySetupError>) -> Void
    ) {
        guard shouldBePrivate != isPrivate else {
            completionHandler(.success(()))
            return
        }
        let url = URL(
            string: "https://api.github.com/repos/\(username()!)/\(repositoryName())"
        )!
        var request = createRequest(url: url, httpMethod: "PATCH")
        do {
            request.httpBody = try JSON(["private": shouldBePrivate]).rawData()
            handleRequest(request) { _, status, error in
                if let error = error {
                    completionHandler(.failure(.network(error.localizedDescription)))
                } else if status == 200 {
                    completionHandler(.success(()))
                } else if status == 401 || status == 403 {
                    completionHandler(.failure(.permissionDenied))
                } else {
                    completionHandler(.failure(.requestFailed(
                        "无法将 \(self.repositoryName()) 仓库设为\(shouldBePrivate ? "私有" : "公开")（HTTP \(status)）。"
                    )))
                }
            }
        } catch {
            completionHandler(.failure(.requestFailed(error.localizedDescription)))
        }
    }

    private func publishStaticSite(
        completionHandler: @escaping (GitHubRepositorySetupError?) -> Void
    ) {
        guard
            let fileURL = Bundle.main.url(
                forResource: "HealthSite",
                withExtension: "html"
            ),
            let html = try? String(contentsOf: fileURL, encoding: .utf8)
        else {
            completionHandler(.sitePublishingFailed("应用内缺少静态页模板。"))
            return
        }

        updateFile(
            path: "docs/index.html",
            content: html,
            message: "Update Hadge health site"
        ) { sha in
            completionHandler(
                sha == nil
                    ? .sitePublishingFailed("静态页写入失败，请检查 GitHub 仓库权限。")
                    : nil
            )
        }
    }

    private func fetchDefaultBranch(
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        let url = URL(
            string: "https://api.github.com/repos/\(username()!)/\(repositoryName())"
        )!
        let request = createRequest(url: url, httpMethod: "GET")
        handleRequest(request) { json, status, error in
            if let error = error {
                completionHandler(.failure(.network(error.localizedDescription)))
                return
            }
            if status == 401 || status == 403 {
                completionHandler(.failure(.permissionDenied))
                return
            }
            guard
                status == 200,
                let branch = json?["default_branch"].string,
                !branch.isEmpty
            else {
                completionHandler(.failure(.pagesSetupFailed(
                    "无法读取仓库的默认分支（HTTP \(status)）。"
                )))
                return
            }
            completionHandler(.success(branch))
        }
    }

    private func enableGitHubPages(
        branch: String,
        completionHandler: @escaping (GitHubRepositorySetupError?) -> Void
    ) {
        configurePagesSource(method: "POST", branch: branch) { result in
            switch result {
            case .success:
                completionHandler(nil)
            case .alreadyExists:
                self.configurePagesSource(method: "PUT", branch: branch) { updateResult in
                    switch updateResult {
                    case .success:
                        completionHandler(nil)
                    case .alreadyExists:
                        completionHandler(nil)
                    case .failure(let error):
                        completionHandler(error)
                    }
                }
            case .failure(let error):
                completionHandler(error)
            }
        }
    }

    private enum PagesConfigurationResult {
        case success
        case alreadyExists
        case failure(GitHubRepositorySetupError)
    }

    private func configurePagesSource(
        method: String,
        branch: String,
        completionHandler: @escaping (PagesConfigurationResult) -> Void
    ) {
        let url = URL(
            string: "https://api.github.com/repos/\(username()!)/\(repositoryName())/pages"
        )!
        var request = createRequest(url: url, httpMethod: method)
        do {
            request.httpBody = try JSON([
                "source": [
                    "branch": branch,
                    "path": "/docs"
                ]
            ]).rawData()
            handleRequest(request) { _, status, error in
                if let error = error {
                    completionHandler(.failure(.network(error.localizedDescription)))
                    return
                }
                if (200...204).contains(status) {
                    completionHandler(.success)
                } else if method == "POST" && status == 409 {
                    completionHandler(.alreadyExists)
                } else if status == 401 || status == 403 {
                    completionHandler(.failure(.permissionDenied))
                } else {
                    completionHandler(.failure(.pagesSetupFailed("HTTP \(status)")))
                }
            }
        } catch {
            completionHandler(.failure(.pagesSetupFailed(error.localizedDescription)))
        }
    }

    private func disablePagesIfNeeded(completionHandler: @escaping () -> Void) {
        let url = URL(
            string: "https://api.github.com/repos/\(username()!)/\(repositoryName())/pages"
        )!
        let request = createRequest(url: url, httpMethod: "DELETE")
        handleRequest(request) { _, _, _ in
            completionHandler()
        }
    }

    private func writeRepositoryMarker(
        name: String,
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void,
        id: String
    ) {
        updateFile(
            path: GitHubRepositoryOwnership.markerPath,
            content: GitHubRepositoryOwnership.markerContents,
            message: "Mark repository as managed by Hadge"
        ) { sha in
            guard sha != nil else {
                completionHandler(.failure(.verificationFailed))
                return
            }
            completionHandler(.success(id))
        }
    }

    private func readRepositoryFile(
        name: String,
        path: String,
        completionHandler: @escaping (RepositoryFileReadResult) -> Void
    ) {
        guard let username = username() else {
            completionHandler(.failed(.notSignedIn))
            return
        }
        let escapedPath = path.addingPercentEncoding(
            withAllowedCharacters: CharacterSet.urlQueryAllowed
        )!
        let url = URL(
            string: "https://api.github.com/repos/\(username)/\(name)/contents/\(escapedPath)"
        )!
        let request = createRequest(url: url, httpMethod: "GET")

        handleRequest(request) { json, status, error in
            if let error = error {
                completionHandler(.failed(.network(error.localizedDescription)))
                return
            }
            if status == 404 {
                completionHandler(.missing)
                return
            }
            guard status == 200 else {
                if status == 401 || status == 403 {
                    completionHandler(.failed(.permissionDenied))
                } else {
                    completionHandler(.failed(.requestFailed("HTTP \(status)")))
                }
                return
            }
            guard
                let encoded = json?["content"].string,
                let data = Data(
                    base64Encoded: encoded,
                    options: .ignoreUnknownCharacters
                ),
                let contents = String(data: data, encoding: .utf8)
            else {
                completionHandler(.failed(.verificationFailed))
                return
            }
            completionHandler(.found(contents))
        }
    }

    private func setupError(from error: NSError) -> GitHubRepositorySetupError {
        if error.code == 401 || error.code == 403 {
            return .permissionDenied
        }
        return .network(error.localizedDescription)
    }
}
