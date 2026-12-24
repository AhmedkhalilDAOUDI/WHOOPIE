import XCTest
@testable import Strand

final class AppLanguageTests: XCTestCase {
    /// English is the only supported language, so no other one may reach the built app or its bundles.
    func testBuiltAppContainsOnlyEnglish() throws {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Bundle.main.bundleURL, includingPropertiesForKeys: nil))
        // The test bundle and Xcode's own test frameworks are copied into the host app; they are not ours.
        let languages = Set(files.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "lproj" && !$0.path.contains(".xctest/") && !$0.path.contains(".framework/") }
            .map { $0.deletingPathExtension().lastPathComponent })
        XCTAssertEqual(languages.subtracting(["Base"]), ["en"])
    }

    func testWordsAreEnglishWhateverTheRegion() {
        XCTAssertEqual(AppLanguage.activeLocale.language.languageCode?.identifier, "en")
    }
}
