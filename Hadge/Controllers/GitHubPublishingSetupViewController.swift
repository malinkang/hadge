import MapKit
import UIKit

// A focused setup flow for publishing selected health data to GitHub.
// swiftlint:disable file_length type_body_length function_body_length

final class GitHubPublishingFlowController: UINavigationController {
    private let onStartSync: (GitHubPublishingOptions) -> Void
    private let onCancel: (() -> Void)?

    init(
        onStartSync: @escaping (GitHubPublishingOptions) -> Void,
        onCancel: (() -> Void)? = nil
    ) {
        self.onStartSync = onStartSync
        self.onCancel = onCancel
        let first = GitHubPublishingSetupViewController()
        super.init(rootViewController: first)
        first.onContinue = { [weak self] in
            self?.showReview()
        }
        first.onCancel = { [weak self] in
            self?.cancel()
        }
        first.onSyncDataOnly = { [weak self] in
            self?.startSync(publishesStaticSite: false)
        }
        modalPresentationStyle = .fullScreen
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setNavigationBarHidden(true, animated: false)
        view.backgroundColor = .systemBackground
    }

    private func showReview() {
        let review = GitHubPublishingReviewViewController()
        review.onPreview = { [weak self] in
            self?.showPreview()
        }
        review.onBack = { [weak self] in
            self?.popViewController(animated: true)
        }
        review.onSyncDataOnly = { [weak self] in
            self?.startSync(publishesStaticSite: false)
        }
        pushViewController(review, animated: true)
    }

    private func showPreview() {
        let preview = GitHubSitePreviewViewController()
        preview.onPublish = { [weak self] in
            self?.startSync(publishesStaticSite: true)
        }
        preview.onBack = { [weak self] in
            self?.popViewController(animated: true)
        }
        pushViewController(preview, animated: true)
    }

    private func startSync(publishesStaticSite: Bool) {
        GitHubPublishingPreferences.publishesStaticSite = publishesStaticSite
        let options = GitHubPublishingOptions(
            repositoryName: GitHubPublishingPreferences.repositoryName,
            publishesStaticSite: publishesStaticSite,
            siteProvider: GitHubPublishingPreferences.siteProvider
        )
        dismiss(animated: true) { [onStartSync] in
            onStartSync(options)
        }
    }

    private func cancel() {
        dismiss(animated: true) { [onCancel] in
            onCancel?()
        }
    }
}

