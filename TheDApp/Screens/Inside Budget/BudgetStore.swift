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

    static let verifierText = "TDA-BUDGET-OK"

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
        generateMonthlyBills()
        return true
    }

    /// Closes Budget: the key and the data leave memory.
    func lock() { key = nil; data = BGData(); isUnlocked = false }

    // MARK: Backup

    /// The sealed data as it is on disk, ready to export. Needs no key.
    func exportFile() throws -> Data {
        guard let salt = UserDefaults.standard.data(forKey: BGFile.saltKey),
              let verifier = UserDefaults.standard.data(forKey: BGFile.verifierKey) else {
            throw BudgetTransferError.nothingToExport
        }
        let sealed = (try? Data(contentsOf: BGFile.url)) ?? Data()
        return try BudgetTransfer.pack(.init(salt: salt, verifier: verifier, sealed: sealed))
    }

    /// Installs a backup (the caller has already checked the key with BudgetTransfer.check) and opens it.
    func install(_ p: BudgetTransfer.Package, keyText: String) -> Bool {
        UserDefaults.standard.set(p.salt, forKey: BGFile.saltKey)
        UserDefaults.standard.set(p.verifier, forKey: BGFile.verifierKey)
        if p.sealed.isEmpty { try? FileManager.default.removeItem(at: BGFile.url) }
        else { try? p.sealed.write(to: BGFile.url, options: [.atomic, .completeFileProtection]) }
        isSetUp = true
        return unlock(keyText)
    }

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
    /// Bills that have been paid (the date and time the amount was saved).
    private var billOut: [Flow] {
        data.bills.flatMap { $0.items }.flatMap { $0.records }.compactMap { r in
            guard let amount = r.amount, let at = r.paidAt else { return nil }
            return Flow(date: at, amount: amount)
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

    /// Other income used for spending (moved into the month's money).
    private var incomeUsedIn: [Flow] { data.incomeUses.map { Flow(date: $0.date, amount: $0.amount) } }

    /// "Added" is only the fixed monthly income entered in the Money added sheet.
    var totalAdded: Double { data.monthly.values.reduce(0, +) }
    var totalSpent: Double { total(expenseOut) + total(groupOut) + total(udhariOut) + total(billOut) }

    /// Other income is a reserve. It only counts in your spending money once it is used.
    var totalOtherIncome: Double { data.income.reduce(0) { $0 + $1.amount } }
    var totalIncomeUsed: Double { total(incomeUsedIn) }
    var otherIncomeLeft: Double { max(totalOtherIncome - totalIncomeUsed, 0) }
    func incomeUsed(in date: Date) -> Double { sum(incomeUsedIn, month: BGMonth.key(date)) }

    /// Everything that came in (monthly, other income used, borrowed money, money returned) minus everything spent.
    var totalSaved: Double { totalAdded + totalIncomeUsed + total(udhariIn) - totalSpent }

    func added(in date: Date) -> Double { data.monthly[BGMonth.key(date)] ?? 0 }

    /// What is left of this month's money: opening + everything that came in this month - spent.
    func left(for date: Date) -> Double {
        let k = BGMonth.key(date)
        return opening(for: date) + added(in: date) + sum(incomeUsedIn, month: k) + sum(udhariIn, month: k) - spent(in: date)
    }

    /// How much more money than is left in that month this spend needs. 0 means there is enough.
    func shortfall(for amount: Double, on date: Date) -> Double {
        guard amount > 0 else { return 0 }
        let short = amount - max(left(for: date), 0)
        return short > 0.005 ? (short * 100).rounded() / 100 : 0
    }

    /// Moves money from Other income into the month of `date`. Returns the amount moved.
    @discardableResult
    func useOtherIncome(_ amount: Double, on date: Date) -> Double {
        let take = min(amount, otherIncomeLeft)
        guard take > 0 else { return 0 }
        data.incomeUses.append(BGIncomeUse(amount: take, date: date))
        save()
        return take
    }
    func delete(_ u: BGIncomeUse) { data.incomeUses.removeAll { $0.id == u.id }; save() }
    func incomeUseList() -> [BGIncomeUse] { data.incomeUses.sorted { $0.date > $1.date } }

    func spent(in date: Date) -> Double {
        let k = BGMonth.key(date)
        return sum(expenseOut, month: k) + sum(groupOut, month: k) + sum(udhariOut, month: k) + sum(billOut, month: k)
    }

    /// Only the Daily expenses of a month.
    func expensesTotal(in date: Date) -> Double { sum(expenseOut, month: BGMonth.key(date)) }

    /// What was left over from all the earlier months, brought into this month.
    func opening(for date: Date) -> Double {
        let k = BGMonth.key(date)
        let addedBefore = data.monthly.filter { $0.key < k }.values.reduce(0, +) + sum(incomeUsedIn, before: k) + sum(udhariIn, before: k)
        let spentBefore = sum(expenseOut, before: k) + sum(groupOut, before: k) + sum(udhariOut, before: k) + sum(billOut, before: k)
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

    // MARK: Other income

    func incomeList() -> [BGIncome] { data.income.sorted { $0.date > $1.date } }
    func add(_ i: BGIncome) { data.income.append(i); save() }
    func delete(_ i: BGIncome) { data.income.removeAll { $0.id == i.id }; save() }

    // MARK: Billing

    var unpaidBillCount: Int { data.bills.reduce(0) { $0 + $1.unpaidCount } }
    func bill(_ id: UUID) -> BGBill? { data.bills.first { $0.id == id } }
    func item(_ id: UUID, in bill: UUID) -> BGBillItem? { self.bill(bill)?.items.first { $0.id == id } }

    private func mutateBill(_ id: UUID, _ change: (inout BGBill) -> Void) {
        guard let i = data.bills.firstIndex(where: { $0.id == id }) else { return }
        change(&data.bills[i])
        save()
    }
    private func mutateItem(_ item: UUID, in bill: UUID, _ change: (inout BGBillItem) -> Void) {
        mutateBill(bill) { b in
            if let j = b.items.firstIndex(where: { $0.id == item }) { change(&b.items[j]) }
        }
    }

    // Bills (kinds)
    func addBill(title: String, symbol: String) { data.bills.append(BGBill(title: title, symbol: symbol)); save() }
    func updateBill(_ id: UUID, title: String, symbol: String) {
        mutateBill(id) { $0.title = title; $0.symbol = symbol }
    }
    func deleteBill(_ id: UUID) { data.bills.removeAll { $0.id == id }; save() }

    // Items (places, vehicles...)
    func addItem(to bill: UUID, name: String, detail: String, auto: Bool) {
        mutateBill(bill) {
            $0.items.append(BGBillItem(name: name, detail: detail, autoMonthly: auto,
                                       lastAutoMonth: BGMonth.key(Date())))
        }
    }
    func updateItem(_ item: UUID, in bill: UUID, name: String, detail: String) {
        mutateItem(item, in: bill) { $0.name = name; $0.detail = detail }
    }
    func deleteItem(_ item: UUID, in bill: UUID) {
        mutateBill(bill) { $0.items.removeAll { $0.id == item } }
    }
    /// Turning it ON starts from this month, so old months are not filled in.
    func setAutoBill(item: UUID, in bill: UUID, on: Bool) {
        mutateItem(item, in: bill) { $0.autoMonthly = on; $0.lastAutoMonth = BGMonth.key(Date()) }
    }

    /// Makes a new unpaid bill for every month that has started since the last time (the 1st of each month).
    /// Runs when Budget opens and when the Billing screens appear.
    func generateMonthlyBills(now: Date = Date()) {
        let current = BGMonth.key(now)
        var changed = false
        for i in data.bills.indices {
            for j in data.bills[i].items.indices {
                var it = data.bills[i].items[j]
                if it.lastAutoMonth >= current { continue }
                if it.autoMonthly {
                    var m = BGMonth.adding(months: 1, to: BGMonth.date(fromKey: it.lastAutoMonth))
                    while BGMonth.key(m) <= current {
                        if !it.records.contains(where: { BGMonth.key($0.period) == BGMonth.key(m) }) {
                            it.records.append(BGBillRecord(period: m))
                        }
                        m = BGMonth.adding(months: 1, to: m)
                    }
                }
                it.lastAutoMonth = current
                data.bills[i].items[j] = it
                changed = true
            }
        }
        if changed { save() }
    }

    /// Saves an amount with its date and time. Editing changes that record. Adding fills
    /// an unpaid bill of the same month if there is one, otherwise makes a new record.
    func savePayment(bill: UUID, item: UUID, record: UUID?, amount: Double, at date: Date) {
        mutateItem(item, in: bill) { it in
            if let record, let k = it.records.firstIndex(where: { $0.id == record }) {
                it.records[k].amount = amount
                it.records[k].paidAt = date
            } else if let k = it.records.firstIndex(where: { !$0.isPaid && BGMonth.key($0.period) == BGMonth.key(date) }) {
                it.records[k].amount = amount
                it.records[k].paidAt = date
            } else {
                it.records.append(BGBillRecord(period: BGMonth.start(date), amount: amount, paidAt: date))
            }
        }
    }
    func deleteRecord(_ record: UUID, item: UUID, bill: UUID) {
        mutateItem(item, in: bill) { $0.records.removeAll { $0.id == record } }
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
