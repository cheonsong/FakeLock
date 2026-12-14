import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 메뉴 → 설정…(⌘,)으로 여는 작은 설정 창.
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let recorder: ShortcutRecorderModel

    init(settings: AppSettings, shortcutCenter: LockShortcutCenter, updater: Updater) {
        recorder = ShortcutRecorderModel(settings: settings, center: shortcutCenter)
        let view = SettingsView(settings: settings, recorder: recorder, updater: updater)
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "FakeLock Settings")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    func show() {
        if window?.isVisible != true { window?.center() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        recorder.cancel()
    }

    #if DEBUG
    /// DEBUG 검증 경로: 녹화 버튼을 누른 것처럼 시작하고, 키 이벤트 대신 조합을 직접 넘겨요.
    func debugRecord(_ combo: KeyCombo) {
        recorder.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [recorder] in
            recorder.handle(keyCode: combo.keyCode, flags: combo.modifierFlags)
        }
    }
    #endif
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var recorder: ShortcutRecorderModel
    @ObservedObject var updater: Updater
    @State private var preview: CGImage?

    private static let previewWidth: CGFloat = 300

    var body: some View {
        Form {
            Section("Lock Shortcut") {
                LabeledContent("Lock Now") {
                    ShortcutRecorderView(model: recorder, settings: settings)
                }
                ShortcutRecorderMessage(model: recorder)
            }

            Section("Background") {
                Picker("Style", selection: modeBinding) {
                    ForEach(BackgroundMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                switch settings.backgroundMode {
                case .desktop:
                    EmptyView()
                case .image:
                    LabeledContent("Image") {
                        HStack {
                            Text(settings.backgroundImagePath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? String(localized: "None Selected"))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                            Button("Choose…") { chooseImage() }
                        }
                    }
                case .color:
                    ColorPicker("Color", selection: colorBinding, supportsOpacity: false)
                }

                if settings.backgroundMode != .color {
                    LabeledContent("Blur") {
                        HStack {
                            Slider(value: $settings.blurRadius, in: 0...AppSettings.maxBlurRadius)
                                .frame(width: 180)
                            (settings.blurRadius < 0.5 ? Text("Off") : Text(verbatim: "\(Int(settings.blurRadius.rounded()))"))
                                .monospacedDigit()
                                .frame(width: 32, alignment: .trailing)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                HStack {
                    Spacer()
                    previewView
                    Spacer()
                }
            }

            Section("Updates") {
                Toggle("Automatically check for updates", isOn: $updater.automaticallyChecks)
                LabeledContent("Version \(updater.versionString)") {
                    Button("Check Now…") { updater.checkForUpdates() }
                        .disabled(!updater.canCheck)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: refreshPreview)
        .onChange(of: settings.backgroundMode) { _ in refreshPreview() }
        .onChange(of: settings.backgroundImagePath) { _ in refreshPreview() }
        .onChange(of: settings.backgroundColor) { _ in refreshPreview() }
        .onChange(of: settings.blurRadius) { _ in refreshPreview() }
    }

    private var previewView: some View {
        let height = previewHeight
        return ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.2))
            if let preview {
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .overlay(settings.backgroundMode == .color ? Color.clear : Color.black.opacity(0.12))
                Text(LockView.timeFormatter.string(from: Date()))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .shadow(color: .black.opacity(0.2), radius: 4)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, height * 0.1)
            }
        }
        .frame(width: Self.previewWidth, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
        .accessibilityLabel("Lock screen background preview")
    }

    private var previewHeight: CGFloat {
        guard let frame = NSScreen.screens.first?.frame, frame.width > 0 else { return Self.previewWidth * 10 / 16 }
        return (Self.previewWidth * frame.height / frame.width).rounded()
    }

    private func refreshPreview() {
        let config = settings.backgroundConfig
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        Wallpaper.preview(config: config, width: Self.previewWidth * scale) { image in
            // 슬라이더를 빠르게 움직일 때 늦게 끝난 이전 결과로 덮지 않게 해요.
            if config == settings.backgroundConfig { preview = image }
        }
    }

    // MARK: - 바인딩

    private var modeBinding: Binding<BackgroundMode> {
        Binding(get: { settings.backgroundMode }, set: { mode in
            if mode == .image, !settings.imageFileExists {
                chooseImage() // 고르지 않으면 이전 모드를 유지해요.
            } else {
                settings.backgroundMode = mode
            }
        })
    }

    private var colorBinding: Binding<Color> {
        Binding(get: { Color(nsColor: settings.backgroundColor) },
                set: { settings.backgroundColor = NSColor($0).usingColorSpace(.sRGB) ?? AppSettings.defaultColor })
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = String(localized: "Choose an image for the lock screen background.")
        if let path = settings.backgroundImagePath {
            panel.directoryURL = URL(fileURLWithPath: path).deletingLastPathComponent()
        }
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.backgroundImagePath = url.path
        settings.backgroundMode = .image
    }
}