private class GitHubPublishingPageViewController: UIViewController {
    let scrollView = UIScrollView()
    let contentStack = UIStackView()
    let accentColor = UIColor(
        red: 0.86,
        green: 0.35,
        blue: 0.26,
        alpha: 1
    )

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        configureScrollView()
    }

    func configureScrollView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        view.addSubview(scrollView)

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 18
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            contentStack.leadingAnchor.constraint(
                equalTo: scrollView.contentLayoutGuide.leadingAnchor,
                constant: 24
            ),
            contentStack.trailingAnchor.constraint(
                equalTo: scrollView.contentLayoutGuide.trailingAnchor,
                constant: -24
            ),
            contentStack.topAnchor.constraint(
                equalTo: scrollView.contentLayoutGuide.topAnchor,
                constant: 18
            ),
            contentStack.bottomAnchor.constraint(
                equalTo: scrollView.contentLayoutGuide.bottomAnchor,
                constant: -32
            ),
            contentStack.widthAnchor.constraint(
                equalTo: scrollView.frameLayoutGuide.widthAnchor,
                constant: -48
            )
        ])
    }

    func makeHeader(
        activeStep: Int?,
        backAction: Selector?,
        closeAction: Selector?
    ) -> UIView {
        let container = UIView()
        let topRow = UIStackView()
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 14
        topRow.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(topRow)

        if let backAction = backAction {
            let back = UIButton(type: .system)
            back.setImage(UIImage(systemName: "chevron.left"), for: .normal)
            back.tintColor = accentColor
            back.addTarget(self, action: backAction, for: .touchUpInside)
            back.accessibilityLabel = "返回"
            NSLayoutConstraint.activate([
                back.widthAnchor.constraint(equalToConstant: 36),
                back.heightAnchor.constraint(equalToConstant: 36)
            ])
            topRow.addArrangedSubview(back)
        }

        if let activeStep = activeStep {
            topRow.addArrangedSubview(makeProgressView(activeStep: activeStep))
        } else {
            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            topRow.addArrangedSubview(spacer)
        }

        if let closeAction = closeAction {
            let close = UIButton(type: .system)
            close.setImage(UIImage(systemName: "xmark"), for: .normal)
            close.tintColor = .secondaryLabel
            close.addTarget(self, action: closeAction, for: .touchUpInside)
            close.accessibilityLabel = "关闭"
            NSLayoutConstraint.activate([
                close.widthAnchor.constraint(equalToConstant: 36),
                close.heightAnchor.constraint(equalToConstant: 36)
            ])
            topRow.addArrangedSubview(close)
        }

        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            topRow.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            topRow.topAnchor.constraint(equalTo: container.topAnchor),
            topRow.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    func makeTitle(_ text: String, subtitle: String?) -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8

        let title = UILabel()
        title.text = text
        title.font = .systemFont(ofSize: 32, weight: .bold)
        title.textColor = .label
        title.numberOfLines = 0
        stack.addArrangedSubview(title)

        if let subtitle = subtitle {
            let detail = UILabel()
            detail.text = subtitle
            detail.font = .preferredFont(forTextStyle: .body)
            detail.adjustsFontForContentSizeCategory = true
            detail.textColor = .secondaryLabel
            detail.numberOfLines = 0
            stack.addArrangedSubview(detail)
        }
        return stack
    }

    func makeSurface(rows: [UIView], padding: CGFloat = 16) -> UIView {
        let surface = UIView()
        surface.backgroundColor = UIColor.secondarySystemGroupedBackground
        surface.layer.cornerRadius = 18
        surface.layer.cornerCurve = .continuous

        let stack = UIStackView(arrangedSubviews: rows)
        stack.axis = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: padding),
            stack.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -padding),
            stack.topAnchor.constraint(equalTo: surface.topAnchor, constant: padding),
            stack.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -padding)
        ])
        return surface
    }

    func makeInfoRow(
        title: String,
        detail: String? = nil,
        value: String? = nil,
        symbol: String? = nil,
        tint: UIColor = .secondaryLabel
    ) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.layoutMargins = UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)
        row.isLayoutMarginsRelativeArrangement = true

        if let symbol = symbol {
            let image = UIImageView(image: UIImage(systemName: symbol))
            image.tintColor = tint
            image.contentMode = .scaleAspectFit
            image.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                image.widthAnchor.constraint(equalToConstant: 22),
                image.heightAnchor.constraint(equalToConstant: 22)
            ])
            row.addArrangedSubview(image)
        }

        let labels = UIStackView()
        labels.axis = .vertical
        labels.spacing = 2
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .label
        labels.addArrangedSubview(titleLabel)
        if let detail = detail {
            let detailLabel = UILabel()
            detailLabel.text = detail
            detailLabel.font = .preferredFont(forTextStyle: .caption1)
            detailLabel.textColor = .secondaryLabel
            detailLabel.numberOfLines = 0
            labels.addArrangedSubview(detailLabel)
        }
        row.addArrangedSubview(labels)

        if let value = value {
            let valueLabel = UILabel()
            valueLabel.text = value
            valueLabel.font = .preferredFont(forTextStyle: .subheadline)
            valueLabel.textColor = .secondaryLabel
            valueLabel.textAlignment = .right
            valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addArrangedSubview(valueLabel)
        }
        return row
    }

    func makeDivider() -> UIView {
        let divider = UIView()
        divider.backgroundColor = .separator
        divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale).isActive = true
        return divider
    }

    func makeNotice(
        text: String,
        symbol: String = "info.circle.fill",
        tint: UIColor? = nil
    ) -> UIView {
        let color = tint ?? accentColor
        let container = UIView()
        container.backgroundColor = color.withAlphaComponent(0.09)
        container.layer.cornerRadius = 14
        container.layer.cornerCurve = .continuous

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)

        let icon = UIImageView(image: UIImage(systemName: symbol))
        icon.tintColor = color
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 20).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 20).isActive = true
        row.addArrangedSubview(icon)

        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .label
        label.numberOfLines = 0
        row.addArrangedSubview(label)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
            row.topAnchor.constraint(equalTo: container.topAnchor, constant: 13),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -13)
        ])
        return container
    }

    func makePrimaryButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.backgroundColor = accentColor
        button.layer.cornerRadius = 15
        button.layer.cornerCurve = .continuous
        button.heightAnchor.constraint(equalToConstant: 54).isActive = true
        return button
    }

    func makeSecondaryButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(accentColor, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    private func makeProgressView(activeStep: Int) -> UIView {
        let container = UIView()
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)

        let repository = makeProgressItem(
            number: "1",
            title: "仓库",
            active: activeStep >= 1
        )
        let connector = UIView()
        connector.backgroundColor = .separator
        connector.heightAnchor.constraint(equalToConstant: 1).isActive = true
        connector.widthAnchor.constraint(equalToConstant: 34).isActive = true
        let publish = makeProgressItem(
            number: "2",
            title: "发布",
            active: activeStep >= 2
        )
        row.addArrangedSubview(repository)
        row.addArrangedSubview(connector)
        row.addArrangedSubview(publish)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            row.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor),
            row.topAnchor.constraint(equalTo: container.topAnchor),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    private func makeProgressItem(
        number: String,
        title: String,
        active: Bool
    ) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 7

        let badge = UILabel()
        badge.text = number
        badge.textAlignment = .center
        badge.font = .systemFont(ofSize: 12, weight: .bold)
        badge.textColor = active ? .white : .secondaryLabel
        badge.backgroundColor = active
            ? accentColor
            : UIColor.secondarySystemGroupedBackground
        badge.layer.cornerRadius = 12
        badge.layer.masksToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 24),
            badge.heightAnchor.constraint(equalToConstant: 24)
        ])

        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 14, weight: active ? .semibold : .regular)
        label.textColor = active ? .label : .secondaryLabel

        row.addArrangedSubview(badge)
        row.addArrangedSubview(label)
        return row
    }
}

