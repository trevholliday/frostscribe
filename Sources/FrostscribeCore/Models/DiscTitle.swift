public struct DiscTitle: Codable, Equatable, Sendable {
    public var number: Int
    public var name: String
    /// Human-readable title description from MakeMKV (attrs[2]), e.g. "Feature Film", "Director's Commentary".
    public var titleDescription: String?
    public var duration: String
    public var chapters: String
    public var sizeBytes: Int
    public var angle: Int?
    public var audioTracks: [AudioTrack]
    /// Video resolution reported by MakeMKV, e.g. "1920x1080", "3840x2160".
    public var videoResolution: String?
    /// Number of subtitle tracks.
    public var subtitleCount: Int
    /// MakeMKV order weight — 0 means this is a primary title candidate. Lower = more likely main feature.
    public var orderWeight: Int
    /// MakeMKV segment map — comma-separated list of BDMV segment IDs used by this title.
    /// Honeypot titles often reuse the same segments as the real title in a different order.
    public var segmentsMap: String?
    /// Primary MPLS playlist file for this title (e.g. "00028.mpls"), from MakeMKV attrs[16].
    public var playlistFile: String?

    public var sizeFormatted: String {
        let gb = Double(sizeBytes) / 1_073_741_824
        return String(format: "%.1f GB", gb)
    }

    /// True when MakeMKV flags this as a primary title (orderWeight == 0).
    public var isMainTitleCandidate: Bool { orderWeight == 0 }

    /// Returns total duration in minutes. Duration string format is "H:MM:SS".
    public var durationMinutes: Int {
        let parts = duration.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 3: return parts[0] * 60 + parts[1]
        case 2: return parts[0]
        default: return 0
        }
    }

    public var durationSeconds: Int { Self.seconds(from: duration) }

    public static func seconds(from duration: String) -> Int {
        duration.split(separator: ":").compactMap { Int($0) }.reduce(0) { $0 * 60 + $1 }
    }

    /// True if the video stream appears to be 4K (width ≥ 3840).
    public var is4K: Bool {
        guard let res = videoResolution,
              let widthStr = res.split(separator: "x").first,
              let width = Int(widthStr) else { return false }
        return width >= 3840
    }

    public init(
        number: Int,
        name: String,
        titleDescription: String? = nil,
        duration: String,
        chapters: String,
        sizeBytes: Int,
        angle: Int? = nil,
        audioTracks: [AudioTrack] = [],
        videoResolution: String? = nil,
        subtitleCount: Int = 0,
        orderWeight: Int = 0,
        segmentsMap: String? = nil,
        playlistFile: String? = nil
    ) {
        self.number = number
        self.name = name
        self.titleDescription = titleDescription
        self.duration = duration
        self.chapters = chapters
        self.sizeBytes = sizeBytes
        self.angle = angle
        self.audioTracks = audioTracks
        self.videoResolution = videoResolution
        self.subtitleCount = subtitleCount
        self.orderWeight = orderWeight
        self.segmentsMap = segmentsMap
        self.playlistFile = playlistFile
    }
}
