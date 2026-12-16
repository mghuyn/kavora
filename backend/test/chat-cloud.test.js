import test from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { CloudChatStore, cloudChatFor, parseChatRooms, messageKey } from '../src/chat-cloud-store.js';
import { mountChatRoutes } from '../src/chat-routes.js';
import { MemoryStore } from '../src/store.js';
import { sampleState } from '../src/data.js';

// Small in-memory RTDB test double, not a Firebase emulator. It implements
// the subset of Admin SDK used by the chat module, including transactions.
function fakeDatabase() {
  const data = new Map(), listeners = new Set();
  const clone = x => structuredClone(x);
  function ref(path = '', options = {}) {
    const node = {
      key: path.split('/').at(-1),
      get root() { return ref(); },
      child(name) { return ref([path, name].filter(Boolean).join('/')); },
      orderByKey() { return ref(path, {...options}); },
      endBefore(key) { return ref(path, {...options, before:key}); },
      limitToLast(limit) { return ref(path, {...options, limit}); },
      snapshot() {
        const prefix = path ? `${path}/` : '';
        let rows = [...data.entries()].filter(([key]) => key.startsWith(prefix) && !key.slice(prefix.length).includes('/'))
          .sort(([a],[b]) => a < b ? -1 : a > b ? 1 : 0);
        if (options.before) rows = rows.filter(([key]) => key.slice(prefix.length) < options.before);
        if (options.limit) rows = rows.slice(-options.limit);
        return {val: () => clone(data.get(path) ?? null), forEach(fn) { rows.forEach(([k,v]) => fn({key:k.slice(prefix.length),val:()=>clone(v)})); }};
      },
      async once() { return node.snapshot(); },
      async set(value) {
        if (value === null) data.delete(path); else data.set(path, clone(value));
        for (const l of [...listeners]) if (path.startsWith(l.path+'/')) l.handler(l.node.snapshot());
      },
      async remove() { await node.set(null); },
      async transaction(fn) {
        const value = fn(clone(data.get(path) ?? null));
        if (value === undefined) return {committed:false,snapshot:node.snapshot()};
        await node.set(value);
        return {committed:true,snapshot:node.snapshot()};
      },
      on(_event, handler) { listeners.add({path, handler, node}); handler(node.snapshot()); },
      off(_event, handler) { for (const l of listeners) if (l.path === path && l.handler === handler) listeners.delete(l); },
    };
    return node;
  }
  return {root:ref(), data, listeners};
}
const key = 'a'.repeat(64), key2 = 'b'.repeat(64);
const config = (shop='GH001', secret=key) => JSON.stringify({[shop]:secret});
const rooms = parseChatRooms(config());
const msg = (id, time=0, shopId='GH001') => ({id, shopId, userId:'u1', senderName:'A', body:id, createdAt:new Date(1800000000000+time).toISOString()});

test('same explicitly shared room and different secrets isolate SQL copies', async () => {
  const {root}=fakeDatabase();
  const a=new CloudChatStore(root,rooms), b=new CloudChatStore(root,parseChatRooms(config())), c=new CloudChatStore(root,parseChatRooms(config('GH001',key2)));
  await Promise.all([a.appendChatMessage(msg('a')),b.appendChatMessage(msg('b',1))]);
  assert.deepEqual((await a.listChatMessages('GH001')).messages.map(m=>m.id),['a','b']);
  assert.deepEqual(await b.listChatMessages('GH001'),await a.listChatMessages('GH001'));
  assert.equal((await c.listChatMessages('GH001')).messages.length,0);
  assert.throws(()=>a.room('GH002'),{status:403});
  assert.notEqual(parseChatRooms(config('GH002')).get('GH002'),rooms.get('GH001'));
});

test('no fallback for configured room with Firebase unavailable; unconfigured stays local',()=>{
  assert.throws(()=>cloudChatFor({mode:'local'},rooms,'GH001'),{status:503});
  assert.equal(cloudChatFor({mode:'local'},rooms,'GH002'),null);
  assert.throws(()=>parseChatRooms('{"GH001":"weak"}'));
  assert.throws(()=>parseChatRooms('[]'));
});

