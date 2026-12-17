import AppKit
import SwiftUI

struct ManageRPCActions {
    var onSelect: (String) -> Void
    var onSetSharing: (String, Bool) -> Void
    var onChooseOption: (String, String, String) -> Void
    var onRetry: (String) -> Void
    var onOpenSafariExtensionSettings: () -> Void
    var onImport: () -> Void
    var onExport: (String) -> Void
    var onRemove: (String) -> Void
    var onStopAll: () -> Void
}

struct ManageRPCState {
    var profiles: [ManagedRPCProfile]
    var selectedName: String?
    var loadError: String?
}

struct ManagedRPCProfile: Identifiable {
    var name: String
    var activityType: PresenceActivityType
    var isSharing: Bool
    var status: PresenceController.Status
    var sourceDescription: String?
    var usesSafariBoard: Bool
    var options: [ManagedRPCOption]

    var id: String { name }

    var statusTint: Color {
        switch status {
        case .published, .publishedWithoutArtwork: .green
        case .stopped: .secondary
        case .waitingForSource, .automationPermissionRequired: .orange
        case .gettingSource, .connecting: .accentColor
        case .issue: .red
        }
    }
}

struct ManagedRPCOption: Identifiable {
    var id: String
    var title: String
    var help: String?
    var selection: String
    var choices: [ManagedRPCChoice]
}

struct ManagedRPCChoice: Identifiable {
    var id: String
    var title: String
}

@MainActor
final class ManageRPCWindowController: NSWindowController {
    private let model: ManageRPCViewModel

    init(actions: ManageRPCActions) {
        let model = ManageRPCViewModel(actions: actions)
        self.model = model

        let rootView = ManageRPCView(model: model)
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "RPC Packages"
        window.toolbarStyle = .unifiedCompact
        window.identifier = NSUserInterfaceItemIdentifier("ManageRPCWindow")
        window.setContentSize(NSSize(width: 730, height: 465))
        window.minSize = NSSize(width: 655, height: 400)
        window.styleMask.insert(.resizable)
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("ManageRPCWindow")

        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ManageRPCWindowController does not support storyboards.")
    }

    func update(_ state: ManageRPCState) {
        model.update(state)
        window?.title = model.selectedProfile?.name ?? "RPC Packages"
    }
}

@MainActor
private final class ManageRPCViewModel: ObservableObject {
    @Published private(set) var state = ManageRPCState(profiles: [], selectedName: nil, loadError: nil)
    let actions: ManageRPCActions

    init(actions: ManageRPCActions) {
        self.actions = actions
    }

    var selectedProfile: ManagedRPCProfile? {
        state.profiles.first { $0.name == state.selectedName }
    }

    func update(_ state: ManageRPCState) {
        self.state = state
    }

    func select(_ name: String?) {
        guard let name, name != state.selectedName else { return }
        actions.onSelect(name)
    }
}

