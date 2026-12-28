//
//  TheDiscDBClient.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

public struct TheDiscDBClient: Sendable {

    private let endpoint = URL(string: "https://thediscdb.com/graphql")!

    // MARK: - Init

    public init() {}

    public func lookup(contentHash: String) async throws -> DiscDBMatch? {
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["query": Self.query(contentHash)])
        let (data, _) = try await URLSession.shared.data(for: request)
        return try Self.parse(data, contentHash: contentHash)
    }

    public static func parse(_ data: Data, contentHash: String) throws -> DiscDBMatch? {
        let response = try JSONDecoder().decode(Response.self, from: data)
        for item in response.data?.mediaItems?.nodes ?? [] {
            let discs = item.releases.flatMap(\.discs).map(\.disc)
            guard let disc = discs.first(where: { $0.contentHash?.uppercased() == contentHash.uppercased() }) else { continue }
            return DiscDBMatch(
                title: item.title,
                year: item.year,
                isSeries: item.type == "Series",
                tmdbId: item.externalids?.tmdb.flatMap(Int.init),
                titles: disc.titles.map { title in
                    DiscDBMatch.Title(
                        index: title.index,
                        durationSeconds: DiscTitle.seconds(from: title.duration ?? ""),
                        sizeBytes: title.size ?? 0,
                        sourceFile: title.sourceFile,
                        kind: DiscDBMatch.Kind(title.item),
                        name: title.item?.title
                    )
                }
            )
        }
        return nil
    }
}

// MARK: - Response

private extension TheDiscDBClient {
    static func query(_ hash: String) -> String {
        """
        { mediaItems(where: { releases: { some: { discs: { some: { disc: { contentHash: { eq: "\(hash)" } } } } } } }) {
            nodes { title year type externalids { tmdb }
              releases { discs { disc { contentHash
                titles { index duration size sourceFile item { title type season episode } } } } } } } }
        """
    }

    struct Response: Decodable {
        var data: DataNode?
        struct DataNode: Decodable { var mediaItems: Connection? }
        struct Connection: Decodable { var nodes: [MediaItem] }
        struct MediaItem: Decodable {
            var title: String
            var year: Int
            var type: String?
            var externalids: ExternalIds?
            var releases: [Release]
        }
        struct ExternalIds: Decodable { var tmdb: String? }
        struct Release: Decodable { var discs: [ReleaseDisc] }
        struct ReleaseDisc: Decodable { var disc: Disc }
        struct Disc: Decodable {
            var contentHash: String?
            var titles: [Title]
        }
        struct Title: Decodable {
            var index: Int
            var duration: String?
            var size: Int?
            var sourceFile: String?
            var item: Item?
        }
        struct Item: Decodable {
            var title: String?
            var type: String?
            var season: String?
            var episode: String?
        }
    }
}

private extension DiscDBMatch.Kind {
    init(_ item: TheDiscDBClient.Response.Item?) {
        switch item?.type {
        case "Episode":
            guard let season = item?.season.flatMap(Int.init), let episode = item?.episode.flatMap(Int.init) else {
                self = .extra
                return
            }
            self = .episode(season: season, episode: episode)
        case "MainMovie":
            self = .feature
        default:
            guard let item else {
                self = .extra
                return
            }
            self = item.title?.localizedCaseInsensitiveContains("play all") == true
                ? .playAll : .bonus(BonusKind(catalogType: item.type, name: item.title))
        }
    }
}
