import AppKit
import Sparkle

@MainActor
final class Updates: NSObject, SPUStandardUserDriverDelegate {
    /// Called with true while Sparkle has a window on screen.
    var presenting: (Bool) -> Void = { _ in }
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)

    func start() { controller.startUpdater() }

    @objc func check(_ sender: Any?) {
        guard controller.updater.canCheckForUpdates else { return }
        presenting(true)
        controller.checkForUpdates(sender)
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                               state: SPUUserUpdateState) {
        MainActor.assumeIsolated { presenting(true) }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { presenting(false) }
    }
}
