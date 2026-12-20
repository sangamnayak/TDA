//
//  BudgetShortfall.swift
//  TheDApp
//
//  The "Not enough money" warning. When a spend is more than what is left for its month,
//  the user can take the missing amount from Other income, continue anyway, or cancel.
//

import SwiftUI

private struct BGShortfallAlert: ViewModifier {
    let store: BudgetStore
    @Binding var isPresented: Bool
    let amount: Double
    let date: Date
    let proceed: () -> Void

    func body(content: Content) -> some View {
        let short = store.shortfall(for: amount, on: date)
        let reserve = store.otherIncomeLeft
        content.alert("Not enough money", isPresented: $isPresented) {
            if reserve > 0 {
                Button("Use other income and continue") {
                    store.useOtherIncome(short, on: date)
                    Haptics.right()
                    proceed()
                }
            }
            Button("Continue anyway") { proceed() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(message(short: short, reserve: reserve))
        }
    }

    private func message(short: Double, reserve: Double) -> String {
        let left = max(store.left(for: date), 0)
        var text = "You have \(BGMoney.text(left)) left for \(date.formatted(.dateTime.month(.wide).year())). This needs \(BGMoney.text(amount)), which is \(BGMoney.text(short)) more."
        if reserve <= 0 {
            text += " You have no other income to use."
        } else if reserve < short {
            text += " Other income has \(BGMoney.text(reserve)), which covers only part of it."
        } else {
            text += " Use \(BGMoney.text(short)) from your other income (\(BGMoney.text(reserve)) available)?"
        }
        return text
    }
}

extension View {
    /// Shows the warning when `isPresented` becomes true. `proceed` saves the spend.
    func shortfallAlert(store: BudgetStore, isPresented: Binding<Bool>, amount: Double, date: Date,
                        proceed: @escaping () -> Void) -> some View {
        modifier(BGShortfallAlert(store: store, isPresented: isPresented, amount: amount, date: date, proceed: proceed))
    }
}
