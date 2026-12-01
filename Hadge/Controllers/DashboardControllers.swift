import UIKit
import HealthKit

final class AppTabBarController: UITabBarController {
    private var didConfigureTabs = false

    init(workoutsNavigationController: UINavigationController) {
        super.init(nibName: nil, bundle: nil)
        configureTabs(workoutsNavigationController: workoutsNavigationController)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(setupFinished),
            name: .didSetUpRepository,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(signedOut),
            name: .didSignOut,
            object: nil
        )
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureAppearance()
        if !didConfigureTabs {
            let storyboard = UIStoryboard(name: "Main", bundle: Bundle.main)
            guard let workouts = storyboard.instantiateInitialViewController() as? UINavigationController else {
                return
            }
            configureTabs(workoutsNavigationController: workouts)
        }
        selectedIndex = 0
        if let argument = ProcessInfo.processInfo.arguments.first(where: {
            $0.hasPrefix("--tab=")
        }), let index = Int(argument.dropFirst("--tab=".count)), (0..<4).contains(index) {
            selectedIndex = index
        } else if let value = ProcessInfo.processInfo.environment["HADGE_INITIAL_TAB"],
                  let index = Int(value),
                  (0..<4).contains(index) {
            selectedIndex = index
        }
    }

    private func configureTabs(workoutsNavigationController: UINavigationController) {
        didConfigureTabs = true

        let overview = EntireNavigationController(
            rootViewController: DashboardOverviewViewController()
        )
        overview.tabBarItem = UITabBarItem(
            title: "概览",
            image: UIImage(systemName: "square.grid.2x2"),
            selectedImage: UIImage(systemName: "square.grid.2x2.fill")
        )

        workoutsNavigationController.tabBarItem = UITabBarItem(
            title: "运动",
            image: UIImage(systemName: "figure.run"),
            selectedImage: UIImage(systemName: "figure.run")
        )

        let health = EntireNavigationController(
            rootViewController: HealthDashboardViewController()
        )
        health.tabBarItem = UITabBarItem(
            title: "健康",
            image: UIImage(systemName: "heart.text.square"),
            selectedImage: UIImage(systemName: "heart.text.square.fill")
        )

        let storyboard = UIStoryboard(name: "Main", bundle: Bundle.main)
        let settingsController = storyboard.instantiateViewController(
            withIdentifier: "SettingsViewController"
        )
        settingsController.navigationItem.rightBarButtonItem = nil
        let settings = EntireNavigationController(rootViewController: settingsController)
        settings.tabBarItem = UITabBarItem(
            title: "设置",
            image: UIImage(systemName: "gearshape"),
            selectedImage: UIImage(systemName: "gearshape.fill")
        )

        setViewControllers(
            [overview, workoutsNavigationController, health, settings],
            animated: false
        )
    }

    func showHealthMetric(_ metric: DashboardHealthMetric) {
        guard let navigation = viewControllers?[2] as? UINavigationController,
              let health = navigation.viewControllers.first as? HealthDashboardViewController else { return }
        health.selectMetric(metric)
        navigation.popToRootViewController(animated: false)
        selectedViewController = navigation
    }

    func showRunning() {
        guard let navigation = viewControllers?[1] as? UINavigationController,
              let workouts = navigation.viewControllers.first as? WorkoutsViewController else { return }
        workouts.selectActivityType(.running)
        navigation.popToRootViewController(animated: false)
        selectedViewController = navigation
    }

    private func configureAppearance() {
        tabBar.tintColor = DashboardPalette.green
        tabBar.unselectedItemTintColor = .secondaryLabel
        tabBar.isTranslucent = true

        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.backgroundEffect = UIBlurEffect(style: .systemChromeMaterial)
        appearance.shadowColor = UIColor.separator.withAlphaComponent(0.28)
        tabBar.standardAppearance = appearance
        if #available(iOS 15.0, *) {
            tabBar.scrollEdgeAppearance = appearance
        }
    }

    @objc private func setupFinished() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.selectedIndex = 0
        }
    }

    @objc private func signedOut() {
        selectedIndex = 1
    }
}

