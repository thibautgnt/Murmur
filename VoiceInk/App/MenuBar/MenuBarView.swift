import SwiftData
import SwiftUI

struct MenuBarView: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var engine: VoiceInkEngine
    @EnvironmentObject var recorderUIManager: RecorderUIManager
    @EnvironmentObject var transcriptionModelManager: TranscriptionModelManager
    @EnvironmentObject var whisperModelManager: WhisperModelManager
    @EnvironmentObject var recordingShortcutManager: RecordingShortcutManager
    @EnvironmentObject var menuBarManager: MenuBarManager
    @EnvironmentObject var mainWindowNavigation: MainWindowNavigation
    @EnvironmentObject var updaterViewModel: UpdaterViewModel
    @EnvironmentObject var enhancementService: AIEnhancementService
    @EnvironmentObject var aiService: AIService
    @ObservedObject private var launchAtLoginManager = LaunchAtLoginManager.shared
    @ObservedObject private var modeManager = ModeManager.shared
    @ObservedObject var audioDeviceManager = AudioDeviceManager.shared
    @AppStorage(OnboardingSettings.completedV2Key) private var hasCompletedOnboardingV2 = false
    @Query(LastTranscriptionService.recentCompleted(limit: 5)) private var recentTranscriptions: [Transcription]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if hasCompletedOnboardingV2 {
                recentTranscripts
                footer
            } else {
                HStack {
                    Button("Complete Onboarding") { showMainWindow() }
                    Spacer()
                    quitButton
                }
            }
        }
        .padding(14)
        .frame(width: 300)
        // Scrim under the glass so contrast holds over a light desktop.
        .background(.black.opacity(0.25))
    }

    private var recentTranscripts: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent Transcripts").font(.system(size: 13, weight: .semibold))
                Spacer()
                if !recentTranscriptions.isEmpty {
                    Text("Click to copy").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 2)

            ForEach(recentTranscriptions) { transcription in
                TranscriptRow(text: transcription.preferredHistoryText, date: transcription.timestamp) {
                    ClipboardManager.copyToClipboard(transcription.preferredHistoryText)
                }
            }

            if recentTranscriptions.isEmpty {
                Text("Your recent transcriptions will appear here.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .panelSurface()
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            modeMenu
            Spacer(minLength: 0)
            let isRecording = engine.recordingState == .recording
            PanelButton(
                symbol: isRecording ? "stop.fill" : "mic.fill",
                help: isRecording ? "Stop Dictation" : "Start Dictation",
                tint: isRecording ? .red.opacity(0.7) : nil
            ) {
                dismiss()
                recorderUIManager.handleToggleRecorderPanelNotification()
            }
            PanelButton(symbol: "clock.arrow.circlepath", help: "Quick History") {
                dismiss()
                menuBarManager.openQuickHistory()
            }
            settingsMenu
            quitButton
        }
    }

    private var quitButton: some View {
        PanelButton(symbol: "power", help: "Quit Murmur") { NSApplication.shared.terminate(nil) }
    }

    private var modeMenu: some View {
        Menu {
            ForEach(modeManager.enabledConfigurations) { config in
                Toggle(
                    config.name,
                    isOn: Binding(
                        get: { modeManager.currentEffectiveConfiguration?.id == config.id },
                        set: { _ in modeManager.setActiveConfiguration(config) }
                    )
                )
            }

            Divider()

            Button("Manage Modes") { showMainWindowAndNavigate(to: "Modes") }
            Button("Manage Models") { showMainWindowAndNavigate(to: "AI Models") }
        } label: {
            Text(modeManager.currentEffectiveConfiguration?.name ?? String(localized: "None"))
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 110, alignment: .leading)
        .help("Mode")
    }

    private var settingsMenu: some View {
        Menu {
            Button("Open Murmur") { showMainWindow() }
            Button("Settings") { showMainWindowAndNavigate(to: "Settings") }

            Divider()

            Menu("Audio Input") {
                ForEach(audioDeviceManager.availableDevices, id: \.id) { device in
                    Toggle(
                        device.name,
                        isOn: Binding(
                            get: { audioDeviceManager.getCurrentDevice() == device.id },
                            set: { _ in audioDeviceManager.selectDeviceAndSwitchToCustomMode(id: device.id) }
                        )
                    )
                }

                if audioDeviceManager.availableDevices.isEmpty {
                    Text("No devices available")
                }
            }

            Button("Retry Last Transcription") {
                LastTranscriptionService.retryLastTranscription(
                    from: engine.modelContext,
                    transcriptionModelManager: transcriptionModelManager,
                    serviceRegistry: engine.serviceRegistry,
                    enhancementService: enhancementService
                )
            }

            Divider()

            Toggle("Hide Dock Icon", isOn: $menuBarManager.isMenuBarOnly)

            Toggle(
                "Launch at Login",
                isOn: Binding(
                    get: { launchAtLoginManager.isEnabled },
                    set: { launchAtLoginManager.setEnabled($0) }
                )
            )
            .disabled(launchAtLoginManager.isUpdating)

            Button("Check for Updates") { updaterViewModel.checkForUpdates() }
                .disabled(!updaterViewModel.canCheckForUpdates)
        } label: {
            PanelIcon(symbol: "slider.horizontal.3")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Settings")
        .accessibilityLabel("Settings")
    }

    private func showMainWindow() {
        dismiss()
        let existingWindow = WindowManager.shared.currentMainWindow()
        menuBarManager.activateForPresentedWindow()

        if existingWindow == nil {
            WindowManager.shared.prepareForUserRequestedMainWindow()
            openWindow(id: AppWindowID.main)
        } else {
            openWindow(id: AppWindowID.main)
            WindowManager.shared.showMainWindow()
        }
    }

    private func showMainWindowAndNavigate(to destination: String) {
        mainWindowNavigation.navigate(to: destination)
        showMainWindow()
    }
}
