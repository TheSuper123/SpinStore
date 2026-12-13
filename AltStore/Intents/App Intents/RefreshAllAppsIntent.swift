//
//  RefreshAllAppsIntent.swift
//  AltStore
//
//  Created by Riley Testut on 8/18/23.
//  Copyright © 2023 Riley Testut. All rights reserved.
//

import AppIntents
import WidgetKit

import AltStoreCore

// Shouldn't conform types we don't own to protocols we don't own, so make custom
// NSError subclass that conforms to CustomLocalizedStringResourceConvertible instead.
//
// Would prefer to just conform ALTLocalizedError to CustomLocalizedStringResourceConvertible,
// but that can't be done without raising minimum version for ALTLocalizedError to iOS 16 :/
@available(iOS 16, *)
class IntentError: NSError, CustomLocalizedStringResourceConvertible
{
    var localizedStringResource: LocalizedStringResource {
        return "\(self.localizedDescription)"
    }
    
    init(_ error: some Error)
    {
        let serializedError = (error as NSError).sanitizedForSerialization()
        super.init(domain: serializedError.domain, code: serializedError.code, userInfo: serializedError.userInfo)
    }
    
    required init?(coder: NSCoder)
    {
        super.init(coder: coder)
    }
}

@available(iOS 17.0, *)
extension RefreshAllAppsIntent
{
    private actor OperationActor
    {
        private(set) var operation: BackgroundRefreshAppsOperation?
        
        private var stopped = false

        func cancel() {
            stopped = true
            operation?.cancel()
        }

        func set(_ operation: BackgroundRefreshAppsOperation?)
        {
            self.operation = operation
            if stopped { operation?.cancel() }
        }
    }
}

@available(iOS 17.0, *)
struct RefreshAllAppsIntent: AppIntent, CustomIntentMigratedAppIntent, PredictableIntent, ProgressReportingIntent, ForegroundContinuableIntent
{
    static let intentClassName = "RefreshAllIntent"
    
    static var title: LocalizedStringResource = "Refresh All Apps"
    static var description = IntentDescription("Refreshes your sideloaded apps to prevent them from expiring.")
    
    static var parameterSummary: some ParameterSummary {
        Summary("Refresh All Apps")
    }
    
    static var predictionConfiguration: some IntentPredictionConfiguration {
        IntentPrediction {
            DisplayRepresentation(
                title: "Refresh All Apps",
                subtitle: ""
            )
        }
    }
    
    let presentsNotifications: Bool
    
    private let operationActor = OperationActor()
    
    init(presentsNotifications: Bool)
    {
        self.presentsNotifications = presentsNotifications
        
        self.progress.completedUnitCount = 0
        self.progress.totalUnitCount = 1
    }
    
    init()
    {
        self.init(presentsNotifications: false)
    }
    
    func perform() async throws -> some IntentResult & ProvidesDialog
    {
        do
        {
            // Request foreground execution at ~27 seconds to gracefully handle timeout.
            let deadline: ContinuousClock.Instant = .now + .seconds(27)
            
            try await withThrowingTaskGroup(of: Void.self) { taskGroup in
                taskGroup.addTask {
                    try await self.refreshAllApps()
                }
                
                taskGroup.addTask {
                    try await Task.sleep(until: deadline)
                    throw OperationError.timedOut
                }
                
                do
                {
                    for try await _ in taskGroup.prefix(1)
                    {
                        // We only care about the first child task to complete.
                        taskGroup.cancelAll()
                        break
                    }
                }
                catch OperationError.timedOut
                {
                    // We took too long to finish and return the final result,
                    // so we'll now present a normal notification when finished.
                    let operation = await self.operationActor.operation
                    operation?.presentsFinishedNotification = true
                    
                    try await self.requestToContinueInForeground()
                    // Do not turn a failed child result into success after foreground handoff.
                    try await taskGroup.waitForAll()
                }
            }
            
            return .result(dialog: "All apps have been refreshed.")
        }
        catch
        {
            let intentError = IntentError(error)
            throw intentError
        }
    }
}

@available(iOS 17.0, *)
private extension RefreshAllAppsIntent
{
    func refreshAllApps() async throws {
        try await withTaskCancellationHandler(operation: {
            try await runRefresh()
        }, onCancel: {
            Task { await self.operationActor.cancel() }
        })
    }

    func runRefresh() async throws
    {
        if !DatabaseManager.shared.isStarted
        {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                DatabaseManager.shared.start { error in
                    if let error
                    {
                        continuation.resume(throwing: error)
                    }
                    else
                    {
                        continuation.resume()
                    }
                }
            }
        }
        
        let context = DatabaseManager.shared.persistentContainer.newBackgroundContext()
        let installedApps = await context.perform { InstalledApp.fetchAppsForRefreshingAll(in: context) }
        
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { continuation in
            let operation = AppManager.shared.backgroundRefresh(installedApps, presentsNotifications: self.presentsNotifications) { (result) in
                do
                {
                    let results = try result.get()
                    
                    for (_, result) in results
                    {
                        guard case let .failure(error) = result else { continue }
                        throw error
                    }
                    
                    guard !results.isEmpty, results.count == installedApps.count else {
                        throw RefreshError(.noInstalledApps)
                    }
                    continuation.resume()
                }
                catch
                {
                    continuation.resume(throwing: error)
                }
            }
            
            operation.ignoresServerNotFoundError = false
            
            self.progress.addChild(operation.progress, withPendingUnitCount: 1)
            
            Task {
                await self.operationActor.set(operation)
            }
        }
    }
}

// A Boolean result lets a Shortcut run its own cleanup action even when refresh fails.
@available(iOS 17.0, *)
struct SpinTunnelRefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "Wait for LocalDevVPN and refresh with SpinStore"
    static var description = IntentDescription("Requires local mode and a trusted Anisette server. Returns false on timeout or refresh failure. Does not change VPN settings.")

    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        guard SpinEndpoint.selected != nil else { return .result(value: false) }
        let refresh = RefreshAllAppsIntent(presentsNotifications: true)
        do {
            try await OnDeviceClient.waitForTunnel()
            let result = await withTaskGroup(of: Bool.self) { group in
                group.addTask {
                    do { try await refresh.refreshAllApps(); return true }
                    catch { return false }
                }
                group.addTask {
                    try? await Task.sleep(nanoseconds: 22_000_000_000)
                    return false
                }
                let first = await group.next() ?? false
                group.cancelAll()
                return first
            }
            return .result(value: result)
        } catch {
            return .result(value: false)
        }
    }
}

@available(iOS 17.0, *)
struct SpinTunnelInterfaceIntent: AppIntent {
    static var title: LocalizedStringResource = "Check SpinTunnel interface"
    static var description = IntentDescription("Checks for the LocalDevVPN interface address. This does not identify the VPN owner.")

    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        .result(value: OnDeviceClient.hasLocalAddress())
    }
}
