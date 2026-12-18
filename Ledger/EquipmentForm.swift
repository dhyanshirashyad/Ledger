import SwiftUI

struct EquipmentForm: View {
    @State var profile: Equipment
    let apply: (Equipment) -> Void
    var body: some View {
        NavigationStack {
            Form {
                Section("Location") {
                    TextField("Machine or equipment ID", text: $profile.machine)
                    TextField("Gym", text: $profile.gym)
                }
                Section("Setup") {
                    TextField("Attachment", text: $profile.attachment)
                    TextField("Grip", text: $profile.grip)
                    TextField("Bench angle", text: $profile.angle)
                    TextField("Range of motion", text: $profile.range)
                    TextField("Tempo", text: $profile.tempo)
                    TextField("Assistance setting", text: $profile.assistance)
                }
                Section {
                    Toggle("Belt", isOn: $profile.belt)
                    Toggle("Straps", isOn: $profile.straps)
                    if profile.straps {
                        Text("Forearm credit × \(profile.gripFactor.short)")
                        Slider(value: $profile.gripFactor, in: 0...1, step: 0.05)
                            .accessibilityLabel("Forearm credit multiplier")
                    }
                } footer: {
                    Text("The multiplier affects estimated forearm credits. Save the movement to store this setup. Existing workouts keep their original equipment.")
                }
            }.navigationTitle("Equipment")
                .toolbar { Button("Apply") { apply(profile) }.disabled(!profile.valid) }
        }
    }
}
