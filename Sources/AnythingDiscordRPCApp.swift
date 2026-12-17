import AppKit
import SafariServices
import ServiceManagement
import UniformTypeIdentifiers

@main
struct AnythingDiscordRPCApp {
    @MainActor
    static func main() {
        #if RPC_TEST_HOST
        // XCTest hosts must never load profiles or start presence sessions.
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.run()
        #else
        if CommandLine.arguments.dropFirst() == ["--rpc-worker"] {
            Task.detached {
                await DiscordRPCProcess.runWorker()
                exit(EXIT_SUCCESS)
            }
            dispatchMain()
        }

        let app = NSApplication.shared
        let delegate = MenuBarDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
        #endif
    }
}

@MainActor
private final class MenuBarDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = ProfileStore()
    private let controller = PresenceController()
    private var library = ProfileLibrary()
    private var statusItem: NSStatusItem!
    private var loadError: Error?
    private var isTerminating = false
    private let menu = NSMenu()
    private var manageWindow: ManageRPCWindowController?

    private static let rpcPackage = UTType(
        exportedAs: (Bundle.main.bundleIdentifier ?? "com.example.AnythingDiscordRPC") + ".package",
        conformingTo: .json
    )

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        do {
            library = try store.load()
        } catch {
            loadError = error
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "AnythingDiscordRPC"
        statusItem.menu = menu
        menu.delegate = self
        menu.autoenablesItems = false
        controller.onStatusChange = { [weak self] in self?.refreshInterface() }

        if !library.activeProfiles.isEmpty {
            controller.use(library.activeProfiles)
        }
        refreshInterface()
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        // Finder can send this before the status item is available.
        let results = filenames.map { importPackage(from: URL(fileURLWithPath: $0)) }
        if results.contains(.failure) {
            sender.reply(toOpenOrPrint: .failure)
        } else if results.contains(.success) {
            sender.reply(toOpenOrPrint: .success)
            Task { [weak self] in self?.showManageWindow() }
        } else {
            sender.reply(toOpenOrPrint: .cancel)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showManageWindow()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard statusItem != nil else { return .terminateNow }
        guard !isTerminating else { return .terminateLater }
        isTerminating = true
        Task {
            await controller.stop()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        menu.removeAllItems()

        let status = NSMenuItem(title: displayedStatus, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())
        menu.addItem(item("Manage RPC…", #selector(showManageWindow), key: ","))

        menu.addItem(.separator())
        let login = item("Open at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(item("Discord Developer Portal", #selector(openDiscordPortal)))
        menu.addItem(.separator())
        menu.addItem(item("Quit AnythingDiscordRPC", #selector(quit), key: "q"))
    }

    private var displayedStatus: String {
        if loadError != nil { return "Couldn’t read saved profiles" }
        if library.profiles.isEmpty { return "No RPC package loaded" }
        if library.activeProfiles.isEmpty { return "Sharing is off" }
        if library.activeProfiles.count == 1, let profile = library.activeProfiles.first {
            return controller.status(for: profile.name).title
        }
        let activeProfiles = library.activeProfiles
        let publishedCount = activeProfiles.filter { controller.status(for: $0.name).isPublished }.count
        if publishedCount == activeProfiles.count { return "\(publishedCount) profiles sharing" }
        if publishedCount == 0 { return "\(activeProfiles.count) profiles enabled" }
        return "\(publishedCount) of \(activeProfiles.count) profiles sharing"
    }

    private func refreshStatusItem() {
        guard let button = statusItem?.button else { return }
        let accessibilityLabel = "AnythingDiscordRPC. \(displayedStatus)"
        let image = NSImage(systemSymbolName: "arrow.up.right", accessibilityDescription: accessibilityLabel)
        image?.isTemplate = true
        button.image = image
        button.setAccessibilityLabel(accessibilityLabel)
        button.toolTip = accessibilityLabel
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func showManageWindow() {
        let window: ManageRPCWindowController
        if let manageWindow {
            window = manageWindow
        } else {
            window = ManageRPCWindowController(actions: ManageRPCActions(
                onSelect: { [weak self] in self?.selectProfile($0) },
                onSetSharing: { [weak self] in self?.setProfileSharing($0, enabled: $1) },
                onChooseOption: { [weak self] in self?.chooseOption($0, option: $1, choice: $2) },
                onRetry: { [weak self] in self?.retrySharing($0) },
                onOpenSafariExtensionSettings: { [weak self] in self?.showSafariExtensionSettings() },
                onImport: { [weak self] in self?.choosePackage() },
                onExport: { [weak self] in self?.exportProfile($0) },
                onRemove: { [weak self] in self?.removeProfile($0) },
                onStopAll: { [weak self] in self?.stopAllSharing() }
            ))
            manageWindow = window
        }
        refreshManagementWindow()
        NSApp.activate()
        window.showWindow(nil)
        window.window?.makeKeyAndOrderFront(nil)
    }

    private func refreshInterface() {
        refreshStatusItem()
        refreshManagementWindow()
    }

    private func refreshManagementWindow() {
        guard let manageWindow else { return }
        let profiles = library.profiles.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let rows = profiles.map { profile in
            let isSharing = library.activeProfileNames.contains(profile.name)
            return ManagedRPCProfile(
                name: profile.name,
                activityType: library.activeConfiguration(for: profile).activityType,
                isSharing: isSharing,
                status: isSharing ? controller.status(for: profile.name) : .stopped,
                sourceDescription: sourceDescription(for: profile),
                usesSafariBoard: profile.urlRoute?.artwork?.useSafariBoard == true,
                options: profile.options.map { option in
                    ManagedRPCOption(
                        id: option.id,
                        title: option.title,
                        help: option.help,
                        selection: library.selection(for: option, in: profile),
                        choices: option.choices.map { ManagedRPCChoice(id: $0.id, title: $0.title) }
                    )
                }
            )
        }
        let error = loadError.map { "\($0.localizedDescription)\n\n\(store.libraryURL.path)" }
        manageWindow.update(ManageRPCState(profiles: rows, selectedName: library.selected?.name ?? rows.first?.name, loadError: error))
    }

    private func sourceDescription(for profile: PresenceConfiguration) -> String? {
        if profile.source == .automation, let source = profile.automation {
            let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.bundleIdentifier)
            let appName = appURL?.deletingPathExtension().lastPathComponent ?? source.bundleIdentifier
            if let endpoint = profile.artworkLookup?.endpoint, let host = URL(string: endpoint)?.host {
                return "Reads activity from \(appName) and looks up artwork at \(host)."
            }
            return "Reads activity from \(appName)."
        }
        if profile.source == .localState, let local = profile.localState {
            if local.reader == .codexRollout { return "Reads local Codex activity." }
            if let file = local.file { return "Reads activity updates from \(file) in the local RPC Inputs folder." }
        }
        return nil
    }

    private func setProfileSharing(_ name: String, enabled: Bool) {
        guard let profile = library.profiles.first(where: { $0.name == name }),
              library.activeProfileNames.contains(name) != enabled else { return }
        var updated = library
        updated.setSharing(enabled, profile: profile)
        updateLibrary(updated)
    }

    private func retrySharing(_ name: String) {
        guard let profile = library.activeProfiles.first(where: { $0.name == name }) else { return }
        controller.retry(profile)
    }

    private func showSafariExtensionSettings() {
        guard !SafariBoardSnapshot.extensionIdentifier.isEmpty else { return }
        SFSafariApplication.showPreferencesForExtension(withIdentifier: SafariBoardSnapshot.extensionIdentifier) {
            [weak self] error in
            guard let error else { return }
            Task { @MainActor in
                self?.showAlert("Couldn’t open Safari Extension Settings", error.localizedDescription)
            }
        }
    }

    private func stopAllSharing() {
        var updated = library
        updated.activeProfileNames.removeAll()
        updateLibrary(updated)
    }

    private func selectProfile(_ name: String) {
        guard name != library.selectedName, library.profiles.contains(where: { $0.name == name }) else { return }
        var updated = library
        updated.selectedName = name
        updateLibrary(updated)
    }

    private func chooseOption(_ name: String, option: String, choice: String) {
        guard let profile = library.profiles.first(where: { $0.name == name }) else { return }
        var updated = library
        guard updated.setOption(option, choice: choice, for: profile) else { return }
        updateLibrary(updated)
    }

    private func choosePackage() {
        let panel = NSOpenPanel()
        panel.title = "Import RPC Package"
        panel.prompt = "Import"
        panel.allowedContentTypes = [Self.rpcPackage, .json]
        panel.allowsMultipleSelection = false
        runPanel(panel) { [weak self] in
            _ = self?.importPackage(from: $0)
        }
    }

    private func importPackage(from url: URL) -> NSApplication.DelegateReply {
        do {
            return addProfile(try PresenceConfiguration.load(from: url))
        } catch {
            showAlert("Couldn’t import \(url.lastPathComponent)", error.localizedDescription)
            return .failure
        }
    }

    private func addProfile(_ profile: PresenceConfiguration) -> NSApplication.DelegateReply {
        if library.profiles.contains(where: { $0.name == profile.name }) {
            NSApp.activate()
            let alert = NSAlert()
            alert.messageText = "Replace “\(profile.name)”?"
            alert.informativeText = "The imported package replaces the saved definition. Choices that this package still supports are kept."
            alert.addButton(withTitle: "Replace")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return .cancel }
        }
        var updated = library
        updated.saveProfile(profile)
        return updateLibrary(updated) ? .success : .failure
    }

    private func exportProfile(_ name: String) {
        guard let profile = library.profiles.first(where: { $0.name == name }) else { return }
        let export = library.exportConfiguration(for: profile)
        let panel = NSSavePanel()
        panel.title = "Export RPC Package"
        panel.allowedContentTypes = [Self.rpcPackage]
        panel.nameFieldStringValue = "\(name.replacingOccurrences(of: "/", with: "-")).discordrpc"
        runPanel(panel) { [weak self] url in
            do {
                try export.encoded().write(to: url, options: .atomic)
            } catch {
                self?.showAlert("Couldn’t export the profile", error.localizedDescription)
            }
        }
    }

    private func runPanel(_ panel: NSSavePanel, onAccept: @escaping (URL) -> Void) {
        NSApp.activate()
        if let window = manageWindow?.window, window.isVisible {
            panel.beginSheetModal(for: window) { response in
                guard response == .OK, let url = panel.url else { return }
                Task { @MainActor in onAccept(url) }
            }
        } else if panel.runModal() == .OK, let url = panel.url {
            onAccept(url)
        }
    }

    private func removeProfile(_ name: String) {
        var updated = library
        updated.removeProfile(named: name)
        updateLibrary(updated)
    }

    @discardableResult
    private func updateLibrary(_ updated: ProfileLibrary) -> Bool {
        if let loadError {
            showAlert("Couldn’t read saved profiles", loadError.localizedDescription)
            return false
        }
        do {
            try store.save(updated)
            library = updated
            controller.use(updated.activeProfiles)
            refreshInterface()
            return true
        } catch {
            let removedShares = library.activeProfileNames.subtracting(updated.activeProfileNames)
            if !removedShares.isEmpty {
                library.activeProfileNames.subtract(removedShares)
                controller.use(library.activeProfiles)
                refreshInterface()
            }
            showAlert("Couldn’t save your profiles", error.localizedDescription)
            return false
        }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled, .requiresApproval:
                try service.unregister()
            default:
                try service.register()
            }
        } catch {
            showAlert("Couldn’t change Open at Login", error.localizedDescription)
        }
    }

    @objc private func openDiscordPortal() {
        NSWorkspace.shared.open(URL(string: "https://discord.com/developers/applications")!)
    }

    private func showAlert(_ title: String, _ message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        if let window = manageWindow?.window, window.isVisible, window.attachedSheet == nil {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
