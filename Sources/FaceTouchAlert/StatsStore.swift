import Foundation

/// Counts touches per day in UserDefaults.
struct StatsStore {
    private let key = "touchCountsByDay"
    private let defaults = UserDefaults.standard

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var counts: [String: Int] {
        get { defaults.dictionary(forKey: key) as? [String: Int] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: key) }
    }

    @discardableResult
    func recordTouch(at date: Date = Date()) -> Int {
        let day = Self.formatter.string(from: date)
        var all = counts
        all[day, default: 0] += 1
        counts = all
        return all[day]!
    }

    func count(daysAgo: Int) -> Int {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        return counts[Self.formatter.string(from: date)] ?? 0
    }

    var today: Int { count(daysAgo: 0) }
    var yesterday: Int { count(daysAgo: 1) }
    var last7Days: Int { (0..<7).reduce(0) { $0 + count(daysAgo: $1) } }
}
