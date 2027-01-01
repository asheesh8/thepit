import SwiftUI

/// Addresses nobody has decided yet. A row appears once its address is filled in, so no button goes nowhere.
enum Links {
    /// Apple needs a privacy policy link inside the app before it can be sold or tested in public.
    static let privacy: URL? = nil
    /// Where a trader can write to ThePit, such as a mailto link.
    static let contact: URL? = nil
}

struct SettingsView: View {
    @Environment(Pit.self) private var pit

    var body: some View {
        Screen {
            TopBar(left: "Settings") { Button("Done") { pit.show(.review) }.frame(minWidth: 44, minHeight: 44, alignment: .trailing) }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 0) {
                        row("My data", "on this iPhone") { pit.page = .about }
                        if let privacy = Links.privacy { link("Privacy policy", privacy) }
                        if let contact = Links.contact { link("Write to ThePit", contact) }
                        Rule()
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 24)
            }
        } panel: {}
    }

    private func link(_ label: String, _ url: URL) -> some View {
        Link(destination: url) { line(label, "") }
    }

    private func row(_ label: String, _ value: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { line(label, value) }.buttonStyle(Pressed()).accessibilityLabel(label)
    }

    private func line(_ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Rule()
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.pitBold(28)).tracking(-0.7)
                Spacer(minLength: 12)
                Text(value).font(.pitLabel(17))
            }
            .frame(minHeight: 64)
        }
        .contentShape(Rectangle())
    }
}
