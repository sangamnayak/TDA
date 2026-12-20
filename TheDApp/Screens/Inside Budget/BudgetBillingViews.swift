//
//  BudgetBillingViews.swift
//  TheDApp
//
//  Billing has three levels:
//    Bill (title + symbol), e.g. "Electricity Bill" or "Vehicle maintenance"
//      -> Items inside it, e.g. each home or shop connection, or each vehicle
//           -> Amounts with a date and time (editable, deletable)
//  On the 1st of every month each item gets a new unpaid bill (red), unless its ON/OFF switch is off.
//

import SwiftUI

private let billTimeFormat = Date.FormatStyle(date: .abbreviated, time: .shortened)

private func unpaidLabel(_ n: Int) -> String { n == 1 ? "Not paid" : "\(n) not paid" }

// MARK: - Level 1: all bills

struct BudgetBillingScreen: View {
    let store: BudgetStore
    @State private var showAdd = false
    @State private var billToEdit: BGBill?
    @State private var billToDelete: BGBill?
    @State private var selected: BGID?

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: "Billing")

            if store.data.bills.isEmpty {
                BGEmptyState(icon: "doc.text", title: "No bills yet",
                             message: "Create a bill like Electricity Bill or Vehicle maintenance. Inside it you add each place or vehicle.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if store.unpaidBillCount > 0 {
                            Label("\(store.unpaidBillCount) not paid",
                                  systemImage: "exclamationmark.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(store.data.bills) { b in
                            BGCard(icon: b.symbol, color: b.unpaidCount > 0 ? .red : BGColor.billing,
                                   title: b.title,
                                   subtitle: b.items.isEmpty ? "No items yet"
                                   : "\(b.items.count) item\(b.items.count == 1 ? "" : "s")",
                                   actions: [
                                       BGAction(title: "Edit", icon: "pencil") { billToEdit = b },
                                       BGAction(title: "Delete", icon: "trash", role: .destructive) { billToDelete = b }
                                   ],
                                   tint: b.unpaidCount > 0 ? .red : nil) {
                                if b.unpaidCount > 0 {
                                    Label(unpaidLabel(b.unpaidCount), systemImage: "exclamationmark.circle.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.red)
                                }
                            }
                            .onTapGesture { selected = BGID(id: b.id) }
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding()
                }
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Create Bill") { showAdd = true }
            }
            .padding()
        }
        .bgScreen()
        .onAppear { store.generateMonthlyBills() }
        .sheet(isPresented: $showAdd) { BudgetBillSheet(store: store, existing: nil) }
        .sheet(item: $billToEdit) { BudgetBillSheet(store: store, existing: $0) }
        .alert("Delete this bill?", isPresented: Binding(get: { billToDelete != nil },
                                                         set: { if !$0 { billToDelete = nil } }),
               presenting: billToDelete) { b in
            Button("Delete", role: .destructive) { store.deleteBill(b.id); Haptics.unchecked() }
            Button("Cancel", role: .cancel) {}
        } message: { b in
            Text("“\(b.title)” with all its items and amounts will be deleted.")
        }
        .navigationDestination(item: $selected) { BudgetBillView(store: store, billID: $0.id) }
    }
}

// MARK: - Create / edit a bill (title + symbol)

struct BudgetBillSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    let existing: BGBill?

    @State private var title: String
    @State private var symbol: String

    init(store: BudgetStore, existing: BGBill?) {
        self.store = store
        self.existing = existing
        _title = State(initialValue: existing?.title ?? "")
        _symbol = State(initialValue: existing?.symbol ?? "doc.text.fill")
    }

    private var valid: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. Electricity Bill", text: $title)
                } header: {
                    Text("Title")
                } footer: {
                    Text("After creating it, open it and add each place or vehicle it covers.")
                }
                Section("Symbol") {
                    SymbolPicker(selection: $symbol)
                }
            }
            .navigationTitle(existing == nil ? "Create Bill" : "Edit Bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Create" : "Save") {
                        let t = title.trimmingCharacters(in: .whitespaces)
                        if let existing { store.updateBill(existing.id, title: t, symbol: symbol) }
                        else { store.addBill(title: t, symbol: symbol) }
                        Haptics.adding(); Sounds.adding()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
            }
        }
    }
}

// MARK: - Level 2: the items inside a bill

struct BudgetBillView: View {
    let store: BudgetStore
    let billID: UUID

    @State private var showAdd = false
    @State private var itemToEdit: BGBillItem?
    @State private var itemToDelete: BGBillItem?
    @State private var selected: BGID?

