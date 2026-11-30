import Foundation

/// A tiny single-pass tokenizer for code blocks: keywords, strings, comments, numbers, types and
/// call sites for ~15 common languages. Not a parser; it aims for "looks right at a glance",
/// runs in O(n), and allocates one segment array. Unknown languages get strings/numbers only.
public enum SyntaxHighlighter {
    public enum Kind: Sendable, Hashable { case plain, keyword, string, comment, number, type, call }

    public struct Segment: Sendable, Hashable {
        public let text: String
        public let kind: Kind
    }

    struct Spec {
        var keywords: Set<String> = []
        var lineComments: [String] = []
        var blockComment: (open: String, close: String)?
        var quotes: Set<Character> = ["\"", "'"]
        var capitalizedTypes = false
    }

    static func spec(for language: String?) -> Spec {
        let lang = (language ?? "").lowercased()
        func kw(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
        switch lang {
        case "swift":
            return Spec(keywords: kw("actor any as associatedtype async await break case catch class continue default defer deinit do else enum extension fallthrough false fileprivate final for func guard if import in init inout internal is lazy let mutating nil nonisolated open operator override private protocol public repeat rethrows return self Self some static struct subscript super switch throw throws true try typealias var weak where while sending consuming borrowing"),
                        lineComments: ["//"], blockComment: ("/*", "*/"), capitalizedTypes: true)
        case "python", "py":
            return Spec(keywords: kw("and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return True try while with yield match case self"),
                        lineComments: ["#"], capitalizedTypes: true)
        case "javascript", "js", "jsx", "typescript", "ts", "tsx", "mjs":
            return Spec(keywords: kw("async await break case catch class const continue debugger default delete do else enum export extends false finally for from function if implements import in instanceof interface let new null of private protected public readonly return static super switch this throw true try type typeof undefined var void while yield as keyof satisfies"),
                        lineComments: ["//"], blockComment: ("/*", "*/"), quotes: ["\"", "'", "`"], capitalizedTypes: true)
        case "json", "jsonc":
            return Spec(keywords: kw("true false null"), lineComments: lang == "jsonc" ? ["//"] : [], quotes: ["\""])
        case "bash", "sh", "zsh", "shell", "console", "fish":
            return Spec(keywords: kw("if then else elif fi for while until do done case esac in function return local export source alias echo exit set unset readonly shift trap cd sudo"),
                        lineComments: ["#"])
        case "go", "golang":
            return Spec(keywords: kw("break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var nil true false iota"),
                        lineComments: ["//"], blockComment: ("/*", "*/"), quotes: ["\"", "'", "`"], capitalizedTypes: true)
        case "rust", "rs":
            return Spec(keywords: kw("as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while"),
                        lineComments: ["//"], blockComment: ("/*", "*/"), capitalizedTypes: true)
        case "c", "h", "cpp", "c++", "cc", "hpp", "objc", "objective-c", "objectivec", "cs", "csharp", "c#":
            return Spec(keywords: kw("auto break case char class const constexpr continue default delete do double else enum extern false float for goto if inline int long namespace new nullptr private protected public return short signed sizeof static struct switch template this throw true try typedef typename union unsigned using virtual void volatile while bool include define ifdef ifndef endif var string override readonly async await"),
                        lineComments: ["//"], blockComment: ("/*", "*/"), capitalizedTypes: true)
        case "java", "kotlin", "kt", "scala":
            return Spec(keywords: kw("abstract break case catch class const continue default do else enum extends final finally for fun if implements import in interface is it null object override package private protected public return static super switch this throw throws true false try val var void when while data sealed suspend"),
                        lineComments: ["//"], blockComment: ("/*", "*/"), capitalizedTypes: true)
        case "ruby", "rb":
            return Spec(keywords: kw("alias and begin break case class def defined? do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield require attr_accessor"),
                        lineComments: ["#"], capitalizedTypes: true)
        case "sql":
            return Spec(keywords: kw("select from where and or not insert into values update set delete create table drop alter index join left right inner outer on group by order having limit offset as distinct union all null is in like between case when then else end primary key references with SELECT FROM WHERE AND OR NOT INSERT INTO VALUES UPDATE SET DELETE CREATE TABLE DROP ALTER INDEX JOIN LEFT RIGHT INNER OUTER ON GROUP BY ORDER HAVING LIMIT OFFSET AS DISTINCT UNION ALL NULL IS IN LIKE BETWEEN CASE WHEN THEN ELSE END PRIMARY KEY REFERENCES WITH"),
                        lineComments: ["--"], blockComment: ("/*", "*/"))
        case "yaml", "yml", "toml":
            return Spec(keywords: kw("true false null yes no"), lineComments: ["#"])
        case "css", "scss", "less":
            return Spec(keywords: kw("important media import from to"), lineComments: lang == "css" ? [] : ["//"], blockComment: ("/*", "*/"))
        case "html", "xml", "svg", "vue":
            return Spec(blockComment: ("<!--", "-->"), quotes: ["\""])
        default:
            return Spec()
        }
    }

    public static func highlight(_ code: String, language: String?) -> [Segment] {
        let spec = spec(for: language)
        let chars = Array(code)
        var segments: [Segment] = []
        var plain = ""
        var i = 0

        func flushPlain() {
            if !plain.isEmpty { segments.append(Segment(text: plain, kind: .plain)); plain = "" }
        }
        func emit(_ from: Int, _ to: Int, _ kind: Kind) {
            flushPlain()
            segments.append(Segment(text: String(chars[from..<to]), kind: kind))
        }
        func matches(_ s: String, at i: Int) -> Bool {
            let p = Array(s)
            guard i + p.count <= chars.count else { return false }
            return Array(chars[i..<(i + p.count)]) == p
        }
        func isIdent(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }

        while i < chars.count {
            let c = chars[i]
            if let lc = spec.lineComments.first(where: { matches($0, at: i) }) {
                _ = lc
                var j = i
                while j < chars.count, chars[j] != "\n" { j += 1 }
                emit(i, j, .comment); i = j; continue
            }
            if let bc = spec.blockComment, matches(bc.open, at: i) {
                var j = i + bc.open.count
                while j < chars.count, !matches(bc.close, at: j) { j += 1 }
                j = min(chars.count, j + bc.close.count)
                emit(i, j, .comment); i = j; continue
            }
            if spec.quotes.contains(c) {
                var j = i + 1
                while j < chars.count, chars[j] != c {
                    if chars[j] == "\\" { j += 1 }
                    // Single/double-quoted strings end at the line; backtick strings may span lines.
                    if j < chars.count, chars[j] == "\n", c != "`" { break }
                    j += 1
                }
                j = min(chars.count, j + 1)
                emit(i, j, .string); i = j; continue
            }
            if c.isNumber, i == 0 || !isIdent(chars[i - 1]) {
                var j = i
                while j < chars.count, chars[j].isHexDigit || "xXoObB._".contains(chars[j]) { j += 1 }
                emit(i, j, .number); i = j; continue
            }
            if c.isLetter || c == "_" || c == "@" || c == "#" || c == "$" {
                var j = i + 1
                while j < chars.count, isIdent(chars[j]) || (c == "#" && chars[j] == "!") { j += 1 }
                let wordStart = (c == "@" || c == "#" || c == "$") ? i + 1 : i
                let word = String(chars[wordStart..<j])
                let kind: Kind
                if spec.keywords.contains(word) || spec.keywords.contains(String(chars[i..<j])) {
                    kind = .keyword
                } else if c == "@" || c == "#" {
                    kind = spec.keywords.isEmpty ? .plain : .keyword  // attributes / directives
                } else if spec.capitalizedTypes, c.isUppercase {
                    kind = .type
                } else if j < chars.count, chars[j] == "(", !spec.keywords.isEmpty {
                    kind = .call
                } else {
                    kind = .plain
                }
                if kind == .plain { plain += String(chars[i..<j]) } else { emit(i, j, kind) }
                i = j; continue
            }
            plain.append(c)
            i += 1
        }
        flushPlain()
        return segments
    }
}
