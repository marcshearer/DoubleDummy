//
//  DoubleDummySolver.swift
//  DDSKit
//
//  Created by Marc Shearer on 13/12/2026.
//

import Foundation
import CDDS

import Foundation
import CDDS

public actor DoubleDummySolver {
    public static let shared = DoubleDummySolver()
    private var isInitialised = false
    private var isBusy = false
    
    private var maxMemoryMB: Int32
    private var maxThreads: Int32

    /// Initialises the solver with safe defaults for iOS and Mac Catalyst (160 MB RAM, 2 threads).
    public init(maxMemoryMB: Int32 = 160, maxThreads: Int32 = 2) {
        self.maxMemoryMB = max(maxMemoryMB, 160)
        self.maxThreads = max(maxThreads, 1)
    }

    private func ensureInitialised() {
        if !isInitialised {
            FileManager.default.changeCurrentDirectoryPath(NSTemporaryDirectory())
            SetMaxThreads(max(maxThreads, 1))
            SetResources(max(maxMemoryMB, 160), max(maxThreads, 1))
            isInitialised = true
        }
    }
    
    public func configure(maxMemoryMB: Int32, maxThreads: Int32) {
        // Only applies if called before module becomes initialised
        if !isInitialised {
            self.maxMemoryMB = max(maxMemoryMB, 160)
            self.maxThreads = max(maxThreads, 1)
        }
    }

    // MARK: - Double Dummy Table (CalcDDtablePBN)
    
    public func solveTable(pbnDeal: String) async throws -> DDSTable {
        ensureInitialised()
        
        if isBusy {
            throw DDSError.solverBusy
        } else {
            isBusy = true
            defer { isBusy = false }
            
            return try await runOnLargeStack { [self] in
                var tableDeal = ddTableDealPBN()
                var results = ddTableResults()
                writePBN(pbnDeal, into: &tableDeal.cards)
                
                let status = CalcDDtablePBN(tableDeal, &results)
                guard status == RETURN_NO_FAULT else {
                    throw DDSError.solverFailed(code: status)
                }
                
                let grid: [[Int]] = withUnsafeBytes(of: results.resTable) { rawBuffer in
                    let ints = rawBuffer.bindMemory(to: Int32.self)
                    return (0..<5).map { strain in
                        (0..<4).map { seat in
                            Int(ints[strain * 4 + seat])
                        }
                    }
                }
                
                return DDSTable(tricks: grid)
            }
        }
    }

    // MARK: - On-Demand Par Calculation (Par)
    /// Computes Par from an already-solved DoubleDummyTable without re-solving the deal.
    ///
    public func calculatePar(from table: DDSTable, vulnerability: DDSVulnerability) async throws -> ParResult {
        ensureInitialised()

        if isBusy {
            throw DDSError.solverBusy
        } else {
            isBusy = true
            defer { isBusy = false }
            
            return try await runOnLargeStack { [self] in
                var cTable = ddTableResults()
                withUnsafeMutableBytes(of: &cTable.resTable) { rawBuffer in
                    let ints = rawBuffer.bindMemory(to: Int32.self)
                    for strain in 0..<5 {
                        for seat in 0..<4 {
                            ints[strain * 4 + seat] = Int32(table.tricks[strain][seat])
                        }
                    }
                }
                
                var cPar = parResults()
                let status = Par(&cTable, &cPar, vulnerability.rawValue)
                guard status == RETURN_NO_FAULT else {
                    throw DDSError.solverFailed(code: status)
                }
                
                return ParResult(
                    scoreNS: extractCString(from: cPar.parScore, offset: 0, stride: 16),
                    scoreEW: extractCString(from: cPar.parScore, offset: 1, stride: 16),
                    contractsNS: extractCString(from: cPar.parContractsString, offset: 0, stride: 128),
                    contractsEW: extractCString(from: cPar.parContractsString, offset: 1, stride: 128)
                )
            }
        }
    }

    /// Solves the 20-contract table and computes Par in one call.
    ///
    public func solveAndCalculatePar (pbnDeal: String, vulnerability: DDSVulnerability) async throws -> (table: DDSTable, par: ParResult) {
        let table = try await solveTable(pbnDeal: pbnDeal)
        let par = try await calculatePar(from: table, vulnerability: vulnerability)
        return (table, par)
    }

    // MARK: - Single-Board Card Play Analysis (SolveBoardPBN)
    /// Evaluates legal plays from the current position.
    /// - Parameters:
    ///   - remainingPBN: PBN string containing only cards *not yet played* (exclude cards in `currentTrick`).
    ///   - trump: Trump strain for the contract.
    ///   - trickLeader: Seat that led the current trick.
    ///   - currentTrick: 0 to 3 cards already played to the current trick.
    ///   - returnAllCards: `true` evaluates all legal plays; `false` returns only optimal plays.
    ///
    public func solveBoard(
        remainingPBN: String,
        trump: DDSStrain,
        trickLeader: DDSSeat,
        currentTrick: [PlayedCard] = [],
        returnAllCards: Bool = true
    ) throws -> [CardPlayResult] {
        guard currentTrick.count <= 3 else {
            throw DDSError.invalidTrickCount
        }
        ensureInitialised()

        var deal = dealPBN()
        deal.trump = trump.rawValue
        deal.first = trickLeader.rawValue
        writePBN(remainingPBN, into: &deal.remainCards)

        var suits: (Int32, Int32, Int32) = (0, 0, 0)
        var ranks: (Int32, Int32, Int32) = (0, 0, 0)
        if currentTrick.count > 0 {
            suits.0 = currentTrick[0].suit.rawValue
            ranks.0 = currentTrick[0].rank
        }
        if currentTrick.count > 1 {
            suits.1 = currentTrick[1].suit.rawValue
            ranks.1 = currentTrick[1].rank
        }
        if currentTrick.count > 2 {
            suits.2 = currentTrick[2].suit.rawValue
            ranks.2 = currentTrick[2].rank
        }
        deal.currentTrickSuit = suits
        deal.currentTrickRank = ranks

        var future = futureTricks()
        let solutionsMode: Int32 = returnAllCards ? 3 : 2
        let status = SolveBoardPBN(deal, -1, solutionsMode, 1, &future, 0)
        guard status == RETURN_NO_FAULT else {
            throw DDSError.solverFailed(code: status)
        }

        let cardCount = Int(future.cards)
        return (0..<cardCount).compactMap { i in
            let suitVal = tupleElement(future.suit, at: i)
            guard let suit = DDSStrain(rawValue: suitVal) else { return nil }
            let score = Int(tupleElement(future.score, at: i))
            return CardPlayResult(
                suit: suit,
                rank: tupleElement(future.rank, at: i),
                equalsMask: tupleElement(future.equals, at: i),
                score: score
            )
        }
    }

    // MARK: - Wrapper function to execute on a large stack nonisolated
    
    nonisolated func runOnLargeStack<T: Sendable>(
        _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let thread = Thread {
                do {
                    let result = try work()
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            thread.stackSize = 8 * 1024 * 1024
            thread.qualityOfService = .userInitiated
            thread.start()
        }
    }
    
    // MARK: - C Interop Helpers
    nonisolated private func writePBN<T>(_ string: String, into field: inout T) {
        let utf8Bytes = Array(string.utf8.prefix(79))
        withUnsafeMutableBytes(of: &field) { rawBuffer in
            rawBuffer.initializeMemory(as: UInt8.self, repeating: 0)
            for (index, byte) in utf8Bytes.enumerated() {
                rawBuffer[index] = byte
            }
        }
    }

    nonisolated private func extractCString<T>(from field: T, offset: Int, stride: Int) -> String {
        withUnsafeBytes(of: field) { rawBuffer in
            let base = rawBuffer.baseAddress!.assumingMemoryBound(to: CChar.self)
            return String(cString: base.advanced(by: offset * stride))
        }
    }

    private func tupleElement<T>(_ tuple: T, at index: Int) -> Int32 {
        withUnsafeBytes(of: tuple) { rawBuffer in
            rawBuffer.bindMemory(to: Int32.self)[index]
        }
    }
}
