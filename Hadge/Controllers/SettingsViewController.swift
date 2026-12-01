import UIKit

protocol ReusableViewEnum {}

extension ReusableViewEnum where Self: RawRepresentable, Self.RawValue == Int {
    static var all: [Self] {
        var index = 0
        var allItems = [Self]()
        while let item = Self(rawValue: index) {
            allItems.append(item)
            index += 1
        }
        return allItems
    }

    static func build(with value: Int) -> Self {
        guard let row = Self(rawValue: value) else {
            fatalError("Unimplemented value: \(value)")
        }
        return row
    }
}

private enum SettingsSections: Int, ReusableViewEnum {
    case appearance = 0
    case export
    case sync
    case debug
}

class SettingsViewController: EntireTableViewController {
    var appearanceHelper = SettingsAppearanceHelper()
    var debugHelper = SettingsDebugHelper()
    var syncHelper = SettingsSyncHelper()
    var exportHelper = SettingsExportDestinationsHelper()
    var pendingPublishingOptions: GitHubPublishingOptions?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "设置"
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return SettingsSections.all.count - debugOffset()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch SettingsSections.build(with: section) {
        case .appearance:
            return 3
        case .sync:
            return syncHelper.numberOfRows()
        case .export:
            return exportHelper.numberOfRows
        case .debug:
            return 3
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch SettingsSections.build(with: indexPath.section) {
        case .appearance:
            appearanceHelper.overrideUserInterfaceStyle = self.overrideUserInterfaceStyle
            return appearanceHelper.tableView(tableView, cellForRow: indexPath.row)
        case .sync:
            return syncHelper.tableView(tableView, cellForRow: indexPath.row)
        case .export:
            return exportHelper.tableView(tableView, cellForRow: indexPath.row)
        case .debug:
            return debugHelper.tableView(tableView, cellForRow: indexPath.row)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        switch SettingsSections.build(with: indexPath.section) {
        case .appearance:
            appearanceHelper.tableView(tableView, didSelectRow: indexPath.row, viewController: self)
        case .sync:
            syncHelper.tableView(tableView, didSelectRow: indexPath.row, viewController: self)
        case .export:
            exportHelper.tableView(tableView, didSelectRow: indexPath.row, viewController: self)
        case .debug:
            debugHelper.tableView(tableView, didSelectRow: indexPath.row, viewController: self)
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch SettingsSections.build(with: section) {
        case .appearance:
            return "外观"
        case .sync:
            return "自动同步"
        case .export:
            return "数据导出"
        case .debug:
            return "调试"
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch SettingsSections.build(with: section) {
        case .appearance:
            return nil
        case .sync:
            return "HealthKit CSV 与可选静态页会写入同一个仓库。GitHub Pages 模式会将仓库设为公开；Vercel 和 Cloudflare 可在同步后连接该仓库部署。重新上传会应用最新的仓库名、可见性和托管设置。"
        case .export:
            return "GitHub 使用可自定义名称的健康仓库；Notion 使用“同步 ID”增量更新模板；JSON 和 CSV 可通过系统分享，Obsidian 会将每日 Markdown 保存到你选择的 Vault。"
        case .debug:
            return "此区域只会在调试构建中显示。"
        }
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if segue.identifier == "UploadSegue" {
            let setupViewController = segue.destination as? SetupViewController
            setupViewController?.delegate = self
            if let pendingPublishingOptions = pendingPublishingOptions {
                setupViewController?.publishingOptions = pendingPublishingOptions
            }
        }
    }

    @IBAction func dismiss(_ sender: Any) {
        self.navigationController!.dismiss(animated: true)
    }

    @objc func didFinishUpload() {
        NotificationCenter.default.removeObserver(self, name: .didSetUpRepository, object: nil)
        tableView.reloadData()
    }

    func debugOffset() -> Int {
        return Constants.debug ? 0 : 1
    }
}

private enum SettingsExportDestination: Int, CaseIterable {
    case github
    case notion
    case obsidian
    case json
    case csv

    var title: String {
        switch self {
        case .github: return "GitHub"
        case .notion: return "Notion"
        case .obsidian: return "Obsidian"
        case .json: return "JSON"
        case .csv: return "CSV"
        }
    }

    var detail: String {
        switch self {
        case .github: return "选择仓库并可选发布静态健康页"
        case .notion: return "导出到指定的 Notion 数据库"
        case .obsidian: return "将每日健康记录保存为 Markdown"
        case .json: return "导出完整健康数据快照"
        case .csv: return "按数据类型导出表格文件"
        }
    }

    var symbolName: String {
        switch self {
        case .github: return "chevron.left.forwardslash.chevron.right"
        case .notion: return "doc.text.fill"
        case .obsidian: return "diamond.fill"
        case .json: return "curlybraces"
        case .csv: return "tablecells"
        }
    }

    var tintColor: UIColor {
        switch self {
        case .github: return .label
        case .notion: return .systemBlue
        case .obsidian: return .systemPurple
        case .json: return .systemOrange
        case .csv: return .systemGreen
        }
    }

    var availabilityText: String {
        switch self {
        case .github, .notion, .json, .csv: return "已支持"
        case .obsidian: return "即将支持"
        }
    }
}

final class SettingsExportDestinationsHelper: NSObject {
    var numberOfRows: Int {
        SettingsExportDestination.allCases.count
    }

    func tableView(_ tableView: UITableView, cellForRow row: Int) -> UITableViewCell {
        guard let destination = SettingsExportDestination(rawValue: row) else {
            return UITableViewCell()
        }
        let identifier = "SettingsExportCell"
        let cell = tableView.dequeueReusableCell(withIdentifier: identifier)
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: identifier)
        cell.textLabel?.text = destination.title
        cell.detailTextLabel?.text = "\(destination.detail) · \(destination.availabilityText)"
        cell.imageView?.image = UIImage(systemName: destination.symbolName)
        cell.imageView?.tintColor = destination.tintColor
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityLabel = "\(destination.title)，\(destination.detail)，\(destination.availabilityText)"
        return cell
    }

    func tableView(
        _ tableView: UITableView,
        didSelectRow row: Int,
        viewController: SettingsViewController
    ) {
        guard let destination = SettingsExportDestination(rawValue: row) else {
            return
        }

        switch destination {
        case .github:
            exportToGitHub(from: viewController)
        case .notion:
            present(
                NotionExportViewController(),
                from: viewController
            )
        case .json:
            present(
                FileExportViewController(format: .json),
                from: viewController
            )
        case .csv:
            present(
                FileExportViewController(format: .csv),
                from: viewController
            )
        case .obsidian:
            present(ObsidianExportViewController(), from: viewController)
        }
    }

    private func exportToGitHub(from viewController: SettingsViewController) {
        guard GitHub.shared().isSignedIn() else {
            let storyboard = UIStoryboard(name: "Main", bundle: Bundle.main)
            guard let setup = storyboard.instantiateViewController(
                withIdentifier: "SetupPageViewController"
            ) as? SetupPageViewController else {
                return
            }
            setup.startsAtGitHub = true
            setup.modalPresentationStyle = .fullScreen
            viewController.present(setup, animated: true)
            return
        }

        let publishing = GitHubPublishingFlowController(
            onStartSync: { [weak viewController] options in
                guard let viewController = viewController else { return }
                viewController.pendingPublishingOptions = options
                NotificationCenter.default.addObserver(
                    viewController,
                    selector: #selector(SettingsViewController.didFinishUpload),
                    name: .didSetUpRepository,
                    object: nil
                )
                viewController.performSegue(
                    withIdentifier: "UploadSegue",
                    sender: self
                )
            }
        )
        viewController.present(publishing, animated: true)
    }

    private func present(
        _ destination: UIViewController,
        from viewController: SettingsViewController
    ) {
        let navigation = UINavigationController(rootViewController: destination)
        navigation.navigationBar.prefersLargeTitles = false
        navigation.modalPresentationStyle = .pageSheet
        viewController.present(navigation, animated: true)
    }
}
