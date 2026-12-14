import Foundation
import Testing
@testable import Bis

/// Bis speaks English and Hebrew. These tests make sure no string is left untranslated.
///
/// The keys used in code come from the `.stringsdata` files the compiler writes
/// next to each Swift file while building the app and the widget (the same list
/// Xcode uses to fill the String Catalog). Every one of them must be in
/// `Bis/Localizable.xcstrings`, with a Hebrew translation.
struct LocalizationTests {
    static let languages = ["en", "he"]

    // MARK: The catalog

    @Test func everyKeyUsedInCodeIsInTheCatalog() throws {
        let catalog = try Catalog.load()
        let used = try CodeKeys.load()
        let missing = used.subtracting(catalog.keys).sorted()
        #expect(missing.isEmpty, "Add these to Localizable.xcstrings: \(missing)")
    }

    @Test func everyCatalogKeyIsStillUsed() throws {
        let catalog = try Catalog.load()
        let used = try CodeKeys.load()
        let unused = Set(catalog.keys).subtracting(used).sorted()
        #expect(unused.isEmpty, "Remove these from Localizable.xcstrings: \(unused)")
    }

    @Test func everyKeyHasHebrew() throws {
        let catalog = try Catalog.load()
        for (key, entry) in catalog {
            #expect(entry.isTranslated(to: "he"), "Missing Hebrew for \"\(key)\"")
        }
    }

    @Test func pluralsHaveEveryForm() throws {
        // Hebrew counts one, two and many differently (יום אחד, יומיים, 3 ימים).
        let forms = ["en": ["one", "other"], "he": ["one", "two", "other"]]
        let catalog = try Catalog.load()
        for (key, entry) in catalog where entry.isPlural {
            for language in Self.languages {
                let plural = entry.localizations?[language]?.variations?.plural ?? [:]
                for form in forms[language, default: []] {
                    #expect(plural[form]?.stringUnit?.value.isEmpty == false, "\"\(key)\" needs the \(language) \(form) form")
                }
            }
        }
    }

    @Test func translationsKeepTheirPlaceholders() throws {
        let catalog = try Catalog.load()
        for (key, entry) in catalog {
            let expected = Catalog.placeholders(in: key)
            for value in entry.values(for: "he") + entry.values(for: "en") {
                let found = Catalog.placeholders(in: value)
                if entry.isPlural {
                    // A plural form may spell the number out ("יום אחד"), but never adds one.
                    #expect(Set(found).isSubset(of: Set(expected)),"\"\(value)\" doesn't match \"\(key)\"")
                } else {
                    #expect(found.sorted() == expected.sorted(), "\"\(value)\" doesn't match \"\(key)\"")
                }
            }
        }
    }

    // MARK: The built app

    @Test func theAppShipsHebrew() throws {
        let hebrew = try #require(Bundle.main.path(forResource: "he", ofType: "lproj").flatMap(Bundle.init(path:)))
        #expect(hebrew.localizedString(forKey: "I ate something 🍽", value: nil, table: nil) == "אכלתי משהו 🍽")
        #expect(hebrew.localizedString(forKey: "CFBundleDisplayName", value: nil, table: "InfoPlist") == "ביס")
    }

    @Test(arguments: [(1, "🔥 יום אחד"), (2, "🔥 יומיים"), (6, "🔥 6 ימים")])
    func hebrewStreakCountsDays(days: Int, expected: String) throws {
        let hebrew = try #require(Bundle.main.path(forResource: "he", ofType: "lproj").flatMap(Bundle.init(path:)))
        let format = hebrew.localizedString(forKey: "🔥 %lld days", value: nil, table: nil)
        #expect(String(format: format, locale: Locale(identifier: "he"), days) == expected)
    }
}

/// `Bis/Localizable.xcstrings`, read straight from the source folder.
enum Catalog {
    struct Entry: Decodable {
        let localizations: [String: Localization]?

        var isPlural: Bool { localizations?.values.contains { $0.variations?.plural != nil } ?? false }

        func values(for language: String) -> [String] {
            guard let localization = localizations?[language] else { return [] }
            if let plural = localization.variations?.plural {
                return plural.values.compactMap(\.stringUnit?.value)
            }
            return localization.stringUnit.map { [$0.value] } ?? []
        }

        func isTranslated(to language: String) -> Bool {
            guard let localization = localizations?[language] else { return false }
            let units = localization.variations?.plural.map { Array($0.values) } ?? [localization]
            return !units.isEmpty && units.allSatisfy {
                $0.stringUnit?.state == "translated" && $0.stringUnit?.value.isEmpty == false
            }
        }
    }

    struct Localization: Decodable {
        let stringUnit: StringUnit?
        let variations: Variations?
    }

    struct Variations: Decodable {
        let plural: [String: Localization]?
    }

    struct StringUnit: Decodable {
        let state: String
        let value: String
    }

    private struct File: Decodable {
        let sourceLanguage: String
        let strings: [String: Entry]
    }

    static let url = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Bis/Localizable.xcstrings")

    static func load() throws -> [String: Entry] {
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        #expect(file.sourceLanguage == "en")
        return file.strings
    }

    /// The format placeholders in a string, such as `%lld` or `%@`, without positions (`%2$lld` is `%lld`).
    static func placeholders(in string: String) -> [String] {
        string.matches(of: /%(?:\d+\$)?(lld|ld|d|@|f)/).map { "%" + $0.output.1 }
    }
}

/// The keys the compiler found in the app's and the widget's Swift code.
enum CodeKeys {
    private struct StringsData: Decodable {
        struct Key: Decodable { let key: String }
        let tables: [String: [Key]]
    }

    static func load() throws -> Set<String> {
        // The Bis scheme's test action sets this to this build's intermediates folder,
        // `$(OBJROOT)/$(PROJECT_NAME).build/$(CONFIGURATION)$(EFFECTIVE_PLATFORM_NAME)`.
        let path = try #require(ProcessInfo.processInfo.environment["BIS_BUILD_INTERMEDIATES"],
                                "Run the tests with the Bis scheme, which sets BIS_BUILD_INTERMEDIATES")
        var files: [URL] = []
        for target in ["Bis", "BisWidgetExtension"] {
            let folder = URL(filePath: path).appending(path: "\(target).build")
            let found = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }
                .filter { $0.pathExtension == "stringsdata" } ?? []
            try #require(!found.isEmpty, "No extracted strings found under \(folder.path())")
            files += found
        }
        var keys = Set<String>()
        for file in files {
            let data = try JSONDecoder().decode(StringsData.self, from: Data(contentsOf: file))
            keys.formUnion(data.tables["Localizable", default: []].map(\.key))
        }
        return keys
    }
}
