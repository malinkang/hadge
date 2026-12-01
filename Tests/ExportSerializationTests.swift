import Foundation

@main
struct ExportSerializationTests {
    // swiftlint:disable:next function_body_length
    static func main() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let daily = DailyHealthRecord(
            syncID: "daily-2027-01-15",
            date: date,
            steps: 12345,
            waterMilliliters: 2100,
            sleepMinutes: 462.5,
            activeEnergyKilocalories: 620,
            exerciseMinutes: 55,
            standHours: 12,
            activeEnergyGoal: 500,
            exerciseGoal: 30,
            standGoal: 10
        )
        let workout = WorkoutHealthRecord(
            syncID: "workout-test",
            name: "跑步, 含\"测试\"",
            startDate: date,
            endDate: date.addingTimeInterval(3600),
            activityType: "Running",
            activityCategory: "跑步",
            durationMinutes: 60,
            distanceKilometers: 10.25,
            activeEnergyKilocalories: 500,
            minimumHeartRate: 120,
            averageHeartRate: 150,
            maximumHeartRate: 180,
            routePointCount: 2048,
            includesRoute: true
        )
        let snapshot = HealthExportSnapshot(
            schemaVersion: 1,
            exportedAt: date,
            range: HealthExportDateRange(
                start: date.addingTimeInterval(-86400),
                end: date
            ),
            daily: [daily],
            workouts: [workout],
            rawRecords: [
                RawHealthExportRecord(
                    module: "heart-rate",
                    date: date,
                    fields: ["sample-id", "72", "count/min"]
                )
            ]
        )

        let json = try HealthExportCodec.encodeJSON(snapshot)
        let jsonObject = try JSONSerialization.jsonObject(with: json)
        let jsonDictionary = jsonObject as? [String: Any]
        expect(jsonDictionary?["schemaVersion"] as? Int == 1)
        expect((jsonDictionary?["daily"] as? [[String: Any]])?.count == 1)
        expect((jsonDictionary?["workouts"] as? [[String: Any]])?.count == 1)

        let dailyCSV = HealthExportCodec.dailyCSV([daily])
        expect(dailyCSV.hasPrefix("\u{feff}同步 ID,日期,步数"))
        expect(dailyCSV.contains("12345"))
        expect(dailyCSV.contains("462.5"))

        let workoutCSV = HealthExportCodec.workoutsCSV([workout])
        expect(workoutCSV.contains("\"跑步, 含\"\"测试\"\"\""))
        expect(workoutCSV.contains(",是\r\n"))

        let dailyProperties = NotionPropertyBuilder.dailyProperties(
            daily,
            syncedAt: date
        )
        let workoutProperties = NotionPropertyBuilder.workoutProperties(
            workout,
            syncedAt: date
        )
        expect(JSONSerialization.isValidJSONObject(dailyProperties))
        expect(JSONSerialization.isValidJSONObject(workoutProperties))
        let steps = (dailyProperties["步数"] as? [String: Any])?["number"] as? Double
        expect(steps == 12345)
        let category = (
            workoutProperties["运动类型"] as? [String: Any]
        )?["select"] as? [String: String]
        expect(category?["name"] == "跑步")

        let emptyDaily = DailyHealthRecord(
            syncID: "daily-empty",
            date: date,
            steps: nil,
            waterMilliliters: nil,
            sleepMinutes: nil,
            activeEnergyKilocalories: nil,
            exerciseMinutes: nil,
            standHours: nil,
            activeEnergyGoal: nil,
            exerciseGoal: nil,
            standGoal: nil
        )
        let emptyProperties = NotionPropertyBuilder.dailyProperties(
            emptyDaily,
            syncedAt: date
        )
        let emptySteps = (
            emptyProperties["步数"] as? [String: Any]
        )?["number"]
        expect(emptySteps is NSNull)

        try testObsidianExport(snapshot)
        testRepositoryOwnership()
        testRepositoryNameValidation()
        print("ExportSerializationTests passed")
    }

    private static func testRepositoryOwnership() {
        expect(GitHubRepositoryOwnership.isManagedMarker(
            GitHubRepositoryOwnership.markerContents
        ))
        expect(!GitHubRepositoryOwnership.isManagedMarker("{}"))
        expect(GitHubRepositoryOwnership.isLegacyHadgeReadme(
            "# Health\n\nThis repo is automatically updated by Hadge."
        ))
        expect(GitHubRepositoryOwnership.isLegacyHadgeReadme(
            "This repo is   managed by Hadge."
        ))
        expect(!GitHubRepositoryOwnership.isLegacyHadgeReadme(
            "This is an unrelated health repository."
        ))
    }

    private static func testRepositoryNameValidation() {
        expect(GitHubPublishingPreferences.normalizedRepositoryName(" health ") == "health")
        expect(GitHubPublishingPreferences.normalizedRepositoryName("health-2026") == "health-2026")
        expect(GitHubPublishingPreferences.normalizedRepositoryName("health.page") == "health.page")
        expect(GitHubPublishingPreferences.normalizedRepositoryName("") == nil)
        expect(GitHubPublishingPreferences.normalizedRepositoryName(".") == nil)
        expect(GitHubPublishingPreferences.normalizedRepositoryName("health/page") == nil)
        expect(GitHubPublishingPreferences.normalizedRepositoryName("health page") == nil)
    }

    private static func testObsidianExport(_ snapshot: HealthExportSnapshot) throws {
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: vault) }
        let date = HealthExportFormatter.isoDay(snapshot.range.end)
        let file = vault.appendingPathComponent("Hadge/\(date).md")
        let first = try ObsidianExport.write(snapshot, at: vault)
        expect(first.created == 1 && first.failed == 0)
        let generated = try String(contentsOf: file, encoding: .utf8)
        expect(generated.hasPrefix("---\nhadge_export: 1\ndate: \(date)\n"))
        expect(generated.contains("steps: 12345"))
        expect(generated.contains("跑步 · 1 小时 0 分钟 · 10.25 公里"))
        expect(!generated.contains("sample-id"))

        let personal = "\n## 我的笔记\n保持这段内容。\n"
        try (generated + personal).write(to: file, atomically: true, encoding: .utf8)
        let repeated = try ObsidianExport.write(snapshot, at: vault)
        expect(repeated.unchanged == 1 && repeated.updated == 0)

        var daily = snapshot.daily[0]
        daily.weightKilograms = 65.2
        let refreshed = HealthExportSnapshot(schemaVersion: 1, exportedAt: Date(), range: snapshot.range,
                                             daily: [daily], workouts: snapshot.workouts, rawRecords: [])
        let update = try ObsidianExport.write(refreshed, at: vault)
        expect(update.updated == 1)
        let updated = try String(contentsOf: file, encoding: .utf8)
        expect(updated.contains("weight_kg: 65.2") && updated.hasSuffix(personal))

        let edited = updated.replacingOccurrences(of: "steps: 12345", with: "steps: 12346")
        for existing in [edited, "# 同名的既有笔记\n"] {
            try existing.write(to: file, atomically: true, encoding: .utf8)
            let report = try ObsidianExport.write(snapshot, at: vault)
            expect(report.protected == 1 && report.updated == 0)
            let preserved = try String(contentsOf: file, encoding: .utf8)
            expect(preserved == existing)
        }
    }

    private static func expect(
        _ condition: @autoclosure () -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard condition() else {
            fatalError("Assertion failed at \(file):\(line)")
        }
    }
}