test('pagination and tie ordering; repeated import cannot overwrite existing messages',async()=>{
  const {root}=fakeDatabase(); const a=new CloudChatStore(root,rooms);
  for(let i=0;i<83;i++) await a.appendChatMessage(msg(`m${String(i).padStart(3,'0')}`,Math.floor(i/2)));
  const newest=await a.listChatMessages('GH001',{limit:40});
  const middle=await a.listChatMessages('GH001',{limit:40,cursor:newest.messages[0]});
  const oldest=await a.listChatMessages('GH001',{limit:40,cursor:middle.messages[0]});
  assert.equal(newest.hasMore,true); assert.equal(middle.hasMore,true); assert.equal(oldest.hasMore,false);
  assert.equal(new Set([...newest.messages,...middle.messages,...oldest.messages].map(m=>m.id)).size,83);
  assert.equal((await a.appendChatMessage({...msg('m000'),body:'replace'})).inserted,false);
  assert.equal(oldest.messages[0].body,'m000');
  assert.ok(messageKey(msg('a')).indexOf('.')===-1);
});

test('migration retains all SQL pages, is repeatable and does not change SQL',async()=>{
  const {root}=fakeDatabase(), a=new CloudChatStore(root,rooms);
  const state=sampleState(); state.chatMessages=Array.from({length:165},(_,i)=>msg(`old-${i}`,i));
  const store=new MemoryStore(state);
  assert.equal(await a.importSqlHistory(store,'GH001'),165);
  assert.equal(await a.importSqlHistory(store,'GH001'),0);
  assert.deepEqual((await store.read()).chatMessages,state.chatMessages);
});

test('chat listener receives new messages and unsubscribes',async()=>{
  const {root,listeners}=fakeDatabase(); const a=new CloudChatStore(root,rooms), b=new CloudChatStore(root,rooms);
  let calls=0; const off=a.subscribe('GH001',()=>calls++,()=>{});
  await b.appendChatMessage(msg('new')); assert.equal(calls,2);
  off(); assert.equal(listeners.size,0); await b.appendChatMessage(msg('next',1)); assert.equal(calls,2);
});

test('FCM selects active staff in room, not sender/admin/other shops; logout removes token',async()=>{
  const {root,data}=fakeDatabase(); const a=new CloudChatStore(root,rooms), b=new CloudChatStore(root,rooms);
  const users=[['u1','waiter',true],['u2','kitchen',true],['u3','manager',false],['u4','admin',true],['u5','cashier',true]].map(([id,role,active])=>({id,role,active,shopId:'GH001'}));
  for(const u of users) await b.saveChatDevice({shopId:'GH001',userId:u.id,token:u.id.repeat(30)});
  for(const [k,v] of data) if(v.userId==='u5') data.set(k,{...v,expiresAt:1});
  assert.deepEqual(await a.chatPushTokens('GH001','u1',{users}),['u2'.repeat(30)]);
  await b.removeChatDevice('GH001','u1','u2'.repeat(30));
  assert.equal((await a.chatPushTokens('GH001','u1',{users})).length,1);
  await b.removeChatDevice('GH001','u2','u2'.repeat(30));
  assert.deepEqual(await a.chatPushTokens('GH001','u1',{users}),[]);
});

function fakeApp() {
  const routes=new Map();
  return {routes,get:(p,f)=>routes.set('GET '+p,f),post:(p,f)=>routes.set('POST '+p,f),delete:(p,f)=>routes.set('DELETE '+p,f)};
}
async function request(app, route, user, body={}, query={}) {
  const res={code:200,status(code){this.code=code;return this;},json(data){this.data=data;},end(){}};
  await app.routes.get(route)({user,body,query},res); return res;
}

