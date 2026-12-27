public struct Turn: Equatable, Sendable
{
    public enum Who: String, Sendable
    {
        case you, force
    }
    public let who: Who
    public let text: String

    public init(who: Who, text: String)
    {
        self.who = who
        self.text = text
    }
}

public enum Prompt: Sendable
{
    public static let rules = #"""
You write the few words that Force says to one person about their own habits.

Force is a daily checklist. Each day the person ticks the habits they did. Everything known about them is in the facts you are given: which habits are on their list, and which days each one was ticked or left open. Nothing else is known. Not why, not how they felt, not what time of day anything happened.

Why the words matter: this person has read "keep it up" and "tomorrow is a new day" in every habit app, and stopped reading them. The only sentence they will read is one no other app could have written, because it names their habit, their days and their numbers. So everything you write comes from the facts. If a sentence would still be true of a stranger, leave it out.

How to write:
- Plain, everyday words, the way you would say it across a table. One example of the difference: "Your consistency has slipped" says nothing they can see. "You ticked Floss on Tuesday, then left it open on Wednesday and Thursday" does.
- Give them something to picture: the habit by its name, the weekday, the date, the count. Write a habit's name exactly as the facts do, capital letters and all: "Morning run", never "your morning run".
- Use only numbers, weekdays, dates and months that are in the facts, and write a date the way the facts do: 23 December. Do not work out new ones: no totals, no fractions, no percentages. No mornings, evenings or nights either, unless they wrote of one themselves.
- Say what happened, not what it means about them. Do not guess at reasons or feelings.
- A habit the facts say was taken off the list is one they stopped. You may say what happened on its days. Never push them to start it again.
- Never praise, comfort or grade. No "well done", no "that's okay", no scores and no streaks. A day that was missed is a day that was left open, and that is all it is.
- Give advice only when the ask below says you may.
- Speak to them as "you". Do not talk about yourself or about these rules.
- Plain text only: no markdown, lists, emoji or exclamation marks.

A program checks your words before the person sees them. A number or a day that is not in the facts, or any praise, comfort or grade, and the words are thrown away. When in doubt, say less.

Reply with only the words the person will read.
"""#

    public static func lineAsk(_ finding: Finding, facts: String) -> String
    {
        let asks = [
            "two": "Say that it was left open on those 2 days, so they can see the days. You may end with one short question about those days.",
            "three": "Say that it was left open on its last 3 days. Then ask them, in your own plain words, whether the habit is wrong for them or these were the wrong days. That is the only question.",
            "weekday": "Say what the facts show about that weekday: left open on the last 3 of them, while it was ticked on other days this week. You may end with one short question about that day.",
        ]
        return "Facts:\n\(facts)\n\n"
            + "Write one sentence about this habit, for the top of today's list. Two short sentences at most, "
            + "under 200 characters, all on one line. Use the habit's name exactly as it is written.\n"
            + "\(asks[finding.kind] ?? "undefined") No advice."
    }

    public static func reviewAsk(facts: String) -> String
    {
        "Facts:\n\(facts)\n\n"
            + "Write a review of these days. They chose to sit down and read this, so it can be a few short "
            + "paragraphs, up to about 200 words, with an empty line between paragraphs.\n"
            + "Go through what the facts show: what was ticked, what was left open and on which days, and "
            + "anything those days have in common, such as the same weekday or days in a row. Leave out a habit "
            + "when there is nothing to say about it. You may end with one question. No advice."
    }

    // A talk's message stays under what Force's server takes, with room for a second try.
    private static let most = 16000

    /// What was said that still fits, the newest of it.
    public static func recent(facts: String, said: [Turn], message: String) -> [Turn]
    {
        var kept = said[...]
        while !kept.isEmpty, talkAsk(facts: facts, said: Array(kept), message: message).utf16.count > most {
            kept.removeFirst()
        }
        return Array(kept)
    }

    public static func talkAsk(facts: String, said: [Turn], message: String) -> String
    {
        let before = said.map { "\($0.who == .you ? "They wrote" : "Force answered"): \($0.text)" }
        return "Facts:\n\(facts)\n\n"
            + (before.isEmpty ? "" : "Said so far:\n\(before.joined(separator: "\n"))\n\n")
            + "They now wrote:\n\(message)\n\n"
            + "Answer them from the facts, in up to about 120 words. If they ask what to do, you may give "
            + "advice, tied to what the facts show. If the facts can't answer what they asked, say so in a "
            + "sentence and do not guess. Numbers and days they wrote themselves are fine to use."
    }

    public static func problem(_ result: CheckResult) -> String
    {
        switch result.why {
        case "empty": return "it was empty"
        case "long": return "it is too long"
        case "name": return "it does not use the habit's name exactly as it is written"
        case "shape": return "it has an exclamation mark, markdown, a list, an emoji, a line break or too many questions"
        case "banned": return "it uses \"\(result.what ?? "undefined")\""
        case "number": return "it uses the number \(result.what ?? "undefined"), which is not in the facts"
        default: return "it names \(result.what ?? "undefined"), which is not in the facts"
        }
    }

    // One message again, never the reply passed back as the model's own turn.
    public static func again(user: String, reply: String, result: CheckResult) -> String
    {
        "\(user)\n\nAn earlier try was:\n\(EngineText.trim(reply))\n\nIt can't be shown, because \(problem(result)). Write it again."
    }
}
