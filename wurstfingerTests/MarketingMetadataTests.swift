//
//  MarketingMetadataTests.swift
//  wurstfingerTests
//
//  The App Store copy and the README list the keyboard layouts by hand.
//  Reads them from the repo (like LocalizationCompletenessTests) and checks the
//  length of each list against the registry, so a new layout cannot ship with
//  stale marketing copy.
//

import Foundation
import Testing
@testable import WurstfingerApp

private enum MarketingMetadataError: Error {
    case unreadableFile(String)
}

/// Repo root: this file lives in `wurstfingerTests/`, so go up two levels.
private func repoRoot(file: String = #filePath) -> URL {
    URL(fileURLWithPath: file)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}

struct MarketingMetadataTests {
    /// Only the length is checked: the names themselves are prose and stay a
    /// manual review item. The list is the one line that names Croatian.
    @Test(arguments: [
        (path: "fastlane/metadata/en-US/description.txt", listedLanguage: "Croatian"),
        (path: "fastlane/metadata/de-DE/description.txt", listedLanguage: "Kroatisch"),
        (path: "README.md", listedLanguage: "Croatian"),
    ])
    func layoutListIsAsLongAsTheRegistry(file: (path: String, listedLanguage: String)) throws {
        let url = repoRoot().appendingPathComponent(file.path)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw MarketingMetadataError.unreadableFile(file.path)
        }

        let lines = text.components(separatedBy: .newlines).filter { $0.contains(file.listedLanguage) }
        let list = try #require(lines.first, "\(file.path) no longer lists the keyboard layouts")
        #expect(lines.count == 1, "\(file.path) names \(file.listedLanguage) on more than one line")

        let listed = list
            .replacingOccurrences(of: ", and ", with: ", ")
            .replacingOccurrences(of: " und ", with: ", ")
            .components(separatedBy: ", ")
            .count
        let shipped = KeyboardRegistry.available.count

        #expect(listed == shipped, "\(file.path) lists \(listed) layouts, but \(shipped) ship")
    }
}