    private var bill: BGBill? { store.bill(billID) }

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: bill?.title ?? "Bill")

            if let bill {
                if bill.items.isEmpty {
                    BGEmptyState(icon: bill.symbol, title: "No items yet",
                                 message: "Tap Add Item below. For example each home or shop connection, or each vehicle.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(bill.items) { it in
                                BGCard(icon: bill.symbol, color: it.unpaidCount > 0 ? .red : BGColor.billing,
                                       title: it.name,
                                       subtitle: it.detail,
                                       actions: [
                                           BGAction(title: "Edit", icon: "pencil") { itemToEdit = it },
                                           BGAction(title: "Delete", icon: "trash", role: .destructive) { itemToDelete = it }
                                       ],
                                       tint: it.unpaidCount > 0 ? .red : nil) {
                                    if it.unpaidCount > 0 {
                                        Label(unpaidLabel(it.unpaidCount), systemImage: "exclamationmark.circle.fill")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.red)
                                    } else {
                                        Text("Total paid \(BGMoney.text(it.paidTotal))")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                .onTapGesture { selected = BGID(id: it.id) }
                                .accessibilityAddTraits(.isButton)
                            }
                        }
                        .padding()
                    }
                }
            } else {
                BGEmptyState(icon: "doc.text", title: "Bill not found", message: "")
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Add Item") { showAdd = true }
            }
            .padding()
        }
        .bgScreen()
        .onAppear { store.generateMonthlyBills() }
        .sheet(isPresented: $showAdd) { BudgetBillItemSheet(store: store, billID: billID, existing: nil) }
        .sheet(item: $itemToEdit) { BudgetBillItemSheet(store: store, billID: billID, existing: $0) }
        .alert("Delete this item?", isPresented: Binding(get: { itemToDelete != nil },
                                                         set: { if !$0 { itemToDelete = nil } }),
               presenting: itemToDelete) { it in
            Button("Delete", role: .destructive) { store.deleteItem(it.id, in: billID); Haptics.unchecked() }
            Button("Cancel", role: .cancel) {}
        } message: { it in
            Text("“\(it.name)” and all its amounts will be deleted.")
        }
        .navigationDestination(item: $selected) { BudgetBillItemView(store: store, billID: billID, itemID: $0.id) }
    }
}

// MARK: - Add / edit an item

