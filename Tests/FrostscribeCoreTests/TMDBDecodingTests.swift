import Foundation
import Testing
@testable import FrostscribeCore

@Suite("TMDB decoding")
struct TMDBDecodingTests {

    @Test func seriesCastUsesRolesAndBillingOrder() {
        let json = #"""
        {"genres":[{"name":"Comedy"}],"first_air_date":"2006-07-07","poster_path":"/p.jpg","credits":{"crew":[]},
         "aggregate_credits":{"cast":[
          {"name":"Dulé Hill","roles":[{"character":"Burton Guster"}],"profile_path":null,"order":1},
          {"name":"James Roday","roles":[{"character":"Shawn Spencer"}],"profile_path":"/a.jpg","order":0}]}}
        """#
        let details = TMDBClient.details(from: Data(json.utf8), mediaType: .tv)
        #expect(details.cast.map(\.name) == ["James Roday", "Dulé Hill"])
        #expect(details.cast.first?.character == "Shawn Spencer")
        #expect(details.cast.first?.photoURL?.absoluteString == "https://image.tmdb.org/t/p/w185/a.jpg")
        #expect(details.cast.last?.photoURL == nil)
        #expect(details.year == "2006")
        #expect(details.posterURL?.lastPathComponent == "p.jpg")
    }

    @Test func movieCastUsesCharacter() {
        let json = #"{"genres":[],"credits":{"crew":[],"cast":[{"name":"A","character":"B","order":0}]}}"#
        #expect(TMDBClient.details(from: Data(json.utf8), mediaType: .movie).cast == [.init(name: "A", character: "B")])
    }

    @Test func episodesCarryStillsAndGuests() throws {
        let json = #"""
        {"episodes":[{"episode_number":7,"name":"In for a Penny","runtime":43,"overview":"O","air_date":"2011-11-30",
          "still_path":"/s.jpg","guest_stars":[{"name":"G","character":"H","order":5}]},{"episode_number":8}]}
        """#
        let episodes = try TMDBClient.episodes(from: Data(json.utf8))
        #expect(episodes[0].stillURL?.lastPathComponent == "s.jpg")
        #expect(episodes[0].airDate == "2011-11-30")
        #expect(episodes[0].guestStars == [.init(name: "G", character: "H")])
        #expect(episodes[1] == .init(number: 8, name: ""))
    }
}
