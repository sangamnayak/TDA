//
//  BudgetIncomeViews.swift
//  TheDApp
//
//  Other income: money that is not part of the fixed monthly income (bonus, gift, freelance...).
//  It is a reserve. It only counts in your spending money when it is used, either from the
//  "Not enough money" warning or with the Use Money button here.
//

import SwiftUI

struct BudgetIncomeScreen: View {
    let store: BudgetStore
    @State private var showAdd = false
    @State private var showUse = false

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: "Other income")

            if store.data.income.isEmpty {
                BGEmptyState(icon: "banknote", title: "No other income",
                             message: "Add money that is not your fixed monthly income, like a bonus, a gift or freelance work. You can use it when your monthly money runs out.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        BGBox {
                            VStack(alignment: .leading, spacing: 8) {
                                row("Total other income", BGMoney.text(store.totalOtherIncome))
                                row("Used so far", BGMoney.text(store.totalIncomeUsed))
                                row("Left to use", BGMoney.text(store.otherIncomeLeft), strong: true)
                            }
                        }

                        BGSectionTitle(text: "Income")
                        ForEach(store.incomeList()) { i in
                            BGCard(icon: "banknote.fill", color: .green, title: BGMoney.text(i.amount),
                                   subtitle: "\(i.title) · \(i.date.formatted(date: .abbreviated, time: .omitted))",
                                   actions: [BGAction(title: "Delete", icon: "trash", role: .destructive) {
                                       store.delete(i); Haptics.unchecked()
                                   }])
                        }

                        if !store.data.incomeUses.isEmpty {
                            BGSectionTitle(text: "Used for spending")
                            ForEach(store.incomeUseList()) { u in
                                BGCard(icon: "arrow.right.circle.fill", color: .orange, title: BGMoney.text(u.amount),
                                       subtitle: "Moved to \(u.date.formatted(.dateTime.month(.wide).year()))",
                                       actions: [BGAction(title: "Undo", icon: "arrow.uturn.backward", role: .destructive) {
                                           store.delete(u); Haptics.unchecked()
                                       }])
                            }
                        }
                    }
                    .padding()
                }
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Add Income") { showAdd = true }
                if store.otherIncomeLeft > 0 {
                    BGSecondaryButton(title: "Use Money", icon: "arrow.right.circle") { showUse = true }
                }
            }
            .padding()
        }
        .bgScreen()
        .sheet(isPresented: $showAdd) { BudgetAddIncomeSheet(store: store) }
        .sheet(isPresented: $showUse) { BudgetUseIncomeSheet(store: store) }
    }

    private func row(_ label: String, _ value: String, strong: Bool = false) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(strong ? .bold : .semibold)
        }
        .font(.subheadline)
    }
}

struct BudgetAddIncomeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    @State private var title = ""
    @State private var amount = ""
    @State private var date = Date()

    private var valid: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && (BGMoney.parse(amount) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Source (e.g. Bonus, Gift)", text: $title)
                TextField("Amount (₹)", text: $amount).keyboardType(.decimalPad)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Section {} footer: {
                    Text("This is kept apart from your fixed monthly income. It only counts in your spending money when you use it.")
                }
            }
            .navigationTitle("Add income")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.add(BGIncome(title: title.trimmingCharacters(in: .whitespaces),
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

/// Moves some of the reserve into this month's spending money.
struct BudgetUseIncomeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    @State private var amount = ""
    @State private var date = Date()

    private var value: Double { BGMoney.parse(amount) ?? 0 }
    private var valid: Bool { value > 0 && value <= store.otherIncomeLeft + 0.005 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Left to use", value: BGMoney.text(store.otherIncomeLeft))
                    TextField("Amount (₹)", text: $amount).keyboardType(.decimalPad)
                    DatePicker("Add to month of", selection: $date, in: ...Date(), displayedComponents: .date)
                } footer: {
                    if value > store.otherIncomeLeft + 0.005 {
                        Text("That is more than you have left.").foregroundStyle(.red)
                    } else {
                        Text("This amount is added to your spending money for that month.")
                    }
                }
            }
            .navigationTitle("Use other income")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") {
                        store.useOtherIncome(value, on: date)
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