struct BudgetBillItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    let billID: UUID
    let existing: BGBillItem?

    @State private var name: String
    @State private var detail: String
    @State private var auto = true

    init(store: BudgetStore, billID: UUID, existing: BGBillItem?) {
        self.store = store
        self.billID = billID
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _detail = State(initialValue: existing?.detail ?? "")
    }

    private var valid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g. Home, Shop, Activa)", text: $name)
                    TextField("Details (e.g. consumer number, vehicle number)", text: $detail)
                }
                if existing == nil {
                    Section {
                        Toggle("Make a bill every month", isOn: $auto)
                    } footer: {
                        Text("ON: a new unpaid bill appears on the 1st of every month. You can change this later inside the item.")
                    }
                }
            }
            .navigationTitle(existing == nil ? "Add Item" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Add" : "Save") {
                        let n = name.trimmingCharacters(in: .whitespaces)
                        let d = detail.trimmingCharacters(in: .whitespaces)
                        if let existing { store.updateItem(existing.id, in: billID, name: n, detail: d) }
                        else { store.addItem(to: billID, name: n, detail: d, auto: auto) }
                        Haptics.adding(); Sounds.adding()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Level 3: one item's monthly bills and amounts

struct BudgetBillItemView: View {
    let store: BudgetStore
    let billID: UUID
    let itemID: UUID

    @State private var sheet: RecordSheet?
    @State private var recordToDelete: BGBillRecord?

    private struct RecordSheet: Identifiable {
        let id = UUID()
        let recordID: UUID?          // nil = add a new amount
    }

    private var item: BGBillItem? { store.item(itemID, in: billID) }

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: item?.name ?? "Item")

            if let item {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        BGBox {
                            VStack(alignment: .leading, spacing: 10) {
                                if !item.detail.isEmpty {
                                    Text(item.detail).font(.subheadline).foregroundStyle(.secondary)
                                    Divider()
                                }
                                Toggle(isOn: Binding(get: { item.autoMonthly },
                                                     set: { store.setAutoBill(item: itemID, in: billID, on: $0); Haptics.selection() })) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Make a bill every month").font(.subheadline.weight(.semibold))
                                        Text(item.autoMonthly
                                             ? "A new unpaid bill appears on the 1st of each month."
                                             : "Off. Add amounts yourself.")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Divider()
                                HStack {
                                    Text("Not paid").foregroundStyle(.secondary)
                                    Spacer()
                                    Text("\(item.unpaidCount)").fontWeight(.semibold)
                                        .foregroundStyle(item.unpaidCount > 0 ? .red : .primary)
                                }
                                .font(.subheadline)
                                HStack {
                                    Text("Total paid").foregroundStyle(.secondary)
                                    Spacer()
                                    Text(BGMoney.text(item.paidTotal)).fontWeight(.semibold)
                                }
                                .font(.subheadline)
                            }
                        }

                        BGSectionTitle(text: "Bills")
                        if item.records.isEmpty {
                            Text("Tap Add Amount below to save the first amount.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(item.records.sorted(by: Self.newestFirst)) { r in
                            recordCard(r)
                        }
                    }
                    .padding()
                }
            } else {
                BGEmptyState(icon: "doc.text", title: "Item not found", message: "")
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Add Amount") { sheet = RecordSheet(recordID: nil) }
            }
            .padding()
        }
        .bgScreen()
        .onAppear { store.generateMonthlyBills() }
        .sheet(item: $sheet) {
            BudgetBillRecordSheet(store: store, billID: billID, itemID: itemID, recordID: $0.recordID)
        }
        .alert("Delete this entry?", isPresented: Binding(get: { recordToDelete != nil },
                                                          set: { if !$0 { recordToDelete = nil } }),
               presenting: recordToDelete) { r in
            Button("Delete", role: .destructive) {
                store.deleteRecord(r.id, item: itemID, bill: billID); Haptics.unchecked()
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes it from the list and from your spent money.")
        }
    }

    private static func newestFirst(_ a: BGBillRecord, _ b: BGBillRecord) -> Bool {
        if a.period != b.period { return a.period > b.period }
        return (a.paidAt ?? .distantFuture) > (b.paidAt ?? .distantFuture)
    }

    private func recordCard(_ r: BGBillRecord) -> some View {
        let month = r.period.formatted(.dateTime.month(.wide).year())
        return Group {
            if let amount = r.amount, let at = r.paidAt {
                BGCard(icon: "checkmark.circle.fill", color: .green,
                       title: BGMoney.text(amount),
                       subtitle: "\(month) · paid \(at.formatted(billTimeFormat))",
                       actions: [
                           BGAction(title: "Edit", icon: "pencil") { sheet = RecordSheet(recordID: r.id) },
                           BGAction(title: "Delete", icon: "trash", role: .destructive) { recordToDelete = r }
                       ])
            } else {
                BGCard(icon: "exclamationmark.circle.fill", color: .red,
                       title: month,
                       subtitle: "Not paid. Tap to add the amount.",
                       actions: [
                           BGAction(title: "Add amount", icon: "plus") { sheet = RecordSheet(recordID: r.id) },
                           BGAction(title: "Delete", icon: "trash", role: .destructive) { recordToDelete = r }
                       ],
                       tint: .red)
            }
        }
        .onTapGesture { sheet = RecordSheet(recordID: r.id) }
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Add / edit an amount (date and time are saved with it)

struct BudgetBillRecordSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    let billID: UUID
    let itemID: UUID
    let recordID: UUID?

    @State private var amount = ""
    @State private var date = Date()
    @State private var showShort = false

    private var record: BGBillRecord? {
        guard let recordID else { return nil }
        return store.item(itemID, in: billID)?.records.first { $0.id == recordID }
    }
    private var valid: Bool { (BGMoney.parse(amount) ?? 0) > 0 }

    /// Only the extra money counts: when editing, the amount already saved is not counted again.
    private var extraAmount: Double { max((BGMoney.parse(amount) ?? 0) - (record?.amount ?? 0), 0) }

    private func attempt() {
        if store.shortfall(for: extraAmount, on: date) > 0 { showShort = true } else { save() }
    }

    private func save() {
        store.savePayment(bill: billID, item: itemID, record: recordID,
                          amount: BGMoney.parse(amount) ?? 0, at: date)
        Haptics.adding(); Sounds.adding()
        dismiss()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let r = record, !r.isPaid {
                        LabeledContent("Bill for", value: r.period.formatted(.dateTime.month(.wide).year()))
                    }
                    TextField("Amount (₹)", text: $amount).keyboardType(.decimalPad)
                    DatePicker("Date and time", selection: $date)
                } footer: {
                    Text("The amount is counted as spent in the month of this date.")
                }
            }
            .shortfallAlert(store: store, isPresented: $showShort, amount: extraAmount, date: date, proceed: save)
            .navigationTitle(record?.isPaid == true ? "Edit amount" : "Add amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { attempt() }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
            }
            .onAppear {
                if let r = record, let a = r.amount {
                    amount = a == a.rounded() ? String(Int(a)) : String(a)
                    date = r.paidAt ?? Date()
                }
            }
        }
        .presentationDetents([.medium])
    }
}
