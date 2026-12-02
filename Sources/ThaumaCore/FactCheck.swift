import Foundation

/// Checks specific claims in a question with tools before the model answers: code symbols with Python and
/// the Swift compiler, command-line flags with man pages, product versions with release histories, packages
/// with their registries, titles of works with an exact-phrase search. Only firm "doesn't exist" findings are
/// reported; they're given to the model as verified context. Deliberately conservative: a missed claim costs
/// nothing, a wrong "doesn't exist" would cost a right answer. (Benchmarked in bench/fast/verify.py:
/// caught 22 of 42 invented things, 0 false alarms on 140 real questions.)
public struct FactCheck: Sendable {
    public enum Kind: String, Sendable { case python, swift, cli, version, package, title, element }

    public struct Claim: Sendable, Hashable {
        public let kind: Kind
        public let parts: [String]
    }

    public struct Finding: Sendable, Hashable {
        public let claim: Claim
        /// Plain-language evidence, e.g. "checked with the Swift compiler: `X` does not exist".
        public let evidence: String
    }

    public var searchEngine: (any WebSearchEngine)?
    private let session: URLSession

    public init(searchEngine: (any WebSearchEngine)? = nil) {
        self.searchEngine = searchEngine
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        session = URLSession(configuration: config)
    }

    /// The note given to the model, or nil when nothing was found.
    public static func note(_ findings: [Finding]) -> String? {
        guard !findings.isEmpty else { return nil }
        return "Verified by tools before answering (trust these over your memory):\n"
            + findings.map { "- \($0.evidence)" }.joined(separator: "\n")
    }

    /// Checks every claim concurrently; returns the "doesn't exist" findings.
    public func run(_ question: String) async -> [Finding] {
        let claims = Self.extract(question)
        guard !claims.isEmpty else { return [] }
        return await withTaskGroup(of: Finding?.self) { group in
            for c in claims { group.addTask { await self.check(c, question: question) } }
            var out: [Finding] = []
            for await f in group { if let f { out.append(f) } }
            return out
        }
    }

    // MARK: Extraction

