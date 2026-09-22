//
//  ScreenGuard.swift
//  TheDApp
//
//  Created by CSPDCL on 22/09/26.
//

import SwiftUI
import UIKit

// MARK: - ======================= Screenshot Protection =======================

/// Custom UIView wrapper that redirects subviews into UITextField's secure text canvas,
/// causing the system compositor to capture only a blank/black frame.
class SecureContainerView: UIView {
    private let secureField: UITextField = {
        let field = UITextField()
        field.isSecureTextEntry = true
        field.backgroundColor = .clear
        field.isUserInteractionEnabled = true
        return field
    }()

    private var secureContainer: UIView? {
        return secureField.subviews.first(where: {
            let name = type(of: $0).description()
            return name.contains("Canvas") || name.contains("TextEffects")
        }) ?? secureField.subviews.first
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupSecureHierarchy()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSecureHierarchy()
    }

    private func setupSecureHierarchy() {
        addSubview(secureField)
        secureField.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            secureField.topAnchor.constraint(equalTo: topAnchor),
            secureField.bottomAnchor.constraint(equalTo: bottomAnchor),
            secureField.leadingAnchor.constraint(equalTo: leadingAnchor),
            secureField.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    func addProtectedSubview(_ view: UIView) {
        let targetView = secureContainer ?? secureField
        targetView.addSubview(view)
    }
}

/// SwiftUI wrapper for embedding arbitrary SwiftUI views inside SecureContainerView
struct ProtectedViewContainer<Content: View>: UIViewRepresentable {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func makeUIView(context: Context) -> SecureContainerView {
        let secureView = SecureContainerView()
        let hostingController = UIHostingController(rootView: content)
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false

        secureView.addProtectedSubview(hostingController.view)

        NSLayoutConstraint.activate([
            hostingController.view.topAnchor.constraint(equalTo: secureView.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: secureView.bottomAnchor),
            hostingController.view.leadingAnchor.constraint(equalTo: secureView.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: secureView.trailingAnchor)
        ])

        return secureView
    }

    func updateUIView(_ uiView: SecureContainerView, context: Context) {}
}

extension View {
    func makeScreenshotProtected() -> some View {
        ProtectedViewContainer {
            self
        }
    }
}
