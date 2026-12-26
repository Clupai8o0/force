import Foundation

public enum Fallback: Sendable
{
    public static func line(_ record: EngineRecord, _ finding: Finding) -> String
    {
        let dates = Days.join(finding.days.map(Days.long))
        if finding.kind == "two" {
            return "\(finding.name) was left open on its last 2 days: \(dates)."
        }
        if finding.kind == "weekday" {
            let dayName = Days.weekday(finding.days.first ?? record.today)
            return "\(finding.name) was left open on the last 3 \(dayName)s: \(Days.join(finding.days.map(Days.short)))."
        }
        let oldest = finding.days.first ?? record.today
        let question = Days.number(record.today) - Days.number(oldest) > 7
            ? "Is the habit wrong, or is the day wrong?"
            : "Is the habit wrong, or is this week wrong?"
        return "\(finding.name) was left open on its last 3 days: \(dates). \(question)"
    }

    public static func review(_ record: EngineRecord, span: Int) -> String?
    {
        Findings.reviewFacts(record, span: span).map { $0.components(separatedBy: "\n").dropFirst().joined(separator: "\n") }
    }
}
