//
//  FetchAnisetteDataOperation.swift
//  AltStore
//
//  Created by Riley Testut on 1/7/20.
//  Copyright © 2020 Riley Testut. All rights reserved.
//

import Foundation

import AltStoreCore
import AltSign
import Roxas

@objc(FetchAnisetteDataOperation)
class FetchAnisetteDataOperation: ResultOperation<ALTAnisetteData>
{
    let context: OperationContext
    
    init(context: OperationContext)
    {
        self.context = context
    }
    
    override func main()
    {
        super.main()
        
        if let error = self.context.error
        {
            self.finish(.failure(error))
            return
        }
        
        if #available(iOS 17, *), let origin = SpinEndpoint.selected {
            Task {
                let manager = AnisetteServerManager()
                defer { manager.session.invalidateAndCancel() }
                do {
                    guard !self.isCancelled else { throw OperationError.cancelled }
                    let data = try await manager.fetchAnisetteData(from: origin)
                    guard !self.isCancelled else { throw OperationError.cancelled }
                    self.finish(.success(data))
                } catch { self.finish(.failure(error)) }
            }
            return
        }

        guard let server = self.context.server else { return self.finish(.failure(OperationError.invalidParameters)) }
        
        Logger.sideload.notice("Fetching anisette data...")
        
        ServerManager.shared.connect(to: server) { (result) in
            switch result
            {
            case .failure(let error):
                self.finish(.failure(error))
            case .success(let connection):
                Logger.sideload.debug("Sending anisette data request...")
                
                let request = AnisetteDataRequest()
                connection.send(request) { (result) in
                    switch result
                    {
                    case .failure(let error):
                        Logger.sideload.error("Failed to send anisette data request.")
                        self.finish(.failure(error))
                        
                    case .success:
                        Logger.sideload.debug("Waiting for anisette data...")
                        connection.receiveResponse() { (result) in
                            switch result
                            {
                            case .failure(let error): 
                                Logger.sideload.error("Failed to receive anisette data response.")
                                self.finish(.failure(error))
                                
                            case .success(.error(let response)): 
                                Logger.sideload.error("Failed to receive anisette data.")
                                self.finish(.failure(response.error))
                                
                            case .success(.anisetteData(let response)):
                                Logger.sideload.info("Successfully received anisette data!")
                                self.finish(.success(response.anisetteData))
                                
                            case .success: self.finish(.failure(ALTServerError(.unknownResponse)))
                            }
                        }
                    }
                }
            }
        }
    }
}

// Anisette v3 adapted from AltStore Classic 96adc5d, Caroline Moore, Riley Testut & contributors.
import CryptoKit
import Combine

private extension URL
{
    static let appleGSALookup = URL(string: "https://gsa.apple.com/grandslam/GsService2/lookup")!
}

@available(iOS 17, *)
private final class AnisetteServerManager: NSObject, URLSessionTaskDelegate {
    private struct Provision: Codable {
        let origin: String
        let info: String
        let identity: Data
        let blob: Data
    }

    lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.allowsCellularAccess = SpinPreferences.current.cellularDownloads
        config.timeoutIntervalForResource = 60
        config.httpShouldSetCookies = false
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    fileprivate struct AnisetteIdentity
    {
        let bytes: Data // 16 random bytes; stored as anisetteIdentityKey in keychain

        var identifier: String { bytes.base64EncodedString() }
        var localUserID: String { SHA256.hash(data: bytes).map { String(format: "%02X", $0) }.joined() }
        var deviceID: String { bytes.withUnsafeBytes { UUID(uuid: $0.load(as: uuid_t.self)) }.uuidString }

        static func make() -> AnisetteIdentity
        {
            let new = AnisetteIdentity(bytes: Data((0..<16).map { _ in UInt8.random(in: .min ... .max) }))
            return new
        }

        init(bytes: Data)
        {
            self.bytes = bytes
        }
    }
    func fetchAnisetteData(from serverURL: URL, resynchronizing sim: String? = nil) async throws -> ALTAnisetteData
    {
        // 1. Fetch client_info from the server
        let clientInfoURL = serverURL.appending(components: "v3", "client_info")

        struct Response: Decodable
        {
            var clientInfo: String
            var userAgent: String
        }

        let decoder = Foundation.JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        let response: Response = try await self.send(URLRequest(url: clientInfoURL), decoder: decoder, anisetteServerURL: serverURL)
        guard [response.clientInfo, response.userAgent].allSatisfy({
            !$0.isEmpty && $0.utf8.count <= 2048 && $0.rangeOfCharacter(from: .controlCharacters) == nil
        }) else { throw SpinServiceError.anisette }

        // 2. Provision against this server unless we have a cached anisette identifier + adi.pb with the same client info.
        // A cached adi.pb from a different anisette implementation is no longer accepted, so discard it when the client info changes.
        let identity: AnisetteIdentity
        let adiPB: Data
        if let bytes = Keychain.shared.spinADI,
           let saved = try? PropertyListDecoder().decode(Provision.self, from: bytes),
           saved.identity.count == 16, saved.origin == serverURL.absoluteString, saved.info == response.clientInfo
        {
            identity = AnisetteIdentity(bytes: saved.identity)
            adiPB = saved.blob
        }
        else
        {
            // A resynchronization only makes sense for the adi.pb Apple just rejected, so never provision a new one here.
            guard sim == nil else { throw SpinServiceError.anisette }


            identity = AnisetteIdentity.make()
            adiPB = try await self.provision(against: serverURL, clientInfo: response.clientInfo, userAgent: response.userAgent, identity: identity)

            let saved = Provision(origin: serverURL.absoluteString, info: response.clientInfo, identity: identity.bytes, blob: adiPB)
            let encoded = try PropertyListEncoder().encode(saved)
            Keychain.shared.spinADI = encoded
            guard Keychain.shared.spinADI == encoded else { throw SpinServiceError.anisette }
        }

        // 3. Fetch anisette headers


        let (machineID, oneTimePassword, routingInfo) = try await self.fetchHeaders(from: serverURL, identity: identity, adiPB: adiPB, sim: sim)

        // 4. Construct & return ALTAnisetteData
        return ALTAnisetteData(
            machineID: machineID,
            oneTimePassword: oneTimePassword,
            localUserID: identity.localUserID,
            routingInfo: routingInfo,
            deviceUniqueIdentifier: identity.deviceID,
            deviceSerialNumber: "C02LKHBBFD57",
            deviceDescription: response.clientInfo.replacingOccurrences(of: "com[.]apple[.]dt[.]Xcode/[0-9.]+", with: "com.apple.akd/1.0", options: [.regularExpression, .caseInsensitive]),
            date: .now,
            locale: .current,
            timeZone: .current
        )
    }

