//
//  ModuleInfoView.swift
//  TheDApp
//
//  The "!" button shown at the bottom right of every module, and the sheet it opens:
//  what the module does, how to use it and why it is useful.
//

import SwiftUI

struct ModuleGuide {
    let whatItDoes: String
    let howToUse: [String]
    let whyUseful: [String]
}

extension AppModule {
    var guide: ModuleGuide {
        switch self {
        case .project:
            return ModuleGuide(
                whatItDoes: "Projects keep related information together in one private place. Every project has its own key, and everything inside it (statuses, to-do lists and notes) is encrypted with that key. The key is never stored, so nobody can read a project without it.",
                howToUse: [
                    "Tap Create New Project, give it a name and a key you will remember.",
                    "Open the project with its key, then tap + to add a Status, To Do or Note.",
                    "Use the magnifying glass to search everything inside the project.",
                    "Use the ⋯ menu on a project to edit, export or delete it. An exported file stays encrypted, and Import Project brings it back.",
                    "Create a document from selected items with the document button."
                ],
                whyUseful: [
                    "Keep private work, plans or records safe from anyone who picks up your phone.",
                    "Separate different parts of your life or work, each with its own key.",
                    "Back up or move a project between devices with an encrypted export."
                ])
        case .todoList:
            return ModuleGuide(
                whatItDoes: "A complete to-do manager that works fully on your phone. Make lists, set due dates and times, priorities, subtasks and repeats, and get a notification when something is due. This module is not encrypted, so it opens fast and can show on the widget.",
                howToUse: [
                    "Tap + to add a to-do. Pick a list, priority, due date and time, repeat and subtasks.",
                    "Tap the circle to complete a to-do. Tap a subtask's box to tick it off.",
                    "Swipe a to-do for quick actions. Use the filter chips (Today, Upcoming, Overdue, Flagged, Done) and the search box to find things.",
                    "Use the ⋯ menu to change the sort order, clear completed to-dos or show them on the home-screen widget."
                ],
                whyUseful: [
                    "Nothing important slips past: overdue items stand out and repeating tasks come back by themselves.",
                    "Break big jobs into subtasks and watch the progress bar fill.",
                    "See today's to-dos on your home screen."
                ])
        case .reminders:
            return ModuleGuide(
                whatItDoes: "Everyday reminders for things you must not forget: medicine, bills, calls, birthdays. Each reminder has a date and time, can repeat, and rings as a notification, even when the app is closed. It is not encrypted, so the home-screen widget can show it. Turn that off in the ⋯ menu if you prefer.",
                howToUse: [
                    "Tap New Reminder, type what to remember, and pick a day and time. The quick buttons set In 1 hour, Tonight, Tomorrow or Next week.",
                    "Choose a repeat: every day, weekdays, weekly, monthly, yearly, or pick your own days. Add an early alert if you want a warning first.",
                    "When it rings, use the Done or Snooze buttons on the notification (press and hold it, or pull it down).",
                    "Use the tiles to see Today, Overdue, Scheduled, Flagged, All and Completed. Use lists to group reminders, for example Home or Work.",
                    "Swipe a reminder right to flag it, or left to snooze or delete it. Tap the circle to mark it done."
                ],
                whyUseful: [
                    "Daily habits and chores come back on their own, so you set them once.",
                    "Snooze from the notification when you are busy, without opening the app.",
                    "Overdue reminders stay in red until you deal with them."
                ])
        case .budget:
            return ModuleGuide(
                whatItDoes: "Your money in one place: what you add each month, what you spend every day, bills, costs shared with friends, and Udhari (money given and borrowed). Everything is encrypted with a key you set the first time you open it. The key is never saved, so if you forget it the data cannot be recovered.",
                howToUse: [
                    "The first time, set an encryption key. Next time, type it to open Budget.",
                    "Tap Edit in the summary to enter your fixed monthly income. Only this counts as Total added. Tap Other income for money from outside it, like a bonus or a gift. It is a reserve: if you run out of money, Budget warns you and offers to use it.",
                    "Daily expenses: tap Add Expense for a title, item and amount. Use the ⋯ menu on a card to delete it.",
                    "Billing: tap Create Bill (a title and a symbol), for example Electricity Bill or Vehicle maintenance. Open it and tap Add Item for each place or vehicle. Inside an item, tap Add Amount to save what you paid, with its date and time. On the 1st of every month each item gets a new unpaid bill in red. Add its amount to mark it paid. Use the switch inside the item to turn this ON or OFF.",
                    "Use the ⋯ menu at the top to Export as Doc: choose what to include and an optional date range, then share or save the PDF.",
                    "Group spends: tap Create Group Spend. You are added automatically. Add people, tap a person to add what they paid, then Calculate to settle up equally or Generate PDF to share it.",
                    "Udhari: choose Have given or Borrowed and add a person with the reason, amount and date. Open the person and tap Add return to record part payments. It completes by itself when all of it is back."
                ],
                whyUseful: [
                    "Know how much you have saved and what is left this month.",
                    "Split trip and party costs fairly with the fewest payments.",
                    "Never forget who owes you, or whom you owe."
                ])
        case .bookReader:
            return ModuleGuide(
                whatItDoes: "A private library on your phone. Import PDF, TXT, EPUB and DOC/DOCX books from the Files app, keep them in libraries with their own symbol and genre colour, and read them with one smooth scroll, never page by page. The books stay on this phone and are not encrypted. A home-screen widget opens the book you were reading.",
                howToUse: [
                    "Tap Create Library: give it a name, a symbol and a genre. Each genre has its own colour.",
                    "Tap Import Books and pick files from the Files app. Choose which library they go into, or create a new one.",
                    "Open a library to see its books with type, size and reading progress.",
                    "Tap the star on a book to keep it at the top of the list.",
                    "Tap a book to read. Scroll down to read on, and use the A buttons to change the text size. Your place is saved automatically.",
                    "Add the Book Reader widget to your Home Screen. Tapping it opens the last book you read."
                ],
                whyUseful: [
                    "Your books are always with you, even without internet.",
                    "Continue exactly where you stopped.",
                    "Keep different kinds of books in separate, colour-coded libraries."
                ])
        case .health:
            return ModuleGuide(
                whatItDoes: "Planned: a place to look after your health and track how you feel over time.",
                howToUse: ["This module is not ready yet. It will arrive in a future update."],
                whyUseful: ["Spot patterns in your sleep, mood and habits.", "Keep health notes private, on your own phone."])
        case .routine:
            return ModuleGuide(
                whatItDoes: "Planned: build the habits and daily routines you want to keep.",
                howToUse: ["This module is not ready yet. It will arrive in a future update."],
                whyUseful: ["Turn good intentions into a daily rhythm.", "See streaks and stay consistent."])
        case .bookWriting:
            return ModuleGuide(
                whatItDoes: "Opens Cipher Write (cipherwrite.com), a book-writing site, inside the app. You write your chapters, outline and story notes there, with your own Cipher Write account. It needs an internet connection.",
                howToUse: [
                    "Tap Cipher Write on the Dashboard. The first time, log in or sign up to Cipher Write on the page that opens.",
                    "Write and organise your book on the page. You stay signed in on this phone.",
                    "Use the arrow button to go back a page and the reload button if a page looks stuck.",
                    "Use the ‹ button at the top to return to the Dashboard."
                ],
                whyUseful: [
                    "Your book is one tap away, next to your projects and to-dos.",
                    "Cipher Write says your chapters are encrypted on your device before they sync.",
                    "It can export to Word, EPUB, PDF and Markdown."
                ])
        }
    }
}

