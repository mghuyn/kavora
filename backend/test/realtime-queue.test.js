import test from 'node:test';
import assert from 'node:assert/strict';
import { Realtime } from '../src/realtime.js';

function fixture() {
  const state = {revision: 1, shops: [{id:'GH001'}], orders: [], tables: [], chatMessages: [], outbox: [{id:'a', shopId:'GH001', published:false}]};
  const store = {
    async read() { return structuredClone(state); },
    async transact(fn) { return fn(state); },
  };
  return {state, rt: new Realtime(store, {})};
}

test('thay đổi đến khi Firebase đang ghi không bị bỏ sót', async () => {
  const {state, rt} = fixture();
  let release, entered;
  const waiting = new Promise(r => { release = r; });
  const started = new Promise(r => { entered = r; });
  const revisions = [];
  rt.ref = {child: () => ({set: async payload => {
    revisions.push(payload.revision);
    if (revisions.length === 1) { entered(); await waiting; }
  }})};
  const first = rt.flush();
  await started;
  state.revision = 2;
  state.outbox.push({id:'b',shopId:'GH001',published:false});
  rt.notify(2,'GH001');
  release();
  await first;
  assert.deepEqual(revisions,[1,2]);
  assert.ok(state.outbox.every(x => x.published));
});

test('Firebase mới bật nhận snapshot dù không có outbox chờ', async () => {
  const {state, rt} = fixture();
  state.outbox[0].published = true;
  state.shops.push({id:'GH002'});
  rt.needsSnapshot = true;
  const paths = [];
  rt.ref = {child: path => ({set: async () => {paths.push(path);}})};
  await rt.flush();
  assert.deepEqual(paths,['GH001/live','GH002/live']);
  assert.equal(rt.needsSnapshot,false);
});

test('lỗi ghi giữ snapshot và outbox để thử lại', async () => {
  const {state,rt} = fixture();
  rt.needsSnapshot = true;
  rt.ref = {child: () => ({set: async () => {throw new Error('offline');}})};
  await rt.flush();
  assert.equal(state.outbox[0].published,false);
  assert.equal(rt.needsSnapshot,true);
  assert.ok(rt.lastError);
  rt.ref = {child: () => ({set: async () => {}})};
  await rt.flush();
  assert.equal(state.outbox[0].published,true);
  assert.equal(rt.needsSnapshot,false);
  assert.equal(rt.lastError,null);
});