final class DashboardOverviewViewController: EntireViewController {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let dateLabel = UILabel()
    private let syncLabel = UILabel()
    private let ringsView = ActivityRingsView()
    private let ringsButton = UIControl()
    private let ringsTitleLabel = UILabel()
    private let ringSummaryLabel = UILabel()
    private let moveLabel = UILabel()
    private let exerciseLabel = UILabel()
    private let standLabel = UILabel()
    private let stepsCard = DashboardMetricCard(title: "步数", symbol: "shoeprints.fill", tint: .systemGreen)
    private let sleepCard = DashboardMetricCard(title: "睡眠", symbol: "moon.zzz.fill", tint: DashboardPalette.purple)
    private let waterCard = DashboardMetricCard(title: "饮水", symbol: "drop.fill", tint: DashboardPalette.blue)
    private let workoutCard = DashboardMetricCard(title: "跑步", symbol: "figure.run", tint: DashboardPalette.green)
    private let heatmapView = AnnualHeatmapView(allowsYearSelection: false)
    private let recentStack = UIStackView()
    private var hasLoaded = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = DashboardPalette.pageBackground
        configureView()
        observeHealthChanges()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        if !hasLoaded {
            reloadData()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DashboardHealthData.shared.requestAuthorization { [weak self] in
            DispatchQueue.main.async {
                self?.reloadData()
            }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .always
        scrollView.refreshControl = UIRefreshControl()
        scrollView.refreshControl?.addTarget(
            self,
            action: #selector(refreshRequested),
            for: .valueChanged
        )
        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 14
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -20),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -40)
        ])

        contentStack.addArrangedSubview(makeHeader())
        contentStack.addArrangedSubview(makeRingsCard())
        contentStack.addArrangedSubview(makeMetricGrid())
        contentStack.addArrangedSubview(DashboardSectionHeader(title: "年度跑步热力图", detail: "\(currentYear) 年"))
        contentStack.addArrangedSubview(makeCard(containing: heatmapView))
        contentStack.addArrangedSubview(DashboardSectionHeader(title: "最近跑步", detail: "Apple 健康"))
        contentStack.addArrangedSubview(makeCard(containing: recentStack))
    }

    private func makeHeader() -> UIView {
        let title = UILabel()
        title.text = "概览"
        title.font = .systemFont(ofSize: 34, weight: .bold)
        title.textColor = .label

        dateLabel.text = DashboardFormatters.ChineseDate.string(from: Date())
        dateLabel.font = .preferredFont(forTextStyle: .subheadline)
        dateLabel.textColor = .secondaryLabel

        syncLabel.text = syncText()
        syncLabel.font = .systemFont(ofSize: 11, weight: .medium)
        syncLabel.textColor = DashboardPalette.green
        syncLabel.textAlignment = .right
        syncLabel.numberOfLines = 2

        let titleStack = UIStackView(arrangedSubviews: [title, dateLabel])
        titleStack.axis = .vertical
        titleStack.spacing = 1
        let row = UIStackView(arrangedSubviews: [titleStack, syncLabel])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 12
        return row
    }

    private func makeRingsCard() -> UIView {
        ringsView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            ringsView.widthAnchor.constraint(equalToConstant: 116),
            ringsView.heightAnchor.constraint(equalToConstant: 116)
        ])

        ringsTitleLabel.text = "今日圆环"
        ringsTitleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        ringsTitleLabel.textColor = .secondaryLabel

        ringSummaryLabel.text = "等待 Apple 健康数据"
        ringSummaryLabel.font = .systemFont(ofSize: 19, weight: .semibold)
        ringSummaryLabel.textColor = .label

        [moveLabel, exerciseLabel, standLabel].forEach {
            $0.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            $0.textColor = .secondaryLabel
            $0.text = "—"
        }
        let details = UIStackView(arrangedSubviews: [moveLabel, exerciseLabel, standLabel])
        details.axis = .vertical
        details.spacing = 5
        let copy = UIStackView(arrangedSubviews: [ringsTitleLabel, ringSummaryLabel, details])
        copy.axis = .vertical
        copy.spacing = 5

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = .tertiaryLabel
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        ringSummaryLabel.numberOfLines = 2
        let row = UIStackView(arrangedSubviews: [ringsView, copy, chevron])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 16
        ringsButton.accessibilityLabel = "活动圆环日历"
        ringsButton.accessibilityTraits = .button
        ringsButton.isAccessibilityElement = true
        row.isUserInteractionEnabled = false
        ringsButton.addTarget(self, action: #selector(openRingsCalendar), for: .touchUpInside)
        return makeCard(containing: row, padding: 14, container: ringsButton)
    }

    private func makeMetricGrid() -> UIView {
        stepsCard.addTarget(self, action: #selector(openSteps), for: .touchUpInside)
        sleepCard.addTarget(self, action: #selector(openSleep), for: .touchUpInside)
        waterCard.addTarget(self, action: #selector(openWater), for: .touchUpInside)
        workoutCard.addTarget(self, action: #selector(openRunning), for: .touchUpInside)
        let firstRow = UIStackView(arrangedSubviews: [stepsCard, sleepCard])
        firstRow.axis = .horizontal
        firstRow.distribution = .fillEqually
        firstRow.spacing = 9

        let secondRow = UIStackView(arrangedSubviews: [waterCard, workoutCard])
        secondRow.axis = .horizontal
        secondRow.distribution = .fillEqually
        secondRow.spacing = 9

        let stack = UIStackView(arrangedSubviews: [firstRow, secondRow])
        stack.axis = .vertical
        stack.spacing = 9
        return stack
    }

    private func makeCard(containing content: UIView, padding: CGFloat = 12, container card: UIView = UIView()) -> UIView {
        card.backgroundColor = DashboardPalette.cardBackground
        card.layer.cornerRadius = 22
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.separator.withAlphaComponent(0.16).cgColor
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: padding),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -padding),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: padding),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -padding)
        ])
        return card
    }

    private func reloadData() {
        hasLoaded = true
        syncLabel.text = syncText()
        let year = currentYear
        loadActivityRings()
        loadMetric(.steps, update: stepsCard)
        loadMetric(.water, update: waterCard)
        loadMetric(.sleep, update: sleepCard)
        loadWorkouts(year: year)
    }

    @objc private func openRingsCalendar() {
        navigationController?.pushViewController(ActivityRingsCalendarViewController(), animated: true)
    }

    @objc private func openSteps() { (tabBarController as? AppTabBarController)?.showHealthMetric(.steps) }
    @objc private func openSleep() { (tabBarController as? AppTabBarController)?.showHealthMetric(.sleep) }
    @objc private func openWater() { (tabBarController as? AppTabBarController)?.showHealthMetric(.water) }
    @objc private func openRunning() { (tabBarController as? AppTabBarController)?.showRunning() }

    private func loadActivityRings() {
        DashboardHealthData.shared.loadLatestActivityRings { [weak self] rings in
            guard let self = self else { return }
            guard let rings = rings else {
                self.ringsTitleLabel.text = "今日圆环"
                self.ringSummaryLabel.text = "没有圆环记录"
                self.ringsButton.accessibilityValue = self.ringSummaryLabel.text
                [self.moveLabel, self.exerciseLabel, self.standLabel].forEach { $0.text = "—" }
                self.ringsView.setProgress(move: 0, exercise: 0, stand: 0)
                return
            }
            self.ringsView.setProgress(
                move: rings.moveProgress,
                exercise: rings.exerciseProgress,
                stand: rings.standProgress
            )
            self.ringsTitleLabel.text = DashboardCalendar.calendar.isDateInToday(rings.date)
                ? "今日圆环"
                : "最近圆环 · \(DashboardFormatters.MonthDay.string(from: rings.date))"
            self.moveLabel.text = String(format: "活动  %.0f / %.0f kcal", rings.move, rings.moveGoal)
            let exercise = DashboardFormatters.duration(minutes: rings.exercise)
            let exerciseGoal = DashboardFormatters.duration(minutes: rings.exerciseGoal)
            self.exerciseLabel.text = "锻炼  \(exercise) / \(exerciseGoal)"
            self.standLabel.text = String(format: "站立  %.0f / %.0f 小时", rings.stand, rings.standGoal)
            let completion = rings.averageProgress
            self.ringSummaryLabel.text = "\(Int((completion * 100).rounded()))% 完成"
            self.ringsButton.accessibilityValue = [self.ringsTitleLabel.text, self.ringSummaryLabel.text]
                .compactMap { $0 }.joined(separator: "，")
        }
    }

    private func loadMetric(_ metric: DashboardHealthMetric, update card: DashboardMetricCard) {
        DashboardHealthData.shared.load(metric: metric, year: currentYear) { records in
            let latest = records.last
            switch metric {
            case .sleep:
                card.configure(
                    value: latest.map { DashboardFormatters.duration(minutes: $0.value) } ?? "暂无数据",
                    caption: latest.map { DashboardFormatters.MonthDay.string(from: $0.date) } ?? "等待健康授权"
                )
            case .steps:
                card.configure(
                    value: latest.map { Int($0.value.rounded()).formatted() } ?? "暂无数据",
                    caption: latest.map { "\(DashboardFormatters.MonthDay.string(from: $0.date)) · 步" } ?? "等待健康授权"
                )
            case .water:
                card.configure(
                    value: latest.map { String(format: "%.1f L", $0.value / 1_000) } ?? "暂无数据",
                    caption: latest.map { DashboardFormatters.MonthDay.string(from: $0.date) } ?? "等待健康授权"
                )
            case .rings, .weight:
                break
            }
        }
    }

    private func loadWorkouts(year: Int) {
        let interval = DashboardCalendar.yearInterval(year)
        Health.shared().getWorkoutsForDates(start: interval.start, end: interval.end) { [weak self] samples in
            guard let self = self else { return }
            let workouts = (samples as? [HKWorkout] ?? []).filter {
                $0.workoutActivityType == .running
            }.sorted { $0.startDate > $1.startDate }
            DispatchQueue.main.async {
                let latest = workouts.first
                self.workoutCard.configure(
                    value: latest.map { WorkoutPresentation.distance(for: $0) } ?? "暂无数据",
                    caption: latest.map {
                        DashboardFormatters.MonthDay.string(from: $0.startDate)
                    } ?? "等待健康授权"
                )
                self.heatmapView.configure(
                    year: year,
                    records: self.workoutRecords(workouts),
                    style: .workout
                )
                self.renderRecentWorkouts(Array(workouts.prefix(3)))
            }
        }
    }

    private func workoutRecords(_ workouts: [HKWorkout]) -> [DailyHealthMetric] {
        let calendar = DashboardCalendar.calendar
        let grouped = Dictionary(grouping: workouts) {
            calendar.startOfDay(for: $0.startDate)
        }
        return grouped.compactMap { date, workouts in
            let meters = workouts.reduce(0.0) {
                $0 + ($1.totalDistance?.doubleValue(for: .meter()) ?? 0)
            }
            guard meters > 0 else { return nil }
            return DailyHealthMetric(date: date, value: meters / 1_000)
        }.sorted { $0.date < $1.date }
    }

    private func renderRecentWorkouts(_ workouts: [HKWorkout]) {
        recentStack.arrangedSubviews.forEach {
            recentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        recentStack.axis = .vertical
        recentStack.spacing = 0
        guard !workouts.isEmpty else {
            recentStack.addArrangedSubview(emptyLabel("还没有跑步记录"))
            return
        }
        workouts.forEach { workout in
            recentStack.addArrangedSubview(DashboardActivityRow(workout: workout))
        }
    }

    private func emptyLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.textAlignment = .center
        return label
    }

    private func syncText() -> String {
        guard GitHub.shared().isSignedIn(),
              let date = UserDefaults.standard.object(forKey: UserDefaultKeys.lastSyncDate) as? Date else {
            return "Apple 健康"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.unitsStyle = .short
        return "同步于 \(formatter.localizedString(for: date, relativeTo: Date()))"
    }

    private var currentYear: Int {
        DashboardCalendar.calendar.component(.year, from: Date())
    }

    private func observeHealthChanges() {
        [
            Notification.Name.didReceiveHealthAccess,
            .didFinishExport,
            .didSetUpRepository
        ].forEach {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(healthDataChanged),
                name: $0,
                object: nil
            )
        }
    }

    @objc private func refreshRequested() {
        reloadData()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.scrollView.refreshControl?.endRefreshing()
        }
    }

    @objc private func healthDataChanged() {
        reloadData()
    }
}

