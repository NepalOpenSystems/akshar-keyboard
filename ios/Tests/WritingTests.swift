import Foundation
import Testing

struct WritingTests {
    @Test(arguments: [
        ("mero na", "mero ", "na"),
        ("मेरो ना", "मेरो ", "ना"),
        ("मेरोna", "मेरो", "na"),
        ("naमे", "na", "मे"),
        ("नेपाल। ", "नेपाल। ", ""),
        ("12", "12", ""),
        ("१२", "१२", ""),
        ("👍🏽ma", "👍🏽", "ma"),
        ("", "", ""),
    ])
    func splitsOffTheLastWord(text: String, before: String, word: String) {
        #expect(Writing(text) == Writing(before: before, word: word))
    }
}

struct SharedTests {
    @Test func oldWordsAreNotOffered() {
        Shared.leave("नमस्ते")
        #expect(Shared.spoken()?.text == "नमस्ते")
        #expect(Shared.spoken(now: .now + 11 * 60) == nil)
    }
}
