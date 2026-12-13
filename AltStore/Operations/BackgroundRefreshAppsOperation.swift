//
//  BackgroundRefreshAppsOperation.swift
//  AltStore
//
//  Created by Riley Testut on 7/6/20.
//  Copyright © 2020 Riley Testut. All rights reserved.
//

import UIKit
import CoreData

import AltStoreCore

typealias RefreshError = RefreshErrorCode.Error
enum RefreshErrorCode: Int, ALTErrorEnum, CaseIterable
{
    case noInstalledApps
    
    var errorFailureReason: String {
        switch self
        {
        case .noInstalledApps: return NSLocalizedString("No active apps require refreshing.", comment: "")
        }
    }
}

private extension CFNotificationName
{
    static let requestAppState = CFNotificationName("com.altstore.RequestAppState" as CFString)
    static let appIsRunning = CFNotificationName("com.altstore.AppState.Running" as CFString)
    
    static func requestAppState(for appID: String) -> CFNotificationName
    {
        let name = String(CFNotificationName.requestAppState.rawValue) + "." + appID
        return CFNotificationName(name as CFString)
    }
    
    static func appIsRunning(for appID: String) -> CFNotificationName
    {
        let name = String(CFNotificationName.appIsRunning.rawValue) + "." + appID
        return CFNotificationName(name as CFString)
    }
}

private let ReceivedApplicationState: @convention(c) (CFNotificationCenter?, UnsafeMutableRawPointer?, CFNotificationName?, UnsafeRawPointer?, CFDictionary?) -> Void =
{ (center, observer, name, object, userInfo) in
    guard let name = name, let observer = observer else { return }
    
    let operation = unsafeBitCast(observer, to: BackgroundRefreshAppsOperation.self)
    operation.receivedApplicationState(notification: name)
}

@objc(BackgroundRefreshAppsOperation)
class BackgroundRefreshAppsOperation: ResultOperation<[String: Result<InstalledApp, Error>]>
{
    let installedApps: [InstalledApp]
    private let managedObjectContext: NSManagedObjectContext
    
    var presentsFinishedNotification: Bool = true
    var ignoresServerNotFoundError: Bool = false
    
    private let refreshIdentifier: String = UUID().uuidString
    private var runningApplications: Set<String> = []
    
    init(installedApps: [InstalledApp])
    {
        self.installedApps = installedApps
        self.managedObjectContext = installedApps.compactMap({ $0.managedObjectContext }).first ?? DatabaseManager.shared.persistentContainer.newBackgroundContext()
        
        super.init()
    }
    
    override func finish(_ result: Result<[String: Result<InstalledApp, Error>], Error>)
    {
        super.finish(result)
        
        self.scheduleFinishedRefreshingNotification(for: result)
        
        self.managedObjectContext.perform {
            self.stopListeningForRunningApps()
        }
        
        DispatchQueue.main.async {
            if UIApplication.shared.applicationState == .background
            {
                ServerManager.shared.stopDiscovering()
            }
        }        
    }
    
    private weak var activeGroup: RefreshGroup?

    override func cancel() {
        super.cancel()
        managedObjectContext.perform { self.activeGroup?.cancel() }
    }

    override func main()
    {
        super.main()
        
        guard !self.installedApps.isEmpty else {
            self.finish(.failure(RefreshError(.noInstalledApps)))
            return
        }
        
        if !ServerManager.shared.isDiscovering
        {
            ServerManager.shared.startDiscovering()
        }
        
        self.managedObjectContext.perform {
            Logger.sideload.notice("Refreshing apps in background: \(self.installedApps.map(\.bundleIdentifier), privacy: .public)")
            
            self.startListeningForRunningApps()
            
            // Wait for 2 seconds (1 now, 1 later in FindServerOperation) to:
            // a) give us time to discover AltServers
            // b) give other processes a chance to respond to requestAppState notification
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.managedObjectContext.perform {
                    
                    guard !self.isCancelled else { return self.finish(.failure(OperationError.cancelled)) }
                    let filteredApps = self.installedApps.filter { !self.runningApplications.contains($0.bundleIdentifier) }
                    if !self.runningApplications.isEmpty
                    {
                        Logger.sideload.notice("Skipping refreshing running apps: \(self.runningApplications, privacy: .public)")
                    }
                    
                    guard !filteredApps.isEmpty else { return self.finish(.failure(RefreshError(.noInstalledApps))) }
                    let group = AppManager.shared.refresh(filteredApps, presentingViewController: nil)
                    self.activeGroup = group
                    group.beginInstallationHandler = { (installedApp) in
                        guard installedApp.bundleIdentifier == StoreApp.altstoreAppID else { return }
                        
                        // iOS may terminate us before the server replies. Handoff is not confirmation.
                        guard self.presentsFinishedNotification else { return }
                        let content = UNMutableNotificationContent()
                        content.title = "SpinRefresh"
                        content.body = spinText("Self-refresh started. Reopen SpinStore to check the expiration date.",
                                                "Rozpoczęto odnawianie SpinStore. Otwórz aplikację i sprawdź datę wygaśnięcia.")
                        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 8, repeats: false)
                        let request = UNNotificationRequest(identifier: self.refreshIdentifier, content: content, trigger: trigger)
                        UNUserNotificationCenter.current().add(request)
                    }
                    group.completionHandler = { (results) in
                        self.finish(.success(results))
                    }
                    
                    self.progress.addChild(group.progress, withPendingUnitCount: 1)
                }
            }
        }
    }
}

