//
//  BudgetShared.swift
//  TheDApp
//
//  Pieces every Budget screen shares. They copy the Projects screen exactly:
//  the same header, the same cards (tinted icon tile, title, grey detail, ⋯ menu),
//  and the same big buttons at the bottom.
//

import SwiftUI

/// Same header as the Projects, Reminder and To Do modules.
struct BGHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Image(systemName: AppModule.budget.icon)
                .foregroundStyle(AppModule.budget.color)

            Text(title)
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()

            trailing()
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }
}

extension BGHeader where Trailing == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

/// A screen with the header on top and no system navigation bar.
extension View {
    func bgScreen() -> some View {
        self.toolbar(.hidden, for: .navigationBar)
    }
}

struct BGID: Identifiable, Hashable { let id: UUID }

// MARK: - Card (like ProjectCard)

struct BGAction: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    var role: ButtonRole? = nil
    let handler: () -> Void
}

struct BGCard<Extra: View>: View {
    let icon: String
    let color: Color
    let title: String
    var subtitle: String?
    var actions: [BGAction]
    var showsChevron: Bool
    var tint: Color?
    @ViewBuilder var extra: () -> Extra

    init(icon: String, color: Color, title: String, subtitle: String? = nil,
         actions: [BGAction] = [], showsChevron: Bool = false, tint: Color? = nil,
         @ViewBuilder extra: @escaping () -> Extra) {
        self.icon = icon; self.color = color; self.title = title; self.subtitle = subtitle
        self.actions = actions; self.showsChevron = showsChevron; self.tint = tint; self.extra = extra
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 48, height: 48)
                .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                extra()
            }
            .padding(.trailing, actions.isEmpty ? 0 : 28)

            Spacer(minLength: 0)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background {
            // A soft, see-through colour (used for bills that are not paid). It sits on top of the card colour.
            if let tint { RoundedRectangle(cornerRadius: 16).fill(tint.opacity(0.18)) }
        }
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .topTrailing) {
            if !actions.isEmpty {
                Menu {
                    ForEach(actions) { a in
                        Button(a.title, systemImage: a.icon, role: a.role, action: a.handler)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
            }
        }
    }
}

extension BGCard where Extra == EmptyView {
    init(icon: String, color: Color, title: String, subtitle: String? = nil,
         actions: [BGAction] = [], showsChevron: Bool = false, tint: Color? = nil) {
        self.init(icon: icon, color: color, title: title, subtitle: subtitle,
                  actions: actions, showsChevron: showsChevron, tint: tint) { EmptyView() }
    }
}

/// A plain card with any content, same look as BGCard.
struct BGBox<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct BGSectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}

// MARK: - Bottom buttons (same as Create New Project / Import Project)

struct BGPrimaryButton: View {
    let title: String
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Group {
                if let icon { Label(title, systemImage: icon) } else { Text(title) }
            }
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

struct BGSecondaryButton: View {
    let title: String
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Group {
                if let icon { Label(title, systemImage: icon) } else { Text(title) }
            }
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}

struct BGEmptyState: View {
    let icon: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: icon).font(.system(size: 56)).foregroundStyle(.secondary)
            Text(title).font(.title2.weight(.semibold))
            if !message.isEmpty {
                Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }
}

enum BGColor {
    static let expenses = Color.orange
    static let billing = Color.blue
    static let groups = Color.purple
    static let udhari = Color.teal
}
