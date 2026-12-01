import Testing
@testable import CozyCore

@Suite struct SpriteTextTests {
    @Test func parsesIndicesAndTransparency() throws {
        let sprite = try SpriteText.parse(["a.", ".b"], key: ["a": 1, "b": 2])
        #expect(sprite.width == 2)
        #expect(sprite.height == 2)
        #expect(sprite.pixels == [1, 0, 0, 2])
    }

    @Test func rejectsRaggedRows() {
        #expect(throws: SpriteText.Failure.ragged(row: 1)) {
            try SpriteText.parse(["aa", "a"], key: ["a": 1])
        }
    }

    @Test func rejectsEmpty() {
        #expect(throws: SpriteText.Failure.empty) {
            try SpriteText.parse([], key: ["a": 1])
        }
    }

    @Test func rejectsUnknownCharacters() {
        #expect(throws: SpriteText.Failure.unknown("x", row: 0, column: 1)) {
            try SpriteText.parse(["ax"], key: ["a": 1])
        }
    }

    @Test func rejectsMoreThanSixtyFour() {
        // The man's baked sheets are up to 40 × 38, so the side is 64; a grid written by hand stays far smaller.
        #expect(throws: Never.self) { try SpriteText.parse([String(repeating: "a", count: 64)], key: ["a": 1]) }
        let wide = [String(repeating: "a", count: 65)]
        #expect(throws: SpriteText.Failure.tooLarge) {
            try SpriteText.parse(wide, key: ["a": 1])
        }
        let tall = Array(repeating: "a", count: 65)
        #expect(throws: SpriteText.Failure.tooLarge) {
            try SpriteText.parse(tall, key: ["a": 1])
        }
    }

    @Test func rejectsIndexZeroOrAboveThirtyOne() {
        #expect(throws: SpriteText.Failure.badIndex("a")) {
            try SpriteText.parse(["a"], key: ["a": 0])
        }
        #expect(throws: SpriteText.Failure.badIndex("a")) {
            try SpriteText.parse(["a"], key: ["a": 32])
        }
    }
}
