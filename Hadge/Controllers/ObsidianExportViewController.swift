import UIKit
import UniformTypeIdentifiers

final class ObsidianExportViewController: UIViewController, UIDocumentPickerDelegate {
    private static let bookmarkKey = "obsidianVaultBookmark"
    private let rangeControl = UISegmentedControl(items: ["7 天", "30 天", "90 天", "全部"])
    private let folderLabel = UILabel()
    private let statusLabel = UILabel()
    private let folderButton = UIButton(type: .system)
    private let exportButton = UIButton(type: .system)
    private let indicator = UIActivityIndicatorView(style: .medium)
    private var vault: URL?
    private var exportAfterPicking = false
    private var builder: HealthExportSnapshotBuilder?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "导出到 Obsidian"
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "关闭", style: .done, target: self, action: #selector(close)
        )
        vault = restoreVault()
        configureView()
        updateFolderLabel()
    }

    private func configureView() {
        let description = UILabel()
        description.text = "在“文件”中选择你的 Obsidian 仓库。每一天会在 Hadge 文件夹中生成一篇 Markdown，包含步数、饮水、睡眠、体重、活动圆环和运动摘要。"
        let tip = UILabel()
        tip.text = "重新导出会更新 Hadge 已生成的部分。你可以把自己的笔记写在生成内容下方。"
        for label in [description, tip, folderLabel, statusLabel] {
            label.font = .preferredFont(forTextStyle: .body)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }
        tip.textColor = .secondaryLabel
        statusLabel.textColor = .secondaryLabel
        folderLabel.font = .preferredFont(forTextStyle: .headline)
        rangeControl.accessibilityLabel = "导出日期范围"
        rangeControl.selectedSegmentIndex = 1
        folderButton.setTitle("选择 Vault 文件夹", for: .normal)
        folderButton.addTarget(self, action: #selector(changeFolder), for: .touchUpInside)
        exportButton.setTitle("导出 Markdown", for: .normal)
        exportButton.addTarget(self, action: #selector(exportRequested), for: .touchUpInside)
        exportButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        exportButton.backgroundColor = .systemIndigo
        exportButton.setTitleColor(.white, for: .normal)
        exportButton.setTitleColor(.lightGray, for: .disabled)
        exportButton.layer.cornerRadius = 12
        for button in [folderButton, exportButton] {
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        }
        indicator.hidesWhenStopped = true

        let content = UIStackView(arrangedSubviews: [description, folderLabel, folderButton, rangeControl,
                                                     exportButton, indicator, statusLabel, tip])
        content.axis = .vertical
        content.spacing = 16
        let scroll = UIScrollView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 22),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -22),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 22),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -22),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -44)
        ])
    }

    @objc private func close() { dismiss(animated: true) }

    @objc private func changeFolder() { pickFolder(thenExport: false) }

    @objc private func exportRequested() {
        if let vault = vault {
            export(to: vault)
        } else {
            pickFolder(thenExport: true)
        }
    }

    private func pickFolder(thenExport: Bool) {
        exportAfterPicking = thenExport
        let picker: UIDocumentPickerViewController
        if #available(iOS 14, *) {
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        } else {
            picker = UIDocumentPickerViewController(documentTypes: ["public.folder"], in: .open)
        }
        picker.delegate = self
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        guard url.startAccessingSecurityScopedResource() else {
            statusLabel.text = "无法访问所选文件夹，请重新选择。"
            return
        }
        let bookmark = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        url.stopAccessingSecurityScopedResource()
        UserDefaults.standard.set(bookmark, forKey: Self.bookmarkKey)
        vault = url
        updateFolderLabel()
        statusLabel.text = bookmark == nil ? "本次可以导出，下次打开 Hadge 时需重新选择文件夹。" : nil
        if exportAfterPicking { export(to: url) }
    }

    private func restoreVault() -> URL? {
        guard let bookmark = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return nil }
        var stale = false
        let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
        guard !stale, let url = url, url.startAccessingSecurityScopedResource() else {
            UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
            return nil
        }
        url.stopAccessingSecurityScopedResource()
        return url
    }

    private func updateFolderLabel() {
        folderLabel.text = vault.map { "\($0.lastPathComponent) / Hadge" } ?? "尚未选择 Vault"
        folderButton.setTitle(vault == nil ? "选择 Vault 文件夹" : "更换 Vault 文件夹", for: .normal)
    }

    private func selectedRange() -> HealthExportDateRange? {
        let end = Date()
        let calendar = DashboardCalendar.calendar
        let days = [7, 30, 90]
        guard days.indices.contains(rangeControl.selectedSegmentIndex) else { return nil }
        let count = days[rangeControl.selectedSegmentIndex]
        let today = calendar.startOfDay(for: end)
        let start = calendar.date(byAdding: .day, value: 1 - count, to: today) ?? today
        return HealthExportDateRange(start: start, end: end)
    }

    private func export(to url: URL) {
        guard builder == nil else { return }
        let builder = HealthExportSnapshotBuilder()
        self.builder = builder
        setExporting(true)
        statusLabel.text = "正在读取 Apple 健康…"
        builder.build(includeRawRecords: false, range: selectedRange(), includeWeight: true,
                      includeWorkoutDetails: false, progress: { [weak self] text in
            self?.statusLabel.text = text
        }) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let error):
                DispatchQueue.main.async { self.finish(.failure(error)) }
            case .success(let snapshot):
                DispatchQueue.main.async { self.statusLabel.text = "正在写入 Markdown…" }
                DispatchQueue.global(qos: .userInitiated).async {
                    let report = Result { try ObsidianExport.writeToVault(snapshot, at: url) }
                    DispatchQueue.main.async { self.finish(report) }
                }
            }
        }
    }

    private func setExporting(_ exporting: Bool) {
        exportButton.isEnabled = !exporting
        folderButton.isEnabled = !exporting
        rangeControl.isEnabled = !exporting
        navigationItem.rightBarButtonItem?.isEnabled = !exporting
        navigationController?.isModalInPresentation = exporting
        if exporting { indicator.startAnimating() } else { indicator.stopAnimating() }
    }

    private func finish(_ result: Result<ObsidianExportReport, Error>) {
        builder = nil
        setExporting(false)
        let message: String
        switch result {
        case .failure(let error):
            message = "导出失败。\(error.localizedDescription)"
        case .success(let report) where report.total == 0:
            message = "所选日期范围没有可导出的记录。可扩大范围，或在 Apple 健康中检查读取权限。"
        case .success(let report):
            let title = report.failed == 0 ? "导出完成" : "部分文件未能写入"
            var lines = [title, "新增 \(report.created) 篇 · 更新 \(report.updated) 篇 · 已是最新 \(report.unchanged) 篇"]
            if report.protected > 0 { lines.append("保留 \(report.protected) 篇已有或已编辑的笔记。") }
            if let failure = report.firstFailure { lines.append("\(report.failed) 篇写入失败。\(failure)") }
            message = lines.joined(separator: "\n")
        }
        statusLabel.text = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}