    func fetchHeaders(from serverURL: URL, identity: AnisetteIdentity, adiPB: Data, sim: String? = nil) async throws -> (machineID: String, oneTimePassword: String, routingInfo: UInt64)
    {
        let headersURL = serverURL.appending(components: "v3", "get_headers")

        var request = URLRequest(url: headersURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        struct Body: Encodable
        {
            var identifier: String
            var adi_pb: String
            // Only sent when resynchronizing, so the server knows which identity to synchronize.
            var sim: String?
            var device_id: String?
            var md_lu: String?
        }

        let body = Body(identifier: identity.identifier,
                        adi_pb: String(decoding: adiPB, as: UTF8.self),
                        sim: sim,
                        device_id: sim == nil ? nil : identity.deviceID,
                        md_lu: sim == nil ? nil : identity.localUserID)
        request.httpBody = try JSONEncoder().encode(body)

        struct Response: Decodable
        {
            var result: String?
            var message: String?
            var machineID: String?
            var oneTimePassword: String?
            var routingInfo: String?

            private enum CodingKeys: String, CodingKey
            {
                case result
                case message
                case machineID = "X-Apple-I-MD-M"
                case oneTimePassword = "X-Apple-I-MD"
                case routingInfo = "X-Apple-I-MD-RINFO"
            }
        }

        let response: Response = try await self.send(request, decoder: Foundation.JSONDecoder(), anisetteServerURL: serverURL)

        guard response.result != "GetHeadersError" else
        {
            throw response.message?.contains("-45063") == true ? SpinServiceError.adi : SpinServiceError.anisette
        }

        guard let machineID = response.machineID,
              let oneTimePassword = response.oneTimePassword,
              let routingInfoString = response.routingInfo,
              let routingInfo = UInt64(routingInfoString)
        else
        {
            throw SpinServiceError.anisette
        }

        return (machineID, oneTimePassword, routingInfo)
    }

    // Based on SideStore's FetchAnisetteDataOperation: https://github.com/SideStore/SideStore/blob/develop/AltStore/Operations/FetchAnisetteDataOperation.swift
    func provision(against serverURL: URL, clientInfo: String, userAgent: String, identity: AnisetteIdentity) async throws -> Data
    {
        let jsonEncoder = JSONEncoder()
        let plistEncoder = PropertyListEncoder()
        plistEncoder.outputFormat = .xml

        // 1. Build Apple GSA lookup request
        let lookupRequest = self.makeAnisetteRequest(for: .appleGSALookup, clientInfo: clientInfo, userAgent: userAgent, identity: identity)

        // 2. Look up Apple's start/end provisioning URLs
        struct Response: Decodable
        {
            var urls: URLs

            struct URLs: Decodable
            {
                var midStartProvisioning: String
                var midFinishProvisioning: String
            }
        }

        let lookupResponse: Response = try await self.send(lookupRequest, decoder: PropertyListDecoder(), anisetteServerURL: nil)

        guard let startProvisioningURL = URL(string: lookupResponse.urls.midStartProvisioning),
              let endProvisioningURL = URL(string: lookupResponse.urls.midFinishProvisioning)
        else {
            throw SpinServiceError.anisette
        }

        // 3. Create and open WebSocket session to anisette server
        let provisioningSessionURL = serverURL.appending(components: "v3", "provisioning_session")

        guard var components = URLComponents(url: provisioningSessionURL, resolvingAgainstBaseURL: false) else { throw SpinServiceError.anisette }
        components.scheme = "wss"
        guard let socketURL = components.url else { throw SpinServiceError.anisette }
        var socketRequest = URLRequest(url: socketURL)
        socketRequest.timeoutInterval = 30

        let socket = self.session.webSocketTask(with: socketRequest)
        socket.maximumMessageSize = 1_048_576
        socket.resume()

        defer { socket.cancel(with: .normalClosure, reason: nil) }

        // 4. Drive provisioning state machine: respond to each server prompt until ProvisioningSuccess
        let watchdog = Task {
            try await Task.sleep(nanoseconds: 60_000_000_000)
            socket.cancel(with: .goingAway, reason: nil)
        }
        defer { watchdog.cancel() }
        var remaining = 8
        while true
        {
            guard remaining > 0 else { throw SpinServiceError.anisette }
            remaining -= 1
            let message = try await socket.receiveMessage()

            guard case .string(let text) = message, let data = text.data(using: .utf8) else {
                throw SpinServiceError.anisette
            }

            struct Message: Decodable
            {
                var result: String
                var message: String?
                var cpim: String?
                var adi_pb: String?
            }

            let response: Message = try Foundation.JSONDecoder().decode(Message.self, from: data)


            switch response.result
            {
            case "GiveIdentifier":
                struct IDMessage: Encodable
                {
                    var identifier: String
                }

                let message = IDMessage(identifier: identity.identifier)
                let data = try jsonEncoder.encode(message)
                let string = String(decoding: data, as: UTF8.self)

                try await socket.send(.string(string))

            case "GiveStartProvisioningData":
                var startRequest = self.makeAnisetteRequest(for: startProvisioningURL, clientInfo: clientInfo, userAgent: userAgent, identity: identity)
                startRequest.httpMethod = "POST"

                struct Body: Encodable
                {
                    var Header: [String: String] = [:]
                    var Request: [String: String] = [:]
                }

                let body = Body()
                startRequest.httpBody = try plistEncoder.encode(body)

                struct StartMessage: Codable
                {
                    var spim: String
                }

                struct Response: Decodable
                {
                    var Response: StartMessage
                }

                let startResponse: Response = try await self.send(startRequest, decoder: PropertyListDecoder(), anisetteServerURL: nil)

                let message = StartMessage(spim: startResponse.Response.spim)
                let data = try jsonEncoder.encode(message)
                let string = String(decoding: data, as: UTF8.self)

                try await socket.send(.string(string))

            case "GiveEndProvisioningData":
                guard let cpim = response.cpim else {
                    throw SpinServiceError.anisette
                }

                var endRequest = self.makeAnisetteRequest(for: endProvisioningURL, clientInfo: clientInfo, userAgent: userAgent, identity: identity)
                endRequest.httpMethod = "POST"

                struct Body: Encodable
                {
                    var Header: [String: String] = [:]
                    var Request: Request

                    struct Request: Encodable
                    {
                        var cpim: String
                    }
                }

                let body = Body(Request: .init(cpim: cpim))
                endRequest.httpBody = try plistEncoder.encode(body)

                struct EndMessage: Codable
                {
                    var ptm: String
                    var tk: String
                }

                struct Response: Decodable
                {
                    var Response: EndMessage
                }

                let endResponse: Response = try await self.send(endRequest, decoder: PropertyListDecoder(), anisetteServerURL: nil)

                let message = EndMessage(ptm: endResponse.Response.ptm, tk: endResponse.Response.tk)
                let data = try jsonEncoder.encode(message)
                let string = String(decoding: data, as: UTF8.self)

                try await socket.send(.string(string))

            case "ProvisioningSuccess":
                guard let adiPB = response.adi_pb, let adiPBData = adiPB.data(using: .utf8) else {
                    throw SpinServiceError.anisette
                }


                return adiPBData

            default:
                // Any unrecognized result is treated as fatal — we don't know what it means, so don't assume it's safe to ignore.
                throw response.message?.contains("-45063") == true ? SpinServiceError.adi : SpinServiceError.anisette
            }
        }
    }
    func send<T: Decodable, Decoder: TopLevelDecoder>(_ request: URLRequest, decoder: Decoder, anisetteServerURL: URL?) async throws -> T where Decoder.Input == Data {
        guard let url = request.url, SpinPolicy.downloadAllowed(url),
              anisetteServerURL != nil || url.host?.lowercased().hasSuffix(".apple.com") == true else { throw SpinServiceError.anisette }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.url == url else { throw SpinServiceError.anisette }
        guard http.statusCode == 200 else { throw SpinServiceError.http(http.statusCode) }
        guard let decoded = try? decoder.decode(T.self, from: data) else { throw SpinServiceError.anisette }
        return decoded
    }
    func makeAnisetteRequest(for url: URL, clientInfo: String, userAgent: String, identity: AnisetteIdentity) -> URLRequest
    {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/x-xml-plist", forHTTPHeaderField: "Content-Type")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue(clientInfo, forHTTPHeaderField: "X-Mme-Client-Info")
        request.setValue(identity.localUserID, forHTTPHeaderField: "X-Apple-I-MD-LU")
        request.setValue(identity.deviceID, forHTTPHeaderField: "X-Mme-Device-Id")
        request.setValue(Locale.current.identifier, forHTTPHeaderField: "X-Apple-Locale")
        request.setValue(TimeZone.current.abbreviation(), forHTTPHeaderField: "X-Apple-I-TimeZone")
        request.setValue(ISO8601DateFormatter().string(from: .now), forHTTPHeaderField: "X-Apple-I-Client-Time")
        return request
    }
}

private extension URLSessionWebSocketTask
{
    func receiveMessage() async throws -> URLSessionWebSocketTask.Message
    {
        try await withCheckedThrowingContinuation { continuation in
            self.receive { result in
                continuation.resume(with: result)
            }
        }
    }
}
