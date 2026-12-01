import UIKit
import HealthKit

final class DashboardMetricCard: UIControl {
    private let titleLabel = UILabel()
    private let iconView = UIImageView()
    private let valueLabel = UILabel()
    private let captionLabel = UILabel()
    private let tint: UIColor

    init(title: String, symbol: String, tint: UIColor) {
        self.tint = tint
        super.init(frame: .zero)
        titleLabel.text = title
        iconView.image = UIImage(systemName: symbol)
        configureView()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(value: String, caption: String) {
        valueLabel.text = value
        captionLabel.text = caption
        accessibilityLabel = "\(titleLabel.text ?? "")，\(value)，\(caption)"
    }

    private func configureView() {
        backgroundColor = DashboardPalette.cardBackground
        layer.cornerRadius = 18
        layer.borderWidth = 1
        layer.borderColor = UIColor.separator.withAlphaComponent(0.16).cgColor

        titleLabel.font = .systemFont(ofSize: 11, weight: .medium)
        titleLabel.textColor = .secondaryLabel

        iconView.tintColor = tint
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16)
        ])

        let top = UIStackView(arrangedSubviews: [titleLabel, iconView])
        top.axis = .horizontal

        valueLabel.text = "—"
        valueLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        valueLabel.textColor = .label
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.7

        captionLabel.text = "等待健康数据"
        captionLabel.font = .preferredFont(forTextStyle: .caption2)
        captionLabel.textColor = .secondaryLabel
        captionLabel.lineBreakMode = .byTruncatingTail

        let stack = UIStackView(arrangedSubviews: [top, valueLabel, captionLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.isUserInteractionEnabled = false
        stack.spacing = 6
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -11),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 92)
        ])
        isAccessibilityElement = true
        accessibilityLabel = titleLabel.text
        accessibilityTraits = .button
    }
}

final class DashboardActivityRow: UIView {
    init(workout: HKWorkout) {
        super.init(frame: .zero)
        configureView(workout: workout)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureView(workout: HKWorkout) {
        let icon = UIImageView(image: UIImage(systemName: "figure.run"))
        icon.tintColor = DashboardPalette.green
        icon.backgroundColor = DashboardPalette.green.withAlphaComponent(0.12)
        icon.layer.cornerRadius = 10
        icon.contentMode = .center
        icon.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel()
        title.text = workout.workoutActivityType.name
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .label
        let subtitle = UILabel()
        subtitle.text = WorkoutPresentation.sourceAndTime(for: workout)
        subtitle.font = .preferredFont(forTextStyle: .caption1)
        subtitle.textColor = .secondaryLabel
        let titleStack = UIStackView(arrangedSubviews: [title, subtitle])
        titleStack.axis = .vertical
        titleStack.spacing = 2

        let value = UILabel()
        value.text = WorkoutPresentation.distance(for: workout)
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        value.textColor = .label
        value.textAlignment = .right
        let detail = UILabel()
        detail.text = WorkoutPresentation.duration(for: workout)
        detail.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        detail.textColor = DashboardPalette.green
        detail.textAlignment = .right
        let valueStack = UIStackView(arrangedSubviews: [value, detail])
        valueStack.axis = .vertical
        valueStack.spacing = 2

        let row = UIStackView(arrangedSubviews: [icon, titleStack, valueStack])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        addSubview(row)

        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 38),
            icon.heightAnchor.constraint(equalToConstant: 38),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
        isAccessibilityElement = true
        accessibilityLabel = "\(title.text ?? ""), \(value.text ?? "")"
    }
}

final class DashboardHealthRow: UIView {
    init(date: Date, value: String, metric: DashboardHealthMetric) {
        super.init(frame: .zero)
        configureView(date: date, value: value, metric: metric)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureView(date: Date, value: String, metric: DashboardHealthMetric) {
        let dot = UIView()
        dot.backgroundColor = metricColor(metric)
        dot.layer.cornerRadius = 5
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10)
        ])

        let dateLabel = UILabel()
        dateLabel.text = DashboardFormatters.MonthDay.string(from: date)
        dateLabel.font = .preferredFont(forTextStyle: .subheadline)
        dateLabel.textColor = .label

        let valueLabel = UILabel()
        valueLabel.text = value
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        valueLabel.textColor = .secondaryLabel
        valueLabel.textAlignment = .right

        let row = UIStackView(arrangedSubviews: [dot, dateLabel, valueLabel])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 9
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    private func metricColor(_ metric: DashboardHealthMetric) -> UIColor {
        switch metric {
        case .sleep: return DashboardPalette.purple
        case .steps: return DashboardPalette.green
        case .water: return DashboardPalette.blue
        case .rings: return DashboardPalette.pink
        case .weight: return DashboardPalette.orange
        }
    }
}

final class DashboardSectionHeader: UIStackView {
    init(title: String, detail: String) {
        super.init(frame: .zero)
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLabel.textColor = .label
        let detailLabel = UILabel()
        detailLabel.text = detail
        detailLabel.font = .systemFont(ofSize: 10, weight: .medium)
        detailLabel.textColor = .secondaryLabel
        addArrangedSubview(titleLabel)
        addArrangedSubview(detailLabel)
        alignment = .firstBaseline
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
