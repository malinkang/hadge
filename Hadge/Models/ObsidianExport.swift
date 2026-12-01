import Foundation
import CryptoKit

struct ObsidianExportReport {
    var created = 0
    var updated = 0
    var unchanged = 0
    var protected = 0
    var failed = 0
    var firstFailure: String?

    var total: Int { created + updated + unchanged + protected + failed }
}

enum ObsidianExport {
    static let folderName = "Hadge"
    private static let header = "---\nhadge_export: 1\n"
    private static let markerPrefix = "<!-- hadge:end sha256:"
    private static let workoutTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    static func writeToVault(_ snapshot: HealthExportSnapshot, at vault: URL) throws -> ObsidianExportReport {
        guard vault.startAccessingSecurityScopedResource() else {
            throw CocoaError(.fileWriteNoPermission)
        }
        defer { vault.stopAccessingSecurityScopedResource() }
        var coordinationError: NSError?
        var writeResult: Result<ObsidianExportReport, Error>?
        NSFileCoordinator().coordinate(writingItemAt: vault, options: [], error: &coordinationError) { url in
            writeResult = Result { try write(snapshot, at: url) }
        }
        if let error = coordinationError { throw error }
        guard let result = writeResult else { throw CocoaError(.fileWriteUnknown) }
        return try result.get()
    }

    static func write(_ snapshot: HealthExportSnapshot, at vault: URL) throws -> ObsidianExportReport {
        let notes = makeNotes(snapshot)
        var report = ObsidianExportReport()
        guard !notes.isEmpty else { return report }
        let folder = vault.appendingPathComponent(folderName, isDirectory: true)
        let files = FileManager.default
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: false)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // Reuse the directory after verifying its type below.
        }
        guard try files.attributesOfItem(atPath: folder.path)[.type] as? FileAttributeType == .typeDirectory else {
            throw CocoaError(.fileWriteNoPermission)
        }
        for (day, generated) in notes {
            let file = folder.appendingPathComponent(day).appendingPathExtension("md")
            do {
                try writeNote(generated, to: file, report: &report)
            } catch {
                report.failed += 1
                if report.firstFailure == nil { report.firstFailure = error.localizedDescription }
            }
        }
        return report
    }

    private static func writeNote(_ generated: String, to file: URL, report: inout ObsidianExportReport) throws {
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            try Data(generated.utf8).write(to: file, options: .withoutOverwriting)
            report.created += 1
            return
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            report.protected += 1
            return
        }
        let existing = try Data(contentsOf: file)
        guard let original = String(data: existing, encoding: .utf8), let personalText = preservedText(in: original) else {
            report.protected += 1
            return
        }
        let replacement = Data((generated + personalText).utf8)
        if replacement == existing {
            report.unchanged += 1
        } else {
            try replacement.write(to: file, options: .atomic)
            report.updated += 1
        }
    }

    private static func preservedText(in note: String) -> String? {
        guard note.hasPrefix(header), let marker = note.range(of: "\n" + markerPrefix) else { return nil }
        let generatedEnd = note.index(after: marker.lowerBound)
        let content = String(note[..<generatedEnd])
        let signature = markerLine(for: content)
        let tail = note[generatedEnd...]
        guard tail.hasPrefix(signature) else { return nil }
        return String(tail.dropFirst(signature.count))
    }

    private static func makeNotes(_ snapshot: HealthExportSnapshot) -> [(String, String)] {
        let rangeStart = HealthExportFormatter.isoDay(snapshot.range.start)
        let rangeEnd = HealthExportFormatter.isoDay(snapshot.range.end)
        let days = Dictionary(snapshot.daily.map { (HealthExportFormatter.isoDay($0.date), $0) },
                              uniquingKeysWith: { _, last in last })
        let workouts = Dictionary(grouping: snapshot.workouts) { HealthExportFormatter.isoDay($0.startDate) }
        let dates = Set(days.keys).union(workouts.keys).filter { rangeStart <= $0 && $0 <= rangeEnd }.sorted()
        return dates.map { date in
            (date, makeNote(date: date, daily: days[date], workouts: workouts[date] ?? []))
        }
    }

    private static func makeNote(date: String, daily: DailyHealthRecord?, workouts: [WorkoutHealthRecord]) -> String {
        let values: [(String, Double?)] = [
            ("steps", daily?.steps),
            ("water_ml", daily?.waterMilliliters),
            ("sleep_minutes", daily?.sleepMinutes),
            ("weight_kg", daily?.weightKilograms),
            ("move_kcal", daily?.activeEnergyKilocalories),
            ("move_goal_kcal", daily?.activeEnergyGoal),
            ("exercise_minutes", daily?.exerciseMinutes),
            ("exercise_goal_minutes", daily?.exerciseGoal),
            ("stand_hours", daily?.standHours),
            ("stand_goal_hours", daily?.standGoal)
        ]
        var properties = "date: \(date)\nsource: Apple Health\nworkout_count: \(workouts.count)\n"
        for (key, value) in values {
            let number = HealthExportFormatter.number(value)
            if !number.isEmpty { properties += "\(key): \(number)\n" }
        }
        var body = "\(header)\(properties)---\n\n# \(date) 健康记录\n"
        if !workouts.isEmpty {
            body += "\n## 运动记录\n\n"
            body += workouts.sorted {
                $0.startDate == $1.startDate ? $0.syncID < $1.syncID : $0.startDate < $1.startDate
            }.map(workoutLine).joined(separator: "\n") + "\n"
        }
        return body + markerLine(for: body)
    }

    private static func workoutLine(_ workout: WorkoutHealthRecord) -> String {
        let time = workoutTime.string(from: workout.startDate)
        let type = workout.activityCategory == "其他" ? workout.activityType : workout.activityCategory
        let duration = workout.durationMinutes.isFinite ? max(0, Int(workout.durationMinutes.rounded())) : 0
        let hours = duration / 60
        let minutes = duration % 60
        var fields = [hours == 0 ? "\(minutes) 分钟" : "\(hours) 小时 \(minutes) 分钟"]
        if let distance = workout.distanceKilometers, distance.isFinite {
            fields.append("\(HealthExportFormatter.number(distance)) 公里")
        }
        if let energy = workout.activeEnergyKilocalories, energy.isFinite {
            fields.append("\(HealthExportFormatter.number(energy)) 千卡")
        }
        return "- \(time) · \(type) · \(fields.joined(separator: " · "))"
    }

    private static func markerLine(for content: String) -> String {
        let hash = SHA256.hash(data: Data(content.utf8)).map { String(format: "%02x", $0) }.joined()
        return "\(markerPrefix)\(hash) -->\n"
    }
}
