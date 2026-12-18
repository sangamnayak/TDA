//
//  BudgetGroupView.swift
//  TheDApp
//
//  Group spends: the list screen, a group (people, Calculate, Generate PDF),
//  a person's spends, the settle-up sheet and the PDF.
//

import SwiftUI
import UIKit

// MARK: - Groups list screen

struct BudgetGroupsScreen: View {
    let store: BudgetStore
    @State private var showAdd = false
    @State private var selected: BGID?

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: "Group spends")

            if store.data.groups.isEmpty {
                BGEmptyState(icon: "person.3", title: "No group spends",
                             message: "Tap Create Group Spend below, then add the people.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(store.data.groups) { g in
                            BGCard(icon: "person.3.fill", color: BGColor.groups, title: g.activity,
                                   subtitle: "\(g.groupName) · \(g.date.formatted(date: .abbreviated, time: .omitted))",
                                   actions: [BGAction(title: "Delete", icon: "trash", role: .destructive) {
                                       store.deleteGroup(g.id); Haptics.unchecked()
                                   }]) {
                                Text(BGMoney.text(g.total)).font(.headline.monospacedDigit())
                            }
                            .onTapGesture { selected = BGID(id: g.id) }
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding()
                }
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Create Group Spend") { showAdd = true }
            }
            .padding()
        }
        .bgScreen()
        .sheet(isPresented: $showAdd) { BudgetAddGroupSheet(store: store) }
        .navigationDestination(item: $selected) { BudgetGroupView(store: store, groupID: $0.id) }
    }
}

struct BudgetAddGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    let store: BudgetStore
    @State private var activity = ""
    @State private var date = Date()
    @State private var groupName = ""

    private var valid: Bool {
        !activity.trimmingCharacters(in: .whitespaces).isEmpty && !groupName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Activity (e.g. Goa trip)", text: $activity)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                TextField("Group (e.g. College friends)", text: $groupName)
                Section {} footer: {
                    Text("You are added to the group automatically. What you pay here is counted in your spent money for the group's month.")
                }
            }
            .navigationTitle("New group spend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        store.add(BGGroup(activity: activity.trimmingCharacters(in: .whitespaces), date: date,
                                          groupName: groupName.trimmingCharacters(in: .whitespaces)),
                                  myName: session.userName)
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

// MARK: - One group

struct BudgetGroupView: View {
    let store: BudgetStore
    let groupID: UUID

    @State private var showAddPerson = false
    @State private var newName = ""
    @State private var showSettle = false
    @State private var pdfURL: URL?
    @State private var showShare = false
    @State private var selected: BGID?

