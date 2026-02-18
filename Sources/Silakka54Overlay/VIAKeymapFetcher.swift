import Foundation
import IOKit.hid

final class VIAHIDTransport {
    private final class PendingRequest {
        let commandID: UInt8
        let semaphore = DispatchSemaphore(value: 0)
        var response: [UInt8]?

        init(commandID: UInt8) {
            self.commandID = commandID
        }
    }

    private let device: IOHIDDevice
    private let lock = NSLock()
    private var pending: PendingRequest?

    init(device: IOHIDDevice) {
        self.device = device
    }

    func transceive(_ payload: [UInt8], timeout: TimeInterval = 0.35) -> [UInt8]? {
        guard payload.count == 32 else { return nil }

        let request = PendingRequest(commandID: payload[0])
        lock.lock()
        pending = request
        lock.unlock()

        let result = payload.withUnsafeBufferPointer { ptr -> IOReturn in
            guard let baseAddress = ptr.baseAddress else { return kIOReturnBadArgument }
            return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(0), baseAddress, payload.count)
        }

        guard result == kIOReturnSuccess else {
            lock.lock()
            if pending === request {
                pending = nil
            }
            lock.unlock()
            return nil
        }

        let waited = request.semaphore.wait(timeout: .now() + timeout)
        if waited != .success {
            lock.lock()
            if pending === request {
                pending = nil
            }
            lock.unlock()
            return nil
        }

        return request.response
    }

    func handleInputReport(_ report: [UInt8]) -> Bool {
        let payload: ArraySlice<UInt8>
        if report.count >= 33, report[0] == 0x00 {
            payload = report[1...]
        } else {
            payload = report[...]
        }

        guard payload.count >= 32 else { return false }
        let bytes = Array(payload.prefix(32))

        lock.lock()
        defer { lock.unlock() }

        guard let pending else { return false }
        guard bytes[0] == pending.commandID || bytes[0] == 0xFF else { return false }

        pending.response = bytes
        if self.pending === pending {
            self.pending = nil
        }
        pending.semaphore.signal()
        return true
    }
}

final class VIAKeymapFetcher {
    private static let cmdGetProtocolVersion: UInt8 = 0x01
    private static let cmdDynamicKeymapGetKeycode: UInt8 = 0x04
    private static let cmdDynamicKeymapGetLayerCount: UInt8 = 0x11

    private let transport: VIAHIDTransport
    private let layout: Silakka54Layout
    private let activeLayerProvider: () -> Int
    private let queue = DispatchQueue(label: "silakka54.via.keymap-fetcher")
    private let onLayerLabels: (Int, [String]) -> Void

    private var isReady = false
    private var layerCount = 10
    private var inFlightLayers: Set<Int> = []
    private var lastFetchAt: [Int: Date] = [:]
    private var refreshTimer: DispatchSourceTimer?

    deinit {
        refreshTimer?.cancel()
    }

    init(
        transport: VIAHIDTransport,
        layout: Silakka54Layout,
        activeLayerProvider: @escaping () -> Int,
        onLayerLabels: @escaping (Int, [String]) -> Void
    ) {
        self.transport = transport
        self.layout = layout
        self.activeLayerProvider = activeLayerProvider
        self.onLayerLabels = onLayerLabels
    }

    func start() {
        queue.async { [weak self] in
            self?.bootstrap()
        }
    }

    func refreshLayer(_ layer: Int, force: Bool = false) {
        queue.async { [weak self] in
            self?.refreshLayerOnQueue(layer, force: force)
        }
    }

    private func bootstrap() {
        guard let response = send(command: Self.cmdGetProtocolVersion) else { return }
        guard response[0] != 0xFF else { return }

        if let layerCountResponse = send(command: Self.cmdDynamicKeymapGetLayerCount), layerCountResponse[0] != 0xFF {
            let count = Int(layerCountResponse[1])
            if count > 0 {
                layerCount = count
            }
        }

        isReady = true
        refreshLayerOnQueue(0, force: true)
        startPollingActiveLayer()
    }

    private func startPollingActiveLayer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 2.0, repeating: 2.0)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.refreshLayerOnQueue(self.activeLayerProvider(), force: false)
        }
        timer.resume()
        refreshTimer = timer
    }

    private func refreshLayerOnQueue(_ layer: Int, force: Bool) {
        guard isReady else { return }
        guard layer >= 0 && layer < layerCount else { return }

        if !force {
            if inFlightLayers.contains(layer) {
                return
            }

            if let lastFetch = lastFetchAt[layer], Date().timeIntervalSince(lastFetch) < 0.8 {
                return
            }
        }

        inFlightLayers.insert(layer)
        defer {
            inFlightLayers.remove(layer)
        }

        var labels = Array(repeating: "", count: layout.keys.count)

        for (index, key) in layout.keys.enumerated() {
            guard let row = key.matrixRow, let col = key.matrixCol else { continue }
            guard let response = send(command: Self.cmdDynamicKeymapGetKeycode, args: [UInt8(layer), UInt8(row), UInt8(col)]) else { continue }
            guard response[0] != 0xFF else { continue }
            guard response.count >= 6 else { continue }

            let keycode = (UInt16(response[4]) << 8) | UInt16(response[5])
            labels[index] = VIAKeycodeLegend.tapLegend(for: keycode)
        }

        lastFetchAt[layer] = Date()
        DispatchQueue.main.async { [onLayerLabels] in
            onLayerLabels(layer, labels)
        }
    }

    private func send(command: UInt8, args: [UInt8] = []) -> [UInt8]? {
        var payload = Array(repeating: UInt8(0), count: 32)
        payload[0] = command
        for (index, arg) in args.enumerated() where (index + 1) < payload.count {
            payload[index + 1] = arg
        }
        return transport.transceive(payload)
    }
}
