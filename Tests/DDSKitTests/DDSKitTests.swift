//
//  DDSKitTests.swift.swift
//  DDSKit
//
//  Created by Marc Shearer on 13/12/2026.
//

import XCTest
@testable import DDSKit

final class DDSKitTests: XCTestCase {
    func testSolveTableAndPar() async throws {
        let solver = DoubleDummySolver()
        // Sample valid 52-card PBN deal
        let pbn = "N:QJ6.K652.J85.T98 873.J97.AT764.Q4 K5.T83.KQ9.A7652 AT942.AQ4.32.KJ3"

        let (table, par) = try await solver.solveAndCalculatePar(
            pbnDeal: pbn,
            vulnerability: .none
        )

        // Verify 5 strains x 4 seats returned
        XCTAssertEqual(table.tricks.count, 5)
        XCTAssertEqual(table.tricks[0].count, 4)
        print("Par NS: \(par.scoreNS) | Contracts: \(par.contractsNS)")
    }
}