@MainActor
private struct ManageRPCView: View {
    @ObservedObject var model: ManageRPCViewModel
    @State private var removalName: String?

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 185, ideal: 195, max: 225)
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: model.actions.onImport) {
                    Label("Import", systemImage: "plus")
                }
                .keyboardShortcut("o", modifiers: .command)
                .help("Import an RPC Package")

                Menu {
                    if let profile = model.selectedProfile {
                        Button("Export RPC Package…", systemImage: "square.and.arrow.up") {
                            model.actions.onExport(profile.name)
                        }
                        Divider()
                        Button("Remove RPC Package…", systemImage: "trash", role: .destructive) {
                            removalName = profile.name
                        }
                    } else {
                        Button("Export RPC Package…", systemImage: "square.and.arrow.up") {}
                            .disabled(true)
                        Button("Remove RPC Package…", systemImage: "trash", role: .destructive) {}
                            .disabled(true)
                    }
                } label: {
                    Label("Package Actions", systemImage: "ellipsis")
                }
                .help("Actions for the selected RPC package")
            }
        }
        .confirmationDialog(
            "Remove \(removalName ?? "RPC Package")?",
            isPresented: Binding(get: { removalName != nil }, set: { if !$0 { removalName = nil } }),
            titleVisibility: .visible,
            presenting: removalName
        ) { name in
            Button("Remove RPC Package", role: .destructive) {
                model.actions.onRemove(name)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes the saved package from AnythingDiscordRPC.")
        }
        .frame(minWidth: 655, minHeight: 400)
    }

    private var sidebar: some View {
        Group {
            if model.state.profiles.isEmpty {
                ContentUnavailableView("No RPC Packages", systemImage: "square.stack.3d.up")
                    .padding(8)
            } else {
                VStack(spacing: 0) {
                    List(selection: selectedName) {
                        ForEach(model.state.profiles) { profile in
                            ProfileRow(profile: profile)
                                .tag(profile.name)
                                .accessibilityLabel(profile.name)
                                .accessibilityValue(profile.status.title)
                                .help(profile.status.title)
                        }
                    }
                    .listStyle(.sidebar)

                    Divider()
                    HStack {
                        Button(action: model.actions.onStopAll) {
                            Label("Stop All Sharing", systemImage: "stop.circle")
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Stop sharing every RPC package")
                        .disabled(!model.state.profiles.contains(where: \.isSharing))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
            }
        }
        .toolbar(removing: .sidebarToggle)
    }

    private var selectedName: Binding<String?> {
        Binding(
            get: { model.state.selectedName },
            set: { model.select($0) }
        )
    }

    @ViewBuilder
    private var detail: some View {
        if let loadError = model.state.loadError {
            ContentUnavailableView("Couldn’t Read Saved Packages",
                                   systemImage: "exclamationmark.triangle",
                                   description: Text(loadError))
        } else if let profile = model.selectedProfile {
            profileDetail(profile)
        } else if model.state.profiles.isEmpty {
            ContentUnavailableView {
                Label("Import an RPC Package", systemImage: "square.and.arrow.down")
            } description: {
                Text("A .discordrpc file can set the text, images and buttons on your card or follow an app on your Mac. You choose when to share it.")
            } actions: {
                VStack(spacing: 10) {
                    Button("Import RPC Package…", action: model.actions.onImport)
                        .buttonStyle(.borderedProminent)
                    if let guide = URL(string: "https://github.com/iamducnhat/AnythingDiscordRPC/tree/main/Examples") {
                        Link("Make your own package", destination: guide)
                            .font(.callout)
                    }
                }
            }
        } else {
            ContentUnavailableView(
                "Select an RPC Package",
                systemImage: "rectangle.leadinghalf.inset.filled",
                description: Text("Choose a package to manage its sharing and options.")
            )
        }
    }

    private func profileDetail(_ profile: ManagedRPCProfile) -> some View {
        Form {
            Section {
                Toggle(isOn: sharingBinding(for: profile)) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Share on Discord")
                        if let source = profile.sourceDescription {
                            Text(source)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .toggleStyle(.switch)
                .accessibilityLabel("Share on Discord")
                .accessibilityHint(Text(profile.sourceDescription ?? ""))

                LabeledContent("Status") {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(profile.statusTint)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(profile.status.title)
                            .foregroundStyle(.secondary)
                    }
                }

                if profile.isSharing && profile.status == .automationPermissionRequired {
                    Button("Retry Sharing", systemImage: "arrow.clockwise") {
                        model.actions.onRetry(profile.name)
                    }
                }

                if profile.usesSafariBoard {
                    LabeledContent("Live board") {
                        Button("Safari Extension Settings…", action: model.actions.onOpenSafariExtensionSettings)
                            .help("Enable RPC Board Reader and allow it on Chess.com.")
                    }
                }
            }

            if !profile.options.isEmpty {
                Section("Display") {
                    ForEach(profile.options) { option in
                        optionControl(option, profileName: profile.name)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func optionControl(_ option: ManagedRPCOption, profileName: String) -> some View {
        LabeledContent {
            optionPicker(option, profileName: profileName)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(option.title)
                if let help = option.help, !help.isEmpty {
                    Text(help)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func optionPicker(_ option: ManagedRPCOption, profileName: String) -> some View {
        if usesSegments(option) {
            Picker(option.title, selection: optionBinding(option, profileName: profileName)) {
                ForEach(option.choices) { Text($0.title).tag($0.id) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .help(option.help ?? option.title)
        } else {
            Picker(option.title, selection: optionBinding(option, profileName: profileName)) {
                ForEach(option.choices) { Text($0.title).tag($0.id) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .help(option.help ?? option.title)
        }
    }

    private func optionBinding(_ option: ManagedRPCOption, profileName: String) -> Binding<String> {
        Binding(
            get: { option.selection },
            set: { model.actions.onChooseOption(profileName, option.id, $0) }
        )
    }

    private func sharingBinding(for profile: ManagedRPCProfile) -> Binding<Bool> {
        Binding(
            get: { profile.isSharing },
            set: { model.actions.onSetSharing(profile.name, $0) }
        )
    }

    private func usesSegments(_ option: ManagedRPCOption) -> Bool {
        (2...3).contains(option.choices.count)
            && option.choices.allSatisfy { $0.title.count <= 14 }
    }
}

@MainActor
private struct ProfileRow: View {
    let profile: ManagedRPCProfile

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: activitySymbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(activityTint, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
            Text(profile.name)
                .lineLimit(1)
            Spacer(minLength: 4)
            if profile.isSharing {
                Circle()
                    .fill(profile.statusTint)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private var activitySymbol: String {
        switch profile.activityType {
        case .playing: "gamecontroller.fill"
        case .listening: "music.note"
        case .watching: "eye.fill"
        case .competing: "trophy.fill"
        }
    }

    private var activityTint: Color {
        switch profile.activityType {
        case .playing: .purple
        case .listening: .pink
        case .watching: .blue
        case .competing: .orange
        }
    }
}
