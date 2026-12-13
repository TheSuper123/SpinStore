import NetworkExtension

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let queue = DispatchQueue(label: "com.marcel.spinstore.tunnel")
    private var watchdog: DispatchSourceTimer?
    private var token: Data?
    private var lifetime: SpinLifetime?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let session = options?["session"] as? NSString, UUID(uuidString: session as String) != nil else {
            completionHandler(URLError(.userAuthenticationRequired))
            return
        }
        let key = Data((session as String).utf8)
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "10.7.0.1")
        let ipv4 = NEIPv4Settings(addresses: ["10.7.0.0"], subnetMasks: ["255.255.255.255"])
        ipv4.includedRoutes = [NEIPv4Route(destinationAddress: "10.7.0.1", subnetMask: "255.255.255.255")]
        settings.ipv4Settings = ipv4
        queue.async {
            self.token = key
            self.lifetime = SpinLifetime(start: self.now, heartbeat: self.now)
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in
                guard let self, self.lifetime?.expired(at: self.now) == true else { return }
                self.close()
                self.cancelTunnelWithError(URLError(.timedOut))
            }
            self.watchdog = timer
            timer.resume()
            self.setTunnelNetworkSettings(settings) { error in
                self.queue.async {
                    guard self.token == key else { return completionHandler(URLError(.cancelled)) }
                    if let error { self.close(); completionHandler(error); return }
                    self.pump(key)
                    completionHandler(nil)
                }
            }
        }
    }

    private func pump(_ key: Data) {
        packetFlow.readPackets { packets, families in
            self.queue.async {
                guard self.token == key else { return }
                let output = zip(packets, families).compactMap { packet, family in
                    family.int32Value == AF_INET ? SpinLoopback.reflect(packet) : nil
                }
                if !output.isEmpty && !self.packetFlow.writePackets(output, withProtocols: Array(repeating: NSNumber(value: AF_INET), count: output.count)) {
                    self.close()
                    self.cancelTunnelWithError(URLError(.networkConnectionLost))
                    return
                }
                self.pump(key)
            }
        }
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        queue.async {
            if let token = self.token, messageData == Data("stop:".utf8) + token {
                self.close()
                completionHandler?(nil)
                self.cancelTunnelWithError(nil)
                return
            }
            guard messageData == self.token, self.lifetime?.expired(at: self.now) == false else {
                completionHandler?(nil)
                return
            }
            self.lifetime?.heartbeat = self.now
            completionHandler?(messageData)
        }
    }

    private func close() {
        watchdog?.cancel()
        watchdog = nil
        token = nil
        lifetime = nil
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        queue.async { self.close(); completionHandler() }
    }
}