    private var group: BGGroup? { store.group(groupID) }

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: group?.activity ?? "Group")

            if let group {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        BGBox {
                            VStack(alignment: .leading, spacing: 8) {
                                row("Group", group.groupName)
                                row("Date", group.date.formatted(date: .abbreviated, time: .omitted))
                                row("Total spent", BGMoney.text(group.total))
                            }
                        }

                        BGSectionTitle(text: "People")
                        if group.people.isEmpty {
                            Text("Tap Add Person below. Then tap a name to add what they paid.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(group.people) { person in
                            BGCard(icon: "person.fill", color: BGColor.groups, title: person.name,
                                   subtitle: (person.isMe ? "You · " : "") + "\(person.spends.count) spend\(person.spends.count == 1 ? "" : "s")",
                                   actions: person.isMe ? [] : [BGAction(title: "Delete", icon: "trash", role: .destructive) {
                                       store.deletePerson(person.id, in: groupID); Haptics.unchecked()
                                   }]) {
                                Text(BGMoney.text(person.total)).font(.headline.monospacedDigit())
                            }
                            .onTapGesture { selected = BGID(id: person.id) }
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    .padding()
                }

                VStack(spacing: 10) {
                    BGPrimaryButton(title: "Add Person") { newName = ""; showAddPerson = true }
                    HStack(spacing: 10) {
                        BGSecondaryButton(title: "Calculate", icon: "equal.circle") { showSettle = true }
                        BGSecondaryButton(title: "Generate PDF", icon: "doc.richtext") {
                            pdfURL = BudgetPDF.make(group: group)
                            showShare = pdfURL != nil
                        }
                    }
                    .disabled(group.people.count < 2)
                }
                .padding()
            } else {
                BGEmptyState(icon: "person.3", title: "Group not found", message: "")
            }
        }
        .bgScreen()
        .alert("Add person", isPresented: $showAddPerson) {
            TextField("Name", text: $newName)
            Button("Add") {
                let n = newName.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { store.addPerson(n, to: groupID); Haptics.adding(); Sounds.adding() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showSettle) {
            if let group { BudgetSettleSheet(group: group) }
        }
        .sheet(isPresented: $showShare) {
            if let pdfURL { BudgetShareSheet(items: [pdfURL]).presentationDetents([.medium, .large]) }
        }
        .navigationDestination(item: $selected) {
            BudgetPersonSpendView(store: store, groupID: groupID, personID: $0.id)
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
}

// MARK: - A person's spends

struct BudgetPersonSpendView: View {
    let store: BudgetStore
    let groupID: UUID
    let personID: UUID

    @State private var showAdd = false
    @State private var title = ""
    @State private var amount = ""

    private var person: BGPerson? { store.group(groupID)?.people.first { $0.id == personID } }

    var body: some View {
        VStack(spacing: 0) {
            BGHeader(title: person?.name ?? "Person")

            if let person {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        BGBox {
                            HStack {
                                Text("Total paid").foregroundStyle(.secondary)
                                Spacer()
                                Text(BGMoney.text(person.total)).fontWeight(.semibold)
                            }
                            .font(.subheadline)
                        }
                        BGSectionTitle(text: "Spends")
                        if person.spends.isEmpty {
                            Text("Tap Add Spend below.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(person.spends) { s in
                            BGCard(icon: "indianrupeesign", color: BGColor.groups, title: s.title,
                                   actions: [BGAction(title: "Delete", icon: "trash", role: .destructive) {
                                       store.deleteSpend(s.id, person: personID, group: groupID)
                                       Haptics.unchecked()
                                   }]) {
                                Text(BGMoney.text(s.amount)).font(.headline.monospacedDigit())
                            }
                        }
                    }
                    .padding()
                }
            } else {
                BGEmptyState(icon: "person", title: "Person not found", message: "")
            }

            VStack(spacing: 10) {
                BGPrimaryButton(title: "Add Spend") { title = ""; amount = ""; showAdd = true }
            }
            .padding()
        }
        .bgScreen()
        .alert("Add spend", isPresented: $showAdd) {
            TextField("Title (e.g. Hotel)", text: $title)
            TextField("Amount (₹)", text: $amount).keyboardType(.decimalPad)
            Button("Add") {
                let t = title.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty, let v = BGMoney.parse(amount), v > 0 {
                    store.addSpend(BGSpend(title: t, amount: v), person: personID, group: groupID)
                    Haptics.adding(); Sounds.adding()
                } else {
                    Haptics.wrong()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

// MARK: - Settle up

struct BudgetSettleSheet: View {
    @Environment(\.dismiss) private var dismiss
    let group: BGGroup

    var body: some View {
        let result = BGSettle.calculate(group)
        NavigationStack {
            List {
                Section("Summary") {
                    LabeledContent("Total spent", value: BGMoney.text(result.total))
                    LabeledContent("Equal share each", value: BGMoney.text(result.share))
                }
                Section("Each person") {
                    ForEach(result.rows) { r in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(r.name)
                                Text("Paid \(BGMoney.text(r.paid))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if r.balance > 0 {
                                Text("gets \(BGMoney.text(r.balance))").foregroundStyle(.green)
                            } else if r.balance < 0 {
                                Text("owes \(BGMoney.text(-r.balance))").foregroundStyle(.red)
                            } else {
                                Text("settled").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Settle up") {
                    if result.transfers.isEmpty {
                        Text("Everyone is even. Nothing to pay.").foregroundStyle(.secondary)
                    }
                    ForEach(result.transfers) { t in
                        HStack {
                            Text("\(t.from)").bold()
                            Image(systemName: "arrow.right").foregroundStyle(.secondary)
                            Text("\(t.to)").bold()
                            Spacer()
                            Text(BGMoney.text(t.amount)).monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("Settle up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Share sheet

struct BudgetShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - PDF

enum BudgetPDF {
    /// Draws the group's report and returns a temporary file, ready to share.
    static func make(group: BGGroup) -> URL? {
        let result = BGSettle.calculate(group)
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)      // A4
        let margin: CGFloat = 40
        let renderer = UIGraphicsPDFRenderer(bounds: page)

        let titleF = UIFont.boldSystemFont(ofSize: 22)
        let headF = UIFont.boldSystemFont(ofSize: 14)
        let bodyF = UIFont.systemFont(ofSize: 12)
        let rupee = { (v: Double) -> String in BGMoney.text(v) }

        let data = renderer.pdfData { ctx in
            var y: CGFloat = margin
            func newPage() { ctx.beginPage(); y = margin }
            func draw(_ text: String, font: UIFont, color: UIColor = .black, gap: CGFloat = 6) {
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let width = page.width - margin * 2
                let rect = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                           options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
                if y + rect.height > page.height - margin { newPage() }
                (text as NSString).draw(in: CGRect(x: margin, y: y, width: width, height: rect.height), withAttributes: attrs)
                y += rect.height + gap
            }
            func row(_ left: String, _ right: String, font: UIFont = bodyF, color: UIColor = .black) {
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                if y + 18 > page.height - margin { newPage() }
                (left as NSString).draw(at: CGPoint(x: margin, y: y), withAttributes: attrs)
                let w = (right as NSString).size(withAttributes: attrs).width
                (right as NSString).draw(at: CGPoint(x: page.width - margin - w, y: y), withAttributes: attrs)
                y += 18
            }
            func rule() {
                let p = UIBezierPath()
                p.move(to: CGPoint(x: margin, y: y)); p.addLine(to: CGPoint(x: page.width - margin, y: y))
                UIColor.lightGray.setStroke(); p.lineWidth = 0.5; p.stroke()
                y += 8
            }

            newPage()
            draw(group.activity, font: titleF, gap: 4)
            draw("\(group.groupName) · \(group.date.formatted(date: .long, time: .omitted))",
                 font: bodyF, color: .darkGray, gap: 14)
            row("Total spent", rupee(result.total), font: headF)
            row("Equal share each (\(group.people.count) people)", rupee(result.share), font: headF)
            y += 8; rule()

            draw("Who paid what", font: headF, gap: 8)
            for p in group.people {
                row(p.name, rupee(p.total), font: UIFont.boldSystemFont(ofSize: 12))
                for s in p.spends { row("    \(s.title)", rupee(s.amount), color: .darkGray) }
                y += 4
            }
            rule()

            draw("Balance", font: headF, gap: 8)
            for r in result.rows {
                let text = r.balance > 0 ? "gets \(rupee(r.balance))" : (r.balance < 0 ? "owes \(rupee(-r.balance))" : "settled")
                row(r.name, text)
            }
            y += 4; rule()

            draw("Settle up", font: headF, gap: 8)
            if result.transfers.isEmpty {
                draw("Everyone is even. Nothing to pay.", font: bodyF)
            }
            for t in result.transfers { row("\(t.from)  →  \(t.to)", rupee(t.amount)) }

            y += 16
            draw("Created with TheDApp · \(Date().formatted(date: .abbreviated, time: .shortened))",
                 font: UIFont.systemFont(ofSize: 9), color: .gray)
        }

        let safe = group.activity.filter { $0.isLetter || $0.isNumber || $0 == " " }
            .trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safe.isEmpty ? "Group spend" : safe) - Settle up.pdf")
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }
}
