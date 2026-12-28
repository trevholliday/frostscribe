//
//  BonusKind.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/28/2026.
//

import Foundation

/// What a bonus feature is, which decides the folder the media server looks for it in.
public enum BonusKind: String, CaseIterable, Equatable, Sendable {
    case behindTheScenes
    case deletedScene
    case featurette
    case interview
    case trailer
    case other

    public var displayName: String {
        switch self {
        case .behindTheScenes: "Behind the Scenes"
        case .deletedScene: "Deleted Scene"
        case .featurette: "Featurette"
        case .interview: "Interview"
        case .trailer: "Trailer"
        case .other: "Other Extra"
        }
    }

    /// Folder names Jellyfin, Emby, and Plex all recognize.
    public var folderName: String {
        switch self {
        case .behindTheScenes: "behind the scenes"
        case .deletedScene: "deleted scenes"
        case .featurette: "featurettes"
        case .interview: "interviews"
        case .trailer: "trailers"
        case .other: "other"
        }
    }

    // MARK: - Init

    /// `type` is TheDiscDB's label. Its catch-all "Extra" is narrowed down by name.
    public init(catalogType type: String?, name: String?) {
        let name = name?.lowercased() ?? ""
        switch type {
        case "DeletedScene": self = .deletedScene
        case "Trailer": self = .trailer
        case "Featurette": self = .featurette
        default:
            if name.contains("deleted scene") {
                self = .deletedScene
            } else if name.contains("interview") {
                self = .interview
            } else if name.contains("behind the scenes") || name.contains("making of") {
                self = .behindTheScenes
            } else {
                self = .other
            }
        }
    }
}
