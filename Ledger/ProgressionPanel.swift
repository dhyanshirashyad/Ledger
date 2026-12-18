import SwiftUI

struct ProgressionPanel: View {
    @EnvironmentObject var store: Store
    let move: Movement
    let right: Bool
    @State private var target = 12
    @State private var hits = 2
    @State private var increment: Double?
    var body: some View {
        Section {
            DisclosureGroup("Double progression") {
                Stepper("Target · \(target) reps", value: $target, in: 1...100)
                Stepper("Sessions · \(hits)", value: $hits, in: 1...10)
                NumberBox(title: "Increase · \(store.symbol)", number: $increment)
                let amount = increment ?? store.unit.barbellIncrement
                let rule = DoubleProgression(target: target, increment: store.kg(amount), sessions: hits)
                Text("Checks every working and top set at one load in the latest \(hits) comparable sessions, across all dates. Increase by \(amount.short) \(store.symbol) only when every set meets the target.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let next = rule.next(in: store.book.history, movement: move, right: right) {
                    Text("Rule met · next load \(store.display(next).short) \(store.symbol)").bold().foregroundStyle(Color.tide)
                } else {
                    Text("No change suggested. Target unmet or insufficient matching data.").font(.subheadline)
                }
            }
        }
    }
}
