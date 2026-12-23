import SwiftUI

/// The six illustrated locations of the adventure map (master plan §4.1, §4.3).
/// Raw values are the `locationKey`s iOS understands (contract `LearningPathUnit.locationKey`).
enum EnvironmentKind: String, CaseIterable, Sendable {
    case dalLake
    case chinarGarden
    case snowyMountains
    case village
    case flowerMeadows
    case himalayanAdventure

    var title: String {
        switch self {
        case .dalLake: return "Dal Lake"
        case .chinarGarden: return "Chinar Garden"
        case .snowyMountains: return "Snowy Mountains"
        case .village: return "Kashmiri Village"
        case .flowerMeadows: return "Flower Meadows"
        case .himalayanAdventure: return "Himalayan Adventure"
        }
    }

    /// One sentence for VoiceOver describing the scene.
    var sceneDescription: String {
        switch self {
        case .dalLake: return "A calm lake with wooden houseboats, a gliding shikara and snowy peaks beyond."
        case .chinarGarden: return "A terraced garden with a water channel, fountains and great chinar trees dropping red leaves."
        case .snowyMountains: return "Snow-covered peaks and deodar forest under falling snow."
        case .village: return "Wooden village houses with tiered roofs, poplar trees and rice terraces."
        case .flowerMeadows: return "Meadows striped with rows of tulips below distant mountains."
        case .himalayanAdventure: return "Towering Himalayan peaks at sunset with drifting clouds and a soaring eagle."
        }
    }

    /// Location for a unit: the content's location key when iOS knows it, else a mapping of
    /// the six legacy units, else a stable choice by position.
    static func forUnit(sceneKey: String, legacyKey: String?, index: Int) -> EnvironmentKind {
        if let kind = EnvironmentKind(rawValue: sceneKey) { return kind }
        if let key = legacyKey ?? Optional(sceneKey), let kind = legacyUnits[key] { return kind }
        return allCases[((index % allCases.count) + allCases.count) % allCases.count]
    }

    /// The six legacy units, matched to places that fit their words.
    static let legacyUnits: [String: EnvironmentKind] = [
        "vegetables": .flowerMeadows,   // fields and kitchen gardens
        "relations": .village,          // family homes
        "numbers": .snowyMountains,     // counting peaks and trees
        "fruits": .chinarGarden,        // orchards and garden terraces
        "colors": .dalLake,             // painted shikaras and houseboats
        "animals": .himalayanAdventure  // wild high country
    ]
}
