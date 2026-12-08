import SwiftUI

/// One shared surface per home section; embedded charts remain unframed.
struct SleepDashboardCard<Content: View>: View {
    let identifier: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18, content: content)
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background { CanopyCardSurface() }
            .accessibilityElement(children: .contain).accessibilityIdentifier(identifier)
    }
}
