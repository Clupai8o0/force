import Foundation

public enum Notes
{
    public static func words(_ ask: Ask, why: String?) -> String?
    {
        guard let why, why != "nothing" else {
            return nil
        }
        var sentences = [ask == .talk ? "No answer." : "From your record."]
        if why == "no key" {
            sentences.append("No key yet. Add one in Settings.")
        } else {
            for part in why.components(separatedBy: ", ") {
                guard let colon = part.range(of: ": ") else {
                    continue
                }
                let name = String(part[..<colon.lowerBound])
                let word = String(part[colon.upperBound...])
                let shown = name == "claude" ? "Claude" : (name == "gpt" ? "GPT" : name)
                let phrase: String
                switch word {
                case "auth": phrase = "the key was refused."
                case "pay": phrase = "the account has no credit."
                case "limit": phrase = "too many requests just now."
                case "down": phrase = "couldn't be reached."
                case "timeout": phrase = "took too long."
                case "refused": phrase = "wouldn't answer."
                case "cut": phrase = "ran out of room."
                case "empty": phrase = "sent back nothing."
                case "check": phrase = "its words didn't pass the check."
                default:
                    phrase = word.hasPrefix("check ") ? "its words didn't pass the check." : "didn't take the request."
                }
                sentences.append("\(shown): \(phrase)")
            }
        }
        return sentences.joined(separator: " ")
    }
}
