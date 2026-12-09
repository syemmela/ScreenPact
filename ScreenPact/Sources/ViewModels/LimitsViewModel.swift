import Foundation
import FamilyControls
import FirebaseFirestore

@MainActor
final class LimitsViewModel: ObservableObject {
    @Published private(set) var groups: [TrackedGroup]
    @Published private(set) var authorizationStatus: ScreenTimeAuthStatus
    @Published private(set) var proposals: [LimitProposal] = []
    @Published var errorMessage: String?

    private let screenTime: ScreenTimeServicing
    private let firestore = FirestoreService.shared
    private let uid: String
    private var remoteGroupsListener: ListenerRegistration?
    private var proposalsListener: ListenerRegistration?
    private var approvedUnlockRequestsListener: ListenerRegistration?

    init(uid: String, screenTime: ScreenTimeServicing? = nil) {
        self.uid = uid
        self.screenTime = screenTime ?? ScreenTimeServiceFactory.make()
        self.groups = AppGroupStore.shared.groups
        self.authorizationStatus = self.screenTime.authorizationStatus

        remoteGroupsListener = firestore.observeGroups(for: uid) { [weak self] remoteGroups in
            Task { @MainActor in self?.reconcile(remoteGroups) }
        }
        proposalsListener = firestore.observeProposals(for: uid) { [weak self] proposals in
            self?.proposals = proposals
        }
        approvedUnlockRequestsListener = firestore.observeApprovedUnlockRequests(for: uid) { [weak self] requests in
            Task { @MainActor in await self?.applyApprovedUnlockRequests(requests) }
        }
    }

    deinit {
        remoteGroupsListener?.remove()
        proposalsListener?.remove()
        approvedUnlockRequestsListener?.remove()
    }

    func requestAuthorization() async {
        do {
            try await screenTime.requestAuthorization()
            authorizationStatus = screenTime.authorizationStatus
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func addGroup(name: String, dailyLimitMinutes: Int, selection: FamilyActivitySelection) {
        guard let data = try? JSONEncoder().encode(selection) else { return }
        groups.append(TrackedGroup(name: name, dailyLimitMinutes: dailyLimitMinutes, selectionData: data))
        persistAndReschedule()
    }

    func updateGroup(_ group: TrackedGroup) {
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[index] = group
        persistAndReschedule()
    }

    func deleteGroup(_ group: TrackedGroup) {
        groups.removeAll { $0.id == group.id }
        persistAndReschedule()
    }

    func progress(for group: TrackedGroup) -> ProgressStep? {
        AppGroupStore.shared.todayProgress[group.id]
    }

    func syncNow() async {
        await SyncService.shared.syncNow(uid: uid)
    }

    /// Re-applies the persisted (friend-change-free) limits to DeviceActivity monitoring.
    /// Called on every foreground so a temporary grantExtraTime bump heals back to normal —
    /// ponytail: the schedule otherwise keeps a bumped threshold indefinitely since
    /// DeviceActivityCenter doesn't revert it at midnight on its own; the fix if the app is
    /// never reopened the next day would be a server-side midnight job, skipped for now.
    func healScheduleToPersistedLimits() {
        try? screenTime.startMonitoring(groups: groups)
    }

    /// A friend with "suggest" permission proposed this change — approving applies it locally,
    /// same as if I'd set it myself.
    func approve(_ proposal: LimitProposal) async {
        guard let proposalId = proposal.id,
              let index = groups.firstIndex(where: { $0.id == proposal.groupId }) else { return }
        groups[index].dailyLimitMinutes = proposal.dailyLimitMinutes
        persistAndReschedule()
        try? await firestore.resolveProposal(forUid: uid, proposalId: proposalId, approve: true)
    }

    func reject(_ proposal: LimitProposal) async {
        guard let proposalId = proposal.id else { return }
        try? await firestore.resolveProposal(forUid: uid, proposalId: proposalId, approve: false)
    }

    /// A friend with "set" permission changed a limit directly in Firestore — pick it up here,
    /// apply it to the local TrackedGroup (never touching the device-local selectionData/tokens),
    /// and reschedule DeviceActivity monitoring with the new threshold.
    private func reconcile(_ remoteGroups: [RemoteGroup]) {
        var changed = false
        for remote in remoteGroups {
            guard let remoteId = remote.id,
                  let index = groups.firstIndex(where: { $0.id == remoteId }),
                  groups[index].dailyLimitMinutes != remote.dailyLimitMinutes else { continue }
            groups[index].dailyLimitMinutes = remote.dailyLimitMinutes
            changed = true
        }
        guard changed else { return }
        AppGroupStore.shared.groups = groups
        do {
            try screenTime.startMonitoring(groups: groups)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// A friend approved my unlock request — clear today's shield for that group and give it a
    /// one-time higher effective limit for today only (not persisted, so it heals back tomorrow).
    private func applyApprovedUnlockRequests(_ requests: [UnlockRequest]) async {
        for request in requests {
            guard let requestId = request.id else { continue }
            screenTime.clearShield(groupId: request.groupId)
            var bumped = groups
            if let index = bumped.firstIndex(where: { $0.id == request.groupId }) {
                bumped[index].dailyLimitMinutes += request.extraMinutes
            }
            try? screenTime.startMonitoring(groups: bumped)
            try? await firestore.markUnlockRequestGranted(fromUid: uid, requestId: requestId)
        }
    }

    private func persistAndReschedule() {
        AppGroupStore.shared.groups = groups
        do {
            try screenTime.startMonitoring(groups: groups)
        } catch {
            errorMessage = error.localizedDescription
        }
        Task { await syncNow() }
    }
}