private final class GitHubPublishingSetupViewController: GitHubPublishingPageViewController {
    var onContinue: (() -> Void)?
    var onCancel: (() -> Void)?
    var onSyncDataOnly: (() -> Void)?

    private let repositoryField = UITextField()
    private let validationLabel = UILabel()
    private let siteSwitch = UISwitch()
    private let siteSection = UIStackView()
    private let primaryButton = UIButton(type: .system)
    private let dataOnlyButton = UIButton(type: .system)
    private let providerControl = UISegmentedControl(
        items: StaticSiteProvider.allCases.map(\.title)
    )
    private let providerDetailLabel = UILabel()
    private let providerURLLabel = UILabel()
    private var isCheckingRepository = false

    override func viewDidLoad() {
        super.viewDidLoad()
        contentStack.addArrangedSubview(makeHeader(
            activeStep: 1,
            backAction: nil,
            closeAction: #selector(cancelFlow)
        ))
        contentStack.addArrangedSubview(makeTitle(
            "创建你的健康仓库",
            subtitle: "健康数据、CSV 与可选静态页共用同一个仓库。"
        ))

        let repositoryPane = makeSurface(rows: [
            makeRepositoryNameRow(),
            makeDivider(),
            validationLabel,
            makeDivider(),
            makeSiteToggleRow()
        ])
        validationLabel.font = .preferredFont(forTextStyle: .footnote)
        validationLabel.textColor = .systemRed
        validationLabel.numberOfLines = 0
        validationLabel.isHidden = true
        contentStack.addArrangedSubview(repositoryPane)

        siteSwitch.isOn = GitHubPublishingPreferences.publishesStaticSite || !hasStoredPreference()
        siteSection.axis = .vertical
        siteSection.spacing = 14
        siteSection.addArrangedSubview(makeNotice(
            text: "静态页会写入同一个仓库的 docs 目录。GitHub Pages 要求仓库公开，因此全部已导出的 CSV 也会公开；Vercel 和 Cloudflare 可在同步后连接这个仓库。"
        ))
        siteSection.addArrangedSubview(makeSurface(rows: [
            makeInfoRow(
                title: "静态页目录",
                detail: "与健康数据位于同一仓库",
                value: "docs",
                symbol: "folder.fill",
                tint: accentColor
            ),
            makeDivider(),
            makeProviderPickerRow()
        ]))
        providerDetailLabel.font = .preferredFont(forTextStyle: .footnote)
        providerDetailLabel.textColor = .secondaryLabel
        providerDetailLabel.numberOfLines = 0
        siteSection.addArrangedSubview(providerDetailLabel)
        providerURLLabel.font = .preferredFont(forTextStyle: .footnote)
        providerURLLabel.textColor = .tertiaryLabel
        providerURLLabel.numberOfLines = 0
        siteSection.addArrangedSubview(providerURLLabel)
        contentStack.addArrangedSubview(siteSection)

        primaryButton.setTitle("继续：确认发布内容", for: .normal)
        stylePrimaryButton()
        primaryButton.addTarget(
            self,
            action: #selector(continueTapped),
            for: .touchUpInside
        )
        contentStack.addArrangedSubview(primaryButton)

        dataOnlyButton.setTitle("仅同步数据（仓库保持私有）", for: .normal)
        dataOnlyButton.setTitleColor(accentColor, for: .normal)
        dataOnlyButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        dataOnlyButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        dataOnlyButton.addTarget(
            self,
            action: #selector(syncDataOnlyTapped),
            for: .touchUpInside
        )
        contentStack.addArrangedSubview(dataOnlyButton)

        updateProviderSection()
        updateSiteSection()
    }

