// MARK: - EmptyStateView.swift

import SwiftUI

struct EmptyStateView: View {
    let isSearchActive: Bool

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: isSearchActive ? "magnifyingglass" : "clipboard")
                .font(.system(size: 40, weight: .ultraLight))
                .foregroundColor(.secondary)
            VStack(spacing: 6) {
                Text(isSearchActive ? "No results found" : "No clipboard history")
                    .font(.headline).foregroundColor(.secondary)
                Text(isSearchActive
                     ? "Try a different search term."
                     : "Start copying text, links, or images and they'll appear here.")
                    .font(.subheadline)
                    .foregroundColor(Color.secondary.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 240)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
