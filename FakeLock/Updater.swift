import AppKit
import Combine
import Sparkle

/// Sparkle 2 자동 업데이트. 피드 주소·공개키는 Info.plist(SUFeedURL, SUPublicEDKey)에 있어요.
final class Updater: ObservableObject {
    let controller: SPUStandardUpdaterController
    @Published var automaticallyChecks: Bool {
        didSet { controller.updater.automaticallyChecksForUpdates = automaticallyChecks }
    }
    @Published private(set) var canCheck = false
    private var cancellable: AnyCancellable?
    private let delegate = UpdaterDelegate()

    init() {
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: delegate, userDriverDelegate: nil)
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
        cancellable = controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.canCheck = $0 }
    }

    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    var versionString: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

private final class UpdaterDelegate: NSObject, SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        #if DEBUG
        // DEBUG 빌드는 빌드 번호가 1이라 어떤 릴리스든 새 버전으로 보여요. 메뉴에서 직접 누를 때만 확인해요.
        if updateCheck == .updatesInBackground, !UserDefaults.standard.bool(forKey: "debugAllowBackgroundUpdateChecks") {
            throw NSError(domain: "FakeLock", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "DEBUG 빌드는 백그라운드 업데이트 확인을 하지 않아요."])
        }
        #endif
    }
}
