import SwiftUI

/// A face, a name, and one line about them. The top of everyone's page.
struct Face: View {
    let name: String
    let photo: String?
    let about: String
    /// Shows a chevron, for my own page, where it opens what I can change.
    var opens = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Photo(name: name, address: photo, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    // A long name goes on to a second line. With a scale factor, a name that was already there while
                    // the page came in stayed at its smallest size.
                    .font(.pitBold(24)).tracking(-0.5).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(about)
                    .font(.pitLabel(16)).foregroundStyle(Color.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if opens {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}
