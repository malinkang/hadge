import UIKit

final class HealthHistoryChart: UIView {
    fileprivate static let dateAreaHeight: CGFloat = 28
    private let scrollView = UIScrollView()
    private let columns = UIStackView()
    private var scrollToLatest = false
    var onDateSelected: ((Date) -> Void)?

    init() {
        super.init(frame: .zero)
        let baseline = UIView()
        baseline.backgroundColor = .separator
        baseline.isUserInteractionEnabled = false
        baseline.translatesAutoresizingMaskIntoConstraints = false
        addSubview(baseline)

        columns.axis = .horizontal
        columns.spacing = 8
        columns.translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.addSubview(columns)
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 196),
            baseline.leadingAnchor.constraint(equalTo: leadingAnchor),
            baseline.trailingAnchor.constraint(equalTo: trailingAnchor),
            baseline.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.dateAreaHeight),
            baseline.heightAnchor.constraint(equalToConstant: 1),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            columns.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            columns.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            columns.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            columns.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            columns.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func configure(records: [DailyHealthMetric], metric: DashboardHealthMetric) {
        columns.arrangedSubviews.forEach {
            columns.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        let maximum = max(records.map(\.value).max() ?? 0, 1)
        let dateFormatter = DashboardFormatters.MonthDay
        for record in records {
            let column = HealthChartColumn(record: record, maximum: maximum, dateText: dateFormatter.string(from: record.date), metric: metric)
            columns.addArrangedSubview(column)
            column.widthAnchor.constraint(equalToConstant: 48).isActive = true
            column.addTarget(self, action: #selector(columnTapped(_:)), for: .touchUpInside)
        }
        select(date: records.last?.date)
        scrollToLatest = true
        setNeedsLayout()
    }

    func select(date: Date?) {
        for case let column as HealthChartColumn in columns.arrangedSubviews {
            column.isSelected = column.date == date
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard scrollToLatest, scrollView.bounds.width > 0 else { return }
        scrollToLatest = false
        scrollView.layoutIfNeeded()
        let offset = max(0, scrollView.contentSize.width - scrollView.bounds.width)
        scrollView.setContentOffset(CGPoint(x: offset, y: 0), animated: false)
    }

    @objc private func columnTapped(_ column: HealthChartColumn) {
        select(date: column.date)
        onDateSelected?(column.date)
    }
}

private final class HealthChartColumn: UIButton {
    let date: Date
    private let fraction: CGFloat
    private let tint: UIColor
    private let bar = UIView()
    private let valueLabel = UILabel()
    private let dateLabel = UILabel()

    init(record: DailyHealthMetric, maximum: Double, dateText: String, metric: DashboardHealthMetric) {
        date = record.date
        fraction = CGFloat(min(max(record.value / maximum, 0), 1))
        tint = metric == .steps ? .systemGreen : DashboardPalette.orange
        super.init(frame: .zero)

        accessibilityLabel = dateText
        dateLabel.text = dateText
        if metric == .steps {
            valueLabel.text = Int(record.value.rounded()).formatted()
            accessibilityValue = AnnualHeatmapStyle.steps.format(record.value)
        } else {
            valueLabel.text = String(format: "%.1f", record.value)
            accessibilityValue = AnnualHeatmapStyle.weight.format(record.value)
        }
        for label in [dateLabel, valueLabel] {
            label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.75
        }
        bar.layer.cornerRadius = 6
        for view in [bar, valueLabel, dateLabel] {
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
        updateAppearance()
    }

    required init?(coder: NSCoder) { nil }

    override var isSelected: Bool {
        didSet { updateAppearance() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let barBottom = bounds.height - HealthHistoryChart.dateAreaHeight
        let barHeight = max(5, (barBottom - 24) * fraction)
        bar.frame = CGRect(x: bounds.midX - 11, y: barBottom - barHeight, width: 22, height: barHeight)
        valueLabel.frame = CGRect(x: 0, y: bar.frame.minY - 21, width: bounds.width, height: 18)
        dateLabel.frame = CGRect(x: 0, y: barBottom + 4, width: bounds.width, height: 22)
    }

    private func updateAppearance() {
        bar.backgroundColor = tint.withAlphaComponent(isSelected ? 1 : 0.54)
        dateLabel.textColor = isSelected ? .label : .secondaryLabel
        valueLabel.textColor = .label
        valueLabel.isHidden = !isSelected
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}
