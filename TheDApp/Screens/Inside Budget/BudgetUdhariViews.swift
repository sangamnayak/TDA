//
//  BudgetUdhariViews.swift
//  TheDApp
//
//  Udhari: money you have given and money you have borrowed. Each entry can be paid
//  back in slots (part payments). When the slots add up to the full amount, the entry
//  completes by itself.
//

import SwiftUI

private func plain(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v) }

// MARK: - Udhari screen

struct BudgetUdhariScreen: View {
    let store: BudgetStore
    @State private var tab: BGDirection = .given
    @State private var showAdd = false
    @State private var selected: BGID?

    var body: some View {
        let people = store.people(tab)
        VStack(spacing: 0) {
            BGHeader(title: "Udhari")

            VStack(spacing: 12) {
                Picker("Type", selection: $tab) {
                    ForEach(BGDirection.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                BGBox {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tab == .given ? "You will get" : "You have to pay")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(BGMoney.text(people.reduce(0) { $0 + $1.pending }))
                                .font(.title2.bold())
                                .foregroundStyle(tab == .given ? .green : .red)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Returned so far").font(.caption).foregroundStyle(.secondary)
                            Text(BGMoney.text(people.reduce(0) { $0 + $1.returned })).font(.headline)
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)

            if people.isEmpty {
                BGEmptyState(icon: "arrow.left.arrow.right",
                             title: tab == .given ? "Nobody owes you" : "You don't owe anyone",
                             message: "Tap Add Person below.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(people) { p in
                            BGCard(icon: "person.fill", color: BGColor.udhari, title: p.name,
                                   subtitle: "\(p.entries.count) \(p.entries.count == 1 ? "entry" : "entries") · returned \(BGMoney.text(p.returned))",
                                   actions: [BGAction(title: "Delete", icon: "trash", role: .destructive) {
                                       store.deleteUdhariPerson(p.id); Haptics.unchecked()
                                   }]) {
                                if p.pending > 0 {
                                    Text("\(BGMoney.text(p.pending)) pending")
                                        .font(.headline.monospacedDigit())
                                        .foregroundStyle(tab == .given ? .green : .red)
                                } else {
                                    Label("Settled", systemImage: "checkmark.circle.fill")
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                                }
                            }
                            .onTapGesture { selected = BGID(id: p.id) }
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom)
                }
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Add Person") { showAdd = true }
            }
            .padding()
        }
        .bgScreen()
        .sheet(isPresented: $showAdd) { BudgetAddUdhariSheet(store: store, direction: tab) }
        .navigationDestination(item: $selected) { BudgetUdhariPersonView(store: store, personID: $0.id) }
    }
}

// MARK: - Add person / entry

struct BudgetAddUdhariSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    @State var direction: BGDirection
    var fixedName: String? = nil

    @State private var name = ""
    @State private var reason = ""
    @State private var amount = ""
    @State private var date = Date()
    @State private var showShort = false

    init(store: BudgetStore, direction: BGDirection, fixedName: String? = nil) {
        self.store = store
        self._direction = State(initialValue: direction)
        self.fixedName = fixedName
    }

    private var finalName: String { (fixedName ?? name).trimmingCharacters(in: .whitespaces) }
    private var valid: Bool { !finalName.isEmpty && (BGMoney.parse(amount) ?? 0) > 0 }

    /// Giving money takes it out of my money, so check there is enough.
    private func attempt() {
        if direction == .given, store.shortfall(for: BGMoney.parse(amount) ?? 0, on: date) > 0 { showShort = true }
        else { save() }
    }

    private func save() {
        store.addUdhari(name: finalName, direction: direction,
                        entry: BGUdhariEntry(amount: BGMoney.parse(amount) ?? 0,
                                             reason: reason.trimmingCharacters(in: .whitespaces),
                                             date: date))
        Haptics.adding(); Sounds.adding()
        dismiss()
    }