    private func makeRepositoryNameRow() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.layoutMargins = UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)
        row.isLayoutMarginsRelativeArrangement = true

        let image = UIImageView(image: UIImage(systemName: "shippingbox.fill"))
        image.tintColor = .systemGreen
        image.contentMode = .scaleAspectFit
        image.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: 22),
            image.heightAnchor.constraint(equalToConstant: 22)
        ])
        row.addArrangedSubview(image)

        let labels = UIStackView()
        labels.axis = .vertical
        labels.spacing = 2
        let title = UILabel()
        title.text = "仓库名称"
        title.font = .preferredFont(forTextStyle: .body)
        title.textColor = .label
        let detail = UILabel()
        detail.text = "默认 health，可改为其他名称"
        detail.font = .preferredFont(forTextStyle: .caption1)
        detail.textColor = .secondaryLabel
        labels.addArrangedSubview(title)
        labels.addArrangedSubview(detail)
        row.addArrangedSubview(labels)

        repositoryField.text = GitHubPublishingPreferences.repositoryName
        repositoryField.placeholder = "health"
        repositoryField.textAlignment = .right
        repositoryField.autocapitalizationType = .none
        repositoryField.autocorrectionType = .no
        repositoryField.spellCheckingType = .no
        repositoryField.keyboardType = .asciiCapable
        repositoryField.returnKeyType = .done
        repositoryField.clearButtonMode = .whileEditing
        repositoryField.font = .monospacedSystemFont(ofSize: 16, weight: .semibold)
        repositoryField.textColor = .label
        repositoryField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        repositoryField.addTarget(
            self,
            action: #selector(repositoryNameChanged),
            for: .editingChanged
        )
        repositoryField.addTarget(
            self,
            action: #selector(dismissKeyboard),
            for: .editingDidEndOnExit
        )
        row.addArrangedSubview(repositoryField)
        return row
    }

    private func makeProviderPickerRow() -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.layoutMargins = UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)
        stack.isLayoutMarginsRelativeArrangement = true

        let title = UILabel()
        title.text = "静态页托管"
        title.font = .preferredFont(forTextStyle: .body)
        title.textColor = .label
        stack.addArrangedSubview(title)

        providerControl.selectedSegmentIndex =
            StaticSiteProvider.allCases.firstIndex(of: GitHubPublishingPreferences.siteProvider) ?? 0
        providerControl.selectedSegmentTintColor = accentColor.withAlphaComponent(0.16)
        providerControl.addTarget(
            self,
            action: #selector(providerChanged),
            for: .valueChanged
        )
        stack.addArrangedSubview(providerControl)
        return stack
    }

    private func makeSiteToggleRow() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 14
        row.layoutMargins = UIEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)
        row.isLayoutMarginsRelativeArrangement = true

        let labels = UIStackView()
        labels.axis = .vertical
        labels.spacing = 2
        let title = UILabel()
        title.text = "附带静态健康页"
        title.font = .preferredFont(forTextStyle: .body)
        title.textColor = .label
        let detail = UILabel()
        detail.text = "在同一仓库生成 docs 页面"
        detail.font = .preferredFont(forTextStyle: .caption1)
        detail.textColor = .secondaryLabel
        detail.numberOfLines = 0
        labels.addArrangedSubview(title)
        labels.addArrangedSubview(detail)
        row.addArrangedSubview(labels)

        siteSwitch.onTintColor = accentColor
        siteSwitch.addTarget(
            self,
            action: #selector(siteSwitchChanged),
            for: .valueChanged
        )
        siteSwitch.accessibilityLabel = "附带静态健康页"
        row.addArrangedSubview(siteSwitch)
        return row
    }

    private func stylePrimaryButton() {
        primaryButton.setTitleColor(.white, for: .normal)
        primaryButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        primaryButton.backgroundColor = accentColor
        primaryButton.layer.cornerRadius = 15
        primaryButton.layer.cornerCurve = .continuous
        primaryButton.heightAnchor.constraint(equalToConstant: 54).isActive = true
    }

    private func hasStoredPreference() -> Bool {
        UserDefaults.standard.object(
            forKey: "github.publishing.publishesStaticSite"
        ) != nil
    }

    private var selectedProvider: StaticSiteProvider {
        let index = providerControl.selectedSegmentIndex
        guard StaticSiteProvider.allCases.indices.contains(index) else {
            return .githubPages
        }
        return StaticSiteProvider.allCases[index]
    }

    @objc private func repositoryNameChanged() {
        validationLabel.isHidden = true
        primaryButton.isEnabled = true
        dataOnlyButton.isEnabled = true
    }

    @objc private func dismissKeyboard() {
        repositoryField.resignFirstResponder()
    }

    @objc private func siteSwitchChanged() {
        updateSiteSection()
    }

    @objc private func providerChanged() {
        updateProviderSection()
    }

    private func updateSiteSection() {
        siteSection.isHidden = !siteSwitch.isOn
        primaryButton.setTitle(
            siteSwitch.isOn
                ? "继续：确认发布内容"
                : "开始同步数据",
            for: .normal
        )
        view.setNeedsLayout()
    }

    private func updateProviderSection() {
        let provider = selectedProvider
        providerDetailLabel.text = provider.detail
        if provider == .githubPages {
            let username = GitHub.shared().username() ?? "<你的 GitHub 用户名>"
            let repository = GitHubPublishingPreferences.normalizedRepositoryName(
                repositoryField.text ?? ""
            ) ?? "health"
            providerURLLabel.text =
                "网页地址：https://\(username).github.io/\(repository)/"
        } else {
            providerURLLabel.text =
                "完成同步后，在 \(provider.title) 中连接 \(repositoryField.text?.isEmpty == false ? repositoryField.text! : "该仓库")。"
        }
    }

    @objc private func continueTapped() {
        validateAndContinue(publishesStaticSite: siteSwitch.isOn)
    }

    @objc private func syncDataOnlyTapped() {
        validateAndContinue(publishesStaticSite: false)
    }

    @objc private func cancelFlow() {
        onCancel?()
    }

    private func validateAndContinue(publishesStaticSite: Bool) {
        view.endEditing(true)
        guard
            let repositoryName = GitHubPublishingPreferences.normalizedRepositoryName(
                repositoryField.text ?? ""
            )
        else {
            showInlineError("仓库名只能包含字母、数字、点、下划线和连字符，且不能超过 100 个字符。")
            return
        }

        setCheckingRepository(true)
        GitHub.shared().checkRepositoryAvailability(name: repositoryName) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.setCheckingRepository(false)
                switch result {
                case .success(let availability):
                    guard availability != .conflict else {
                        self.showInlineError(
                            "\(repositoryName) 已存在，而且不是 Hadge 管理的健康仓库。请换一个仓库名。"
                        )
                        return
                    }
                    GitHubPublishingPreferences.repositoryName = repositoryName
                    GitHubPublishingPreferences.publishesStaticSite = publishesStaticSite
                    GitHubPublishingPreferences.siteProvider = self.selectedProvider
                    if publishesStaticSite {
                        self.onContinue?()
                    } else {
                        self.onSyncDataOnly?()
                    }
                case .failure(let error):
                    self.showInlineError(error.localizedDescription)
                }
            }
        }
    }

    private func showInlineError(_ message: String) {
        validationLabel.text = message
        validationLabel.isHidden = false
        repositoryField.becomeFirstResponder()
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func setCheckingRepository(_ checking: Bool) {
        isCheckingRepository = checking
        primaryButton.isEnabled = !checking
        dataOnlyButton.isEnabled = !checking
        if checking {
            primaryButton.setTitle("正在检查仓库…", for: .normal)
        } else {
            primaryButton.setTitle(
                siteSwitch.isOn
                    ? "继续：确认发布内容"
                    : "开始同步数据",
                for: .normal
            )
        }
        repositoryField.isEnabled = !checking
    }
}

