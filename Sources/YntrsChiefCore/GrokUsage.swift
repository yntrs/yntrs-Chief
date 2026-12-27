import Foundation

public struct GrokUsage: Equatable, Sendable {
    public var status: String
    public var plan: String?
    public var period: String?
    public var usedPercent: Double?
    public var resetsAt: Date?
    public var partialFailure: String?

    public init(
        status: String,
        plan: String? = nil,
        period: String? = nil,
        usedPercent: Double? = nil,
        resetsAt: Date? = nil,
        partialFailure: String? = nil
    ) {
        self.status = status
        self.plan = plan
        self.period = period
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.partialFailure = partialFailure
    }

    public var isOK: Bool {
        status == "ok" && usedPercent != nil
    }
}

public enum GrokUsageParser {
    public static func parse(data: Data) -> GrokUsage? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return parse(object: object)
    }

    public static func parse(json: String) -> GrokUsage? {
        guard let data = json.data(using: .utf8) else { return nil }
        return parse(data: data)
    }

    public static func parse(object: [String: Any]) -> GrokUsage? {
        let status = (object["status"] as? String) ?? ""
        let plan = object["plan"] as? String
        let period = object["period"] as? String
        let usedPercent = doubleValue(object["usedPercent"])
        let resetsAt = parseDate(object["resetsAt"] as? String)
        let partialFailure: String?
        if object["partialFailure"] is NSNull || object["partialFailure"] == nil {
            partialFailure = nil
        } else if let text = object["partialFailure"] as? String {
            partialFailure = text
        } else {
            partialFailure = String(describing: object["partialFailure"]!)
        }

        if status.isEmpty && usedPercent == nil && plan == nil {
            return nil
        }

        return GrokUsage(
            status: status.isEmpty ? "unknown" : status,
            plan: plan,
            period: period,
            usedPercent: usedPercent,
            resetsAt: resetsAt,
            partialFailure: partialFailure
        )
    }

    public static func displayLines(for usage: GrokUsage, locale: Locale = Locale(identifier: "el_GR")) -> [String] {
        var lines: [String] = []
        if let percent = usage.usedPercent {
            let formatted = formatPercent(percent, locale: locale)
            lines.append("Χρήση Grok: \(formatted)")
        }
        var meta: [String] = []
        if let plan = usage.plan, !plan.isEmpty {
            meta.append(plan)
        }
        if let period = usage.period, !period.isEmpty {
            meta.append(periodLabel(period))
        }
        if !meta.isEmpty {
            lines.append(meta.joined(separator: " · "))
        }
        if let resetsAt = usage.resetsAt {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            lines.append("Επαναφορά: \(formatter.string(from: resetsAt))")
        }
        if let partial = usage.partialFailure, !partial.isEmpty {
            lines.append("Μερική αποτυχία χρήσης")
        }
        return lines
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let number = value as? Double { return number }
        if let number = value as? Int { return Double(number) }
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: value) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return iso.date(from: value)
    }

    private static func formatPercent(_ percent: Double, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        let number = formatter.string(from: NSNumber(value: percent)) ?? String(percent)
        return "\(number)%"
    }

    private static func periodLabel(_ period: String) -> String {
        switch period.lowercased() {
        case "weekly": return "εβδομαδιαία"
        case "monthly": return "μηνιαία"
        default: return period
        }
    }
}
