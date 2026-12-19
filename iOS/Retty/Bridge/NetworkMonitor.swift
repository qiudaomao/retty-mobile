import Foundation
import Network

/// Watches OS network path transitions (Wi-Fi <-> 5G/Cellular, VPN/Tailscale,
/// offline <-> online) via `NWPathMonitor` and triggers a debounced callback on the
/// main queue whenever the active route changes or recovers, so Retty immediately
/// recycles stalled SSH / herdr-core / Rex WebSocket connections.
final class NetworkMonitor {
    private struct RouteSignature: Equatable {
        let interfaceNames: [String]
        let interfaceMask: Int
        let isExpensive: Bool
        let isConstrained: Bool
    }

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.retty.network-monitor", qos: .utility)
    private let onNetworkChanged: () -> Void

    private var started = false
    private var hasBaseline = false
    private var lastCommitted: RouteSignature?
    private var wasUnsatisfied = false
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
        if path.usesInterfaceType(.other) { mask |= 8 }
        let names = path.availableInterfaces.map(\.name).sorted()
        return RouteSignature(
            interfaceNames: names,
            interfaceMask: mask,
            isExpensive: path.isExpensive,
            isConstrained: path.isConstrained
        )
    }

    private func handlePath(_ path: NWPath) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.started else { return }

            if path.status != .satisfied {
                self.wasUnsatisfied = true
                self.debounceWork?.cancel()
                self.debounceWork = nil
                return
            }

            let sig = self.signature(for: path)
            if !self.hasBaseline {
                self.hasBaseline = true
                self.lastCommitted = sig
                self.wasUnsatisfied = false
                return
            }

            let changed = self.wasUnsatisfied || self.lastCommitted != sig
            guard changed else { return }

            self.debounceWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.started else { return }
                let stillChanged = self.wasUnsatisfied || self.lastCommitted != sig
                self.lastCommitted = sig
                self.wasUnsatisfied = false
                if stillChanged {
                    self.onNetworkChanged()
                }
            }
            self.debounceWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        }
    }
}