private final class GitHubPublishingReviewViewController: GitHubPublishingPageViewController {
    var onPreview: (() -> Void)?
    var onBack: (() -> Void)?
    var onSyncDataOnly: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        contentStack.addArrangedSubview(makeHeader(
            activeStep: 2,
            backAction: #selector(backTapped),
            closeAction: nil
        ))
        contentStack.addArrangedSubview(makeTitle(
            "确认单仓库发布",
            subtitle: "健康数据与静态页使用同一个 GitHub 仓库。"
        ))
        contentStack.addArrangedSubview(makeSurface(rows: [
            makeCheckRow("运动与每日摘要", symbol: "figure.run"),
            makeDivider(),
            makeCheckRow("睡眠、步数与饮水", symbol: "bed.double.fill"),
            makeDivider(),
            makeCheckRow("体重与活动圆环", symbol: "circle.hexagongrid.fill"),
            makeDivider(),
            makeCheckRow("HealthKit CSV 文件", symbol: "doc.text.fill")
        ]))
        contentStack.addArrangedSubview(makeNotice(
            text: "使用 GitHub Pages 时，同一仓库会设为公开，仓库内所有健康 CSV 都可被访问。使用 Vercel 或 Cloudflare 时，需要你完成一次仓库连接。",
            symbol: "exclamationmark.shield.fill"
        ))