    var body: some View {
        NavigationStack {
            Form {
                if fixedName == nil {
                    Picker("Type", selection: $direction) {
                        ForEach(BGDirection.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField("Person's name", text: $name)
                } else {
                    LabeledContent("Person", value: fixedName ?? "")
                }
                TextField("Reason", text: $reason)
                TextField("Amount (₹)", text: $amount).keyboardType(.decimalPad)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Section {} footer: {
                    Text(direction == .given
                         ? "This amount is taken out of your money for that date's month."
                         : "This amount is added to your money for that date's month.")
                }
            }
            .shortfallAlert(store: store, isPresented: $showShort, amount: BGMoney.parse(amount) ?? 0,
                            date: date, proceed: save)
            .navigationTitle(direction == .given ? "Money given" : "Money borrowed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { attempt() }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - One person's ledger

struct BudgetUdhariPersonView: View {
    let store: BudgetStore
    let personID: UUID

    @State private var showAddEntry = false
    @State private var returnTarget: ReturnTarget?

    private struct ReturnTarget: Identifiable { let id: UUID }   // entry id

    private var person: BGUdhariPerson? { store.udhariPerson(personID) }

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: person?.name ?? "Person")

            if let person {
                let given = person.direction == .given
                ScrollView {
                    LazyVStack(spacing: 12) {
                        BGBox {
                            VStack(alignment: .leading, spacing: 8) {
                                row(given ? "Total given" : "Total borrowed", BGMoney.text(person.total))
                                row("Returned", BGMoney.text(person.returned))
                                row("Pending", BGMoney.text(person.pending))
                            }
                        }
                        BGSectionTitle(text: "History")
                        ForEach(person.entries.sorted { $0.date > $1.date }) { e in
                            entryCard(e, person: person)
                        }
                    }
                    .padding()
                }
            } else {
                BGEmptyState(icon: "person", title: "Person not found", message: "")
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Add Entry") { showAddEntry = true }
            }
            .padding()
        }
        .bgScreen()
        .sheet(isPresented: $showAddEntry) {
            if let person {
                BudgetAddUdhariSheet(store: store, direction: person.direction, fixedName: person.name)
            }
        }
        .sheet(item: $returnTarget) { target in
            BudgetAddReturnSheet(store: store, personID: personID, entryID: target.id)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold)
        }
        .font(.subheadline)
    }

    private func entryCard(_ e: BGUdhariEntry, person: BGUdhariPerson) -> some View {
        let given = person.direction == .given
        return BGCard(
            icon: given ? "arrow.up.right" : "arrow.down.left",
            color: e.isCompleted ? .green : BGColor.udhari,
            title: BGMoney.text(e.amount),
            subtitle: [e.reason, e.date.formatted(date: .abbreviated, time: .omitted)]
                .filter { !$0.isEmpty }.joined(separator: " · "),
            actions: [BGAction(title: "Delete", icon: "trash", role: .destructive) {
                store.deleteEntry(e.id, person: personID); Haptics.unchecked()
            }]
        ) {
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: e.progress).tint(e.isCompleted ? .green : .accentColor)
                Text("Returned \(BGMoney.text(e.returned)) of \(BGMoney.text(e.amount))")
                    .font(.caption).foregroundStyle(.secondary)

                ForEach(e.returns.sorted { $0.date < $1.date }) { r in
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.turn.down.left").foregroundStyle(.green)
                        Text(r.date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline)
                        Spacer()
                        Text(BGMoney.text(r.amount)).font(.subheadline.monospacedDigit())
                        Button {
                            store.deleteReturn(r.id, entry: e.id, person: personID); Haptics.unchecked()
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Delete this return")
                    }
                }

                if e.isCompleted {
                    Label("Completed\(e.completedAt.map { " on " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "")",
                          systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                } else {
                    Button {
                        Haptics.selection()
                        returnTarget = ReturnTarget(id: e.id)
                    } label: {
                        Label(given ? "Add return received" : "Add payment made", systemImage: "plus.circle")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }
}

// MARK: - Add a return slot

struct BudgetAddReturnSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    let personID: UUID
    let entryID: UUID

    @State private var amount = ""
    @State private var date = Date()
    @State private var showShort = false

    private var entry: BGUdhariEntry? { store.udhariPerson(personID)?.entries.first { $0.id == entryID } }
    private var remaining: Double { entry?.remaining ?? 0 }
    private var value: Double? { BGMoney.parse(amount) }
    private var valid: Bool { (value ?? 0) > 0 && (value ?? 0) <= remaining + 0.005 }

    /// Paying back borrowed money takes it out of my money, so check there is enough.
    private var isRepaying: Bool { store.udhariPerson(personID)?.direction == .borrowed }

    private func attempt() {
        if isRepaying, store.shortfall(for: value ?? 0, on: date) > 0 { showShort = true } else { save() }
    }

    private func save() {
        let done = store.addReturn(amount: value ?? 0, date: date, entry: entryID, person: personID)
        if done { Haptics.completed(); Sounds.completed() } else { Haptics.adding(); Sounds.adding() }
        dismiss()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Pending", value: BGMoney.text(remaining))
                    TextField("Amount (₹)", text: $amount).keyboardType(.decimalPad)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                } footer: {
                    if let v = value, v > remaining + 0.005 {
                        Text("That is more than the pending amount.").foregroundStyle(.red)
                    } else {
                        Text("A part payment is fine. When the slots add up to the full amount, this entry completes by itself. Money received is added to your money for that date's month; money you pay back is taken out.")
                    }
                }
                Section {
                    Button("Fill the full pending amount") { amount = plain(remaining) }
                }
            }
            .shortfallAlert(store: store, isPresented: $showShort, amount: value ?? 0, date: date, proceed: save)
            .navigationTitle("Add return")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { attempt() }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
            }
            .onAppear { if amount.isEmpty { amount = plain(remaining) } }
        }
        .presentationDetents([.medium])
    }
}
