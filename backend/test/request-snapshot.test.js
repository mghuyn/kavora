import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app.js';
import { MemoryStore } from '../src/store.js';
import { sampleState } from '../src/data.js';
import { signToken } from '../src/security.js';

test('bootstrap reads one fresh snapshot and rejects locked shop or revoked session',async t=>{
  const state=sampleState(), store=new MemoryStore(state);
  const user=state.users.find(u=>u.role==='manager');
  const secret='test-secret-for-request-snapshot-123456789';
  const read=store.read.bind(store);let reads=0;
  store.read=async()=>{reads++;return read()};
  const server=createApp(store,{mode:'local',notify(){}},{JWT_SECRET:secret}).listen(0,'127.0.0.1');
  await new Promise(resolve=>server.once('listening',resolve));
  t.after(async()=>{server.closeAllConnections();await new Promise(resolve=>server.close(resolve));});
  const base=`http://127.0.0.1:${server.address().port}`;
  const headers={Authorization:`Bearer ${signToken(user,secret)}`};
  const get=()=>fetch(base+'/api/bootstrap',{headers});
  const res=await get();assert.equal(res.status,200);assert.equal(reads,1);
  assert.equal((await res.json()).shop.id,user.shopId);
  await store.transact(s=>{s.shops.find(x=>x.id===user.shopId).active=false;});
  assert.equal((await get()).status,403);
  await store.transact(s=>{s.shops.find(x=>x.id===user.shopId).active=true;s.users.find(x=>x.id===user.id).tokenVersion++;});
  assert.equal((await get()).status,401);
});
