import UIKit

final class ActivityRingsCalendarViewController: UIViewController {
    private let calendar = DashboardCalendar.calendar
    private let earliestMonth = DashboardCalendar.date(year: 2014, month: 1, day: 1) ?? .distantPast
    private let monthLabel = UILabel()
    private let previousButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let grid = UIStackView()
    private let detailStack = UIStackView()
    private let dateLabel = UILabel()
    private let detailsLabel = UILabel()
    private var days: [Date: ActivityRingDayButton] = [:]
    private var records: [Date: DashboardActivityRings] = [:]
    private var selectedDate = DashboardCalendar.calendar.startOfDay(for: Date())
    private var month: DateInterval?
    private var isLoading = false
    private var monthRequest = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "活动圆环"
        view.backgroundColor = DashboardPalette.pageBackground
        configureView()
        showMonth(containing: selectedDate)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func configureView() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        let content = UIStackView(arrangedSubviews: [makeMonthHeader(), makeWeekHeader(), grid, detailStack])
        content.axis = .vertical
        content.spacing = 12
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        grid.axis = .vertical
        grid.spacing = 4
        configureDetail()

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -12),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -24)
        ])
    }

    private func makeMonthHeader() -> UIView {
        previousButton.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        previousButton.accessibilityLabel = "上个月"
        previousButton.addTarget(self, action: #selector(previousMonth), for: .touchUpInside)
        nextButton.setImage(UIImage(systemName: "chevron.right"), for: .normal)
        nextButton.accessibilityLabel = "下个月"
        nextButton.addTarget(self, action: #selector(nextMonth), for: .touchUpInside)
        for button in [previousButton, nextButton] {
            button.widthAnchor.constraint(equalToConstant: 44).isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        monthLabel.font = .preferredFont(forTextStyle: .title2)
        monthLabel.adjustsFontForContentSizeCategory = true
        monthLabel.textAlignment = .center
        monthLabel.accessibilityTraits = .header
        let row = UIStackView(arrangedSubviews: [previousButton, monthLabel, nextButton])
        row.alignment = .center
        return row
    }

    private func makeWeekHeader() -> UIView {
        let labels = calendar.veryShortStandaloneWeekdaySymbols.map { weekday -> UILabel in
            let label = UILabel()
            label.text = weekday
            label.font = .preferredFont(forTextStyle: .caption1)
            label.textColor = .secondaryLabel
            label.textAlignment = .center
            return label
        }
        let row = UIStackView(arrangedSubviews: labels)
        row.distribution = .fillEqually
        row.accessibilityElementsHidden = true
        return row
    }

    private func configureDetail() {
        detailStack.axis = .vertical
        detailStack.spacing = 10
        detailStack.isLayoutMarginsRelativeArrangement = true
        detailStack.layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        detailStack.backgroundColor = DashboardPalette.cardBackground
        detailStack.layer.cornerRadius = 16
        dateLabel.font = .preferredFont(forTextStyle: .headline)
        dateLabel.accessibilityTraits = .header
        detailsLabel.font = .preferredFont(forTextStyle: .body)
        detailsLabel.textColor = .secondaryLabel
        for label in [dateLabel, detailsLabel] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            detailStack.addArrangedSubview(label)
        }
    }

    private func showMonth(containing date: Date) {
        guard let interval = calendar.dateInterval(of: .month, for: date),
              let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return }
        let today = calendar.startOfDay(for: Date())
        month = interval
        selectedDate = min(calendar.startOfDay(for: date), today)
        monthLabel.text = "\(calendar.component(.year, from: date)) 年 \(calendar.component(.month, from: date)) 月"
        previousButton.isEnabled = interval.start > earliestMonth
        nextButton.isEnabled = interval.end <= today
        monthRequest += 1
        let request = monthRequest
        records.removeAll()
        isLoading = true
        buildGrid(start: interval.start, today: today)
        renderSelection()
        DashboardHealthData.shared.loadActivityRings(from: interval.start, through: min(lastDay, today)) { [weak self] rings in
            guard let self = self, self.monthRequest == request else { return }
            self.records = Dictionary(rings.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
            self.isLoading = false
            self.renderSelection()
        }
    }

    private func buildGrid(start: Date, today: Date) {
        for row in grid.arrangedSubviews {
            grid.removeArrangedSubview(row)
            row.removeFromSuperview()
        }
        days.removeAll()
        guard let dayRange = calendar.range(of: .day, in: .month, for: start) else { return }
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        for index in stride(from: 0, to: offset + dayRange.count, by: 7) {
            let row = UIStackView()
            row.distribution = .fillEqually
            row.heightAnchor.constraint(equalToConstant: 56).isActive = true
            for column in 0..<7 {
                let day = index + column - offset
                guard (0..<dayRange.count).contains(day),
                      let date = calendar.date(byAdding: .day, value: day, to: start) else {
                    row.addArrangedSubview(UIView())
                    continue
                }
                let button = ActivityRingDayButton(date: date, dayNumber: day + 1)
                button.isEnabled = date <= today
                button.addTarget(self, action: #selector(selectDay(_:)), for: .touchUpInside)
                days[date] = button
                row.addArrangedSubview(button)
            }
            grid.addArrangedSubview(row)
        }
    }

    private func renderSelection() {
        for (date, button) in days {
            button.render(records[date], selected: date == selectedDate, isLoading: isLoading)
        }
        dateLabel.text = DashboardFormatters.ChineseDate.string(from: selectedDate)
        guard let rings = records[selectedDate] else {
            detailsLabel.text = isLoading ? "正在读取圆环记录…" : "当天没有圆环记录"
            return
        }
        let exercise = DashboardFormatters.duration(minutes: rings.exercise)
        let exerciseGoal = DashboardFormatters.duration(minutes: rings.exerciseGoal)
        detailsLabel.text = [
            String(format: "活动  %.0f / %.0f 千卡", rings.move, rings.moveGoal),
            "锻炼  \(exercise) / \(exerciseGoal)",
            String(format: "站立  %.0f / %.0f 小时", rings.stand, rings.standGoal)
        ].joined(separator: "\n")
    }

    @objc private func selectDay(_ sender: ActivityRingDayButton) {
        selectedDate = sender.date
        renderSelection()
    }

    @objc private func previousMonth() { changeMonth(by: -1) }
    @objc private func nextMonth() { changeMonth(by: 1) }

    private func changeMonth(by offset: Int) {
        guard let start = month?.start,
              let date = calendar.date(byAdding: .month, value: offset, to: start),
              date >= earliestMonth, date <= Date() else { return }
        showMonth(containing: calendar.isDate(date, equalTo: Date(), toGranularity: .month) ? Date() : date)
    }
}

private final class ActivityRingDayButton: UIControl {
    let date: Date
    private let ringsView = ActivityRingsView()
    private let dayLabel = UILabel()

    init(date: Date, dayNumber: Int) {
        self.date = date
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityLabel = DashboardFormatters.ChineseDate.string(from: date)
        layer.cornerRadius = 10
        dayLabel.text = "\(dayNumber)"
        dayLabel.textColor = .secondaryLabel
        dayLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let stack = UIStackView(arrangedSubviews: [ringsView, dayLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 2
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            ringsView.widthAnchor.constraint(equalToConstant: 29),
            ringsView.heightAnchor.constraint(equalTo: ringsView.widthAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func render(_ rings: DashboardActivityRings?, selected: Bool, isLoading: Bool) {
        backgroundColor = selected ? .tertiarySystemFill : .clear
        dayLabel.textColor = isEnabled ? .label : .tertiaryLabel
        accessibilityTraits = [.button]
        if selected { accessibilityTraits.insert(.selected) }
        if !isEnabled { accessibilityTraits.insert(.notEnabled) }
        ringsView.alpha = rings == nil ? 0 : 1
        if let rings = rings {
            ringsView.setProgress(move: rings.moveProgress, exercise: rings.exerciseProgress, stand: rings.standProgress)
            let percentages = [rings.moveProgress, rings.exerciseProgress, rings.standProgress].map {
                "\(Int(($0 * 100).rounded()))%"
            }
            accessibilityValue = "活动 \(percentages[0])，锻炼 \(percentages[1])，站立 \(percentages[2])"
        } else {
            accessibilityValue = isLoading && isEnabled ? "正在读取" : "无记录"
        }
    }
}
