import SwiftUI

/// The maker's quiet signature in the panel's bottom corner; opens their GitHub page.
struct AuthorCredit: View {
    static let pageURL = URL(string: "https://github.com/albooren")
    /// Distance from the panel's bottom edge.
    static let bottomMargin: CGFloat = 6

    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(verbatim: "powered by").foregroundStyle(.secondary)
                Text(verbatim: "albooren").fontWeight(.semibold)
                    .foregroundStyle(Color.primary.opacity(hovering ? 1 : 0.8))
                    .underline(hovering)
            }
            .font(.system(size: 10.5))
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(Text(verbatim: "github.com/albooren"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "powered by albooren"))
        .accessibilityAddTraits(.isLink)
        .accessibilityAction(.default, action)
    }
}