private extension BackgroundRefreshAppsOperation
{
    func startListeningForRunningApps()
    {
        let notificationCenter = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        
        for installedApp in self.installedApps
        {
            let appIsRunningNotification = CFNotificationName.appIsRunning(for: installedApp.bundleIdentifier)
            CFNotificationCenterAddObserver(notificationCenter, observer, ReceivedApplicationState, appIsRunningNotification.rawValue, nil, .deliverImmediately)
            
            let requestAppStateNotification = CFNotificationName.requestAppState(for: installedApp.bundleIdentifier)
            CFNotificationCenterPostNotification(notificationCenter, requestAppStateNotification, nil, nil, true)
        }
    }
    
    func stopListeningForRunningApps()
    {
        let notificationCenter = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        
        for installedApp in self.installedApps
        {
            let appIsRunningNotification = CFNotificationName.appIsRunning(for: installedApp.bundleIdentifier)
            CFNotificationCenterRemoveObserver(notificationCenter, observer, appIsRunningNotification, nil)
        }
    }
    
    func receivedApplicationState(notification: CFNotificationName)
    {
        let baseName = String(CFNotificationName.appIsRunning.rawValue)
        
        let appID = String(notification.rawValue).replacingOccurrences(of: baseName + ".", with: "")
        self.runningApplications.insert(appID)
    }
    
    func scheduleFinishedRefreshingNotification(for result: Result<[String: Result<InstalledApp, Error>], Error>)
    {
        func scheduleFinishedRefreshingNotification()
        {
            self.cancelFinishedRefreshingNotification()
            
            let content = UNMutableNotificationContent()
            
            var shouldPresentAlert = true
            
            do
            {
                let results = try result.get()
                shouldPresentAlert = !results.isEmpty
                
                for (_, result) in results
                {
                    guard case let .failure(error) = result else { continue }
                    throw error
                }
                
                guard results.count == self.installedApps.count else { throw SpinPartialRefresh() }
                content.title = NSLocalizedString("Refreshed Apps", comment: "")
                content.body = spinText("Refreshed apps: ", "Odnowione aplikacje: ") + String(results.count)
            }
            catch is CancellationError
            {
                shouldPresentAlert = false
            }
            catch ~OperationError.Code.serverNotFound where self.ignoresServerNotFoundError
            {
                shouldPresentAlert = false
            }
            catch ~RefreshErrorCode.noInstalledApps
            {
                shouldPresentAlert = false
            }
            catch
            {
                Logger.sideload.error("Background refresh error code: \((error as NSError).code)")
                
                content.title = NSLocalizedString("Failed to Refresh Apps", comment: "")
                if let failure = error as? SpinServiceError {
                    content.body = failure.localizedDescription
                } else if let failure = error as? SpinDeviceFailure {
                    content.body = failure.localizedDescription
                } else if error is SpinPartialRefresh {
                    content.body = spinText("Some apps were skipped. Close running apps and retry.", "Pominięto część aplikacji. Zamknij je i ponów próbę.")
                } else {
                    content.body = spinText("Check the connection and refresh history.", "Sprawdź połączenie i historię odnowień.")
                }
                
                shouldPresentAlert = true
            }
            
            if shouldPresentAlert
            {
                let request = UNNotificationRequest(identifier: self.refreshIdentifier, content: content, trigger: nil)
                UNUserNotificationCenter.current().add(request)
            }
        }

        if self.presentsFinishedNotification
        {
            scheduleFinishedRefreshingNotification()
        }        
        
        // Perform synchronously to ensure app doesn't quit before we've finishing saving to disk.
        let context = DatabaseManager.shared.persistentContainer.newBackgroundContext()
        context.performAndWait {
            _ = RefreshAttempt(identifier: self.refreshIdentifier, result: result, context: context)
            
            do { try context.save() }
            catch { Logger.sideload.error("Failed to save refresh attempt. \(error.localizedDescription, privacy: .public)") }
        }
    }
    
    func cancelFinishedRefreshingNotification()
    {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [self.refreshIdentifier])
    }
}

private struct SpinPartialRefresh: Error {}
