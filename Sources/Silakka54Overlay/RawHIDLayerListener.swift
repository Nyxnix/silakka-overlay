import Foundation
import CoreFoundation
import IOKit.hid

final class RawHIDLayerListener {
    private let appState: AppState
    private let layout: Silakka54Layout
    private var manager: IOHIDManager?
    private var deviceContexts: [IOHIDDevice: DeviceContext] = [:]

    // silakka54 USB IDs
    private let vendorID: Int = 0xFEED
    private let productID: Int = 0x1212

    // QMK Raw HID defaults
    private let usagePage: Int = 0xFF60
    private let usage: Int = 0x61

    init(appState: AppState) {
        self.appState = appState
        self.layout = Silakka54Layout.loadFromQMKRepo() ?? .fallback
    }

    func start() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager

        let matching: [String: Any] = [
            kIOHIDVendorIDKey as String: vendorID,
            kIOHIDProductIDKey as String: productID,
            kIOHIDPrimaryUsagePageKey as String: usagePage,
            kIOHIDPrimaryUsageKey as String: usage,
        ]

        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, deviceMatchedCallback, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerRegisterDeviceRemovalCallback(manager, deviceRemovedCallback, Unmanaged.passUnretained(self).toOpaque())

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.commonModes.rawValue)
        let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if openResult != kIOReturnSuccess {
            fputs("Failed to open IOHIDManager: \(openResult)\n", stderr)
        }
    }

    fileprivate func handleMatchedDevice(_ device: IOHIDDevice) {
        if deviceContexts[device] != nil { return }

        let openResult = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        if openResult != kIOReturnSuccess {
            fputs("Failed to open IOHIDDevice: \(openResult)\n", stderr)
            return
        }

        // Keep a buffer alive for the callback.
        let context = DeviceContext(bufferLength: 64)
        deviceContexts[device] = context

        IOHIDDeviceRegisterInputReportCallback(
            device,
            context.buffer,
            context.bufferLength,
            inputReportCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )

        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.commonModes.rawValue)

        let transport = VIAHIDTransport(device: device)
        let fetcher = VIAKeymapFetcher(
            transport: transport,
            layout: layout,
            activeLayerProvider: { [appState] in appState.currentLayerIndex },
            onLayerLabels: { [appState] layer, labels in
                appState.setLiveLayerLabels(labels, for: layer)
            }
        )
        context.viaTransport = transport
        context.viaKeymapFetcher = fetcher
        fetcher.start()
        fetcher.refreshLayer(appState.currentLayerIndex, force: true)
    }

    fileprivate func handleRemovedDevice(_ device: IOHIDDevice) {
        if let context = deviceContexts.removeValue(forKey: device) {
            _ = context
        }
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        if deviceContexts.isEmpty {
            DispatchQueue.main.async { [appState] in
                appState.clearPressedKeys()
            }
        }
    }

    fileprivate func handleInputReport(_ report: [UInt8]) {
        for context in deviceContexts.values {
            if let transport = context.viaTransport, transport.handleInputReport(report) {
                return
            }
        }

        // QMK Raw HID is 32 bytes, but some APIs include a leading Report ID byte.
        let payload: ArraySlice<UInt8>
        if report.count >= 33, report[0] == 0x00 {
            payload = report[1...]
        } else {
            payload = report[...]
        }

        guard payload.count >= 3 else { return }
        let bytes = Array(payload.prefix(32))

        guard let event = parseOverlayEvent(bytes) else { return }
        DispatchQueue.main.async { [weak self, appState] in
            switch event {
            case let .layer(highestLayer, reason):
                if reason == 0x00 {
                    appState.clearPressedKeys()
                }
                appState.setCurrentLayerIndex(highestLayer)
                self?.refreshViaLayer(highestLayer)
            case let .key(row, col, isPressed):
                appState.setKeyPressed(row: row, col: col, isPressed: isPressed)
            }
        }
    }

    private func parseOverlayEvent(_ bytes: [UInt8]) -> OverlayEvent? {
        // Legacy format:
        // [0] = 0x4C ('L'), [1] = protocol version, [2] = highest active layer
        if bytes.count >= 4, bytes[0] == 0x4C, bytes[1] == 0x01 {
            return .layer(highestLayer: Int(bytes[2]), reason: nil)
        }

        // Compact format:
        // [0] = 0x01 (layer report), [1] = reason (0x00 boot, 0x01 layer change), [2] = active layer
        if bytes[0] == 0x01 {
            let reason = bytes[1]
            guard reason == 0x00 || reason == 0x01 else { return nil }
            return .layer(highestLayer: Int(bytes[2]), reason: reason)
        }

        // Key event format:
        // [0] = 0x02 (key event), [1] = pressed flag (0x01 down, 0x00 up), [2] = matrix row, [3] = matrix col
        if bytes.count >= 4, bytes[0] == 0x02 {
            guard bytes[1] == 0x00 || bytes[1] == 0x01 else { return nil }
            return .key(row: Int(bytes[2]), col: Int(bytes[3]), isPressed: bytes[1] == 0x01)
        }

        return nil
    }

    private func refreshViaLayer(_ layerIndex: Int) {
        for context in deviceContexts.values {
            context.viaKeymapFetcher?.refreshLayer(layerIndex)
        }
    }
}

private enum OverlayEvent {
    case layer(highestLayer: Int, reason: UInt8?)
    case key(row: Int, col: Int, isPressed: Bool)
}

private final class DeviceContext {
    let bufferLength: CFIndex
    let buffer: UnsafeMutablePointer<UInt8>
    var viaTransport: VIAHIDTransport?
    var viaKeymapFetcher: VIAKeymapFetcher?

    init(bufferLength: Int) {
        self.bufferLength = CFIndex(bufferLength)
        self.buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferLength)
        self.buffer.initialize(repeating: 0, count: bufferLength)
    }

    deinit {
        buffer.deinitialize(count: Int(bufferLength))
        buffer.deallocate()
    }
}

private func deviceMatchedCallback(context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, device: IOHIDDevice!) {
    guard let context else { return }
    let listener = Unmanaged<RawHIDLayerListener>.fromOpaque(context).takeUnretainedValue()
    listener.handleMatchedDevice(device)
}

private func deviceRemovedCallback(context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, device: IOHIDDevice!) {
    guard let context else { return }
    let listener = Unmanaged<RawHIDLayerListener>.fromOpaque(context).takeUnretainedValue()
    listener.handleRemovedDevice(device)
}

private func inputReportCallback(context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, type: IOHIDReportType, reportID: UInt32, report: UnsafeMutablePointer<UInt8>, reportLength: Int) {
    guard let context else { return }
    guard reportLength > 0 else { return }

    let listener = Unmanaged<RawHIDLayerListener>.fromOpaque(context).takeUnretainedValue()
    let bytes = Array(UnsafeBufferPointer(start: report, count: reportLength))
    listener.handleInputReport(bytes)
}
