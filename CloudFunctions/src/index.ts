import { initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { onDocumentCreated, onDocumentUpdated, onDocumentWritten } from "firebase-functions/v2/firestore";

initializeApp();
const db = getFirestore();
const messaging = getMessaging();

async function tokensFor(uid: string): Promise<string[]> {
  const doc = await db.collection("users").doc(uid).get();
  return (doc.data()?.fcmTokens as string[] | undefined) ?? [];
}

async function displayNameFor(uid: string): Promise<string> {
  const doc = await db.collection("users").doc(uid).get();
  return (doc.data()?.displayName as string | undefined) ?? "A friend";
}

async function acceptedFriendUids(uid: string): Promise<string[]> {
  const snapshot = await db.collection("friendships")
    .where("uids", "array-contains", uid)
    .where("status", "==", "accepted")
    .get();
  return snapshot.docs
    .map((d) => (d.data().uids as string[]).find((other) => other !== uid))
    .filter((other): other is string => !!other);
}

async function sendToUid(uid: string, title: string, body: string, data: Record<string, string> = {}) {
  const tokens = await tokensFor(uid);
  if (tokens.length === 0) return;
  await messaging.sendEachForMulticast({
    tokens,
    notification: { title, body },
    data,
  });
}

// Unlock request created -> notify the friend who needs to approve/deny.
export const onUnlockRequestCreated = onDocumentCreated(
  "unlockRequests/{fromUid}/requests/{requestId}",
  async (event) => {
    const request = event.data?.data();
    if (!request) return;
    const name = await displayNameFor(request.fromUid);
    await sendToUid(
      request.toFriendUid,
      `${name} needs more time`,
      `+${request.extraMinutes} min for ${request.groupName}`,
      { type: "unlockRequest", requestId: event.params.requestId }
    );
  }
);

// Unlock request resolved (approved/denied) -> notify the requester.
export const onUnlockRequestResolved = onDocumentUpdated(
  "unlockRequests/{fromUid}/requests/{requestId}",
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after || before.status === after.status) return;
    if (after.status !== "approved" && after.status !== "denied") return;

    const name = await displayNameFor(after.toFriendUid);
    const verb = after.status === "approved" ? "approved" : "denied";
    await sendToUid(
      after.fromUid,
      `${name} ${verb} your request`,
      `${after.groupName}: +${after.extraMinutes} min`,
      { type: "unlockRequestResolved", requestId: event.params.requestId, status: after.status }
    );
  }
);

// Limit proposal created -> notify the owner to approve/reject.
export const onLimitProposalCreated = onDocumentCreated(
  "limitProposals/{uid}/items/{proposalId}",
  async (event) => {
    const proposal = event.data?.data();
    if (!proposal) return;
    const name = await displayNameFor(proposal.fromUid);
    await sendToUid(
      event.params.uid,
      `${name} suggested a limit`,
      `${proposal.groupName}: ${proposal.dailyLimitMinutes} min/day`,
      { type: "limitProposal", proposalId: event.params.proposalId }
    );
  }
);

// A friend's device changed one of my groups remotely -> notify me + wake my app in background
// so it can reschedule DeviceActivity monitoring with the new limit right away.
export const onGroupChangedByFriend = onDocumentWritten(
  "groups/{uid}/items/{groupId}",
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after || !after.updatedBy || after.updatedBy === event.params.uid) return;
    if (before?.dailyLimitMinutes === after.dailyLimitMinutes) return;

    const name = await displayNameFor(after.updatedBy);
    const tokens = await tokensFor(event.params.uid);
    if (tokens.length === 0) return;
    await messaging.sendEachForMulticast({
      tokens,
      notification: { title: `${name} changed your limit`, body: `${after.name}: ${after.dailyLimitMinutes} min/day` },
      data: { type: "groupChanged", groupId: event.params.groupId },
      apns: { payload: { aps: { "content-available": 1 } } },
    });
  }
);

// A group's progress hit its limit today -> notify accepted friends.
export const onLimitHit = onDocumentWritten(
  "progress/{uid}/daily/{date}",
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after) return;

    const newlyHitGroups = Object.entries(after.groups ?? {}).filter(([groupId, g]: [string, any]) => {
      const prev = before?.groups?.[groupId];
      return g.limitHit && !prev?.limitHit;
    });
    if (newlyHitGroups.length === 0) return;

    const name = await displayNameFor(event.params.uid);
    const friends = await acceptedFriendUids(event.params.uid);
    for (const [, group] of newlyHitGroups as [string, any][]) {
      await Promise.all(friends.map((friendUid) =>
        sendToUid(friendUid, `${name} hit a limit`, `${group.name}: ${group.limitMinutes} min/day`, { type: "limitHit" })
      ));
    }
  }
);