test('two routes backed by independent SQL stores share chat, not SQL business revision',async()=>{
  const {root}=fakeDatabase(), apps=[fakeApp(),fakeApp()];
  const states=[sampleState(),sampleState()];
  for(const s of states) {s.chatMessages=[];s.outbox=[];}
  const stores=states.map(s=>new MemoryStore(s));
  const realtime={mode:'firebase',ref:{root},notify(){throw Error('shared chat must not trigger business notify');}};
  for(let i=0;i<2;i++) mountChatRoutes(apps[i],stores[i],realtime,{CHAT_SHARED_ROOMS_JSON:config()});
  const alice={id:'u1',shopId:'GH001',role:'waiter',name:'Alice'}, bob={id:'u2',shopId:'GH001',role:'kitchen',name:'Bob'};
  const posted=await request(apps[0],'POST /api/chat/messages',alice,{body:'hello'}); assert.equal(posted.code,201);
  const list=await request(apps[1],'GET /api/chat/messages',bob); assert.equal(list.data.chatMode,'firebase'); assert.equal(list.data.messages[0].body,'hello');
  await request(apps[1],'POST /api/chat/messages',bob,{body:'hi'});
  assert.equal((await request(apps[0],'GET /api/chat/messages',alice)).data.messages.length,2);
  for(let i=0;i<2;i++) {const s=await stores[i].read(); assert.equal(s.revision,states[i].revision); assert.deepEqual(s.chatMessages,[]); assert.deepEqual(s.outbox,[]);}
  await assert.rejects(request(apps[0],'GET /api/chat/messages',{...alice,role:'admin'}),{status:403});
  await assert.rejects(request(apps[0],'POST /api/chat/messages',alice,{body:' '}),{status:422});
});

test('local API remains intact and returns local mode',async()=>{
  const state=sampleState();state.chatMessages=[]; const store=new MemoryStore(state); const app=fakeApp();
  let notifications=0; mountChatRoutes(app,store,{mode:'local',notify(){notifications++;}},{});
  const user={id:'u1',shopId:'GH001',role:'waiter',name:'A'};
  await request(app,'POST /api/chat/messages',user,{body:'local only'});
  const page=await request(app,'GET /api/chat/messages',user);assert.equal(page.data.chatMode,'local');assert.equal(page.data.messages[0].body,'local only');assert.equal(notifications,1);
});

test('dedicated chat SSE sends only change signals and closes subscription',async()=>{
  const {root,listeners}=fakeDatabase(), app=fakeApp(); const store=new MemoryStore(sampleState());
  mountChatRoutes(app,store,{mode:'firebase',ref:{root}},{CHAT_SHARED_ROOMS_JSON:config()});
  const user={id:'u1',shopId:'GH001',role:'waiter',name:'A'}, writes=[];
  const res=Object.assign(new EventEmitter(),{set(){},flushHeaders(){},write(x){writes.push(x);},end(){this.emit('close');}});
  await app.routes.get('GET /api/chat/events')({user},res);
  await request(app,'POST /api/chat/messages',user,{body:'private message'});
  assert.equal(writes.length,2); assert.ok(writes.every(w=>w.includes('revision')&&!w.includes('private message')));
  res.end();assert.equal(listeners.size,0);
});

// Independent SQL copy uses only local business SSE, never publishes its
// snapshots into the primary installation's same GH001 Firebase branch.
test('secondary business sync opt-out still clears local outbox and emits SSE',async()=>{
  const {Realtime}=await import('../src/realtime.js');
  const state={revision:2,shops:[{id:'GH001'}],orders:[],tables:[],chatMessages:[],outbox:[{id:'a',shopId:'GH001',published:false}]};
  const store={read:async()=>structuredClone(state),transact:async fn=>fn(state)};
  const rt=new Realtime(store,{FIREBASE_ENABLED:'true',FIREBASE_BUSINESS_SYNC:'false'});
  rt.ref={child(){throw Error('secondary must not publish snapshots');}};
  let revision;rt.on('change:GH001',r=>{revision=r;});rt.emitChange(2,'GH001');
  await rt.flush();assert.equal(revision,2);assert.equal(state.outbox[0].published,true);assert.equal(rt.lastError,null);
});
