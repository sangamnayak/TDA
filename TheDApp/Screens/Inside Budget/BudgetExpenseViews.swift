//
//  BudgetExpenseViews.swift
//  TheDApp
//
//  Daily expenses screen (month by month) and the Billing placeholder screen.
//

import SwiftUI

struct BudgetExpensesScreen: View {
    let store: BudgetStore
    @State private var month = Date()
    @State private var showAdd = false

    private var isCurrentMonth: Bool { BGMonth.key(month) == BGMonth.key(Date()) }

    private var days: [(day: Date, items: [BGExpense])] {
        let list = store.expenses(in: month)
        let grouped = Dictionary(grouping: list) { Calendar.current.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        let groups = days
        VStack(spacing: 0) {
            BGHeader(title: "Daily expenses")
            monthBar

            if groups.isEmpty {
                BGEmptyState(icon: "cart", title: "No expenses",
                             message: "Tap Add Expense below to record what you spent.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(groups, id: \.day) { group in
                            BGSectionTitle(text: group.day.formatted(date: .complete, time: .omitted))
                            ForEach(group.items) { e in
                                BGCard(icon: "cart.fill", color: BGColor.expenses,
                                       title: e.item.isEmpty ? BGMoney.text(e.amount) : "\(BGMoney.text(e.amount)) - \(e.item)",
                                       subtitle: e.title,
                                       actions: [BGAction(title: "Delete", icon: "trash", role: .destructive) {
                                           store.delete(e); Haptics.unchecked()
                                       }])
                            }
                        }
                    }
                    .padding()
                }
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Add Expense") { showAdd = true }
            }
            .padding()
        }
        .bgScreen()
        .sheet(isPresented: $showAdd) { BudgetAddExpenseSheet(store: store) }
    }

    private var monthBar: some View {
        HStack(spacing: 12) {
            Button { shift(-1) } label: { Image(systemName: "chevron.left.circle.fill") }
            VStack(spacing: 2) {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.subheadline.weight(.semibold))
                Text("\(BGMoney.text(store.expensesTotal(in: month))) spent").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            Button { shift(1) } label: { Image(systemName: "chevron.right.circle.fill") }
                .disabled(isCurrentMonth)
        }
        .font(.title3)
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    private func shift(_ by: Int) {
        Haptics.selection()
        month = Calendar.current.date(byAdding: .month, value: by, to: month) ?? month
    }
}

struct BudgetAddExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    @State private var title = ""
    @State private var item = ""
    @State private var amount = ""
    @State private var date = Date()

    private var valid: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && (BGMoney.parse(amount) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title (e.g. Lunch)", text: $title)
                TextField("Item (e.g. Thali)", text: $item)
                TextField("Amount (₹)", text: $amount).keyboardType(.decimalPad)
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
            }
            .navigationTitle("Add expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.add(BGExpense(title: title.trimmingCharacters(in: .whitespaces),
                                            item: item.trimmingCharacters(in: .whitespaces),
                                            amount: BGMoney.parse(amount) ?? 0, date: date))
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

struct BudgetBillingScreen: View {
    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: "Billing")
            BGEmptyState(icon: "doc.text", title: "Coming soon",
                         message: "Bills and due dates will arrive in a future update.")
        }
        .bgScreen()
    }
}
