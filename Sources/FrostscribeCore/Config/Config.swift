public struct Config: Sendable {
    public var mediaServer: MediaServer
    public var moviesDir: String
    public var tvDir: String
    public var tempDir: String
    public var tmdbApiKey: String
    public var makemkvKey: String
    public var makemkvBin: String
    public var handbrakeBin: String
    /// Shell command run on lifecycle events. Receives FROSTSCRIBE_EVENT, FROSTSCRIBE_TITLE, FROSTSCRIBE_BODY.
    public var eventHook: String
    /// When true, the user is present — the app guides ripping interactively (Vigil Mode).
    /// When false, AutoScribe is active — the app auto-rips any inserted disc without user input.
    public var vigilMode: Bool
    public var selectAudioTracks: Bool
    /// When true, stopping a rip or ejecting a disc plays a sound. Off until the user turns it on.
    public var funMode: Bool
    public var encoderTypeDVD: EncoderType
    public var encoderTypeBluray: EncoderType
    public var encoderTypeUHD: EncoderType
    public var qualityDVD: EncodeQuality
    public var qualityBluray: EncodeQuality
    public var qualityUHD: EncodeQuality
    public var filterMovieTitles: Bool
    /// When true, DVD rips skip HandBrake and the raw MKV is moved directly to the library.
    public var skipEncodingDVD: Bool

    public init(
        mediaServer: MediaServer = .jellyfin,
        moviesDir: String = "",
        tvDir: String = "",
        tempDir: String = "",
        tmdbApiKey: String = "",
        makemkvKey: String = "",
        makemkvBin: String = "",
        handbrakeBin: String = "",
        eventHook: String = "",
        vigilMode: Bool = true,
        selectAudioTracks: Bool = false,
        funMode: Bool = false,
        encoderTypeDVD: EncoderType = .software,
        encoderTypeBluray: EncoderType = .hardware,
        encoderTypeUHD: EncoderType = .hardware,
        qualityDVD: EncodeQuality = .rf20,
        qualityBluray: EncodeQuality = .rf18,
        qualityUHD: EncodeQuality = .rf18,
        filterMovieTitles: Bool = true,
        skipEncodingDVD: Bool = false
    ) {
        self.mediaServer = mediaServer
        self.moviesDir = moviesDir
        self.tvDir = tvDir
        self.tempDir = tempDir
        self.tmdbApiKey = tmdbApiKey
        self.makemkvKey = makemkvKey
        self.makemkvBin = makemkvBin
        self.handbrakeBin = handbrakeBin
        self.eventHook = eventHook
        self.vigilMode = vigilMode
        self.selectAudioTracks = selectAudioTracks
        self.funMode = funMode
        self.encoderTypeDVD = encoderTypeDVD
        self.encoderTypeBluray = encoderTypeBluray
        self.encoderTypeUHD = encoderTypeUHD
        self.qualityDVD = qualityDVD
        self.qualityBluray = qualityBluray
        self.qualityUHD = qualityUHD
        self.filterMovieTitles = filterMovieTitles
        self.skipEncodingDVD   = skipEncodingDVD
    }
}

extension Config {
    public func encoderType(for discType: DiscType) -> EncoderType {
        switch discType {
        case .dvd, .unknown: return encoderTypeDVD
        case .bluray:        return encoderTypeBluray
        case .uhd:           return encoderTypeUHD
        }
    }
}

extension Config: Codable {
    enum CodingKeys: String, CodingKey {
        case mediaServer, moviesDir, tvDir, tempDir, tmdbApiKey, makemkvKey,
             makemkvBin, handbrakeBin, eventHook, vigilMode,
             selectAudioTracks, funMode,
             encoderTypeDVD, encoderTypeBluray, encoderTypeUHD,
             qualityDVD, qualityBluray, qualityUHD,
             filterMovieTitles, skipEncodingDVD
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mediaServer          = (try? c.decode(MediaServer.self,    forKey: .mediaServer))      ?? .jellyfin
        moviesDir            = (try? c.decode(String.self,         forKey: .moviesDir))         ?? ""
        tvDir                = (try? c.decode(String.self,         forKey: .tvDir))             ?? ""
        tempDir              = (try? c.decode(String.self,         forKey: .tempDir))           ?? ""
        tmdbApiKey           = (try? c.decode(String.self,         forKey: .tmdbApiKey))        ?? ""
        makemkvKey           = (try? c.decode(String.self,         forKey: .makemkvKey))        ?? ""
        makemkvBin           = (try? c.decode(String.self,         forKey: .makemkvBin))        ?? ""
        handbrakeBin         = (try? c.decode(String.self,         forKey: .handbrakeBin))      ?? ""
        eventHook            = (try? c.decode(String.self,         forKey: .eventHook))            ?? ""
        vigilMode            = (try? c.decode(Bool.self,           forKey: .vigilMode))         ?? true
        selectAudioTracks    = (try? c.decode(Bool.self,           forKey: .selectAudioTracks)) ?? false
        funMode              = (try? c.decode(Bool.self,           forKey: .funMode))           ?? false
        encoderTypeDVD       = (try? c.decode(EncoderType.self,    forKey: .encoderTypeDVD))    ?? .software
        encoderTypeBluray    = (try? c.decode(EncoderType.self,    forKey: .encoderTypeBluray)) ?? .hardware
        encoderTypeUHD       = (try? c.decode(EncoderType.self,    forKey: .encoderTypeUHD))    ?? .hardware
        qualityDVD           = (try? c.decode(EncodeQuality.self,  forKey: .qualityDVD))        ?? .rf20
        qualityBluray        = (try? c.decode(EncodeQuality.self,  forKey: .qualityBluray))     ?? .rf18
        qualityUHD           = (try? c.decode(EncodeQuality.self,  forKey: .qualityUHD))        ?? .rf18
        filterMovieTitles    = (try? c.decode(Bool.self,           forKey: .filterMovieTitles)) ?? true
        skipEncodingDVD      = (try? c.decode(Bool.self,           forKey: .skipEncodingDVD))   ?? false
    }
}
