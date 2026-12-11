import SwiftUI
import Combine

@MainActor
struct BIOAutoConnectionLifecycle: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var scanner: RingScanner
    @ObservedObject var ring: VeepooRingClient
    @ObservedObject var encryptedBand: EncryptedBandStore
    @State private var isVisible = false

    private var syncBusy: AnyPublisher<Bool, Never> {
        ring.$isBusy.combineLatest(encryptedBand.$isBusy)
            .map { $0.0 || $0.1 }.removeDuplicates().eraseToAnyPublisher()
    }

    func body(content: Content) -> some View {
        content
            .onAppear { isVisible = true; update() }
            .onChange(of: scenePhase) { _, _ in update() }
            .onReceive(syncBusy) { update(busy: $0) }
            .onDisappear { isVisible = false; scanner.setAutomaticConnectionActive(false) }
    }

    private func update(busy: Bool? = nil) {
        // Temporary inactive states (permission prompts, Control Center) must not
        // tear down a connection that is already in progress.
        scanner.setAutomaticConnectionActive(isVisible && scenePhase != .background && !(busy ?? (ring.isBusy || encryptedBand.isBusy)))
    }
}
