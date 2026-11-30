import FermiumCore
import Testing

@Suite struct CopyTests {
    @Test func oneSentencePerLineWithNoFinalFullStop() {
        #expect(Copy.lines("Prints files. Every page prints.") == "Prints files\nEvery page prints")
        #expect(Copy.lines("Queue name or display name.") == "Queue name or display name")
    }

    @Test func keepsDotsThatAreNotSentenceEnds() {
        #expect(Copy.lines("Listens on 127.0.0.1. Send the token.") == "Listens on 127.0.0.1\nSend the token")
        #expect(Copy.lines("countdown: prints. review: waits.") == "countdown: prints. review: waits")
        #expect(Copy.lines("Set in Peel Good Inc. Settings.") == "Set in Peel Good Inc. Settings")
        #expect(Copy.lines("Returns ok while Peel Good Inc.") == "Returns ok while Peel Good Inc.")
    }

    @Test func replacesDashes() {
        #expect(Copy.lines("One \u{2014} two") == "One, two")
        #expect(Copy.lines("1\u{2013}2") == "1-2")
    }

    @Test func keepsExistingLines() {
        #expect(Copy.lines("One.\nTwo.") == "One\nTwo")
    }
}
