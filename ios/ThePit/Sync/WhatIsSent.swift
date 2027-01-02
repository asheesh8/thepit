import SwiftUI

/// Read before signing in, and any time after.
struct WhatIsSent: View {
    let to: String
    let back: () -> Void

    private var parts: [(name: String, first: String, rest: String)] {
        let app = Bundle.main.appName
        return [
            ("My trades", "Sent", "to my journal on the website, where only I see them until I share one."),
            (
                "My accounts, days and notes", "Sent,",
                "so a new iPhone gets everything back. Nobody sees them on the website."
            ),
            (
                "My check-ins", "Not sent unless I turn it on.",
                "They say how I slept, how I felt, and whether I was drinking, high or sick."
            ),
            ("My chart pictures", "Not sent.", "If I lose this iPhone, only its own backup can bring them back."),
            ("Who can see it", "Other traders can’t.", "The people who run \(app)’s server could."),
        ]
    }

    var body: some View {
        Screen {
            OpenedTop(title: "What gets sent", to: to, back: back)
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Block {
                        ForEach(Array(parts.enumerated()), id: \.element.name) { index, part in
                            if index > 0 { Hair() }
                            Explained(name: part.name, first: part.first, rest: part.rest)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.ground)
        } panel: {
        }
    }
}
