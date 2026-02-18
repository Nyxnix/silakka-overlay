import AppKit

struct MatrixPosition: Hashable {
    let row: Int
    let col: Int
}

struct LaunchOptions {
    let noUI: Bool
    let logLayers: Bool

    static func parse(_ args: [String]) -> LaunchOptions {
        let noUI = args.contains("--no-ui")
        let logLayers = args.contains("--log-layers") || noUI
        return LaunchOptions(noUI: noUI, logLayers: logLayers)
    }
}

final class AppState {
    var overlayController: OverlayWindowController?
    var hidListener: RawHIDLayerListener?
    var menuController: MenuController?

    private(set) var currentLayerIndex: Int = 0 {
        didSet { notifyLayer() }
    }

    private(set) var liveLayerLabels: [Int: [String]] = [:] {
        didSet { notifyKeymap() }
    }

    private(set) var pressedKeys: Set<MatrixPosition> = [] {
        didSet { notifyPressedKeys() }
    }

    func setCurrentLayerIndex(_ value: Int) {
        guard value != currentLayerIndex else { return }
        currentLayerIndex = value
    }

    func setLiveLayerLabels(_ labels: [String], for layerIndex: Int) {
        guard layerIndex >= 0 else { return }
        guard liveLayerLabels[layerIndex] != labels else { return }
        var next = liveLayerLabels
        next[layerIndex] = labels
        liveLayerLabels = next
    }

    func setKeyPressed(row: Int, col: Int, isPressed: Bool) {
        guard row >= 0 && col >= 0 else { return }
        let position = MatrixPosition(row: row, col: col)

        if isPressed {
            guard !pressedKeys.contains(position) else { return }
            var next = pressedKeys
            next.insert(position)
            pressedKeys = next
            return
        }

        guard pressedKeys.contains(position) else { return }
        var next = pressedKeys
        next.remove(position)
        pressedKeys = next
    }

    func clearPressedKeys() {
        guard !pressedKeys.isEmpty else { return }
        pressedKeys = []
    }

    private var layerObservers: [UUID: (Int) -> Void] = [:]
    private var keymapObservers: [UUID: ([Int: [String]]) -> Void] = [:]
    private var pressedKeyObservers: [UUID: (Set<MatrixPosition>) -> Void] = [:]

    func observeLayerChanges(_ handler: @escaping (Int) -> Void) -> UUID {
        let id = UUID()
        layerObservers[id] = handler
        handler(currentLayerIndex)
        return id
    }

    func observeKeymapChanges(_ handler: @escaping ([Int: [String]]) -> Void) -> UUID {
        let id = UUID()
        keymapObservers[id] = handler
        handler(liveLayerLabels)
        return id
    }

    func observePressedKeyChanges(_ handler: @escaping (Set<MatrixPosition>) -> Void) -> UUID {
        let id = UUID()
        pressedKeyObservers[id] = handler
        handler(pressedKeys)
        return id
    }

    func removeObserver(_ id: UUID) {
        layerObservers.removeValue(forKey: id)
        keymapObservers.removeValue(forKey: id)
        pressedKeyObservers.removeValue(forKey: id)
    }

    private func notifyLayer() {
        for handler in layerObservers.values {
            handler(currentLayerIndex)
        }
    }

    private func notifyKeymap() {
        for handler in keymapObservers.values {
            handler(liveLayerLabels)
        }
    }

    private func notifyPressedKeys() {
        for handler in pressedKeyObservers.values {
            handler(pressedKeys)
        }
    }
}

let app = NSApplication.shared

final class MenuController: NSObject {
    private let appState: AppState
    private var statusItem: NSStatusItem?

    init(appState: AppState) {
        self.appState = appState
    }

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Silakka54"

        let menu = NSMenu()

        let toggleClickThrough = NSMenuItem(title: "Toggle Click-Through", action: #selector(toggleClickThroughAction), keyEquivalent: "")
        toggleClickThrough.target = self

        let quit = NSMenuItem(title: "Quit", action: #selector(quitAction), keyEquivalent: "")
        quit.target = self

        menu.addItem(toggleClickThrough)
        menu.addItem(.separator())
        menu.addItem(quit)

        item.menu = menu
        self.statusItem = item
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    @objc private func toggleClickThroughAction() {
        appState.overlayController?.toggleClickThrough()
    }
}

enum Logger {
    static func log(_ s: String) {
        guard let data = (s + "\n").data(using: .utf8) else { return }
        FileHandle.standardError.write(data)
    }
}

let options = LaunchOptions.parse(CommandLine.arguments)
let appState = AppState()

if options.noUI {
    app.setActivationPolicy(.prohibited)
} else {
    app.setActivationPolicy(.accessory)
    let menu = MenuController(appState: appState)
    menu.install()
    appState.menuController = menu
}

if !options.noUI {
    let overlayController = OverlayWindowController(appState: appState)
    overlayController.show()
    appState.overlayController = overlayController
}

let hidListener = RawHIDLayerListener(appState: appState)
hidListener.start()
appState.hidListener = hidListener

if options.logLayers {
    let keymap = Silakka54FallbackKeymap()
    _ = appState.observeLayerChanges { layerIndex in
        Logger.log("Layer \(layerIndex): \(keymap.layerName(for: layerIndex))")
    }
}

app.run()
