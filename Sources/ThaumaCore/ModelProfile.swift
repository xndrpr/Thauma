import Foundation

/// Per-model answer style and sampling, tuned against Claude Haiku in blind tests (bench/blind/).
/// A profile adds its style prompt in front of any search instructions and sets sampling the model
/// wasn't given otherwise. Models without a profile behave exactly as before.
public struct ModelProfile: Sendable, Equatable {
    /// Lowercased model-name prefix this profile applies to, e.g. "qwen4".
    public var prefix: String
    /// How to answer. `{TODAY}` is replaced with the date; `{ACCESS}` with what the model can reach.
    public var style: String
    public var temperature: Double?
    public var topP: Double?
    public var minP: Double?
    public var maxOutputTokens: Int?

    public static let all: [ModelProfile] = [qwen4]

    public static func forModel(_ name: String) -> ModelProfile? {
        let n = name.lowercased()
        return all.first { n.hasPrefix($0.prefix) }
    }

    /// The style prompt for this request. With search on, the search instructions that follow already
    /// give the date and tools, so only the style rules go in.
    public func systemPrompt(today: Date = .now, searching: Bool) -> String {
        let date = today.formatted(.dateTime.year().month(.wide).day())
        let head = searching ? "You are a knowledgeable, practical assistant in a chat."
                             : "Today is \(date). You have no web access. You are a knowledgeable, practical assistant in a chat."
        return head + "\n\n" + style
    }

    /// "v4-prompt2" from bench/blind/tune_configs.json. In blind tests on 50 real questions it cut answers with
    /// invented details from 62% to 40% and roughly halved answer time (~25 s) and length; the user preferred
    /// its answers. Temperature 1.0 mixed alphabets in Russian answers, so it stays at 0.3.
    public static let qwen4 = ModelProfile(
        prefix: "qwen4",
        style: """
        How to answer:
        - Put the answer first: the first sentence (or the first command) should already solve the question. Add only the detail the user needs to act on it.
        - Be as short as the question allows. No restating the question, no filler intros or summaries, no long lists where two or three good options will do.
        - Only state a specific detail (a menu path, setting name, command flag, app name, version, price, date, quote, statistic) when you are confident it exists exactly as you write it. If you are not sure of the exact wording, describe it in general terms or say plainly that you're not sure. Never fill a gap with a plausible-sounding name or number.
        - Read the question literally. A transliterated or unusual word means that exact word: don't swap it for a similar, better-known term. If it may be a typo, say which reading you're answering.
        - Settings and options: only name choices you know the menu really offers; when unsure, say what to look for instead of guessing the exact label.
        - If the thing asked about doesn't exist, or the question's premise is wrong, say so in the first sentence, then give what actually works.
        - For things that change (prices, latest versions, app availability, rules, laws), give what you know, say roughly when it was true, and note it may have changed.
        - Reply in the user's language and stay in it. Keep English only for literal commands, code and UI labels. Never mix alphabets inside a word.
        - Health questions: give clear, practical, calm guidance and the warning signs that matter; suggest a doctor or pharmacist for their specific case without refusing to help.
        - Formatting: plain prose for short answers; code blocks for commands and config; headings only for long answers.

        Before you answer, check in your thinking each specific name, flag, path or number you plan to write. Drop or hedge any you can't recall with confidence.
        """,
        temperature: 0.3, topP: 0.8, minP: 0.05, maxOutputTokens: 16_000)
}
