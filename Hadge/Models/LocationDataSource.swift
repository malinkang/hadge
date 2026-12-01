import UIKit
import CoreLocation
import HealthKit
import SwiftDate
import os.log

class LocationDataSource {
    func getAllForWorkout(_ workout: HKWorkout, completionHandler: @escaping ([CLLocation]?) -> Void) {
        loadRoute(for: workout) { result in completionHandler(try? result.get()) }
    }

    func loadRoute(for workout: HKWorkout, completion: @escaping (Result<[CLLocation], Error>) -> Void) {
        guard let store = Health.shared().healthStore else {
            completion(.failure(HealthExportSnapshotError.healthStoreUnavailable))
            return
        }
        let type = HKSeriesType.workoutRoute()
        let predicate = HKQuery.predicateForObjects(from: workout)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) {
            [weak self] _, results, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            let routes = results as? [HKWorkoutRoute] ?? []
            #if DEBUG
            if ProcessInfo.processInfo.environment["HADGE_ROUTE_DEBUG"] == "1" {
                print("HadgeRoute workout samples=\(routes.count)")
                if routes.isEmpty {
                    store.execute(HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: nil) { _, samples, _ in
                        print("HadgeRoute any readable route=\(!(samples ?? []).isEmpty)")
                    })
                }
            }
            #endif
            guard let self = self else { return }
            self.readRoutes(routes[...], in: store, completion: completion)
        }
        store.execute(query)
    }

    private func readRoutes(
        _ routes: ArraySlice<HKWorkoutRoute>,
        in store: HKHealthStore,
        collected: [CLLocation] = [],
        previousError: Error? = nil,
        completion: @escaping (Result<[CLLocation], Error>) -> Void
    ) {
        guard let route = routes.first else {
            if collected.count < 2, let error = previousError {
                completion(.failure(error))
            } else {
                completion(.success(collected.sorted { $0.timestamp < $1.timestamp }))
            }
            return
        }
        var points = collected
        var finished = false
        let query = HKWorkoutRouteQuery(route: route) { _, batch, done, error in
            guard !finished else { return }
            if let batch = batch { points.append(contentsOf: batch) }
            guard done || error != nil else { return }
            finished = true
            self.readRoutes(routes.dropFirst(), in: store, collected: points,
                            previousError: previousError ?? error, completion: completion)
        }
        store.execute(query)
    }

    func generateContent(_ locations: [CLLocation]?) -> String {
        let header = "Date,Latitude,Longitude,Altitude,Speed,Course,Horizontal Accuracy,Vertical Accuracy\n"
        let content: NSMutableString = NSMutableString.init(string: header)
        locations?.forEach { location in
            var components: [String] = []
            components.append(location.timestamp.toISO())
            components.append(String(format: "%.15f", location.coordinate.latitude))
            components.append(String(format: "%.15f", location.coordinate.longitude))
            components.append(String(format: "%.2f", location.altitude))
            components.append(String(format: "%.2f", location.speed))
            components.append(String(format: "%.2f", location.course))
            components.append(String(format: "%.2f", location.horizontalAccuracy))
            components.append(String(format: "%.2f", location.verticalAccuracy))

            content.append(components.joined(separator: ","))
            content.append("\n")
        }
        return String.init(content)
    }
}
