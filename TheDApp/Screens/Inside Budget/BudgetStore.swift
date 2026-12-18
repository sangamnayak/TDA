//
//  BudgetStore.swift
//  TheDApp
//
//  Holds the Budget data. It is encrypted with the user's own key (AES-GCM).
//  Only a random salt and a small "verifier" are kept to check the key; the key
//  itself lives in memory while the module is open and is never stored.
//

import SwiftUI
import CryptoKit

/// The encrypted file on disk (also erased when the app wipes everything).
enum BGFile {
    static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("budget.tdab")
    }
    static let saltKey = "budget.keySalt"
    static let verifierKey = "budget.keyVerifier"

    static func erase() {
        try? FileManager.default.removeItem(at: url)
        UserDefaults.standard.removeObject(forKey: saltKey)
        UserDefaults.standard.removeObject(forKey: verifierKey)
    }
}

@Observable
final class BudgetStore {
    private(set) var isSetUp: Bool
    private(set) var isUnlocked = false
    private(set) var data = BGData()
    private var key: SymmetricKey?

    private static let verifierText = "TDA-BUDGET-OK"

    init() {
        isSetUp = UserDefaults.standard.data(forKey: BGFile.verifierKey) != nil
    }

    // MARK: Key

    func setKey(_ text: String) throws {
        let salt = CryptoManager.randomSalt()
        let k = CryptoManager.symmetricKey(from: text, salt: salt)
        let verifier = try CryptoManager.encrypt(Self.verifierText, with: k)
        UserDefaults.standard.set(salt, forKey: BGFile.saltKey)
        UserDefaults.standard.set(verifier, forKey: BGFile.verifierKey)
        key = k
        data = BGData()
        isSetUp = true
        isUnlocked = true
        save()
    }

    /// Returns false when the key is wrong.
    func unlock(_ text: String) -> Bool {
        guard let salt = UserDefaults.standard.data(forKey: BGFile.saltKey),
              let verifier = UserDefaults.standard.data(forKey: BGFile.verifierKey) else { return false }
        let k = CryptoManager.symmetricKey(from: text, salt: salt)
        guard let check = try? CryptoManager.decrypt(verifier, with: k), check == Self.verifierText else { return false }
        key = k
        if let blob = try? Data(contentsOf: BGFile.url),
           let json = try? CryptoManager.decrypt(blob, with: k),
           let loaded = try? JSONDecoder().decode(BGData.self, from: Data(json.utf8)) {
            data = loaded
        } else {
            data = BGData()
        }
        isUnlocked = true
        return true
    }

    /// Closes Budget: the key and the data leave memory.
    func lock() { key = nil; data = BGData(); isUnlocked = false }

    /// For a forgotten key: the data cannot be recovered, so it is erased.
    func eraseEverything() {
        BGFile.erase()
        key = nil
        data = BGData()
        isSetUp = false
        isUnlocked = false
    }

    private func save() {
        guard let key,
              let json = try? JSONEncoder().encode(data),
              let blob = try? CryptoManager.encrypt(String(decoding: json, as: UTF8.self), with: key) else { return }
        try? blob.write(to: BGFile.url, options: [.atomic, .completeFileProtection])
    }

    // MARK: Summary

    /// One movement of money in or out of "my money".
    private struct Flow { let date: Date; let amount: Double }

    /// Money coming in besides the monthly amount: money borrowed, and money given earlier that came back.
    private var udhariIn: [Flow] {
        var out: [Flow] = []
        for p in data.udhari {
            if p.direction == .borrowed { out += p.entries.map { Flow(date: $0.date, amount: $0.amount) } }
            else { out += p.entries.flatMap { $0.returns }.map { Flow(date: $0.date, amount: $0.amount) } }
        }
        return out
    }
    /// Money going out through Udhari: money given, and borrowed money paid back.
    private var udhariOut: [Flow] {
        var out: [Flow] = []
        for p in data.udhari {
            if p.direction == .given { out += p.entries.map { Flow(date: $0.date, amount: $0.amount) } }
            else { out += p.entries.flatMap { $0.returns }.map { Flow(date: $0.date, amount: $0.amount) } }
        }
        return out
    }
    /// What I paid in group spends (the group's date).
    private var groupOut: [Flow] {
        data.groups.compactMap { g in
            let mine = g.people.filter { $0.isMe }.reduce(0) { $0 + $1.total }
            return mine > 0 ? Flow(date: g.date, amount: mine) : nil
        }
    }
    private var expenseOut: [Flow] { data.expenses.map { Flow(date: $0.date, amount: $0.amount) } }

    private func sum(_ flows: [Flow], month key: String) -> Double {
        flows.filter { BGMonth.key($0.date) == key }.reduce(0) { $0 + $1.amount }
    }
    private func sum(_ flows: [Flow], before key: String) -> Double {
        flows.filter { BGMonth.key($0.date) < key }.reduce(0) { $0 + $1.amount }
    }
    private func total(_ flows: [Flow]) -> Double { flows.reduce(0) { $0 + $1.amount } }

    var totalAdded: Double { data.monthly.values.reduce(0, +) + total(udhariIn) }
    var totalSpent: Double { total(expenseOut) + total(groupOut) + total(udhariOut) }
    var totalSaved: Double { totalAdded - totalSpent }

    func added(in date: Date) -> Double {
        let k = BGMonth.key(date)
        return (data.monthly[k] ?? 0) + sum(udhariIn, month: k)
    }

    func spent(in date: Date) -> Double {
        let k = BGMonth.key(date)
        return sum(expenseOut, month: k) + sum(groupOut, month: k) + sum(udhariOut, month: k)
    }

    /// Only the Daily expenses of a month.
    func expensesTotal(in date: Date) -> Double { sum(expenseOut, month: BGMonth.key(date)) }

