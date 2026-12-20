//
//  BudgetModuleView.swift
//  TheDApp
//
//  The Budget module home: key gate, summary, and a tile for each section.
//  Each section (Daily expenses, Billing, Group spends, Udhari) is its own screen.
//

import SwiftUI
import UniformTypeIdentifiers

struct BudgetModuleView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session

    @State private var store = BudgetStore()
    @State private var showEditMonths = false
    @State private var showExport = false

    private let now = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BGHeader(title: "Budget") {
                    if store.isUnlocked {
                        Menu {
                            Button("Export as Doc", systemImage: "doc.richtext") { showExport = true }
                            Button("Lock Budget", systemImage: "lock.fill") { store.lock() }
                        } label: { Image(systemName: "ellipsis.circle") }
                    }
                }
                if store.isUnlocked {
                    home
                } else {
                    BudgetKeyGate(store: store)
                }
            }
            .bgScreen()
        }
        .onAppear { store.generateMonthlyBills() }
        .sheet(isPresented: $showEditMonths) { BudgetEditMonthsSheet(store: store) }
        .sheet(isPresented: $showExport) { BudgetExportSheet(store: store, name: session.userName) }
    }

    // MARK: Home

    private var home: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                summaryCard

                NavigationLink { BudgetExpensesScreen(store: store) } label: {
                    BGCard(icon: "cart.fill", color: BGColor.expenses, title: "Daily expenses",
                           subtitle: "\(BGMoney.text(store.expensesTotal(in: now))) spent this month", showsChevron: true)
                }
                NavigationLink { BudgetBillingScreen(store: store) } label: {
                    BGCard(icon: "doc.text.fill", color: store.unpaidBillCount > 0 ? .red : BGColor.billing,
                           title: "Billing", subtitle: billingDetail, showsChevron: true,
                           tint: store.unpaidBillCount > 0 ? .red : nil)
                }
                NavigationLink { BudgetGroupsScreen(store: store) } label: {
                    BGCard(icon: "person.3.fill", color: BGColor.groups, title: "Group spends",
                           subtitle: store.data.groups.isEmpty ? "Split costs with friends"
                           : "\(store.data.groups.count) group\(store.data.groups.count == 1 ? "" : "s")",
                           showsChevron: true)
                }
                NavigationLink { BudgetUdhariScreen(store: store) } label: {
                    BGCard(icon: "arrow.left.arrow.right", color: BGColor.udhari, title: "Udhari",
                           subtitle: udhariDetail, showsChevron: true)
                }
            }
            .buttonStyle(.plain)
            .padding()
        }
    }

    private var billingDetail: String {
        if store.data.bills.isEmpty { return "Bills and their monthly amounts" }
        let n = store.unpaidBillCount
        return n == 0 ? "All bills paid" : "\(n) not paid"
    }

    private var udhariDetail: String {
        let toGet = store.people(.given).reduce(0) { $0 + $1.pending }
        let toPay = store.people(.borrowed).reduce(0) { $0 + $1.pending }
        if toGet == 0 && toPay == 0 { return "Money given and borrowed" }
        return "To get \(BGMoney.text(toGet)) · To pay \(BGMoney.text(toPay))"
    }

    private var summaryCard: some View {
        BGBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Name").font(.caption).foregroundStyle(.secondary)
                        Text(session.userName.isEmpty ? "You" : session.userName).font(.headline)
                    }
                    Spacer()
                    NavigationLink { BudgetIncomeScreen(store: store) } label: {
                        Text("Other income")
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    Button("Edit") { Haptics.selection(); showEditMonths = true }
                        .buttonStyle(.bordered).controlSize(.small)
                }
                Divider()
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        stat("Total added", store.totalAdded)
                        stat("Total saved", store.totalSaved, tint: store.totalSaved < 0 ? .red : .green)
                    }
                    GridRow {
                        stat("This month added", store.added(in: now))
                        stat("This month opening", store.opening(for: now))
                    }
                    GridRow {
                        stat("This month spent", store.spent(in: now))
                        stat("Left this month", store.left(for: now))
                    }
                    GridRow {
                        stat("Other income left", store.otherIncomeLeft)
                        stat("Used from other income", store.incomeUsed(in: now))
                    }
                }
            }
        }
    }

    private func stat(_ label: String, _ value: Double, tint: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(BGMoney.text(value)).font(.headline).foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Key gate

struct BudgetKeyGate: View {
    let store: BudgetStore
    @State private var key = ""
    @State private var confirm = ""
    @State private var error: String?
    @State private var showReset = false

    // Backup: export the sealed data, or import a file when Budget is empty
    @State private var exportDocument = BudgetExportDocument()
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: BudgetTransfer.Package?
    @State private var showImportKey = false
    @State private var importKey = ""
    @State private var showWrongImportKey = false
    @State private var infoTitle = ""
    @State private var infoMessage = ""
    @State private var showInfo = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.secondary)
                        .padding(.top, 40)

                    Text(store.isSetUp ? "Enter your Budget key" : "Set your Budget key")
                        .font(.title2.weight(.semibold))

                    Text(store.isSetUp
                         ? "Type the encryption key you set for Budget."
                         : "Everything in Budget is encrypted with this key. It is never saved on the phone or sent anywhere, so it cannot be recovered. If you forget it, the data is lost.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    VStack(spacing: 10) {
                        field(store.isSetUp ? "Encryption key" : "Encryption key (min 6 characters)", text: $key)
                        if !store.isSetUp { field("Confirm key", text: $confirm) }
                    }

                    if let error {
                        Text(error).font(.subheadline).foregroundStyle(.red)
                    }
                }
                .padding(24)
            }

            VStack(spacing: 10) {
                if store.isSetUp {
                    BGPrimaryButton(title: "Unlock", action: unlock)
                        .disabled(key.isEmpty)
                    BGSecondaryButton(title: "Export Budget", icon: "square.and.arrow.up", action: exportBudget)
                    Button("Forgot key? Erase Budget data", role: .destructive) { showReset = true }
                        .font(.subheadline)
                } else {
                    BGPrimaryButton(title: "Set Key and Open", action: setKey)
                        .disabled(key.isEmpty || confirm.isEmpty)
                    // Budget is empty, so a backup can be brought back.
                    BGSecondaryButton(title: "Import Budget", icon: "square.and.arrow.down") { showImporter = true }
                }
            }
            .padding()
        }
        .fileExporter(isPresented: $showExporter, document: exportDocument,
                      contentType: BudgetTransfer.fileType, defaultFilename: BudgetTransfer.fileName) { result in
            switch result {
            case .success:
                present("Exported", "Keep the file and your Budget key safe. You need both to bring this data back.")
            case .failure(let error):
                present("Export failed", error.localizedDescription)
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
            handlePicked(result)
        }
        .alert("Import Budget", isPresented: $showImportKey) {
            SecureField("Encryption key", text: $importKey)
            Button("Import") { runImport() }
            Button("Cancel", role: .cancel) { pendingImport = nil; importKey = "" }
        } message: {
            Text("Enter the Budget key this file was exported with.")
        }
        .alert("Incorrect encryption key", isPresented: $showWrongImportKey) {
            Button("Try Again") { DispatchQueue.main.async { showImportKey = true } }
            Button("Cancel", role: .cancel) { pendingImport = nil }
        } message: {
            Text("That key can't open this file.")
        }
        .alert(infoTitle, isPresented: $showInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(infoMessage)
        }
        .alert("Erase all Budget data?", isPresented: $showReset) {
            Button("Erase", role: .destructive) { store.eraseEverything(); key = ""; error = nil }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Without the key the data cannot be opened. This deletes it so you can start again with a new key.")
        }
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        SecureField(placeholder, text: text)
            .textContentType(.password)
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func present(_ title: String, _ message: String) {
        infoTitle = title; infoMessage = message; showInfo = true
    }

    private func exportBudget() {
        do {
            exportDocument = BudgetExportDocument(data: try store.exportFile())
            Haptics.right()
            showExporter = true
        } catch {
            present("Export failed", error.localizedDescription)
        }
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            present("Couldn't open the file", error.localizedDescription)
        case .success(let url):
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), let package = try? BudgetTransfer.unpack(data) else {
                present("Not a Budget file", BudgetTransferError.notABudgetFile.localizedDescription)
                return
            }
            pendingImport = package
            importKey = ""
            DispatchQueue.main.async { showImportKey = true }
        }
    }

    private func runImport() {
        defer { importKey = "" }
        guard let package = pendingImport else { return }
        do {
            try BudgetTransfer.check(package, keyText: importKey)
            if store.install(package, keyText: importKey) {
                pendingImport = nil
                Haptics.adding(); Sounds.right()
            } else {
                present("Import failed", "The file could not be opened.")
            }
        } catch BudgetTransferError.wrongKey {
            Haptics.wrong(); Sounds.wrong()
            showWrongImportKey = true
        } catch {
            Haptics.wrong()
            pendingImport = nil
            present("Import failed", error.localizedDescription)
        }
    }

    private func unlock() {
        if store.unlock(key) {
            Haptics.right(); Sounds.right()
        } else {
            error = "Incorrect key."
            key = ""
            Haptics.wrong(); Sounds.wrong()
        }
    }

    private func setKey() {
        guard key.count >= 6 else { error = "Use at least 6 characters."; Haptics.wrong(); return }
        guard key == confirm else { error = "The two keys don't match."; Haptics.wrong(); return }
        do {
            try store.setKey(key)
            Haptics.right(); Sounds.right()
        } catch {
            self.error = "Could not set the key."
        }
    }
}