        let button = makePrimaryButton(title: "继续：预览静态页")
        button.addTarget(
            self,
            action: #selector(previewTapped),
            for: .touchUpInside
        )
        contentStack.addArrangedSubview(button)
        let privateButton = makeSecondaryButton(title: "仅同步数据")
        privateButton.addTarget(
            self,
            action: #selector(syncDataOnlyTapped),
            for: .touchUpInside
        )
        contentStack.addArrangedSubview(privateButton)
    }

    private func makeCheckRow(_ text: String, symbol: String) -> UIView {
        let row = makeInfoRow(
            title: text,
            symbol: symbol,
            tint: accentColor
        )
        let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        check.tintColor = .systemGreen
        check.contentMode = .scaleAspectFit
        check.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            check.widthAnchor.constraint(equalToConstant: 20),
            check.heightAnchor.constraint(equalToConstant: 20)
        ])
        (row as? UIStackView)?.addArrangedSubview(check)
        row.accessibilityLabel = "\(text)，会公开"
        return row
    }

    @objc private func backTapped() {
        onBack?()
    }

    @objc private func previewTapped() {
        onPreview?()
    }

    @objc private func syncDataOnlyTapped() {
        onSyncDataOnly?()
    }
}

private final class GitHubSitePreviewViewController: GitHubPublishingPageViewController {
    var onPublish: (() -> Void)?
    var onBack: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        contentStack.addArrangedSubview(makeHeader(
            activeStep: 2,
            backAction: #selector(backTapped),
            closeAction: nil
        ))
        contentStack.addArrangedSubview(makeTitle(
            "发布静态健康页",
            subtitle: "页面与数据位于同一个仓库。GitHub Pages 会随同步更新，Vercel 和 Cloudflare 在连接仓库后自动部署。"
        ))

        contentStack.addArrangedSubview(makePreviewCard())
        contentStack.addArrangedSubview(makeSurface(rows: [
            makeInfoRow(
                title: "数据来源",
                value: "Apple 健康",
                symbol: "heart.fill",
                tint: accentColor
            ),
            makeDivider(),
            makeInfoRow(
                title: "更新方式",
                value: "GitHub 同步后更新",
                symbol: "arrow.triangle.2.circlepath",
                tint: .systemBlue
            ),
            makeDivider(),
            makeInfoRow(
                title: "托管方式",
                value: GitHubPublishingPreferences.siteProvider.title,
                symbol: "globe",
                tint: .systemGreen
            )
        ]))
        contentStack.addArrangedSubview(makeNotice(
            text: "GitHub Pages 模式下仓库和全部 CSV 会公开。关闭静态页并重新同步后，健康仓库会恢复为私有。",
            symbol: "mappin.and.ellipse",
            tint: .systemOrange
        ))

