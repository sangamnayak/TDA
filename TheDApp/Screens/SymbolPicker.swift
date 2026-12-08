//
//  SymbolPicker.swift
//  TheDApp
//
//  Created by Sangam Nayak on 08/12/26.
//

import SwiftUI

struct SymbolPicker: View {
    static let options = [
        "folder.fill", "briefcase.fill", "book.fill", "graduationcap.fill", "house.fill", "heart.fill",
        "star.fill", "bolt.fill", "leaf.fill", "flame.fill", "cart.fill", "creditcard.fill",
        "airplane", "car.fill", "camera.fill", "music.note", "gamecontroller.fill", "dumbbell.fill",
        "cross.case.fill", "lightbulb.fill", "wrench.and.screwdriver.fill", "bubble.left.fill", "globe", "gift.fill"
    ]

    @Binding var selection: String

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 6)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Self.options, id: \.self) { name in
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
            }
        }
    }
}
