import Foundation

public final class TMDBClient: Sendable {
    public enum MediaType: String, Sendable {
        case movie
        case tv
    }

    public struct Episode: Equatable, Sendable {
        public var number: Int
        public var name: String
        public var runtimeMinutes: Int?
        public var overview: String
        public var airDate: String?      // "2011-10-12"
        public var stillURL: URL?
        public var guestStars: [MediaDetails.CastMember]

        public init(
            number: Int, name: String, runtimeMinutes: Int? = nil, overview: String = "",
            airDate: String? = nil, stillURL: URL? = nil, guestStars: [MediaDetails.CastMember] = []
        ) {
            self.number = number
            self.name = name
            self.runtimeMinutes = runtimeMinutes
            self.overview = overview
            self.airDate = airDate
            self.stillURL = stillURL
            self.guestStars = guestStars
        }
    }

    public struct SearchResult: Hashable, Identifiable, Sendable {
        public var id: Int
        public var title: String
        public var year: String
        public var mediaType: MediaType
        public var posterPath: String?
        public var backdropPath: String?

        public var posterURL: URL? {
            guard let path = posterPath else { return nil }
            return URL(string: "https://image.tmdb.org/t/p/w500\(path)")
        }

        public var backdropURL: URL? {
            guard let path = backdropPath else { return nil }
            return URL(string: "https://image.tmdb.org/t/p/w1280\(path)")
        }
    }

    private let apiKey: String

    public init(apiKey: String) {
        self.apiKey = apiKey
    }

    public var isConfigured: Bool { !apiKey.isEmpty }

    public func searchMulti(query: String) async throws -> [SearchResult] {
        guard isConfigured else { return [] }
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return [] }

        let url = URL(string: "https://api.themoviedb.org/3/search/multi?api_key=\(apiKey)&query=\(encoded)&language=en-US&page=1")!
        let request = URLRequest(url: url)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
        guard let decoded = try? JSONDecoder().decode(MultiSearchResponse.self, from: data) else { return [] }

