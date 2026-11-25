import test from "node:test";
import assert from "node:assert/strict";
import { MemoryStore } from "../src/store.js";
import { sampleState } from "../src/data.js";
import { createApp } from "../src/app.js";
import { signToken } from "../src/security.js";

test("Chat chỉ hiển thị tin cùng gian hàng và không cho admin đọc", async () => {
  const secret = "x".repeat(32);
  const state = sampleState();
  state.shops.push({ ...state.shops[0], id: "quan-khac", code: "KHAC" });
  state.users.push({ ...state.users[3], id: "waiter2", shopId: "quan-khac" });
  const store = new MemoryStore(state);
  const app = createApp(
    store,
    { mode: "local", notify() {} },
    { JWT_SECRET: secret },
  );
  const server = app.listen(0, "127.0.0.1");
  await new Promise((done) => server.once("listening", done));
  const base = `http://127.0.0.1:${server.address().port}`;
  const headers = (user) => ({
    Authorization: `Bearer ${signToken(user, secret)}`,
    "Content-Type": "application/json",
  });

  try {
    const sent = await fetch(`${base}/api/chat/messages`, {
      method: "POST",
      headers: headers(state.users[3]),
      body: JSON.stringify({ body: "Bếp chuẩn bị bàn 3 nhé" }),
    });
    assert.equal(sent.status, 201);
    assert.equal((await sent.json()).body, "Bếp chuẩn bị bàn 3 nhé");

    const own = await fetch(`${base}/api/chat/messages`, {
      headers: headers(state.users[4]),
    });
    assert.equal((await own.json()).messages.length, 1);

    const other = await fetch(`${base}/api/chat/messages`, {
      headers: headers(state.users.at(-1)),
    });
    assert.equal((await other.json()).messages.length, 0);

    const admin = await fetch(`${base}/api/chat/messages`, {
      headers: headers(state.users[0]),
    });
    assert.equal(admin.status, 403);
  } finally {
    await new Promise((done) => server.close(done));
  }
});

test("Chat tải được lịch sử theo từng trang mà không trùng tin", async () => {
  const secret = "x".repeat(32);
  const state = sampleState();
  const store = new MemoryStore(state);
  const app = createApp(
    store,
    { mode: "local", notify() {} },
    { JWT_SECRET: secret },
  );
  const server = app.listen(0, "127.0.0.1");
  await new Promise((done) => server.once("listening", done));
  const base = `http://127.0.0.1:${server.address().port}`;
  const headers = {
    Authorization: `Bearer ${signToken(state.users[3], secret)}`,
    "Content-Type": "application/json",
  };

  try {
    for (let index = 1; index <= 12; index++) {
      const response = await fetch(`${base}/api/chat/messages`, {
        method: "POST",
        headers,
        body: JSON.stringify({ body: `Tin nhắn ${index}` }),
      });
      assert.equal(response.status, 201);
    }

    const newest = await fetch(`${base}/api/chat/messages?limit=10`, {
      headers,
    });
    const newestPage = await newest.json();
    assert.equal(newestPage.messages.length, 10);
    assert.equal(newestPage.hasMore, true);
    assert.ok(newestPage.nextCursor);

    const older = await fetch(
      `${base}/api/chat/messages?limit=10&before=${encodeURIComponent(newestPage.nextCursor)}`,
      { headers },
    );
    const olderPage = await older.json();
    assert.equal(olderPage.messages.length, 2);
    assert.equal(olderPage.hasMore, false);
    assert.equal(
      new Set(
        [...olderPage.messages, ...newestPage.messages].map((row) => row.id),
      ).size,
      12,
    );
  } finally {
    await new Promise((done) => server.close(done));
  }
});