final class HealthDashboardViewController: EntireViewController {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let metricControl = UISegmentedControl(
        items: DashboardHealthMetric.allCases.map(\.title)
    )
    private let heroTitleLabel = UILabel()
    private let heroValueLabel = UILabel()
    private let heroCaptionLabel = UILabel()
    private let recentTitleLabel = UILabel()
    private let recentStack = UIStackView()
    private let historyChart = HealthHistoryChart()
    private let heatmapView = AnnualHeatmapView()
    private var selectedMetric: DashboardHealthMetric = .sleep
    private var selectedYear = DashboardCalendar.calendar.component(.year, from: Date())
    private var records: [DailyHealthMetric] = []
    private var requestToken = UUID()
    private var hasRequestedAccess = false
    private var isReading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = DashboardPalette.pageBackground
        configureView()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        if hasRequestedAccess { reloadData() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasRequestedAccess else { return }
        hasRequestedAccess = true
        DashboardHealthData.shared.requestAuthorization { [weak self] in
            DispatchQueue.main.async {
                self?.reloadData()
            }
        }
    }

    func selectMetric(_ metric: DashboardHealthMetric) {
        selectedMetric = metric
        if isViewLoaded { metricControl.selectedSegmentIndex = metric.rawValue }
    }

    private func configureView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .always
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 14
        scrollView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -20),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 14),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -40)
        ])

        contentStack.addArrangedSubview(makeHeader())
        contentStack.addArrangedSubview(makeMetricSelector())
        contentStack.addArrangedSubview(makeHeroCard())
        contentStack.addArrangedSubview(makeHeatmapCard())
        contentStack.addArrangedSubview(makeRecentCard())
    }

    private func makeHeader() -> UIView {
        let title = UILabel()
        title.text = "健康"
        title.font = .systemFont(ofSize: 34, weight: .bold)
        title.textColor = .label
        let subtitle = UILabel()
        subtitle.text = "数据来自 Apple 健康"
        subtitle.font = .preferredFont(forTextStyle: .subheadline)
        subtitle.textColor = .secondaryLabel
        let titleStack = UIStackView(arrangedSubviews: [title, subtitle])
        titleStack.axis = .vertical
        titleStack.spacing = 1
        return titleStack
    }

    private func makeMetricSelector() -> UIView {
        metricControl.selectedSegmentIndex = selectedMetric.rawValue
        metricControl.selectedSegmentTintColor = DashboardPalette.purple
        metricControl.setTitleTextAttributes(
            [.foregroundColor: UIColor.white],
            for: .selected
        )
        metricControl.setTitleTextAttributes(
            [.font: UIFont.systemFont(ofSize: 12, weight: .semibold)],
            for: .normal
        )
        metricControl.addTarget(self, action: #selector(metricChanged), for: .valueChanged)
        return metricControl
    }

    private func makeHeroCard() -> UIView {
        heroTitleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        heroTitleLabel.textColor = .secondaryLabel
        heroValueLabel.font = .systemFont(ofSize: 28, weight: .bold)
        heroValueLabel.textColor = .label
        heroValueLabel.adjustsFontSizeToFitWidth = true
        heroValueLabel.minimumScaleFactor = 0.65
        heroCaptionLabel.font = .preferredFont(forTextStyle: .footnote)
        heroCaptionLabel.textColor = .secondaryLabel
        let stack = UIStackView(arrangedSubviews: [heroTitleLabel, heroValueLabel, heroCaptionLabel])
        stack.axis = .vertical
        stack.spacing = 5
        return makeCard(containing: stack, background: DashboardPalette.elevatedBackground)
    }

    private func makeHeatmapCard() -> UIView {
        heatmapView.onYearChanged = { [weak self] year in
            self?.selectedYear = year
            self?.reloadData()
        }
        heatmapView.onDateSelected = { [weak self] date in
            guard let self = self else { return }
            guard !self.isReading else { return }
            self.updateHero(for: date)
            self.historyChart.select(date: date)
        }
        return makeCard(containing: heatmapView)
    }

    private func makeRecentCard() -> UIView {
        recentTitleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        recentTitleLabel.textColor = .label
        historyChart.onDateSelected = { [weak self] date in
            self?.updateHero(for: date)
            self?.heatmapView.select(date: date)
        }
        let stack = UIStackView(arrangedSubviews: [recentTitleLabel, recentStack])
        stack.axis = .vertical
        stack.spacing = 9
        return makeCard(containing: stack)
    }

    private func makeCard(
        containing content: UIView,
        background: UIColor = DashboardPalette.cardBackground
    ) -> UIView {
        let card = UIView()
        card.backgroundColor = background
        card.layer.cornerRadius = 22
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.separator.withAlphaComponent(0.16).cgColor
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        return card
    }

    private func reloadData() {
        let token = UUID()
        requestToken = token
        isReading = true
        records = []
        heroTitleLabel.text = "\(selectedMetric.title) · \(selectedYear) 年"
        heroValueLabel.text = "正在读取…"
        heroCaptionLabel.text = nil
        let currentYear = DashboardCalendar.calendar.component(.year, from: Date())
        let fallbackDate = selectedYear == currentYear ? Date() : DashboardCalendar.yearInterval(selectedYear).start
        heatmapView.configure(year: selectedYear, records: [], style: heatmapStyle, selectedDate: fallbackDate)
        renderRecentRecords()

        DashboardHealthData.shared.load(metric: selectedMetric, year: selectedYear) { [weak self] records in
            guard let self = self, self.requestToken == token else { return }
            self.isReading = false
            self.records = records.sorted { $0.date < $1.date }
            let date = self.records.last?.date ?? fallbackDate
            self.heatmapView.configure(year: self.selectedYear, records: self.records, style: self.heatmapStyle, selectedDate: date)
            self.updateHero(for: date)
            self.renderRecentRecords()
        }
    }

    private var heatmapStyle: AnnualHeatmapStyle {
        switch selectedMetric {
        case .sleep: return .sleep
        case .steps: return .steps
        case .water: return .water
        case .rings: return .rings
        case .weight: return .weight
        }
    }

    private func updateHero(for date: Date) {
        heroTitleLabel.text = "\(selectedMetric.title) · \(selectedYear) 年"
        guard let value = records.value(on: date) else {
            heroValueLabel.text = "没有记录"
            heroCaptionLabel.text = records.isEmpty ? "\(selectedYear) 年暂无\(selectedMetric.title)记录"
                : "\(DashboardFormatters.MonthDay.string(from: date)) · 当日无记录"
            return
        }
        heroValueLabel.text = formatted(value: value)
        let stats = statistics()
        heroCaptionLabel.text = "\(DashboardFormatters.MonthDay.string(from: date)) · \(stats)"
    }

    private func formatted(value: Double) -> String {
        switch selectedMetric {
        case .sleep:
            return DashboardFormatters.duration(minutes: value)
        case .steps:
            return "\(Int(value.rounded()).formatted()) 步"
        case .water:
            return String(format: "%.2f 升", value / 1_000)
        case .rings:
            return "\(Int((value * 100).rounded()))% 完成"
        case .weight:
            return heatmapStyle.format(value)
        }
    }

    private func statistics() -> String {
        guard !records.isEmpty else { return "暂无记录" }
        let total = records.reduce(0) { $0 + $1.value }
        let average = total / Double(records.count)
        let suffix: String
        switch selectedMetric {
        case .sleep:
            suffix = "共 \(records.count) 晚，平均 \(DashboardFormatters.duration(minutes: average))"
        case .steps:
            suffix = "共 \(records.count) 天，日均 \(Int(average.rounded()).formatted()) 步"
        case .water:
            suffix = String(format: "共 %d 天，日均 %.0f 毫升", records.count, average)
        case .rings:
            let closed = records.filter { $0.value >= 0.995 }.count
            suffix = "闭合 \(closed) 天，平均 \(Int((average * 100).rounded()))%"
        case .weight:
            suffix = "共 \(records.count) 天，平均 \(heatmapStyle.format(average))"
        }
        return suffix
    }

    private func renderRecentRecords() {
        recentStack.arrangedSubviews.forEach {
            recentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        recentStack.axis = .vertical
        recentStack.spacing = 0
        switch selectedMetric {
        case .weight: recentTitleLabel.text = "近期体重（公斤）"
        case .steps: recentTitleLabel.text = "近期步数（步）"
        default: recentTitleLabel.text = "最近记录"
        }
        guard !records.isEmpty else {
            let label = UILabel()
            label.text = isReading ? "正在读取\(selectedMetric.title)记录…"
                : "这一年暂无记录。记录有出入时，可在 Apple 健康检查读取权限。"
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.textColor = .secondaryLabel
            label.numberOfLines = 0
            label.textAlignment = .center
            recentStack.addArrangedSubview(label)
            return
        }
        if selectedMetric == .weight || selectedMetric == .steps {
            historyChart.configure(records: Array(records.suffix(7)), metric: selectedMetric)
            recentStack.addArrangedSubview(historyChart)
            return
        }
        records.suffix(7).reversed().forEach { record in
            recentStack.addArrangedSubview(
                DashboardHealthRow(
                    date: record.date,
                    value: formatted(value: record.value),
                    metric: selectedMetric
                )
            )
        }
    }

    @objc private func metricChanged() {
        guard let metric = DashboardHealthMetric(rawValue: metricControl.selectedSegmentIndex) else {
            return
        }
        selectedMetric = metric
        reloadData()
    }
}
