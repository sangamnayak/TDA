//
//  SymbolPicker.swift
//  TheDApp
//
//  Created by Sangam Nayak on 08/12/26.
//

import SwiftUI

struct SymbolPicker: View {
    /// Every available symbol. `options[0]` is still "folder.fill", so existing defaults keep working.
    static let options = SymbolCatalog.all

    @Binding var selection: String

    @State private var search = ""
    @State private var categoryID = "all"

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    private var isSearching: Bool {
        !search.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var visible: [String] {
        if isSearching {
            let query = search.trimmingCharacters(in: .whitespaces).lowercased()
            return Self.options.filter { $0.contains(query) }
        }
        if categoryID == "all" { return Self.options }
        return SymbolCatalog.categories.first { $0.id == categoryID }?.symbols ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            searchField
            categoryChips

            ScrollViewReader { proxy in
                ScrollView {
                    if visible.isEmpty {
                        Text("No symbols match “\(search)”")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(visible, id: \.self) { name in
                                symbolButton(name).id(name)
                            }
                        }
                        .padding(2)
                    }
                }
                .frame(height: 260)
                .onAppear { proxy.scrollTo(selection, anchor: .center) }
                .onChange(of: categoryID) { _, _ in
                    if let first = visible.first { proxy.scrollTo(first, anchor: .top) }
                }
            }

            Text("\(visible.count) symbols")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Pieces

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search symbols (e.g. heart, car, book)", text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(id: "all", title: "All")
                ForEach(SymbolCatalog.categories) { category in
                    chip(id: category.id, title: category.title)
                }
            }
        }
        .opacity(isSearching ? 0.4 : 1)
        .disabled(isSearching)
    }

    private func chip(id: String, title: String) -> some View {
        let selected = categoryID == id
        return Button { categoryID = id } label: {
            Text(title)
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? Color.accentColor : Color(.secondarySystemBackground), in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func symbolButton(_ name: String) -> some View {
        Button { selection = name } label: {
            Image(systemName: name)
                .font(.title3)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selection == name ? Color.accentColor.opacity(0.2)
                                              : Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(selection == name ? Color.accentColor : .clear, lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name.replacingOccurrences(of: ".", with: " "))
    }
}
