import AppKit

/// Watches for things happening on the Mac and hands the pet a batch of them
/// to react to. Events that land close together are debounced into one batch,
/// and after reacting the monitor stays quiet for a cooldown so the pet
/// doesn't spam comments.
@MainActor
final class EventMonitor {
    /// How long to gather events before reacting to the batch.
    private let debounce: Duration = .seconds(1)
    /// How long to stay quiet after reacting.
    private let cooldown: Duration = .seconds(25)

    private let onBatch: ([String]) async -> Void
    private var pending: [String] = []
    private var debounceTask: Task<Void, Never>?
    private var inCooldown = false
    private var observers: [NSObjectProtocol] = []

    init(onBatch: @escaping ([String]) async -> Void) {
        self.onBatch = onBatch
        registerWorkspaceObservers()
    }

    private func registerWorkspaceObservers() {
        observe(NSWorkspace.didActivateApplicationNotification) { name in
            "The user switched to \(name)."
        }
        observe(NSWorkspace.didLaunchApplicationNotification) { name in
            "\(name) just launched."
        }
        observe(NSWorkspace.didTerminateApplicationNotification) { name in
            "\(name) just quit."
        }
    }

    /// Observe a workspace notification carrying a running application and turn
    /// it into a human-readable line via `describe`.
    private func observe(
        _ notificationName: Notification.Name,
        describe: @escaping @Sendable (String) -> String
    ) {
        let observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: notificationName,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let appName = app?.localizedName else { return }
            let line = describe(appName)
            // Hop back onto the main actor; the queue is .main so this is immediate.
            MainActor.assumeIsolated {
                self?.add(line)
            }
        }
        observers.append(observer)
    }

    /// Feed in an event from an outside source (e.g. Spotify playback). It rides
    /// the same debounce and cooldown as the workspace events, so the pet won't
    /// comment on a track change right after reacting to something else.
    func add(_ description: String) {
        guard !inCooldown else {
            Log.write("in cooldown, dropping: \(description)", category: "Events")
            return
        }
        Log.write("recorded: \(description)", category: "Events")
        pending.append(description)

        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: self?.debounce ?? .seconds(1))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    private func flush() {
        let batch = pending
        pending = []
        guard !batch.isEmpty else { return }

        Log.write("flushing batch of \(batch.count): \(batch.joined(separator: " | "))", category: "Events")
        inCooldown = true
        Task { [weak self] in
            guard let self else { return }
            await self.onBatch(batch)
            try? await Task.sleep(for: self.cooldown)
            self.inCooldown = false
            Log.write("cooldown ended", category: "Events")
        }
    }
}
