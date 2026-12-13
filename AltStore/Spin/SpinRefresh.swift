import UIKit
import BackgroundTasks
import Network
import AltStoreCore

// All scheduling and completion transitions run on the main queue.
final class SpinRefresh {
    static let shared = SpinRefresh()
    private let identifier = "com.marcel.spinstore.refresh"
    private let defaults = UserDefaults.standard
    private let network = NWPathMonitor()
    private var retryWork: DispatchWorkItem?
    private var operation: BackgroundRefreshAppsOperation?
    private var activeID: UUID?
    private var task: BGAppRefreshTask?
    private var enabled: Bool { defaults.isBackgroundRefreshEnabled }

    func register() {
        network.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.async {
                guard let self, self.defaults.object(forKey: "spin.retry") != nil,
                      UIApplication.shared.applicationState == .active else { return }
                self.run()
            }
        }
        network.start(queue: DispatchQueue(label: "com.marcel.spinstore.recovery"))
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.run(refresh)
        }
        schedule()
    }

    func schedule() {
        retryWork?.cancel()
        retryWork = nil
        let scheduler = BGTaskScheduler.shared
        guard enabled else {
            scheduler.cancel(taskRequestWithIdentifier: identifier)
            return
        }
        if retryAfter > Date() {
            let item = DispatchWorkItem { [weak self] in
                guard UIApplication.shared.applicationState == .active else { return }
                self?.run()
            }
            retryWork = item
            DispatchQueue.main.asyncAfter(deadline: .now() + max(1, retryAfter.timeIntervalSinceNow), execute: item)
        }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = max(Date().addingTimeInterval(3600), retryAfter)
        do { try scheduler.submit(request) }
        catch { NSLog("SpinRefresh scheduling failed (%ld)", (error as NSError).code) }
    }

    private var retryAfter: Date {
        defaults.object(forKey: "spin.retry") as? Date ?? .distantPast
    }

    func run(_ background: BGAppRefreshTask? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        if background != nil { schedule() }
        guard enabled, activeID == nil, Date() >= retryAfter else {
            background?.setTaskCompleted(success: true)
            return
        }
        if network.currentPath.usesInterfaceType(.cellular) && !SpinPreferences.current.cellularDownloads {
            background?.setTaskCompleted(success: false)
            return
        }
        let id = UUID()
        activeID = id
        task = background
        background?.expirationHandler = {
            DispatchQueue.main.async { self.timeout(id) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 180) { self.timeout(id) }
        DatabaseManager.shared.start { error in
            DispatchQueue.main.async {
                guard self.activeID == id else { return }
                guard error == nil else { return self.finish(id, success: false) }
                if background != nil { AppManager.shared.updateAllSources { _ in } }
                let context = DatabaseManager.shared.viewContext
                let policy = SpinPolicy(days: SpinPreferences.current.days)
                let now = Date()
                var due = InstalledApp.fetchAppsForRefreshingAll(in: context).filter {
                    $0.isActive && policy.due(refreshed: $0.refreshedDate, expires: $0.expirationDate, now: now)
                        && AppManager.shared.refreshProgress(for: $0) == nil
                }
                guard self.enabled, !due.isEmpty else { return self.finish(id, success: true) }
                // Prefer the store in local mode when a profile-only refresh is expected.
                // A reinstall may terminate this process and should remain last.
                if self.defaults.bool(forKey: "spin.local"),
                   let index = due.firstIndex(where: { $0.bundleIdentifier == StoreApp.altstoreAppID && !$0.needsResign }) {
                    let store = due.remove(at: index)
                    due.insert(store, at: 0)
                }
                let requested = due.count
                self.operation = AppManager.shared.backgroundRefresh(due) { result in
                    let success: Bool
                    switch result {
                    case .failure: success = false
                    case .success(let results):
                        success = results.count == requested && results.values.allSatisfy {
                            if case .success = $0 { return true }
                            return false
                        }
                    }
                    DispatchQueue.main.async { self.finish(id, success: success) }
                }
            }
        }
    }

    private func timeout(_ id: UUID) {
        guard activeID == id else { return }
        operation?.cancel()
        finish(id, success: false)
    }

    private func finish(_ id: UUID, success: Bool) {
        guard activeID == id else { return }
        activeID = nil
        operation = nil
        let failures = success ? 0 : min(4, defaults.integer(forKey: "spin.failures") + 1)
        defaults.set(failures, forKey: "spin.failures")
        if success {
            defaults.removeObject(forKey: "spin.retry")
        } else {
            defaults.set(Date().addingTimeInterval(SpinPolicy.retryDelay(failures: failures)), forKey: "spin.retry")
        }
        if task != nil || !success || retryWork != nil { schedule() }
        task?.expirationHandler = nil
        task?.setTaskCompleted(success: success)
        task = nil
    }
}
