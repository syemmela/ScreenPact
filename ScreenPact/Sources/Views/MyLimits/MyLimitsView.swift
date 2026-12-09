import SwiftUI

struct MyLimitsView: View {
    @ObservedObject var viewModel: LimitsViewModel
    @State private var isAddingGroup = false
    @State private var editingGroup: TrackedGroup?

    var body: some View {
        NavigationStack {
            List {
                if !viewModel.proposals.isEmpty {
                    Section("Suggested by friends") {
                        ForEach(viewModel.proposals) { proposal in
                            ProposalRow(
                                proposal: proposal,
                                onApprove: { Task { await viewModel.approve(proposal) } },
                                onReject: { Task { await viewModel.reject(proposal) } }
                            )
                        }
                    }
                }

                ForEach(viewModel.groups) { group in
                    Button {
                        editingGroup = group
                    } label: {
                        GroupRow(group: group, progress: viewModel.progress(for: group))
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { indexSet in
                    indexSet.map { viewModel.groups[$0] }.forEach(viewModel.deleteGroup)
                }

                Section {
                    NavigationLink("My Usage") {
                        UsageReportView()
                    }
                }
            }
            .navigationTitle("My Limits")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { isAddingGroup = true }) {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $isAddingGroup) {
                GroupEditorView(viewModel: viewModel, editingGroup: nil)
            }
            .sheet(item: $editingGroup) { group in
                GroupEditorView(viewModel: viewModel, editingGroup: group)
            }
            .alert("Error", isPresented: .constant(viewModel.errorMessage != nil), actions: {
                Button("OK") { viewModel.errorMessage = nil }
            }, message: {
                Text(viewModel.errorMessage ?? "")
            })
        }
    }
}

private struct ProposalRow: View {
    let proposal: LimitProposal
    let onApprove: () -> Void
    let onReject: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(proposal.groupName).font(.headline)
                Text("\(proposal.dailyLimitMinutes) min/day").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Approve", action: onApprove).buttonStyle(.borderedProminent)
            Button("Reject", action: onReject).buttonStyle(.bordered)
        }
    }
}

private struct GroupRow: View {
    let group: TrackedGroup
    let progress: ProgressStep?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(group.name).font(.headline)
            if let progress {
                Text("\(progress.step)+ min / \(group.dailyLimitMinutes) min limit\(progress.limitHit ? " — limit hit" : "")")
                    .font(.subheadline)
                    .foregroundStyle(progress.limitHit ? .red : .secondary)
            } else {
                Text("0 min / \(group.dailyLimitMinutes) min limit")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
