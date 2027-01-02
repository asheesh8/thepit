import SwiftUI

struct StrategiesView: View {
    var body: some View {
        Screen {
            JournalTitle()
        } content: {
            StrategyList()
        } panel: {
            WriteAStrategy()
        }
    }
}
