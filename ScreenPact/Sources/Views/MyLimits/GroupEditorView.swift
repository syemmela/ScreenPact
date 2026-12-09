import SwiftUI
import FamilyControls

struct GroupEditorView: View {
    @ObservedObject var viewModel: LimitsViewModel
    let editingGroup: TrackedGroup?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var dailyLimitMinutes: Int
    @State private var selection: FamilyActivitySelection
    @State private var isPickerPresented = false

    init(viewModel: LimitsViewModel, editingGroup: TrackedGroup?) {
        self.viewModel = viewModel
        self.editingGroup = editingGroup
        _name = State(initialValue: editingGroup?.name ?? "")
        _dailyLimitMinutes = State(initialValue: editingGroup?.dailyLimitMinutes ?? 60)
        if let data = editingGroup?.selectionData, let decoded = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) {
            _selection = State(initialValue: decoded)
        } else {
            _selection = State(initialValue: FamilyActivitySelection())
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Group name") {
                    TextField("e.g. Social, Games", text: $name)
                }
                Section("Daily limit") {
                    Stepper("\(dailyLimitMinutes) minutes", value: $dailyLimitMinutes, in: 15...480, step: 15)
                }
                Section("Apps & categories") {
                    Button("Choose Apps") { isPickerPresented = true }
                    Text("\(selection.applicationTokens.count) apps, \(selection.categoryTokens.count) categories selected")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(editingGroup == nil ? "New Group" : "Edit Group")
            .familyActivityPicker(isPresented: $isPickerPresented, selection: $selection)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        if let editingGroup {
            guard let data = try? JSONEncoder().encode(selection) else { return }
            var updated = editingGroup
            updated.name = name
            updated.dailyLimitMinutes = dailyLimitMinutes
            updated.selectionData = data
            viewModel.updateGroup(updated)
        } else {
            viewModel.addGroup(name: name, dailyLimitMinutes: dailyLimitMinutes, selection: selection)
        }
        dismiss()
    }
}
