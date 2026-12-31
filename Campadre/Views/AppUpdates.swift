import Combine
import Sparkle

/// Installs new versions from Campadre's releases on GitHub. Sparkle does the work; this keeps it to one switch.
@MainActor @Observable
final class AppUpdates {
    /// False when Campadre was opened from its download instead of being moved out of it, where macOS doesn't let it be replaced.
    let canInstall: Bool
    private(set) var canCheck = false
    private(set) var lastCheck: Date?
    /// Whether new versions are found and installed without asking.
    var isAutomatic: Bool {
        didSet {
            guard isAutomatic != oldValue else { return }
            updater.automaticallyChecksForUpdates = isAutomatic
            // Sparkle ignores this while checking is off.
            if isAutomatic { updater.automaticallyDownloadsUpdates = true }
        }
    }

    @ObservationIgnored private let controller: SPUStandardUpdaterController
    @ObservationIgnored private var watching: Set<AnyCancellable> = []
    private var updater: SPUUpdater { controller.updater }

    init() {
        let disk = try? Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey])
        canInstall = disk?.volumeIsReadOnly != true
        controller = SPUStandardUpdaterController(startingUpdater: canInstall, updaterDelegate: nil, userDriverDelegate: nil)
        isAutomatic = controller.updater.automaticallyDownloadsUpdates
        // The window that offers a new version has its own checkbox for this. Unchecking it turns the switch off.
        updater.publisher(for: \.automaticallyDownloadsUpdates)
            .sink { [weak self] isOn in MainActor.assumeIsolated { self?.isAutomatic = isOn } }
            .store(in: &watching)
        updater.publisher(for: \.canCheckForUpdates)
            .sink { [weak self] canCheck in MainActor.assumeIsolated { self?.canCheck = canCheck } }
            .store(in: &watching)
        updater.publisher(for: \.sessionInProgress)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.lastCheck = self?.updater.lastUpdateCheckDate } }
            .store(in: &watching)
    }

    /// Looks for a new version now, and shows what it finds.
    func check() { controller.checkForUpdates(nil) }
}
