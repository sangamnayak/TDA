//
//  BGReportSection.swift
//  TheDApp
//
//  Created by Sangam Nayak on 21/12/26.
//


//
//  BudgetReport.swift
//  TheDApp
//
//  "Export as Doc": the user picks which parts of Budget to include and, if wanted, a date range.
//  The result is a PDF that opens in a preview with Share and Save.
//

import SwiftUI
import UIKit

// MARK: - Options

enum BGReportSection: String, CaseIterable, Identifiable {
    case summary, monthly, expenses, groups, udhari, bills, income
    var id: String { rawValue }

    var title: String {
        switch self {
        case .summary:  return "Summary"
        case .monthly:  return "Money added (monthly income)"
        case .expenses: return "Daily expenses"
        case .groups:   return "Group spends"
        case .udhari:   return "Udhari"
        case .bills:    return "Billing"
        case .income:   return "Other income"
        }
    }
    var icon: String {
        switch self {
        case .summary:  return "list.bullet.rectangle"
        case .monthly:  return "calendar"
        case .expenses: return "cart.fill"
        case .groups:   return "person.3.fill"
        case .udhari:   return "arrow.left.arrow.right"
        case .bills:    return "doc.text.fill"
        case .income:   return "banknote.fill"
        }
    }
}

struct BGReportOptions {
    var sections: Set<BGReportSection> = Set(BGReportSection.allCases)
    var useRange = false
    var from = BGMonth.start(Date())
    var to = Date()

    /// Whether a date falls in the chosen range (always true when no range is set).
    func includes(_ date: Date) -> Bool {
        guard useRange else { return true }
        let cal = Calendar.current
        let start = cal.startOfDay(for: min(from, to))
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: max(from, to))) ?? max(from, to)
        return date >= start && date < end
    }

    /// Month keys ("2026-12") inside the range, for the monthly income.
    func includesMonth(_ key: String) -> Bool {
        guard useRange else { return true }
        return key >= BGMonth.key(min(from, to)) && key <= BGMonth.key(max(from, to))
    }

    var periodText: String {
        guard useRange else { return "All time" }
        let f = Date.FormatStyle(date: .abbreviated, time: .omitted)
        return "\(min(from, to).formatted(f)) to \(max(from, to).formatted(f))"
    }
}

// MARK: - The sheet where the user chooses

struct BudgetExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore
    let name: String

    @State private var options = BGReportOptions()
    @State private var preview: PreviewItem?
    @State private var failed = false

    private struct PreviewItem: Identifiable { let id = UUID(); let url: URL }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(BGReportSection.allCases) { section in
                        Toggle(isOn: Binding(
                            get: { options.sections.contains(section) },
                            set: { on in
                                if on { options.sections.insert(section) } else { options.sections.remove(section) }
                            })) {
                            Label(section.title, systemImage: section.icon)
                        }
                    }
                } header: {
                    Text("What to include")
                }

                Section {
                    Toggle("Filter by date", isOn: $options.useRange)
                    if options.useRange {
                        DatePicker("From", selection: $options.from, displayedComponents: .date)
                        DatePicker("To", selection: $options.to, in: options.from..., displayedComponents: .date)
                    }
                } header: {
                    Text("Date")
                } footer: {
                    Text(options.useRange ? "Only items dated \(options.periodText) are included."
                                          : "Off: everything is included.")
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    BGPrimaryButton(title: "Generate PDF", icon: "doc.richtext") { generate() }
                        .disabled(options.sections.isEmpty)
                }
                .padding()
                .background(.bar)
            }
            .navigationTitle("Export as Doc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .onChange(of: options.from) { _, new in
                if options.to < new { options.to = new }
            }
            .sheet(item: $preview) { BudgetPDFPreviewSheet(url: $0.url) }
            .alert("Couldn't create the PDF", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Please try again.")
            }
        }
    }

    private func generate() {
        if let url = BudgetReportPDF.make(data: store.data, saved: store.totalSaved, name: name, options: options) {
            preview = PreviewItem(url: url)
        } else {
            failed = true
        }
    }
}

// MARK: - PDF writer

private final class BGPDFWriter {
    let ctx: UIGraphicsPDFRendererContext
    let page = CGRect(x: 0, y: 0, width: 595, height: 842)      // A4
    let margin: CGFloat = 40
    var y: CGFloat = 40

    static let title = UIFont.boldSystemFont(ofSize: 22)
    static let head = UIFont.boldSystemFont(ofSize: 15)
    static let bold = UIFont.boldSystemFont(ofSize: 12)
    static let body = UIFont.systemFont(ofSize: 12)
    static let small = UIFont.systemFont(ofSize: 10)

    init(_ ctx: UIGraphicsPDFRendererContext) {
        self.ctx = ctx
        newPage()
    }

    private var width: CGFloat { page.width - margin * 2 }

    func newPage() { ctx.beginPage(); y = margin }

    private func need(_ height: CGFloat) { if y + height > page.height - margin { newPage() } }

    func space(_ h: CGFloat) { y += h }

