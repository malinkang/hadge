import Foundation
import OctoKit
import SwiftyJSON
import os.log

extension GitHub {
    private enum RepositoryFileReadResult {
        case found(String)
        case missing
        case failed(GitHubRepositorySetupError)
    }

    func getRepository(
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        guard let config = self.config, let username = username() else {
            completionHandler(.failure(.notSignedIn))
            return
        }

        Octokit(config).repository(
            owner: username,
            name: GitHub.defaultRepository
        ) { response in
            switch response {
            case .success(let repository):
                os_log("Repository ID: %d", type: .debug, repository.id)
                self.verifyExistingRepository(
                    id: "\(repository.id)",
                    completionHandler: completionHandler
                )
            case .failure(let error as NSError):
                if error.code == 404 {
                    self.createRepository(completionHandler: completionHandler)
                } else {
                    completionHandler(.failure(self.setupError(from: error)))
                }
            case .failure(let error):
                completionHandler(.failure(.requestFailed(error.localizedDescription)))
            }
        }
    }

    private func verifyExistingRepository(
        id: String,
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        readRepositoryFile(path: GitHubRepositoryOwnership.markerPath) { result in
            switch result {
            case .found(let contents):
                guard GitHubRepositoryOwnership.isManagedMarker(contents) else {
                    completionHandler(.failure(.unsafeExistingRepository))
                    return
                }
                completionHandler(.success(id))
            case .missing:
                self.readRepositoryFile(path: "README.md") { readmeResult in
                    switch readmeResult {
                    case .found(let contents)
                        where GitHubRepositoryOwnership.isLegacyHadgeReadme(contents):
                        self.writeRepositoryMarker(completionHandler: completionHandler, id: id)
                    case .found, .missing:
                        completionHandler(.failure(.unsafeExistingRepository))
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
        completionHandler: @escaping (Result<String, GitHubRepositorySetupError>) -> Void
    ) {
        let url = URL(string: "https://api.github.com/user/repos")!
        var request = createRequest(url: url, httpMethod: "POST")
        let parameters: [String: Any] = [
            "name": GitHub.defaultRepository,
            "private": true,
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
                        completionHandler(.failure(.unsafeExistingRepository))
                    } else if status == 401 || status == 403 {
                        completionHandler(.failure(.permissionDenied))
                    } else {
                        completionHandler(.failure(.requestFailed("HTTP \(status)")))
                    }
                    return
                }
                guard let repositoryID = json?["id"].int else {
                    completionHandler(.failure(.requestFailed("仓库创建成功，但响应中没有仓库 ID。")))
                    return
                }
                self.writeRepositoryMarker(
                    completionHandler: completionHandler,
                    id: String(repositoryID)
                )
            }
        } catch {
            completionHandler(.failure(.requestFailed(error.localizedDescription)))
        }
    }

    private func writeRepositoryMarker(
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
            string: "https://api.github.com/repos/\(username)/\(GitHub.defaultRepository)/contents/\(escapedPath)"
        )!
        let request = createRequest(url: url, httpMethod: "GET")

        handleRequest(request) { json, status, error in
            if let error = error {
                completionHandler(.failed(.requestFailed(error.localizedDescription)))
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
        return .requestFailed(error.localizedDescription)
    }
}
