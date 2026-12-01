import UIKit
import HealthKit

class SetupViewController: EntireViewController {
    var backgroundTaskIdentifier: UIBackgroundTaskIdentifier?
    var stopped = false
    var years: [String: [Any]] = [:]
    var publishingOptions = GitHubPublishingOptions.current

    @IBOutlet weak var titleView: UITextView!
    @IBOutlet weak var bodyView: UITextView!

    // If the delegate is set, we assume that the controller is used outside the setup flow
    weak var delegate: NSObject?

    override func viewDidLoad() {
        initalizeRepository()

        if delegate != nil {
            self.titleView.text = "Re-upload all data"
        }
    }

    func initalizeRepository() {
        stopped = false
        backgroundTaskIdentifier = UIApplication.shared.beginBackgroundTask(withName: "InitialExport") {
            self.stopped = true
            UIApplication.shared.endBackgroundTask(self.backgroundTaskIdentifier!)
        }

        GitHub.shared().getRepository(options: publishingOptions) { result in
            switch result {
            case .success:
                GitHub.shared().updateFile(
                    path: "README.md",
                    content: self.loadReadMeTemplate(),
                    message: "Update README"
                ) { sha in
                    guard sha != nil else {
                        self.finishRepositorySetup(
                            error: .requestFailed("README 写入失败，请检查网络和仓库权限。")
                        )
                        return
                    }
                    (
                        self.collectWorkoutData ||
                        self.collectActivityData ||
                        self.collectDistanceData ||
                        self.collectAdditionalHealthData ||
                        self.finishExport
                    ) { }
                }
            case .failure(let error):
                self.finishRepositorySetup(error: error)
            }
        }
    }

    private func finishRepositorySetup(error: GitHubRepositorySetupError) {
        stopped = true
        if let identifier = backgroundTaskIdentifier {
            UIApplication.shared.endBackgroundTask(identifier)
            backgroundTaskIdentifier = nil
        }

        DispatchQueue.main.async {
            self.titleView.text = "无法开始同步"
            self.bodyView.text = error.localizedDescription

            guard self.view.window != nil else { return }
            let alert = UIAlertController(
                title: "无法安全开始同步",
                message: error.localizedDescription,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "重试", style: .default) { _ in
                self.initalizeRepository()
            })
            self.present(alert, animated: true)
        }
    }

    func collectWorkoutData(completionHandler: @escaping () -> Void) {
        Health.shared().getWorkoutsForDates(start: nil, end: nil) { workouts in
            self.initalizeYears()
            workouts?.forEach { workout in
                guard let workout = workout as? HKWorkout else { return }
                self.addDataToYears(self.yearFromDate(workout.startDate), data: workout)
            }
            Health.shared().exportData(self.years, directory: "workouts", contentHandler: { workouts in
                return Health.shared().generateContentForWorkouts(workouts: workouts)
            }, completionHandler: completionHandler)
        }
    }

    func collectActivityData(completionHandler: @escaping () -> Void) {
        let start = Calendar.current.date(from: DateComponents(year: 2014, month: 1, day: 1))
        Health.shared().getActivityDataForDates(start: start, end: Health.shared().yesterday) { summaries in
            self.initalizeYears()
            summaries?.forEach { summary in
                self.addDataToYears(String(summary.dateComponents(for: Calendar.current).year!), data: summary)
            }
            Health.shared().exportData(self.years, directory: "activity", contentHandler: { summaries in
                return Health.shared().generateContentForActivityData(summaries: summaries)
            }, completionHandler: completionHandler)
        }
    }

    func collectDistanceData(completionHandler: @escaping () -> Void) {
        let start = Calendar.current.date(from: DateComponents(year: 2014, month: 1, day: 1))
        Health.shared().distanceDataSource?.getAllDistances(start: start!, end: Health.shared().today!) { distances in
            self.initalizeYears()
            distances?.forEach { entry in
                let date = entry["date"] as? String
                self.addDataToYears(String(date!.prefix(4)), data: entry)
            }
            Health.shared().exportData(self.years, directory: "distances", contentHandler: { distances in
                return Health.shared().generateContentForDistances(distances: distances)
            }, completionHandler: completionHandler)
        }
    }

    func collectAdditionalHealthData(completionHandler: @escaping () -> Void) {
        collectHealthModule(at: 0, modules: Health.enabledExportModules(), completionHandler: completionHandler)
    }

    func collectHealthModule(
        at index: Int,
        modules: [HealthExportModule],
        completionHandler: @escaping () -> Void
    ) {
        guard index < modules.count, !stopped else { completionHandler(); return }
        let module = modules[index]
        let start = Calendar.current.date(from: DateComponents(year: 2014, month: 1, day: 1))
        Health.shared().getHealthRecords(for: module, start: start, end: Date()) { records in
            self.initalizeYears()
            records.forEach { record in
                self.addDataToYears(self.yearFromDate(record.date), data: record)
            }
            guard !self.years.isEmpty else {
                self.collectHealthModule(at: index + 1, modules: modules, completionHandler: completionHandler)
                return
            }
            Health.shared().exportData(self.years, directory: module.rawValue, contentHandler: { values in
                return Health.shared().generateContentForHealthRecords(module: module, records: values)
            }, completionHandler: {
                self.collectHealthModule(at: index + 1, modules: modules, completionHandler: completionHandler)
            })
        }
    }

    func initalizeYears() {
        self.years = [:]
    }

    func addDataToYears(_ year: String, data: Any) {
        years[year] = (years[year] == nil ? [] : years[year])
        years[year]?.append(data)
    }

    func finishExport(completionHandler: @escaping () -> Void) {
        UserDefaults.standard.set(true, forKey: UserDefaultKeys.setupFinished)
        UserDefaults.standard.set(Health.exportAuthorizationVersion, forKey: UserDefaultKeys.healthExportAuthorizationVersion)
        UserDefaults.standard.set(Date(), forKey: UserDefaultKeys.lastSyncDate)
        NotificationCenter.default.post(name: .didSetUpRepository, object: nil)
        BackgroundTaskHelper.shared().registerBackgroundDelivery()
        UIApplication.shared.endBackgroundTask(backgroundTaskIdentifier!)

        if delegate != nil {
            DispatchQueue.main.async {
                self.dismiss(animated: true, completion: nil)
            }
        }

        completionHandler()
    }

    func yearFromDate(_ date: Date) -> String {
        let calendar = Calendar.current
        let yearComponent = calendar.dateComponents([.year], from: date)
        return String(yearComponent.year!)
    }

    func loadReadMeTemplate() -> String {
        if let filepath = Bundle.main.path(forResource: "ReadMeTemplate", ofType: "md") {
            do {
                let contents = try String(contentsOfFile: filepath)
                return contents
            } catch {
            }
        } else {
        }

        return "This repo is managed by Hadge."
    }
}