    func text(_ s: String, font: UIFont = BGPDFWriter.body, color: UIColor = .black, gap: CGFloat = 6) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let rect = (s as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
        need(rect.height)
        (s as NSString).draw(in: CGRect(x: margin, y: y, width: width, height: rect.height), withAttributes: attrs)
        y += rect.height + gap
    }

    /// Left text (cut with … if long) and right-aligned text on one line.
    func row(_ left: String, _ right: String = "", font: UIFont = BGPDFWriter.body,
             color: UIColor = .black, indent: CGFloat = 0) {
        need(18)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let rightWidth = (right as NSString).size(withAttributes: attrs).width
        if !right.isEmpty {
            (right as NSString).draw(at: CGPoint(x: page.width - margin - rightWidth, y: y), withAttributes: attrs)
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        var leftAttrs = attrs
        leftAttrs[.paragraphStyle] = style
        let leftWidth = width - indent - rightWidth - (right.isEmpty ? 0 : 12)
        (left as NSString).draw(in: CGRect(x: margin + indent, y: y, width: max(leftWidth, 40), height: 16),
                                withAttributes: leftAttrs)
        y += 18
    }

    func rule() {
        need(10)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: margin, y: y))
        p.addLine(to: CGPoint(x: page.width - margin, y: y))
        UIColor.lightGray.setStroke()
        p.lineWidth = 0.5
        p.stroke()
        y += 8
    }

    func heading(_ s: String) {
        need(40)
        space(8)
        text(s, font: BGPDFWriter.head, gap: 4)
        rule()
    }
}

// MARK: - The report

