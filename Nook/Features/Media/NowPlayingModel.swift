import AppKit
import SwiftUI

struct Track: Equatable {
    var title: String
    var artist: String
    var isPlaying: Bool
    var app: PlayerApp
    var artworkURL: URL?
}

enum PlayerApp: String {
    case spotify = "Spotify"
    case music = "Music"
    var bundleID: String { self == .spotify ? "com.spotify.client" : "com.apple.Music" }
    var displayName: String { self == .spotify ? "Spotify" : "Müzik" }
}

/// Spotify ve Apple Müzik'i AppleScript ile izler. Uygulama kapalıysa asla açmaz.
final class NowPlayingModel: ObservableObject {
    static let shared = NowPlayingModel()
    @Published private(set) var track: Track?
    private var timer: Timer?

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
    }

    private func isRunning(_ app: PlayerApp) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == app.bundleID }
    }

    private var refreshing = false

    func refresh() {
        guard !refreshing else { return }
        let apps = [PlayerApp.spotify, .music].filter(isRunning)
        guard !apps.isEmpty else {
            if track != nil { track = nil }
            return
        }
        refreshing = true
        var found: [Track] = []
        let group = DispatchGroup()
        for app in apps {
            group.enter()
            Shell.appleScriptAsync(script(for: app)) { r in
                if let t = Self.parse(r, app: app) { found.append(t) }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            self.refreshing = false
            let next = found.first(where: \.isPlaying) ?? found.first
            if next != self.track { self.track = next }
        }
    }

    private func script(for app: PlayerApp) -> String {
        let art = app == .spotify ? " & \"||\" & (artwork url of current track)" : ""
        return """
        tell application "\(app.rawValue)"
            if player state is stopped then return ""
            return (name of current track) & "||" & (artist of current track) & "||" & (player state as string)\(art)
        end tell
        """
    }

    private static func parse(_ r: String?, app: PlayerApp) -> Track? {
        guard let r, !r.isEmpty else { return nil }
        let parts = r.components(separatedBy: "||")
        guard parts.count >= 3 else { return nil }
        return Track(title: parts[0], artist: parts[1], isPlaying: parts[2] == "playing", app: app,
                     artworkURL: parts.count > 3 ? URL(string: parts[3]) : nil)
    }

    private func send(_ command: String) {
        guard let app = track?.app else { return }
        Shell.appleScriptAsync("tell application \"\(app.rawValue)\" to \(command)") { _ in
            self.refresh()
        }
    }

    func playPause() { send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }
}

struct ArtworkView: View {
    let track: Track
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let url = track.artworkURL {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { placeholder }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "music.note").font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(.white)
        }
    }
}