// MARK: - Edit monthly "added" amounts

struct BudgetEditMonthsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BudgetStore

    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var texts: [String: String] = [:]     // "yyyy-MM" -> typed text

    private let months = Calendar.current.monthSymbols

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Year  \(String(year))", value: $year, in: 2000...2100)
                } footer: {
                    Text("Enter your fixed monthly income (for example your salary) for each month. Money from outside it goes in Other income.")
                }
                Section {
                    ForEach(0..<12, id: \.self) { i in
                        let k = BGMonth.key(year: year, month: i + 1)
                        HStack {
                            Text(months[i])
                            Spacer()
                            TextField("0", text: binding(k))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 140)
                        }
                    }
                }
            }
            .navigationTitle("Money added")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).fontWeight(.semibold) }
            }
            .onAppear(perform: load)
        }
    }

    private func binding(_ k: String) -> Binding<String> {
        Binding(get: { texts[k] ?? "" }, set: { texts[k] = $0 })
    }

    private func load() {
        for (k, v) in store.data.monthly {
            texts[k] = v == v.rounded() ? String(Int(v)) : String(v)
        }
    }

    private func save() {
        var out: [String: Double] = [:]
        for (k, t) in texts {
            if t.trimmingCharacters(in: .whitespaces).isEmpty { out[k] = 0 }
            else if let v = BGMoney.parse(t) { out[k] = v }
        }
        store.setMonthly(out)
        Haptics.adding(); Sounds.adding()
        dismiss()
    }
}