    /// What was left over from all the earlier months, brought into this month.
    func opening(for date: Date) -> Double {
        let k = BGMonth.key(date)
        let addedBefore = data.monthly.filter { $0.key < k }.values.reduce(0, +) + sum(udhariIn, before: k)
        let spentBefore = sum(expenseOut, before: k) + sum(groupOut, before: k) + sum(udhariOut, before: k)
        return addedBefore - spentBefore
    }

    /// Where this month's money came from and went, for the summary card.
    struct Breakdown {
        var monthly = 0.0, borrowed = 0.0, returnsReceived = 0.0
        var expenses = 0.0, groups = 0.0, given = 0.0, repaid = 0.0
    }
    func breakdown(for date: Date) -> Breakdown {
        let k = BGMonth.key(date)
        var b = Breakdown()
        b.monthly = data.monthly[k] ?? 0
        b.expenses = sum(expenseOut, month: k)
        b.groups = sum(groupOut, month: k)
        for p in data.udhari {
            for e in p.entries {
                if p.direction == .borrowed, BGMonth.key(e.date) == k { b.borrowed += e.amount }
                if p.direction == .given, BGMonth.key(e.date) == k { b.given += e.amount }
                for r in e.returns where BGMonth.key(r.date) == k {
                    if p.direction == .given { b.returnsReceived += r.amount } else { b.repaid += r.amount }
                }
            }
        }
        return b
    }

    func setMonthly(_ values: [String: Double]) {
        for (k, v) in values {
            if v == 0 { data.monthly.removeValue(forKey: k) } else { data.monthly[k] = v }
        }
        save()
    }

    // MARK: Daily expenses

    func expenses(in date: Date) -> [BGExpense] {
        let k = BGMonth.key(date)
        return data.expenses.filter { BGMonth.key($0.date) == k }.sorted { $0.date > $1.date }
    }
    func add(_ e: BGExpense) { data.expenses.append(e); save() }
    func delete(_ e: BGExpense) { data.expenses.removeAll { $0.id == e.id }; save() }

    // MARK: Group spends

    /// A new group always includes me, so what I pay counts against my money.
    func add(_ g: BGGroup, myName: String) {
        var group = g
        let name = myName.trimmingCharacters(in: .whitespaces)
        group.people.insert(BGPerson(name: name.isEmpty ? "Me" : name, isMe: true), at: 0)
        data.groups.insert(group, at: 0)
        save()
    }
    func deleteGroup(_ id: UUID) { data.groups.removeAll { $0.id == id }; save() }
    func group(_ id: UUID) -> BGGroup? { data.groups.first { $0.id == id } }

    private func mutate(_ id: UUID, _ change: (inout BGGroup) -> Void) {
        guard let i = data.groups.firstIndex(where: { $0.id == id }) else { return }
        change(&data.groups[i])
        save()
    }
    func addPerson(_ name: String, to group: UUID) { mutate(group) { $0.people.append(BGPerson(name: name)) } }
    func deletePerson(_ person: UUID, in group: UUID) { mutate(group) { $0.people.removeAll { $0.id == person } } }
    func addSpend(_ s: BGSpend, person: UUID, group: UUID) {
        mutate(group) { g in
            if let i = g.people.firstIndex(where: { $0.id == person }) { g.people[i].spends.append(s) }
        }
    }
    func deleteSpend(_ s: UUID, person: UUID, group: UUID) {
        mutate(group) { g in
            if let i = g.people.firstIndex(where: { $0.id == person }) { g.people[i].spends.removeAll { $0.id == s } }
        }
    }

    // MARK: Udhari

    func people(_ d: BGDirection) -> [BGUdhariPerson] {
        data.udhari.filter { $0.direction == d }.sorted { $0.pending > $1.pending }
    }
    func udhariPerson(_ id: UUID) -> BGUdhariPerson? { data.udhari.first { $0.id == id } }

    /// Adds an entry. A person who already exists (same name, same side) gets a new line in their ledger.
    func addUdhari(name: String, direction: BGDirection, entry: BGUdhariEntry) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        if let i = data.udhari.firstIndex(where: {
            $0.direction == direction && $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
            data.udhari[i].entries.append(entry)
        } else {
            data.udhari.append(BGUdhariPerson(name: clean, direction: direction, entries: [entry]))
        }
        save()
    }
    /// Adds a return slot. It can never be more than what is still pending.
    /// Returns true when this slot completes the entry.
    @discardableResult
    func addReturn(amount: Double, date: Date, entry: UUID, person: UUID) -> Bool {
        guard let i = data.udhari.firstIndex(where: { $0.id == person }),
              let j = data.udhari[i].entries.firstIndex(where: { $0.id == entry }) else { return false }
        let remaining = data.udhari[i].entries[j].remaining
        let take = min(amount, remaining)
        guard take > 0 else { return false }
        data.udhari[i].entries[j].returns.append(BGReturn(amount: take, date: date))
        save()
        return data.udhari[i].entries[j].isCompleted
    }
    func deleteReturn(_ id: UUID, entry: UUID, person: UUID) {
        guard let i = data.udhari.firstIndex(where: { $0.id == person }),
              let j = data.udhari[i].entries.firstIndex(where: { $0.id == entry }) else { return }
        data.udhari[i].entries[j].returns.removeAll { $0.id == id }
        save()
    }
    func deleteEntry(_ entry: UUID, person: UUID) {
        guard let i = data.udhari.firstIndex(where: { $0.id == person }) else { return }
        data.udhari[i].entries.removeAll { $0.id == entry }
        if data.udhari[i].entries.isEmpty { data.udhari.remove(at: i) }
        save()
    }
    func deleteUdhariPerson(_ id: UUID) { data.udhari.removeAll { $0.id == id }; save() }
}
