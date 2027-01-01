import SwiftUI

/// People to call, under any reply that isn't a critique. Both lines are only in the US.
/// Numbers checked 2027-01-01 at 988lifeline.org and ncpgambling.org. Check them again before launch.
struct BossHelp: View {
    var body: some View {
        BlockTitle(title: "Free, day and night, in the US")
        Block {
            HelpLine(name: "988", number: "988", when: "If you’re thinking about hurting yourself")
            Hair()
            HelpLine(
                name: "1-800-MY-RESET",
                number: "18006973738",
                when: "If trading has started to feel like gambling"
            )
        }
    }

    private struct HelpLine: View {
        let name: String
        let number: String
        let when: String
        @State private var isChoosing = false
        @Environment(\.openURL) private var openURL

        var body: some View {
            Button { isChoosing = true } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Call or text \(name)").font(.pitButton(19))
                        Text(when).font(.pitLabel(15)).foregroundStyle(Color.soft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14).frame(minHeight: 64).contentShape(Rectangle())
            }
            .buttonStyle(Pressed())
            .confirmationDialog(name, isPresented: $isChoosing, titleVisibility: .visible) {
                Button("Call") { open("tel") }
                Button("Text") { open("sms") }
            }
        }

        private func open(_ scheme: String) {
            guard let url = URL(string: "\(scheme):\(number)") else { return }
            openURL(url)
        }
    }
}