        return decoded.results
            .filter { $0.mediaType == "movie" || $0.mediaType == "tv" }
            .prefix(10)
            .compactMap { result -> SearchResult? in
                guard let mediaType = MediaType(rawValue: result.mediaType) else { return nil }
                let title = result.title ?? result.name ?? "Unknown"
                let date = result.releaseDate ?? result.firstAirDate ?? ""
                let year = String(date.prefix(4))
                return SearchResult(id: result.id, title: title, year: year, mediaType: mediaType,
                                   posterPath: result.posterPath, backdropPath: result.backdropPath)
            }
    }

    /// Fetches all backdrop URLs for a movie or TV show, up to `limit`.
    public func backdrops(id: Int, mediaType: MediaType, limit: Int = 12) async throws -> [URL] {
        guard isConfigured else { return [] }
        let type = mediaType == .movie ? "movie" : "tv"
        let url = URL(string: "https://api.themoviedb.org/3/\(type)/\(id)/images?api_key=\(apiKey)")!
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url))
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return [] }
        guard let decoded = try? JSONDecoder().decode(ImagesResponse.self, from: data) else { return [] }
        return decoded.backdrops
            .sorted { $0.voteAverage > $1.voteAverage }
            .prefix(limit)
            .compactMap { URL(string: "https://image.tmdb.org/t/p/w1280\($0.filePath)") }
    }

    /// Fetches full details (tagline, overview, genres, runtime, certification, crew) for a movie or TV show.
    public func details(id: Int, mediaType: MediaType) async throws -> MediaDetails {
        guard isConfigured else { return MediaDetails() }
        let type = mediaType == .movie ? "movie" : "tv"
        let append = mediaType == .movie ? "credits,release_dates" : "aggregate_credits,credits,content_ratings"
        let url = URL(string: "https://api.themoviedb.org/3/\(type)/\(id)?api_key=\(apiKey)&language=en-US&append_to_response=\(append)")!
        let (data, _) = try await URLSession.shared.data(for: URLRequest(url: url))
        return Self.details(from: data, mediaType: mediaType)
    }

    static func details(from data: Data, mediaType: MediaType) -> MediaDetails {
        if mediaType == .movie {
            guard let r = try? JSONDecoder().decode(MovieDetailResponse.self, from: data) else { return MediaDetails() }
            let usRelease = r.releaseDates?.results.first(where: { $0.iso31661 == "US" })?
                .releaseDates.first(where: { $0.type == 3 || $0.type == 4 || $0.type == 5 })
            let cert = usRelease?.certification
            let releaseDate = usRelease?.releaseDate.prefix(10).description
                .replacingOccurrences(of: #"(\d{4})-(\d{2})-(\d{2})"#,
                                      with: "$2/$3/$1", options: .regularExpression)
            let crew: [MediaDetails.CrewMember] = (r.credits?.crew ?? [])
                .filter { ["Director", "Screenplay", "Writer", "Story"].contains($0.job) }
                .map { MediaDetails.CrewMember(name: $0.name, job: $0.job) }
            return MediaDetails(
                tagline: r.tagline.flatMap { $0.isEmpty ? nil : $0 },
                overview: r.overview.flatMap { $0.isEmpty ? nil : $0 },
                runtimeMinutes: r.runtime,
                genres: r.genres.map(\.name),
                releaseDate: releaseDate.map { "\($0) (US)" },
                certification: cert.flatMap { $0.isEmpty ? nil : $0 },
                crew: crew,
                cast: Self.cast(r.credits?.cast ?? []),
                year: r.releaseDate.map { String($0.prefix(4)) },
                posterURL: Self.imageURL(r.posterPath, size: "w500")
            )
        } else {
            guard let r = try? JSONDecoder().decode(TVDetailResponse.self, from: data) else { return MediaDetails() }
            let cert = r.contentRatings?.results.first(where: { $0.iso31661 == "US" })?.rating
            var crew: [MediaDetails.CrewMember] = (r.createdBy ?? [])
                .map { MediaDetails.CrewMember(name: $0.name, job: "Creator") }
            crew += (r.credits?.crew ?? [])
                .filter { ["Director", "Screenplay", "Writer", "Story"].contains($0.job) }
                .prefix(4)
                .map { MediaDetails.CrewMember(name: $0.name, job: $0.job) }
            return MediaDetails(
                tagline: r.tagline.flatMap { $0.isEmpty ? nil : $0 },
                overview: r.overview.flatMap { $0.isEmpty ? nil : $0 },
                runtimeMinutes: r.episodeRunTime?.first,
                genres: r.genres.map(\.name),
                releaseDate: nil,
                certification: cert.flatMap { $0.isEmpty ? nil : $0 },
                crew: crew,
                cast: Self.cast(r.aggregateCredits?.cast ?? r.credits?.cast ?? []),
                year: r.firstAirDate.map { String($0.prefix(4)) },
                posterURL: Self.imageURL(r.posterPath, size: "w500")
            )
        }
    }

    private static func imageURL(_ path: String?, size: String) -> URL? {
        path.flatMap { URL(string: "https://image.tmdb.org/t/p/\(size)\($0)") }
    }

    /// Billing order, best known first.
    private static func cast(_ entries: [CastEntry], limit: Int = 20) -> [MediaDetails.CastMember] {
        entries.sorted { ($0.order ?? .max) < ($1.order ?? .max) }.prefix(limit).map {
            MediaDetails.CastMember(
                name: $0.name,
                character: $0.character ?? $0.roles?.first?.character ?? "",
                photoURL: imageURL($0.profilePath, size: "w185")
            )
        }
    }

    // TMDBSearching conformance is declared in an extension below.

    public func episodes(tvId: Int, season: Int) async throws -> [Episode] {
        guard isConfigured else { return [] }
        let url = URL(string: "https://api.themoviedb.org/3/tv/\(tvId)/season/\(season)?api_key=\(apiKey)&language=en-US")!
        let (data, _) = try await URLSession.shared.data(for: URLRequest(url: url))
        return try Self.episodes(from: data)
    }

    static func episodes(from data: Data) throws -> [Episode] {
        let response = try JSONDecoder().decode(SeasonResponse.self, from: data)
        return (response.episodes ?? []).map {
            Episode(
                number: $0.episodeNumber, name: $0.name ?? "", runtimeMinutes: $0.runtime,
                overview: $0.overview ?? "", airDate: $0.airDate,
                stillURL: imageURL($0.stillPath, size: "w780"),
                guestStars: cast($0.guestStars ?? [], limit: 12)
            )
        }
    }

    private struct MultiSearchResponse: Decodable {
        var results: [MultiSearchResult]
    }

    private struct MultiSearchResult: Decodable {
        var id: Int
        var mediaType: String
        var title: String?
        var name: String?
        var releaseDate: String?
        var firstAirDate: String?
        var posterPath: String?
        var backdropPath: String?

        enum CodingKeys: String, CodingKey {
            case id
            case mediaType = "media_type"
            case title
            case name
            case releaseDate = "release_date"
            case firstAirDate = "first_air_date"
            case posterPath = "poster_path"
            case backdropPath = "backdrop_path"
        }
    }

    private struct ImagesResponse: Decodable {
        var backdrops: [ImageEntry]
        struct ImageEntry: Decodable {
            var filePath: String
            var voteAverage: Double
            enum CodingKeys: String, CodingKey {
                case filePath = "file_path"
                case voteAverage = "vote_average"
            }
        }
    }

    private struct SeasonResponse: Decodable {
        var episodes: [SeasonEpisode]?
        struct SeasonEpisode: Decodable {
            var episodeNumber: Int
            var name: String?
            var runtime: Int?
            var overview: String?
            var airDate: String?
            var stillPath: String?
            var guestStars: [CastEntry]?
            enum CodingKeys: String, CodingKey {
                case episodeNumber = "episode_number"
                case name, runtime, overview
                case airDate = "air_date"
                case stillPath = "still_path"
                case guestStars = "guest_stars"
            }
        }
    }

    // MARK: - Details response types

    private struct Genre: Decodable { var name: String }
    private struct CrewEntry: Decodable { var name: String; var job: String }
    private struct Credits: Decodable { var crew: [CrewEntry]; var cast: [CastEntry]? }
    private struct AggregateCredits: Decodable { var cast: [CastEntry] }

    /// `character` comes with a movie or a single episode, `roles` with a whole series.
    private struct CastEntry: Decodable {
        var name: String
        var character: String?
        var roles: [Role]?
        var profilePath: String?
        var order: Int?
        enum CodingKeys: String, CodingKey {
            case name, character, roles, order
            case profilePath = "profile_path"
        }
        struct Role: Decodable { var character: String? }
    }

    private struct MovieDetailResponse: Decodable {
        var tagline: String?
        var overview: String?
        var runtime: Int?
        var genres: [Genre]
        var releaseDates: ReleaseDatesWrapper?
        var credits: Credits?
        var releaseDate: String?
        var posterPath: String?
        enum CodingKeys: String, CodingKey {
            case tagline, overview, runtime, genres
            case releaseDate = "release_date"
            case posterPath = "poster_path"
            case releaseDates = "release_dates"
            case credits
        }
        struct ReleaseDatesWrapper: Decodable {
            var results: [ReleaseDateCountry]
        }
        struct ReleaseDateCountry: Decodable {
            var iso31661: String
            var releaseDates: [ReleaseDate]
            enum CodingKeys: String, CodingKey {
                case iso31661 = "iso_3166_1"
                case releaseDates = "release_dates"
            }
        }
        struct ReleaseDate: Decodable {
            var certification: String
            var releaseDate: String
            var type: Int
            enum CodingKeys: String, CodingKey {
                case certification
                case releaseDate = "release_date"
                case type
            }
        }
    }

    // MARK: - Response types (TV)

    private struct TVDetailResponse: Decodable {
        var tagline: String?
        var overview: String?
        var episodeRunTime: [Int]?
        var genres: [Genre]
        var createdBy: [Creator]?
        var contentRatings: ContentRatingsWrapper?
        var credits: Credits?
        var aggregateCredits: AggregateCredits?
        var firstAirDate: String?
        var posterPath: String?
        enum CodingKeys: String, CodingKey {
            case tagline, overview, genres, credits
            case aggregateCredits = "aggregate_credits"
            case firstAirDate = "first_air_date"
            case posterPath = "poster_path"
            case episodeRunTime = "episode_run_time"
            case createdBy = "created_by"
            case contentRatings = "content_ratings"
        }
        struct Creator: Decodable { var name: String }
        struct ContentRatingsWrapper: Decodable { var results: [ContentRating] }
        struct ContentRating: Decodable {
            var iso31661: String
            var rating: String
            enum CodingKeys: String, CodingKey {
                case iso31661 = "iso_3166_1"
                case rating
            }
        }
    }
}

extension TMDBClient: TMDBSearching {
    public func backdrops(id: Int, mediaType: TMDBClient.MediaType) async throws -> [URL] {
        try await backdrops(id: id, mediaType: mediaType, limit: 12)
    }
}
