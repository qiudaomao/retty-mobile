import Foundation
import Network

/// Watches OS network path transitions (Wi-Fi <-> 5G/Cellular, VPN/Tailscale,
/// offline <-> online) via `NWPathMonitor` and triggers a debounced callback on the
/// main queue whenever the active route changes or recovers, so Retty immediately
/// recycles stalled SSH / herdr-core / Rex WebSocket connections.
final class NetworkMonitor {
    private struct RouteSignature: Equatable {
        /// Primary active transport bitmask (wifi=1, cellular=2, wired=4).
        /// Ignores auxiliary interface churn (AWDL/AirDrop/utun list changes), `isExpensive`,
        /// and `isConstrained` probes so Wi-Fi mesh AP roaming doesn't spam reconnects.
        let primaryTransportMask: Int
        /// Whether a VPN / Tailscale tunnel (`.other`) is actively routing traffic.
        let usesOtherTunnel: Bool
    }

    private static let settleDebounceSeconds: TimeInterval = 1.5
    private static let roamingOfflineGraceSeconds: TimeInterval = 3.0
    private static let notifyCooldownSeconds: TimeInterval = 8.0

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.retty.network-monitor", qos: .utility)
    private let onNetworkChanged: () -> Void

    private var started = false
    private var hasBaseline = false
    private var lastCommitted: RouteSignature?
    private var unsatisfiedSince: Date?
    private var lastNotifiedAt: Date?
    private var debounceWork: DispatchWorkItem?

    init(onNetworkChanged: @escaping () -> Void) {
        self.onNetworkChanged = onNetworkChanged
    }

    func start() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            self?.handlePath(path)
        }
        monitor.start(queue: queue)
    }

    func stop() {
        debounceWork?.cancel()
        debounceWork = nil
        guard started else { return }
        started = false
        monitor.cancel()
    }

    private func signature(for path: NWPath) -> RouteSignature {
        var mask = 0
        if path.usesInterfaceType(.wifi) { mask |= 1 }
        if path.usesInterfaceType(.cellular) { mask |= 2 }
        if path.usesInterfaceType(.wiredEthernet) { mask |= 4 }
        return RouteSignature(
            primaryTransportMask: mask,
            usesOtherTunnel: path.usesInterfaceType(.other)
        )
    }

    private func handlePath(_ path: NWPath) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.started else { return }

            if path.status != .satisfied {
                if self.unsatisfiedSince == nil {
                    self.unsatisfiedSince = Date()
                }
                self.debounceWork?.cancel()
                self.debounceWork = nil
                return
            }

            let sig = self.signature(for: path)
            if !self.hasBaseline {
                self.hasBaseline = true
                self.lastCommitted = sig
                self.unsatisfiedSince = nil
                return
            }

            let offlineDuration = self.unsatisfiedSince.map { Date().timeIntervalSince($0) } ?? 0
            let hadRealDrop = offlineDuration >= Self.roamingOfflineGraceSeconds
            let routeChanged = self.lastCommitted != sig

            // Ignore brief (< 3s) Wi-Fi AP roaming blips that recover on the exact same route.
            if !routeChanged && !hadRealDrop {
                self.unsatisfiedSince = nil
                self.debounceWork?.cancel()
                self.debounceWork = nil
                return
            }

            self.debounceWork?.cancel()
            let now = Date()
            let cooldownRemaining: TimeInterval = {
                guard let last = self.lastNotifiedAt else { return 0 }
                return max(0, Self.notifyCooldownSeconds - now.timeIntervalSince(last))
            }()
            let delay = max(Self.settleDebounceSeconds, cooldownRemaining)
            let pendingDrop = hadRealDrop

            let work = DispatchWorkItem { [weak self] in
                guard let self, self.started else { return }
                let stillChanged = pendingDrop || self.lastCommitted != sig
                self.lastCommitted = sig
                self.unsatisfiedSince = nil
                self.debounceWork = nil
                if stillChanged {
                    self.lastNotifiedAt = Date()
                    self.onNetworkChanged()
                }
            }
            self.debounceWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }
}