enum BudgetReportPDF {
    static func make(data: BGData, saved: Double, name: String, options: BGReportOptions) -> URL? {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        let money = { (v: Double) -> String in BGMoney.text(v) }
        let day = Date.FormatStyle(date: .abbreviated, time: .omitted)
        let dayTime = Date.FormatStyle(date: .abbreviated, time: .shortened)
        let gray = UIColor.darkGray

        // Everything is filtered once here, so the sections below only print.
        let expenses = data.expenses.filter { options.includes($0.date) }.sorted { $0.date < $1.date }
        let groups = data.groups.filter { options.includes($0.date) }.sorted { $0.date < $1.date }
        let income = data.income.filter { options.includes($0.date) }.sorted { $0.date < $1.date }
        let uses = data.incomeUses.filter { options.includes($0.date) }.sorted { $0.date < $1.date }
        let months = data.monthly.filter { options.includesMonth($0.key) && $0.value > 0 }.sorted { $0.key < $1.key }

        let myGroupTotal = groups.reduce(0) { $0 + $1.people.filter { $0.isMe }.reduce(0) { $0 + $1.total } }
        let expenseTotal = expenses.reduce(0) { $0 + $1.amount }

        var billPaid = 0.0
        for b in data.bills { for i in b.items { for r in i.records {
            if let a = r.amount, let at = r.paidAt, options.includes(at) { billPaid += a }
        } } }

        var given = 0.0, borrowed = 0.0, returnedToMe = 0.0, repaid = 0.0
        for p in data.udhari {
            for e in p.entries {
                if options.includes(e.date) { if p.direction == .given { given += e.amount } else { borrowed += e.amount } }
                for r in e.returns where options.includes(r.date) {
                    if p.direction == .given { returnedToMe += r.amount } else { repaid += r.amount }
                }
            }
        }
        let monthlyTotal = months.reduce(0) { $0 + $1.value }
        let incomeTotal = income.reduce(0) { $0 + $1.amount }
        let usedTotal = uses.reduce(0) { $0 + $1.amount }
        let spentTotal = expenseTotal + myGroupTotal + billPaid + given + repaid

        let pdf = renderer.pdfData { ctx in
            let w = BGPDFWriter(ctx)

            w.text("Budget report", font: BGPDFWriter.title, gap: 4)
            w.text(name.isEmpty ? "TheDApp" : name, font: BGPDFWriter.bold, color: gray, gap: 2)
            w.text("Period: \(options.periodText)", color: gray, gap: 2)
            w.text("Created \(Date().formatted(dayTime))", font: BGPDFWriter.small, color: .gray, gap: 8)

            if options.sections.contains(.summary) {
                w.heading("Summary")
                w.row("Monthly income", money(monthlyTotal))
                w.row("Other income received", money(incomeTotal))
                w.row("Other income used for spending", money(usedTotal))
                w.row("Borrowed money received", money(borrowed))
                w.row("Money returned to me", money(returnedToMe))
                w.space(4)
                w.row("Daily expenses", money(expenseTotal))
                w.row("Group spends (what I paid)", money(myGroupTotal))
                w.row("Bills paid", money(billPaid))
                w.row("Money given (Udhari)", money(given))
                w.row("Borrowed money paid back", money(repaid))
                w.space(4)
                w.row("Total spent", money(spentTotal), font: BGPDFWriter.bold)
                if !options.useRange {
                    w.row("Total saved (all time)", money(saved), font: BGPDFWriter.bold)
                }
            }

            if options.sections.contains(.monthly) {
                w.heading("Money added (monthly income)")
                if months.isEmpty { w.text("Nothing in this period.", color: gray) }
                for m in months {
                    w.row(BGMonth.date(fromKey: m.key).formatted(.dateTime.month(.wide).year()), money(m.value))
                }
                if !months.isEmpty { w.row("Total", money(monthlyTotal), font: BGPDFWriter.bold) }
            }

            if options.sections.contains(.expenses) {
                w.heading("Daily expenses")
                if expenses.isEmpty { w.text("Nothing in this period.", color: gray) }
                for e in expenses {
                    let label = e.item.isEmpty ? e.title : "\(e.title) - \(e.item)"
                    w.row("\(e.date.formatted(day))   \(label)", money(e.amount))
                }
                if !expenses.isEmpty { w.row("Total", money(expenseTotal), font: BGPDFWriter.bold) }
            }

            if options.sections.contains(.groups) {
                w.heading("Group spends")
                if groups.isEmpty { w.text("Nothing in this period.", color: gray) }
                for g in groups {
                    w.row("\(g.activity)  (\(g.groupName), \(g.date.formatted(day)))", money(g.total), font: BGPDFWriter.bold)
                    for p in g.people {
                        w.row(p.isMe ? "\(p.name) (you)" : p.name, money(p.total), indent: 14)
                        for s in p.spends { w.row(s.title, money(s.amount), font: BGPDFWriter.small, color: gray, indent: 28) }
                    }
                    if g.people.count > 1 {
                        let result = BGSettle.calculate(g)
                        w.row("Equal share each", money(result.share), color: gray, indent: 14)
                        for t in result.transfers {
                            w.row("\(t.from) pays \(t.to)", money(t.amount), color: gray, indent: 14)
                        }
                    }
                    w.space(6)
                }
            }

            if options.sections.contains(.udhari) {
                w.heading("Udhari")
                var any = false
                for direction in BGDirection.allCases {
                    let people = data.udhari.filter { $0.direction == direction }
                        .map { p -> (BGUdhariPerson, [BGUdhariEntry]) in
                            (p, p.entries.filter { options.includes($0.date) }.sorted { $0.date < $1.date })
                        }
                        .filter { !$0.1.isEmpty }
                    if people.isEmpty { continue }
                    any = true
                    w.text(direction == .given ? "Money given" : "Money borrowed", font: BGPDFWriter.bold, gap: 4)
                    for (p, entries) in people {
                        w.row(p.name, money(entries.reduce(0) { $0 + $1.amount }), font: BGPDFWriter.bold, indent: 8)
                        for e in entries {
                            let note = e.reason.isEmpty ? "" : "  \(e.reason)"
                            w.row("\(e.date.formatted(day))\(note)", money(e.amount), indent: 22)
                            for r in e.returns {
                                w.row("returned \(r.date.formatted(day))", money(r.amount),
                                      font: BGPDFWriter.small, color: gray, indent: 36)
                            }
                            w.row(e.isCompleted ? "completed" : "pending", e.isCompleted ? "" : money(e.remaining),
                                  font: BGPDFWriter.small, color: gray, indent: 36)
                        }
                    }
                    w.space(4)
                }
                if !any { w.text("Nothing in this period.", color: gray) }
            }

            if options.sections.contains(.bills) {
                w.heading("Billing")
                var any = false
                for b in data.bills {
                    for i in b.items {
                        let rows = i.records.filter { r in
                            if let at = r.paidAt, r.isPaid { return options.includes(at) }
                            return options.includes(r.period)
                        }.sorted { $0.period < $1.period }
                        if rows.isEmpty { continue }
                        any = true
                        w.row("\(b.title) - \(i.name)", money(i.records.reduce(0) { $0 + ($1.amount ?? 0) }), font: BGPDFWriter.bold)
                        for r in rows {
                            let month = r.period.formatted(.dateTime.month(.wide).year())
                            if let a = r.amount, let at = r.paidAt {
                                w.row("\(month)   paid \(at.formatted(dayTime))", money(a), indent: 14)
                            } else {
                                w.row("\(month)   not paid", "", color: .red, indent: 14)
                            }
                        }
                        w.space(4)
                    }
                }
                if !any { w.text("Nothing in this period.", color: gray) }
            }

            if options.sections.contains(.income) {
                w.heading("Other income")
                if income.isEmpty && uses.isEmpty { w.text("Nothing in this period.", color: gray) }
                for i in income { w.row("\(i.date.formatted(day))   \(i.title)", money(i.amount)) }
                if !income.isEmpty { w.row("Total", money(incomeTotal), font: BGPDFWriter.bold) }
                if !uses.isEmpty {
                    w.space(6)
                    w.text("Used for spending", font: BGPDFWriter.bold, gap: 4)
                    for u in uses { w.row(u.date.formatted(day), money(u.amount)) }
                    w.row("Total used", money(usedTotal), font: BGPDFWriter.bold)
                }
            }
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Budget report.pdf")
        do { try pdf.write(to: url, options: .atomic); return url } catch { return nil }
    }
}