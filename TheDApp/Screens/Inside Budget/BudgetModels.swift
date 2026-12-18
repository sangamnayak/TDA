//
//  BudgetModels.swift
//  TheDApp
//
//  Data types and the "settle up" maths for the Budget module.
//

import Foundation

// MARK: - Money formatting

enum BGMoney {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "INR"
        f.locale = Locale(identifier: "en_IN")
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        return f
    }()

    static func text(_ value: Double) -> String {
        formatter.string(from: NSNumber(value: value)) ?? "₹\(value)"
    }

    /// Reads what the user typed ("1,250.50") into a number.
    static func parse(_ s: String) -> Double? {
        let cleaned = s.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        guard let v = Double(cleaned), v >= 0, v.isFinite else { return nil }
        return v
    }
}

// MARK: - Daily expenses

struct BGExpense: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var item: String
    var amount: Double
    var date: Date = Date()
}

// MARK: - Group spends

struct BGSpend: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var amount: Double
}

struct BGPerson: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var spends: [BGSpend] = []
    var isMe = false             // the account owner, added automatically to every group
    var total: Double { spends.reduce(0) { $0 + $1.amount } }

    init(name: String, isMe: Bool = false) { self.name = name; self.isMe = isMe }

    enum CodingKeys: String, CodingKey { case id, name, spends, isMe }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        spends = try c.decodeIfPresent([BGSpend].self, forKey: .spends) ?? []
        isMe = try c.decodeIfPresent(Bool.self, forKey: .isMe) ?? false
    }
}

struct BGGroup: Identifiable, Codable, Hashable {
    var id = UUID()
    var activity: String
    var date: Date
    var groupName: String
    var people: [BGPerson] = []
    var total: Double { people.reduce(0) { $0 + $1.total } }
}

/// One line of the answer: `from` pays `to` this much.
struct BGTransfer: Identifiable, Hashable {
    let id = UUID()
    let from: String
    let to: String
    let amount: Double
}

struct BGSettlement {
    struct Row: Identifiable {
        let id: UUID
        let name: String
        let paid: Double
        let balance: Double      // paid minus fair share. Positive = gets money back.
    }
    let total: Double
    let share: Double
    let rows: [Row]
    let transfers: [BGTransfer]
}

enum BGSettle {
    /// Everyone's spending is pooled and split equally. Works in whole paise so nothing drifts.
    static func calculate(_ group: BGGroup) -> BGSettlement {
        let people = group.people
        let n = people.count
        guard n > 0 else { return BGSettlement(total: 0, share: 0, rows: [], transfers: []) }

        let paid = people.map { Int(($0.total * 100).rounded()) }
        let totalP = paid.reduce(0, +)
        // Share in paise. Any leftover paise go to the first people so the books balance exactly.
        let baseShare = totalP / n
        let extra = totalP % n
        var balances: [Int] = []
        for i in 0..<n {
            let share = baseShare + (i < extra ? 1 : 0)
            balances.append(paid[i] - share)
        }

        var rows: [BGSettlement.Row] = []
        for i in 0..<n {
            rows.append(.init(id: people[i].id, name: people[i].name,
                              paid: Double(paid[i]) / 100, balance: Double(balances[i]) / 100))
        }

        // Fewest payments: the biggest debtor pays the biggest creditor, repeat.
        var debtors = balances.enumerated().filter { $0.element < 0 }.map { ($0.offset, -$0.element) }
        var creditors = balances.enumerated().filter { $0.element > 0 }.map { ($0.offset, $0.element) }
        var transfers: [BGTransfer] = []
        while !debtors.isEmpty && !creditors.isEmpty {
            debtors.sort { $0.1 > $1.1 }
            creditors.sort { $0.1 > $1.1 }
            let pay = min(debtors[0].1, creditors[0].1)
            transfers.append(BGTransfer(from: people[debtors[0].0].name,
                                        to: people[creditors[0].0].name,
                                        amount: Double(pay) / 100))
            debtors[0].1 -= pay
            creditors[0].1 -= pay
            if debtors[0].1 == 0 { debtors.removeFirst() }
            if creditors[0].1 == 0 { creditors.removeFirst() }
        }
        return BGSettlement(total: Double(totalP) / 100, share: Double(totalP) / 100 / Double(n),
                            rows: rows, transfers: transfers)
    }
}

// MARK: - Udhari

enum BGDirection: String, Codable, CaseIterable, Identifiable {
    case given, borrowed
    var id: String { rawValue }
    var title: String { self == .given ? "Have given" : "Borrowed" }
}

/// One slot of money coming back (a part payment).
struct BGReturn: Identifiable, Codable, Hashable {
    var id = UUID()
    var amount: Double
    var date: Date
}

struct BGUdhariEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var amount: Double
    var reason: String
    var date: Date
    var returns: [BGReturn] = []

    init(amount: Double, reason: String, date: Date) {
        self.amount = amount; self.reason = reason; self.date = date
    }

    // Older saved data had a single "returnedAt" date. It is turned into one full return.
    enum CodingKeys: String, CodingKey { case id, amount, reason, date, returns, returnedAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        amount = try c.decode(Double.self, forKey: .amount)
        reason = try c.decode(String.self, forKey: .reason)
        date = try c.decode(Date.self, forKey: .date)
        returns = try c.decodeIfPresent([BGReturn].self, forKey: .returns) ?? []
        if returns.isEmpty, let old = try c.decodeIfPresent(Date.self, forKey: .returnedAt) {
            returns = [BGReturn(amount: amount, date: old)]
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(amount, forKey: .amount)
        try c.encode(reason, forKey: .reason)
        try c.encode(date, forKey: .date)
        try c.encode(returns, forKey: .returns)
    }

    var returned: Double { returns.reduce(0) { $0 + $1.amount } }
    var remaining: Double { max(((amount - returned) * 100).rounded() / 100, 0) }
    /// Completes by itself once the slots add up to the full amount.
    var isCompleted: Bool { remaining <= 0 }
    var completedAt: Date? { isCompleted ? returns.map(\.date).max() : nil }
    var progress: Double { amount > 0 ? min(returned / amount, 1) : 0 }
}

struct BGUdhariPerson: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var direction: BGDirection
    var entries: [BGUdhariEntry] = []
    var total: Double { entries.reduce(0) { $0 + $1.amount } }
    var returned: Double { entries.reduce(0) { $0 + $1.returned } }
    var pending: Double { entries.reduce(0) { $0 + $1.remaining } }
}

// MARK: - Everything, in one encrypted file

struct BGData: Codable {
    var monthly: [String: Double] = [:]      // "2026-12" -> amount added that month
    var expenses: [BGExpense] = []
    var groups: [BGGroup] = []
    var udhari: [BGUdhariPerson] = []
}

enum BGMonth {
    static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }
    static func key(year: Int, month: Int) -> String { String(format: "%04d-%02d", year, month) }
    static func start(_ date: Date) -> Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: date)) ?? date
    }
}
