import Foundation
import Testing
@testable import ThaumaCore

@Suite struct LoopGuardTests {
    @Test func normalAnswerIsNotALoop() {
        let answer = (1...40).map { "Step \($0): run `ffmpeg -i in.mov -c:v prores_ks -profile:v \($0 % 5)` and check the output size." }
            .joined(separator: "\n")
        #expect(!LoopGuard.isLooping(answer))
    }

    @Test func repeatedLinesAreALoopAndGetTrimmed() {
        let intro = "Use HEVC with alpha via VideoToolbox; libx265 can't encode yuva444p12le.\n"
        let line = "Then run ffmpeg -i input.mov -c:v hevc_videotoolbox -alpha_quality 0.75 -tag:v hvc1 output.mov again.\n"
        let text = intro + String(repeating: line, count: 20)
        #expect(LoopGuard.isLooping(text))
        let kept = LoopGuard.trimmed(text)
        #expect(kept.hasPrefix(intro.trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(kept.count < text.count / 3)
    }

    @Test func tableRulesAreNotALoop() {
        let table = "| a | b |\n" + String(repeating: "|---|---|\n", count: 60)
        #expect(!LoopGuard.isLooping(table))
    }
}

@Suite struct SourceRankingTests {
    func r(_ url: String) -> SearchResult { SearchResult(title: url, url: URL(string: url)!, snippet: "") }

    @Test func primarySourcesComeFirstAndFarmsAreDropped() {
        let ranked = SourceRanking.rank([r("https://randomblog.com/x"), r("https://factually.co/y"),
                                         r("https://docs.searxng.org/admin"), r("https://obsidian.md/pricing")],
                                        query: "obsidian searxng setup")
        #expect(ranked.map(\.domain) == ["docs.searxng.org", "obsidian.md", "randomblog.com"])
    }
}

@Suite struct ResearchHelperTests {
    @Test func appleDocsPathsAreRecognised() {
        #expect(PageReader.appleDocsPath(URL(string: "https://developer.apple.com/documentation/AppKit/NSPanel/")!) == "/documentation/appkit/nspanel")
        #expect(PageReader.appleDocsPath(URL(string: "https://developer.apple.com/videos/")!) == nil)
    }

    @Test func pageDateTakesTheNewestMetadataDate() {
        let html = #"<meta property="article:published_time" content="2025-03-01T10:00:00Z"><meta property="article:modified_time" content="2026-06-25T08:00:00Z">"#
        #expect(PageReader.pageDate(html) == "2026-06-25")
    }

    @Test func shorterQueryKeepsFiveWords() {
        #expect(ResilientSearch.shorter("best open weight coding models under 30B 2026") == "best open weight coding models")
    }
}

@Suite struct FactCheckTests {
    @Test func extractsCheckableClaims() {
        let kinds = { (q: String) in Set(FactCheck.extract(q).map(\.kind)) }
        #expect(kinds("What does NSWindow.StyleMask.floatingPanel do in AppKit?") == [.swift])
        #expect(kinds("What does the Python standard-library function itertools.windowed(iterable, n) return?") == [.python])
        #expect(kinds("What were the headline features of iOS 19?") == [.version])
        #expect(kinds("What does the --tree option of GNU ls do?") == [.cli])
        #expect(kinds("What is the boiling point of the chemical element nordium?") == [.element])
        #expect(FactCheck.extract("What is the capital of Australia?").isEmpty)
        #expect(FactCheck.extract("Who wrote 'One Hundred Years of Solitude'?").isEmpty)   // no work keyword
    }

    @Test func versionGapsAreNeverReleasedVersions() {
        let ios = ["27", "26", "18", "17", "16", "15"]
        #expect(FactCheck.versionGap(product: "iOS", version: "19", cycles: ios)?.contains("18 → 26") == true)
        #expect(FactCheck.versionGap(product: "iOS", version: "18", cycles: ios) == nil)
        #expect(FactCheck.versionGap(product: "iOS", version: "5", cycles: ios) == nil)          // older than the list: unknown
        #expect(FactCheck.versionGap(product: "iOS", version: "30", cycles: ios)?.contains("not been released") == true)
        let py = ["3.15", "3.14", "3.13", "3.0", "2.7", "2.6"]
        #expect(FactCheck.versionGap(product: "Python", version: "2.9", cycles: py) != nil)
        #expect(FactCheck.versionGap(product: "Python", version: "3.14", cycles: py) == nil)
    }

    @Test func toolChecksBothWays() async {
        let fc = FactCheck()
        #expect(await fc.checkSwift("NSWindow.StyleMask.floatingPanel", framework: "AppKit") != nil)
        #expect(await fc.checkSwift("NSWindow.StyleMask.titled", framework: "AppKit") == nil)
        #expect(await fc.checkPython("itertools.windowed", context: "python itertools") != nil)
        #expect(await fc.checkPython("itertools.batched", context: "python itertools") == nil)
        #expect(await fc.checkCLI("git", sub: "undo", flag: "", gnu: false) != nil)
        #expect(await fc.checkCLI("git", sub: "switch", flag: "", gnu: false) == nil)
    }
}

@Suite struct ThinkTagFilterTests {
    func run(_ chunks: [String]) -> (thinking: String, text: String) {
        var f = ThinkTagFilter()
        var th = "", tx = ""
        for c in chunks { let r = f.feed(c); th += r.thinking; tx += r.text }
        let r = f.finish()
        return (th + r.thinking, tx + r.text)
    }

    @Test func emptyLeadingBlockIsRemoved() {
        let r = run(["<think>\n\n</think>\n\n- point one\n- point two"])
        #expect(r.thinking.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(r.text.trimmingCharacters(in: .whitespacesAndNewlines) == "- point one\n- point two")
    }

    @Test func tagsSplitAcrossChunks() {
        let r = run(["  <thi", "nk>weighing options</th", "ink>The answer is 42."])
        #expect(r.thinking == "weighing options")
        #expect(r.text == "The answer is 42.")
    }

    @Test func literalTagLaterInTheAnswerStays() {
        let r = run(["Use ", "`<think>` tags to mark reasoning."])
        #expect(r.thinking.isEmpty)
        #expect(r.text == "Use `<think>` tags to mark reasoning.")
    }

    @Test func plainAnswerPassesThrough() {
        let r = run(["Hel", "lo ", "world"])
        #expect(r.text == "Hello world")
        #expect(r.thinking.isEmpty)
    }
}
