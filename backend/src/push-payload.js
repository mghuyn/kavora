import { randomUUID } from 'node:crypto';

export function pushPayload({ type, shopId, title, body, eventId = randomUUID() }) {
  // Data-only Android messages are not collapsed by FCM. The app posts each
  // notification to Android with its own stable identifier, even in background.
  return {
    data: { type, shopId, title, body, eventId },
    android: { priority: 'high', ttl: 24 * 60 * 60 * 1000 },
    // Preserve visible Apple delivery if an iOS build is configured later.
    apns: {
      headers: { 'apns-push-type': 'alert', 'apns-priority': '10' },
      payload: { aps: { alert: { title, body }, sound: 'default' } },
    },
  };
}
