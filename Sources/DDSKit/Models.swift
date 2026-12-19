//
//  Untitled.swift
//  DDSKit
//
//  Created by Marc Shearer on 13/12/2026.
//

import Foundation

public enum DDSStrain: Int32, CaseIterable, Sendable {
    case spades = 0
    case hearts = 1
    case diamonds = 2
    case clubs = 3
    case noTrump = 4
}

public enum DDSSeat: Int32, CaseIterable, Sendable {
    case north = 0
    case east = 1
    case south = 2
    case west = 3
}

public enum DDSVulnerability: Int32, Sendable {
    case none = 0
    case both = 1
    case northSouth = 2
    case eastWest = 3
}

public struct PlayedCard: Sendable {
    /// Suit strain (0 = spades, 1 = hearts, 2 = diamonds, 3 = clubs)
    public let suit: DDSStrain
    /// Card rank from 2 (deuce) to 14 (Ace)
    public let rank: Int32

    public init(suit: DDSStrain, rank: Int32) {
        self.suit = suit
        self.rank = rank
    }
}

public struct CardPlayResult: Sendable {
    public let suit: DDSStrain
    /// Highest card rank in an equivalent sequence (2..14, where 14 = Ace)
    public let rank: Int32
    /// Bitmask of lower-ranked equivalent cards (e.g., Q when holding KQ)
    public let equalsMask: Int32
    /// Maximum tricks the declaring/leading side can take after playing this card
    public let score: Int

    /// All equivalent ranks represented by this move, sorted highest to lowest.
    public var equivalentRanks: [Int32] {
        var ranks = [rank]
        for candidate in stride(from: rank - 1, through: 2, by: -1) {
            if (equalsMask & (1 << candidate)) != 0 {
                ranks.append(candidate)
            }
        }
        return ranks
    }
}

public struct ParResult: Sendable {
    public let scoreNS: String
    public let scoreEW: String
    public let contractsNS: String
    public let contractsEW: String
}

public struct DDSTable: Sendable {
    /// Makeable tricks indexed by `[strain][seat]`
    public let tricks: [[Int]]
}

public enum DDSError: Error, Sendable {
    case solverFailed(code: Int32)
    case invalidTrickCount
    case solverBusy
}