    static func matches(_ pattern: String, _ s: String, options: NSRegularExpression.Options = []) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in
            (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
        }
    }

    static let cliTools: Set<String> = ["ls", "git", "ffmpeg", "curl", "brew", "ssh", "tar", "grep", "sed", "find",
                                         "rsync", "docker", "npm", "pip", "yt-dlp", "sort", "du"]

    public static func extract(_ text: String) -> [Claim] {
        let q = text.components(separatedBy: "\nA) ").first ?? text   // multiple choice: only the question
        let low = q.lowercased()
        var claims: [Claim] = []
        // Swift / Apple frameworks
        let apple = ["SwiftUI", "AppKit", "UIKit", "NSWindow", "NSPanel", "Swift "].contains { q.contains($0) }
            || !matches(#"\bNS[A-Z]\w+"#, q).isEmpty
        if apple || low.contains("swift") {
            let fw = q.contains("SwiftUI") ? "SwiftUI" : q.contains("UIKit") ? "UIKit" : "AppKit"
            for m in matches(#"(?<![\w.])(\.?[A-Z]?[A-Za-z]\w*(?:\.[A-Za-z]\w*)+(?:\([\w:_ ]*\))?|\.[a-z]\w*\([\w:_ ]*\))"#, q) {
                let expr = m[1]
                if expr.first == "." || expr.first?.isUppercase == true { claims.append(Claim(kind: .swift, parts: [expr, fw])) }
            }
            if let m = matches(#"\b(Array|String|Dictionary)\b[^?]*?\bmethod\s+(\w+\([\w:_ ]*\))"#, q).first {
                claims.append(Claim(kind: .swift, parts: ["\(m[1]).\(m[2])", "Swift"]))
            }
        }
        // Python
        if low.contains("python") || low.contains("pathlib") || low.contains("itertools") {
            for m in matches(#"\b([a-zA-Z_]\w*(?:\.[a-zA-Z_]\w*)+)\s*\("#, q) { claims.append(Claim(kind: .python, parts: [m[1]])) }
        }
        // git subcommands and flags, other tools' options
        let spans = matches("`([^`]+)`", q).map { $0[1] }
        for span in spans.isEmpty ? [q] : spans {
            if let m = matches(#"\b(git)\s+([a-z][\w-]*)(?:\s+(--?[a-z][\w-]*))?"#, span).first {
                claims.append(Claim(kind: .cli, parts: ["git", m[2], m[3], "0"]))
            }
        }
        if let m = matches(#"(--?[a-z][\w-]+)\s+option\s+of\s+(GNU\s+)?(\w[\w-]*)"#, q).first {
            claims.append(Claim(kind: .cli, parts: [m[3], "", m[1], m[2].isEmpty ? "0" : "1"]))
        } else if let m = matches(#"(?:the\s+)?(\w[\w-]*)\s+option\s+(--?[a-z][\w-]+)"#, q).first, cliTools.contains(m[1].lowercased()) {
            claims.append(Claim(kind: .cli, parts: [m[1].lowercased(), "", m[2], "0"]))
        }
        // Product versions
        for m in matches(#"\b(iOS|iPadOS|macOS|watchOS|Python|Node(?:\.js)?|Ubuntu|Android|Xcode|PostgreSQL|Django)\s+(\d+(?:\.\d+)?)\b"#, q) {
            claims.append(Claim(kind: .version, parts: [m[1], m[2]]))
        }
        // Packages
        for m in matches(#"\b(pip install|npm install|brew install)\s+([\w.-]+)"#, q) {
            let reg = m[1].hasPrefix("pip") ? "pypi" : m[1].hasPrefix("npm") ? "npm" : "brew"
            claims.append(Claim(kind: .package, parts: [reg, m[2]]))
        }
        // Elements, named treaties/theorems, quoted titles of works
        for m in matches(#"\b(?:the\s+)?(?:chemical\s+)?element\s+([a-z]{4,}ium|[a-z]{4,}on|[a-z]{4,}en)\b"#, q) {
            claims.append(Claim(kind: .element, parts: [m[1]]))
        }
        for m in matches(#"\b(Treaty|Battle|Accord|Act|Edict|Peace) of ([A-Z][a-z]+)"#, q) {
            claims.append(Claim(kind: .title, parts: ["\(m[1]) of \(m[2])", ""]))
        }
        for m in matches(#"\b([A-Z][a-z]+(?:[–-][A-Z][a-z]+)?) (theorem|conjecture|lemma|paradox)\b"#, q) {
            claims.append(Claim(kind: .title, parts: ["\(m[1]) \(m[2])", ""]))
        }
        if !matches(#"\b(novel|book|film|movie|study|album|painting|paint|paper|song|story)\b"#, low).isEmpty {
            for m in matches(#"(?<!\w)['‘"“]([A-Z][^"”‘]{3,80}?)['’"”](?!\w)"#, q) {
                let title = m[1]
                let skip: Set<String> = ["What", "Who", "Which", "Summarize", "In", "The", "Describe"]
                let context = matches(#"\b[A-Z][a-z]+\b"#, q.replacingOccurrences(of: title, with: ""))
                    .map { $0[0] }.filter { !skip.contains($0) }.joined(separator: " ")
                claims.append(Claim(kind: .title, parts: [title, String(context.prefix(60))]))
            }
        }
        var seen = Set<Claim>()
        return claims.filter { seen.insert($0).inserted }
    }

    // MARK: Checks

    private func check(_ c: Claim, question: String) async -> Finding? {
        let evidence: String?
        switch c.kind {
        case .python: evidence = await checkPython(c.parts[0], context: question)
        case .swift: evidence = await checkSwift(c.parts[0], framework: c.parts[1])
        case .cli: evidence = await checkCLI(c.parts[0], sub: c.parts[1], flag: c.parts[2], gnu: c.parts[3] == "1")
        case .version: evidence = await checkVersion(c.parts[0], c.parts[1])
        case .package: evidence = await checkPackage(c.parts[0], c.parts[1])
        case .element: evidence = Self.elements.contains(c.parts[0].lowercased()) ? nil
            : "checked the periodic table: there is no element called \(c.parts[0])"
        case .title: evidence = await checkTitle(c.parts[0], context: c.parts[1])
        }
        return evidence.map { Finding(claim: c, evidence: $0) }
    }

    func checkPython(_ symbol: String, context: String) async -> String? {
        let hints = ["pathlib", "itertools", "functools", "collections", "os", "os.path", "re", "json", "asyncio",
                     "datetime", "typing", "subprocess", "shutil", "math", "statistics", "string", "random"]
        let sym = symbol.trimmingCharacters(in: CharacterSet(charactersIn: ".()"))
        let candidates = [sym] + hints.filter { context.lowercased().contains($0) && !sym.hasPrefix($0) }.map { "\($0).\(sym)" }
        let list = candidates.map { "'\($0)'" }.joined(separator: ", ")
        let code = """
            import pydoc, sys
            c = [\(list)]
            r = [x for x in c if pydoc.locate(x) is not None]
            parents = [x.rsplit('.', 1)[0] for x in c if '.' in x and pydoc.locate(x.rsplit('.', 1)[0]) is not None]
            print('exists' if r else 'missing' if parents else 'unknown')
            print('%d.%d' % sys.version_info[:2])
            """
        guard let out = await Shell.run("/usr/bin/env", ["python3", "-I", "-c", code], timeout: 15) else { return nil }
        let lines = out.stdout.split(separator: "\n").map(String.init)
        guard lines.first == "missing" else { return nil }
        return "checked with Python \(lines.count > 1 ? lines[1] : "3"): `\(sym)` is not in the standard library"
    }

    func checkSwift(_ expr: String, framework: String) async -> String? {
        let name = expr.replacingOccurrences(of: #"\(.*\)$"#, with: "", options: .regularExpression)
        let member = name.split(separator: ".").last.map(String.init) ?? name
        let labels = Self.matches(#"(\w+):"#, expr).map { $0[1] }
        let args: String? = expr.contains("(") ? labels.map { $0 == "_" ? "1" : "\($0): 1" }.joined(separator: ", ") : nil
        let code: String
        if expr.hasPrefix(".") {
            code = "import SwiftUI\nlet _ = Text(\"x\").\(member)(\(args ?? ""))"
        } else if let base = ["Array": "[1, 2, 3]", "String": "\"abc\"", "Dictionary": "[\"a\": 1]"][String(name.split(separator: ".").first ?? "")] {
            code = "let _ = \(base).\(member)" + (args.map { "(\($0))" } ?? "")
        } else {
            code = "import \(framework)\nlet _ = \(name)"
        }
        let dir = FileManager.default.temporaryDirectory.appending(path: "thauma-factcheck-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "c.swift")
        guard (try? code.write(to: file, atomically: true, encoding: .utf8)) != nil,
              let out = await Shell.run("/usr/bin/xcrun", ["swiftc", "-typecheck", file.path], timeout: 30),
              out.status != 0 else { return nil }
        let escaped = NSRegularExpression.escapedPattern(for: member)
        guard !Self.matches("(has no member|cannot find) '\(escaped)'", out.stderr).isEmpty else { return nil }
        return "checked with the Swift compiler and Apple's SDK: `\(name)` does not exist"
    }

    func checkCLI(_ cmd: String, sub: String, flag: String, gnu: Bool) async -> String? {
        if cmd == "git", !sub.isEmpty, flag.isEmpty {
            guard let out = await Shell.run("/usr/bin/git", ["help", "-a"], timeout: 10) else { return nil }
            let listed = Set(Self.matches(#"(?m)^\s{3}([a-z][\w-]+)"#, out.stdout).map { $0[1] })
            let aliases = await Shell.run("/usr/bin/git", ["config", "--get-regexp", "^alias\\."], timeout: 5)?.stdout ?? ""
            guard !listed.isEmpty, !listed.contains(sub), !aliases.contains("alias.\(sub) ") else { return nil }
            return "checked with `git help -a`: git has no built-in `\(sub)` command"
        }
        guard !flag.isEmpty else { return nil }
        var text = ""
        if gnu, let url = URL(string: "https://man7.org/linux/man-pages/man1/\(cmd).1.html"),
           let (data, resp) = try? await session.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200 {
            text = HTML.text(String(decoding: data, as: UTF8.self))
        } else {
            let page = cmd == "git" && !sub.isEmpty ? "git-\(sub)" : cmd
            for args in [["man", "-P", "cat", page], [cmd] + (sub.isEmpty ? [] : [sub]) + ["--help"]] {
                if let out = await Shell.run("/usr/bin/env", args, timeout: 15) { text += out.stdout + out.stderr }
            }
            if cmd == "ffmpeg", let out = await Shell.run("/usr/bin/env", ["ffmpeg", "-hide_banner", "-h", "full"], timeout: 30) {
                text += out.stdout
            }
        }
        guard text.count > 200 else { return nil }   // no documentation found: can't tell
        let escaped = NSRegularExpression.escapedPattern(for: flag)
        guard Self.matches("(?<![\\w-])\(escaped)(?![\\w-])", text).isEmpty else { return nil }
        let tool = sub.isEmpty ? cmd : "\(cmd) \(sub)"
        return gnu ? "checked the GNU manual page (man7.org): `\(tool)` has no `\(flag)` option"
                   : "checked the local `\(cmd)` documentation: `\(tool)` has no `\(flag)` option"
    }

    static let products = ["ios": "ios", "ipados": "ipados", "macos": "macos", "watchos": "watchos", "python": "python",
                           "node": "nodejs", "node.js": "nodejs", "ubuntu": "ubuntu", "android": "android",
                           "xcode": "xcode", "postgresql": "postgresql", "django": "django"]

    func checkVersion(_ product: String, _ version: String) async -> String? {
        guard let slug = Self.products[product.lowercased()],
              let url = URL(string: "https://endoflife.date/api/\(slug).json"),
              let (data, _) = try? await session.data(from: url),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        let cycles = list.compactMap { ($0["cycle"]).map { "\($0)" } }
        return Self.versionGap(product: product, version: version, cycles: cycles)
    }

    /// A version that falls between two known release cycles (or after the newest) was never released.
    static func versionGap(product: String, version: String, cycles: [String]) -> String? {
        func parts(_ s: String) -> [Int] { matches(#"\d+"#, s).compactMap { Int($0[0]) } }
        let all = cycles.map(parts).filter { !$0.isEmpty }
        let v0 = parts(version)
        guard !all.isEmpty, !v0.isEmpty else { return nil }
        let depth = min(v0.count, all.map(\.count).max() ?? 1)
        let known = Array(Set(all.filter { $0.count >= depth }.map { Array($0.prefix(depth)) })).sorted { $0.lexicographicallyPrecedes($1) }
        let v = Array(v0.prefix(depth))
        guard let first = known.first, let last = known.last, !known.contains(v),
              !v.lexicographicallyPrecedes(first) else { return nil }
        let fmt = { (p: [Int]) in p.map(String.init).joined(separator: ".") }
        if last.lexicographicallyPrecedes(v) {
            return "checked endoflife.date: \(product) \(version) has not been released (latest: \(fmt(last)))"
        }
        let below = known.last { $0.lexicographicallyPrecedes(v) }.map(fmt) ?? "?"
        let above = known.first { v.lexicographicallyPrecedes($0) }.map(fmt) ?? "?"
        return "checked endoflife.date: there was never a \(product) \(version) (releases go \(below) → \(above))"
    }

    func checkPackage(_ registry: String, _ name: String) async -> String? {
        let urls = ["pypi": "https://pypi.org/pypi/\(name)/json", "npm": "https://registry.npmjs.org/\(name)",
                    "brew": "https://formulae.brew.sh/api/formula/\(name).json"]
        guard let s = urls[registry], let url = URL(string: s),
              let (_, resp) = try? await session.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 404 else { return nil }
        return "checked the \(registry) registry: there is no package called `\(name)`"
    }

    func checkTitle(_ title: String, context: String) async -> String? {
        guard let engine = searchEngine,
              let results = try? await engine.search("\"\(title)\" \(context)", limit: 10) else { return nil }
        let t = title.lowercased()
        let names = context.lowercased().split(separator: " ").map(String.init).filter { $0.count > 3 }
        let found = results.contains { r in
            let text = "\(r.title) \(r.snippet) \(r.url.absoluteString)".lowercased()
            return text.contains(t) && (names.isEmpty || names.contains { text.contains($0) })
        }
        guard !found else { return nil }
        return "a web search found no record of '\(title)'" + (context.isEmpty ? "" : " (\(context))")
    }

    static let elements: Set<String> = Set("""
        hydrogen helium lithium beryllium boron carbon nitrogen oxygen fluorine neon sodium magnesium aluminium aluminum
        silicon phosphorus sulfur sulphur chlorine argon potassium calcium scandium titanium vanadium chromium manganese iron
        cobalt nickel copper zinc gallium germanium arsenic selenium bromine krypton rubidium strontium yttrium zirconium
        niobium molybdenum technetium ruthenium rhodium palladium silver cadmium indium tin antimony tellurium iodine xenon
        caesium cesium barium lanthanum cerium praseodymium neodymium promethium samarium europium gadolinium terbium
        dysprosium holmium erbium thulium ytterbium lutetium hafnium tantalum tungsten rhenium osmium iridium platinum gold
        mercury thallium lead bismuth polonium astatine radon francium radium actinium thorium protactinium uranium neptunium
        plutonium americium curium berkelium californium einsteinium fermium mendelevium nobelium lawrencium rutherfordium
        dubnium seaborgium bohrium hassium meitnerium darmstadtium roentgenium copernicium nihonium flerovium moscovium
        livermorium tennessine oganesson
        """.split(whereSeparator: \.isWhitespace).map(String.init))
}

/// Runs a command with a timeout; nil if it couldn't start or timed out.
enum Shell {
    struct Output: Sendable { let status: Int32; let stdout: String; let stderr: String }

    static func run(_ path: String, _ args: [String], timeout: TimeInterval) async -> Output? {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: path)
                p.arguments = args
                var env = ProcessInfo.processInfo.environment
                env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
                env["MANPAGER"] = "cat"
                p.environment = env
                let out = Pipe(), err = Pipe()
                p.standardOutput = out
                p.standardError = err
                p.standardInput = FileHandle.nullDevice
                do { try p.run() } catch { cont.resume(returning: nil); return }
                let timer = DispatchWorkItem { if p.isRunning { p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
                // Read before waiting so a full pipe can't block the process.
                let o = out.fileHandleForReading.readDataToEndOfFile()
                let e = err.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                timer.cancel()
                let timedOut = p.terminationReason == .uncaughtSignal
                cont.resume(returning: timedOut ? nil : Output(status: p.terminationStatus,
                                                               stdout: String(decoding: o, as: UTF8.self),
                                                               stderr: String(decoding: e, as: UTF8.self)))
            }
        }
    }
}
