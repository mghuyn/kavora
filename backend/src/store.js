import { emptyState } from "./data.js";
export class MemoryStore {
  constructor(state = emptyState()) {
    this.state = structuredClone(state);
    // Module tích hợp hiện thử bằng RAM; chưa ghi vào bộ bảng SQL cũ.
    this.state.integrationDemo = true;
    this.queue = Promise.resolve();
  }
  async read() {
    await this.queue;
    return structuredClone(this.state);
  }
  async transact(fn) {
    const task = this.queue.then(async () => {
      const draft = structuredClone(this.state);
      const result = await fn(draft);
      this.state = draft;
      return result;
    });
    this.queue = task.catch(() => {});
    return task;
  }

  async listChatMessages(shopId, { cursor = null, limit = 40 } = {}) {
    await this.queue;
    const older = (row) =>
      !cursor ||
      row.createdAt < cursor.createdAt ||
      (row.createdAt === cursor.createdAt && row.id < cursor.id);
    const rows = this.state.chatMessages
      .filter((row) => row.shopId === shopId && older(row))
      .sort(
        (a, b) =>
          b.createdAt.localeCompare(a.createdAt) || b.id.localeCompare(a.id),
      );
    return {
      messages: rows.slice(0, limit).reverse(),
      hasMore: rows.length > limit,
    };
  }

  async appendChatMessage(message, outboxId) {
    return this.transact((state) => {
      state.chatMessages.push(message);
      state.revision++;
      state.outbox.push({
        id: outboxId,
        shopId: message.shopId,
        revision: state.revision,
        createdAt: message.createdAt,
        published: false,
      });
      return { message, revision: state.revision };
    });
  }

  async chatPushTokens(shopId, senderId) {
    await this.queue;
    return [
      ...new Set(
        this.state.pushDevices
          .filter(
            (device) => device.shopId === shopId && device.userId !== senderId,
          )
          .filter((device) =>
            this.state.users.some(
              (user) => user.id === device.userId && user.active,
            ),
          )
          .map((device) => device.token),
      ),
    ];
  }

  async saveChatDevice(device) {
    await this.transact((state) => {
      state.pushDevices = state.pushDevices.filter(
        (row) => row.token !== device.token,
      );
      state.pushDevices.push(device);
    });
  }

  async removeChatDevice(userId, token) {
    await this.transact((state) => {
      state.pushDevices = state.pushDevices.filter(
        (row) => !(row.userId === userId && row.token === token),
      );
    });
  }

  async removeChatTokens(tokens) {
    await this.transact((state) => {
      state.pushDevices = state.pushDevices.filter(
        (row) => !tokens.includes(row.token),
      );
    });
  }
}