struct ModuleInfoSheet: View {
    let module: AppModule
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 14) {
                        Image(systemName: module.icon)
                            .font(.title)
                            .foregroundStyle(module.color)
                            .frame(width: 60, height: 60)
                            .background(module.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 16))
                        Text(module.title).font(.title2.weight(.bold))
                    }

                    block("What it does") {
                        Text(module.guide.whatItDoes)
                    }
                    block("How to use it") {
                        bullets(module.guide.howToUse, numbered: true)
                    }
                    block("Why it's useful") {
                        bullets(module.guide.whyUseful, numbered: false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func block<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func bullets(_ lines: [String], numbered: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .top, spacing: 8) {
                    Text(numbered ? "\(index + 1)." : "•")
                        .frame(minWidth: 18, alignment: .leading)
                    Text(line)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// The round "!" button. Put it in the bottom-right corner of a module.
struct ModuleInfoButton: View {
    let module: AppModule
    @State private var show = false

    var body: some View {
        Button {
            Haptics.selection()
            show = true
        } label: {
            Image(systemName: "exclamationmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(module.color, in: Circle())
                .frame(width: 44, height: 44)          // comfortable tap area
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("About \(module.title)")
        .sheet(isPresented: $show) { ModuleInfoSheet(module: module) }
    }
}

/// A row that pushes the "!" button to the bottom-right, above a screen's bottom buttons.
struct ModuleInfoRow: View {
    let module: AppModule

    var body: some View {
        HStack {
            Spacer()
            ModuleInfoButton(module: module)
        }
        .padding(.horizontal, 12)
    }
}
