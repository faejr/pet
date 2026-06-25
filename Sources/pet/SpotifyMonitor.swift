import Foundation

/// Listens to Spotify's playback. Spotify broadcasts a distributed notification
/// on every track change, play and pause, with the track's metadata attached.
/// We hold onto the latest track so the pet always knows what's playing, and
/// turn each change into an event for the pet to react to.
@MainActor
final class SpotifyMonitor {
    struct NowPlaying {
        var name: String
        var artist: String
        var album: String?
        var isPlaying: Bool
    }

    /// What's playing as far as we last heard. Nil until Spotify first tells us
    /// something — i.e. it isn't running, or hasn't changed state since launch.
    private(set) var nowPlaying: NowPlaying?

    private let onEvent: (String) -> Void

    /// Spotify posts this on every play, pause and track change. The track's
    /// metadata rides along in the notification's `userInfo`.
    private static let playbackChanged =
        Notification.Name("com.spotify.client.PlaybackStateChanged")

    init(onEvent: @escaping (String) -> Void) {
        self.onEvent = onEvent
        DistributedNotificationCenter.default().addObserver(
            forName: Self.playbackChanged,
            object: nil,
            queue: .main
        ) { [weak self] note in
            // Pull the plain values out here, where we're off the main actor,
            // then hop on with only Sendable strings in hand.
            let info = note.userInfo
            let state = info?["Player State"] as? String
            let name = info?["Name"] as? String
            let artist = info?["Artist"] as? String
            let album = info?["Album"] as? String
            // The queue is .main, so we're already on the main actor.
            MainActor.assumeIsolated {
                self?.handle(state: state, name: name, artist: artist, album: album)
            }
        }
        Log.write("listening for playback changes", category: "Spotify")
    }

    /// A line about what's playing, for the pet's context. Nil if we know of
    /// nothing playing.
    func describe() -> String? {
        guard let track = nowPlaying else { return nil }
        let label = "\"\(track.name)\" by \(track.artist)"
        return track.isPlaying
            ? "On Spotify, the user is listening to \(label)."
            : "The user has Spotify paused on \(label)."
    }

    private func handle(state: String?, name: String?, artist: String?, album: String?) {
        Log.write("notification: state=\(state ?? "nil"), name=\(name ?? "nil"), artist=\(artist ?? "nil")", category: "Spotify")

        let isPlaying = state == "Playing"
        let previous = nowPlaying

        // Without at least a track name, there's nothing playing — Spotify quit
        // or stopped. Note that if anything was playing before.
        guard let name, let artist else {
            if previous != nil {
                nowPlaying = nil
                emit("The user stopped the music on Spotify.")
            } else {
                Log.write("no track info and nothing was playing; ignoring", category: "Spotify")
            }
            return
        }

        nowPlaying = NowPlaying(
            name: name,
            artist: artist,
            album: album,
            isPlaying: isPlaying
        )

        if let event = changeEvent(from: previous, name: name, artist: artist, isPlaying: isPlaying) {
            emit(event)
        } else {
            Log.write("no meaningful change; not notifying the pet", category: "Spotify")
        }
    }

    /// Hand an event to the pet, logging it on the way out.
    private func emit(_ event: String) {
        Log.write("event: \(event)", category: "Spotify")
        onEvent(event)
    }

    /// Work out what kind of change just happened, as a line for the pet. Nil
    /// when nothing worth mentioning moved.
    private func changeEvent(
        from previous: NowPlaying?,
        name: String,
        artist: String,
        isPlaying: Bool
    ) -> String? {
        let label = "\"\(name)\" by \(artist)"
        let switchedTrack = previous?.name != name || previous?.artist != artist

        if switchedTrack {
            return isPlaying
                ? "The user started playing \(label) on Spotify."
                : "The user lined up \(label) on Spotify, paused."
        }

        // Same track — only play/pause moved.
        if isPlaying, previous?.isPlaying == false {
            return "The user resumed the music: \(label)."
        }
        if !isPlaying, previous?.isPlaying == true {
            return "The user paused the music (\(label))."
        }
        return nil
    }
}
