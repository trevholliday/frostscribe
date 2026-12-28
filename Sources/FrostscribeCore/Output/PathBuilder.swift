import Foundation

public enum PathBuilder {
    public static func moviePath(
        title: String,
        year: String,
        baseDir: URL,
        mediaServer: MediaServer
    ) -> URL {
        let folder = "\(title) (\(year))"
        let filename = "\(title) (\(year)).mkv"
        return baseDir.appending(path: folder).appending(path: filename)
    }

    /// Used when multiple titles from the same disc are ripped as separate files.
    /// e.g. version 1 → "Title (Year) - t01.mkv"
    public static func moviePathVersioned(
        title: String,
        year: String,
        version: Int,
        baseDir: URL,
        mediaServer: MediaServer
    ) -> URL {
        let folder = "\(title) (\(year))"
        let filename = "\(title) (\(year)) - t\(String(format: "%02d", version)).mkv"
        return baseDir.appending(path: folder).appending(path: filename)
    }

    public static func episodePath(
        show: String,
        year: String,
        season: Int,
        episode: Int,
        baseDir: URL,
        mediaServer: MediaServer
    ) -> URL {
        let episodeID = String(format: "S%02dE%02d", season, episode)

        switch mediaServer {
        case .jellyfin, .emby:
            let showFolder   = "\(show) (\(year))"
            let seasonFolder = String(format: "Season %02d", season)
            let filename     = "\(show) (\(year)) - \(episodeID).mkv"
            return baseDir.appending(path: showFolder).appending(path: seasonFolder).appending(path: filename)

        case .plex:
            let showFolder   = show
            let seasonFolder = String(format: "Season %02d", season)
            let filename     = "\(episodeID).mkv"
            return baseDir.appending(path: showFolder).appending(path: seasonFolder).appending(path: filename)

        case .kodi:
            let showFolder   = show
            let seasonFolder = String(format: "Season%02d", season)
            let filename     = "\(show) \(episodeID).mkv"
            return baseDir.appending(path: showFolder).appending(path: seasonFolder).appending(path: filename)
        }
    }

    /// Bonus features live in a named folder beside the movie, or inside the show's season folder.
    public static func bonusPath(name: String, kind: BonusKind, beside video: URL, mediaServer: MediaServer) -> URL {
        let folder = mediaServer == .kodi ? "extras" : kind.folderName
        return video.deletingLastPathComponent().appending(path: folder).appending(path: "\(safeFileName(name)).mkv")
    }

    /// Drops characters that Windows and SMB shares reject.
    public static func safeFileName(_ name: String) -> String {
        let cleaned = name
            .replacing(": ", with: " - ")
            .replacing("\"", with: "'")
            .replacing(/[\/\\:|]/, with: "-")
            .replacing(/[?*<>\p{Cc}]/, with: "")
            .replacing(/\s+/, with: " ")
        let trimmed = String(cleaned.prefix(120)).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return trimmed.isEmpty ? "Bonus" : trimmed
    }
}