        let publish = makePrimaryButton(title: "开始同步并发布")
        publish.addTarget(
            self,
            action: #selector(publishTapped),
            for: .touchUpInside
        )
        contentStack.addArrangedSubview(publish)
        let back = makeSecondaryButton(title: "返回修改")
        back.addTarget(
            self,
            action: #selector(backTapped),
            for: .touchUpInside
        )
        contentStack.addArrangedSubview(back)
    }

    private func makePreviewCard() -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor(
            red: 0.075,
            green: 0.082,
            blue: 0.095,
            alpha: 1
        )
        card.layer.cornerRadius = 24
        card.layer.cornerCurve = .continuous

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])

        stack.addArrangedSubview(makePreviewHeader())
        stack.addArrangedSubview(makeMetricRow())

        let lowerRow = UIStackView()
        lowerRow.axis = .horizontal
        lowerRow.alignment = .fill
        lowerRow.distribution = .fillEqually
        lowerRow.spacing = 12

        let mapPanel = makeMapPanel()
        let heatmapPanel = makeHeatmapPanel()
        lowerRow.addArrangedSubview(mapPanel)
        lowerRow.addArrangedSubview(heatmapPanel)
        stack.addArrangedSubview(lowerRow)
        return card
    }

    private func makePreviewHeader() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10

        let icon = UILabel()
        icon.text = "♥"
        icon.textAlignment = .center
        icon.font = .systemFont(ofSize: 17, weight: .bold)
        icon.textColor = UIColor.white
        icon.backgroundColor = accentColor
        icon.layer.cornerRadius = 16
        icon.layer.masksToBounds = true
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 32),
            icon.heightAnchor.constraint(equalToConstant: 32)
        ])
        row.addArrangedSubview(icon)

        let labels = UIStackView()
        labels.axis = .vertical
        labels.spacing = 2
        let title = UILabel()
        title.text = "我的健康数据"
        title.font = .systemFont(ofSize: 17, weight: .bold)
        title.textColor = .white
        let detail = UILabel()
        detail.text = "基于 Apple 健康 · 自动更新"
        detail.font = .systemFont(ofSize: 11, weight: .regular)
        detail.textColor = UIColor.white.withAlphaComponent(0.58)
        labels.addArrangedSubview(title)
        labels.addArrangedSubview(detail)
        row.addArrangedSubview(labels)

        let updated = UILabel()
        updated.text = "更新于\n\(currentDayText())"
        updated.font = .systemFont(ofSize: 10, weight: .medium)
        updated.textColor = UIColor.white.withAlphaComponent(0.48)
        updated.textAlignment = .right
        updated.numberOfLines = 2
        row.addArrangedSubview(updated)
        return row
    }

    private func makeMetricRow() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.distribution = .fillEqually
        row.spacing = 8
        row.addArrangedSubview(makeMetric("128.4 km", "跑步", periodText()))
        row.addArrangedSubview(makeMetric("286,317", "步数", periodText()))
        row.addArrangedSubview(makeMetric("7时24分", "睡眠日平均", periodText()))
        return row
    }

    private func makeMetric(_ value: String, _ title: String, _ detail: String) -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 3
        let valueLabel = UILabel()
        valueLabel.text = value
        valueLabel.font = .systemFont(ofSize: 17, weight: .bold)
        valueLabel.textColor = .white
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.72
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 11, weight: .medium)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        let detailLabel = UILabel()
        detailLabel.text = detail
        detailLabel.font = .systemFont(ofSize: 9, weight: .regular)
        detailLabel.textColor = UIColor.white.withAlphaComponent(0.4)
        stack.addArrangedSubview(valueLabel)
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(detailLabel)
        return stack
    }

    private func makeMapPanel() -> UIView {
        let panel = UIView()
        panel.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        panel.layer.cornerRadius = 14
        panel.layer.cornerCurve = .continuous

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 9),
            stack.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -9),
            stack.topAnchor.constraint(equalTo: panel.topAnchor, constant: 9),
            stack.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -9)
        ])

        let title = UILabel()
        title.text = "最近一次跑步"
        title.font = .systemFont(ofSize: 10, weight: .semibold)
        title.textColor = UIColor.white.withAlphaComponent(0.7)
        stack.addArrangedSubview(title)

        let map = PreviewRouteMapView()
        map.layer.cornerRadius = 10
        map.layer.masksToBounds = true
        map.heightAnchor.constraint(equalToConstant: 116).isActive = true
        stack.addArrangedSubview(map)

        let stats = UILabel()
        stats.text = "10.21 km  ·  56:38\n5'33\" / km"
        stats.font = .systemFont(ofSize: 10, weight: .medium)
        stats.textColor = UIColor.white.withAlphaComponent(0.82)
        stats.numberOfLines = 2
        stack.addArrangedSubview(stats)
        return panel
    }

    private func makeHeatmapPanel() -> UIView {
        let panel = UIView()
        panel.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        panel.layer.cornerRadius = 14
        panel.layer.cornerCurve = .continuous

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 9),
            stack.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -9),
            stack.topAnchor.constraint(equalTo: panel.topAnchor, constant: 9),
            stack.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -9)
        ])

        let title = UILabel()
        title.text = "活动热力图"
        title.font = .systemFont(ofSize: 10, weight: .semibold)
        title.textColor = UIColor.white.withAlphaComponent(0.7)
        stack.addArrangedSubview(title)

        let heatmap = HeatmapPreviewView()
        heatmap.heightAnchor.constraint(equalToConstant: 116).isActive = true
        stack.addArrangedSubview(heatmap)

        let footer = UILabel()
        footer.text = "11-01     11-08     11-15"
        footer.font = .systemFont(ofSize: 8, weight: .regular)
        footer.textColor = UIColor.white.withAlphaComponent(0.42)
        stack.addArrangedSubview(footer)
        return panel
    }

    private func currentDayText() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    private func periodText() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月"
        return formatter.string(from: Date())
    }

    @objc private func backTapped() {
        onBack?()
    }

    @objc private func publishTapped() {
        onPublish?()
    }
}

private final class PreviewRouteMapView: MKMapView, MKMapViewDelegate {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        pointOfInterestFilter = .excludingAll
        delegate = self
        configureSampleRoute()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureSampleRoute() {
        let center = CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)
        setRegion(
            MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(latitudeDelta: 0.028, longitudeDelta: 0.035)
            ),
            animated: false
        )
        let coordinates = [
            CLLocationCoordinate2D(latitude: 31.2365, longitude: 121.4580),
            CLLocationCoordinate2D(latitude: 31.2330, longitude: 121.4660),
            CLLocationCoordinate2D(latitude: 31.2280, longitude: 121.4710),
            CLLocationCoordinate2D(latitude: 31.2250, longitude: 121.4795),
            CLLocationCoordinate2D(latitude: 31.2180, longitude: 121.4880)
        ]
        addOverlay(MKPolyline(coordinates: coordinates, count: coordinates.count))
        addAnnotation(makeAnnotation(
            coordinate: coordinates[0],
            title: "起点"
        ))
        addAnnotation(makeAnnotation(
            coordinate: coordinates[coordinates.count - 1],
            title: "终点"
        ))
    }

    private func makeAnnotation(
        coordinate: CLLocationCoordinate2D,
        title: String
    ) -> MKPointAnnotation {
        let annotation = MKPointAnnotation()
        annotation.coordinate = coordinate
        annotation.title = title
        return annotation
    }

    func mapView(
        _ mapView: MKMapView,
        rendererFor overlay: MKOverlay
    ) -> MKOverlayRenderer {
        guard let line = overlay as? MKPolyline else {
            return MKOverlayRenderer(overlay: overlay)
        }
        let renderer = MKPolylineRenderer(polyline: line)
        renderer.strokeColor = UIColor(
            red: 0.96,
            green: 0.52,
            blue: 0.20,
            alpha: 1
        )
        renderer.lineWidth = 4
        renderer.lineCap = .round
        return renderer
    }

    func mapView(
        _ mapView: MKMapView,
        viewFor annotation: MKAnnotation
    ) -> MKAnnotationView? {
        guard annotation is MKPointAnnotation else { return nil }
        let identifier = "PreviewRouteEndpoint"
        let marker = mapView.dequeueReusableAnnotationView(
            withIdentifier: identifier
        ) as? MKMarkerAnnotationView
            ?? MKMarkerAnnotationView(
                annotation: annotation,
                reuseIdentifier: identifier
            )
        let isStart = annotation.title == "起点"
        marker.annotation = annotation
        marker.markerTintColor = isStart ? .systemGreen : .systemRed
        marker.glyphText = isStart ? "起" : "终"
        marker.displayPriority = .required
        return marker
    }
}

private final class HeatmapPreviewView: UIView {
    private let levels: [[Int]] = (0..<7).map { row in
        (0..<18).map { column in
            let seed = (row * 11 + column * 7 + row * column) % 10
            return seed < 3 ? 0 : (seed < 6 ? 1 : (seed < 8 ? 2 : 3))
        }
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let columns = 18
        let rows = levels.count
        let gap: CGFloat = 2
        let cellWidth = max(1, (rect.width - CGFloat(columns - 1) * gap) / CGFloat(columns))
        let cellHeight = max(1, (rect.height - CGFloat(rows - 1) * gap) / CGFloat(rows))
        let colors = [
            UIColor.white.withAlphaComponent(0.06),
            UIColor(red: 0.14, green: 0.38, blue: 0.31, alpha: 1),
            UIColor(red: 0.12, green: 0.60, blue: 0.43, alpha: 1),
            UIColor(red: 0.35, green: 0.86, blue: 0.53, alpha: 1)
        ]

        for (row, values) in levels.enumerated() {
            for (column, level) in values.enumerated() {
                context.setFillColor(colors[level].cgColor)
                let cellRect = CGRect(
                    x: CGFloat(column) * (cellWidth + gap),
                    y: CGFloat(row) * (cellHeight + gap),
                    width: cellWidth,
                    height: cellHeight
                )
                context.addPath(UIBezierPath(
                    roundedRect: cellRect,
                    cornerRadius: 1.5
                ).cgPath)
                context.fillPath()
            }
        }
    }
}
