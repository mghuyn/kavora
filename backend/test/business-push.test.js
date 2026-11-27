import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { sampleState } from '../src/data.js';
import { MemoryStore } from '../src/store.js';
import { execute } from '../src/domain.js';
import { businessPushEvents, pushSnapshot, recipientTokens, withBusinessPush, sendBusinessPush } from '../src/business-push.js';

function fixture() {
  const state = sampleState();
  const raw = new MemoryStore(state);
  const events = [];
  const store = withBusinessPush(raw, { app: {} }, batch => events.push(...batch));
  const run = (role, command, body, key = randomUUID()) => execute(store, state.users.find(u => u.role === role), command, body, key);
  return { state, raw, store, events, run };
}

test('order creation, replay, extra items, preparing, ready, served and payment', async () => {
  const {run, events, raw} = fixture();
  const key = randomUUID();
  const body = { tableId: 't1', items: [{ productId: 'p1', quantity: 1 }] };
  let o = await run('waiter', 'order.create', body, key);
  await run('waiter', 'order.create', body, key);
  o = await run('waiter', 'order.add', {orderId:o.id, version:o.version, items:body.items});
  assert.deepEqual(events.map(e=>e.type), ['order_new', 'order_new']);
  for (const item of o.items) {
    for (const status of ['preparing','ready','served']) {
      o = await run(status==='served'?'waiter':'kitchen', 'item.status', {orderId:o.id, itemId:item.id, version:o.version, status});
    }
  }
  const payKey=randomUUID();
  const payment={orderId:o.id,version:o.version,method:'cash',received:100000};
  await run('cashier','order.pay',payment,payKey);
  await run('cashier','order.pay',payment,payKey);
  assert.deepEqual(events.map(e=>e.type), ['order_new','order_new','item_ready','item_ready','payment_paid']);
  assert.equal((await raw.read()).invoices.length,1);
});

test('cancellation notifies once and invalid transition does not send', async () => {
  const {run,events}=fixture();
  const o=await run('waiter','order.create',{tableId:'t1',items:[{productId:'p1',quantity:1}]});
  await assert.rejects(run('waiter','item.status',{orderId:o.id,itemId:o.items[0].id,version:o.version,status:'ready'}));
  const key=randomUUID(), body={orderId:o.id,version:o.version,reason:'Khách đổi ý'};
  await run('manager','order.cancel',body,key);
  await run('manager','order.cancel',body,key);
  assert.deepEqual(events.map(e=>e.type),['order_new','order_cancelled']);
});

test('only threshold crossing sends, recovery permits a later alert', async () => {
  const {store,events}=fixture();
  await store.transact(s=>{s.ingredients[0].stock=s.ingredients[0].threshold;});
  await store.transact(s=>{s.ingredients[0].stock=0;});
  assert.deepEqual(events.map(e=>e.type),['stock_low']);
  await store.transact(s=>{s.ingredients[0].stock=s.ingredients[0].threshold+1;});
  await store.transact(s=>{s.ingredients[0].stock=s.ingredients[0].threshold;});
  assert.deepEqual(events.map(e=>e.type),['stock_low','stock_low']);
});

test('recipients are active, permission-scoped and confined to one shop',()=>{
  const s=sampleState();
  const shopId=s.shops[0].id;
  s.pushDevices=s.users.map(u=>({shopId,userId:u.id,token:u.role}));
  s.users.push({id:'foreign',shopId:'other',role:'kitchen',active:true},{id:'off',shopId,role:'kitchen',active:false});
  s.pushDevices.push({shopId,userId:'foreign',token:'foreign'},{shopId,userId:'off',token:'off'},{shopId,userId:s.users.find(u=>u.role==='kitchen').id,token:'kitchen'});
  assert.deepEqual(recipientTokens(s,{shopId,permission:'prepare'}).sort(),['kitchen','manager']);
  assert.deepEqual(recipientTokens(s,{shopId,permission:'serve'}).sort(),['cashier','manager','waiter']);
  assert.deepEqual(recipientTokens(s,{shopId,permission:'stock'}).sort(),['manager','stock']);
  assert.deepEqual(recipientTokens(s,{shopId,permission:'pay'}).sort(),['cashier','manager']);
  s.shops[0].active=false;
  assert.deepEqual(recipientTokens(s,{shopId,permission:'prepare'}),[]);
});

test('rollback does not deliver; sender error does not undo committed data',async()=>{
  const {raw,store,events}=fixture();
  await assert.rejects(store.transact(s=>{s.ingredients[0].stock=0;throw Error('rollback');}));
  assert.equal(events.length,0);
  const broken=withBusinessPush(raw,{app:{}},()=>{throw Error('network');});
  await broken.transact(s=>{s.ingredients[0].stock=0;});
  assert.equal((await raw.read()).ingredients[0].stock,0);
});

test('outer transaction detects payment draft only on final commit',async()=>{
  const {store,events,state}=fixture();
  await store.transact(async s=>{
    const draft=structuredClone(s);
    draft.invoices.push({id:'invoice1',shopId:state.shops[0].id,number:'HD1'});
    Object.assign(s,draft);
    assert.equal(events.length,0);
  });
  assert.deepEqual(events.map(e=>e.type),['payment_paid']);
  await store.transact(s=>{});
  assert.equal(events.length,1);
});

test('FCM batches at 500 and removes only explicitly invalid tokens',async()=>{
  const s=sampleState(), user=s.users.find(u=>u.role==='kitchen');
  s.pushDevices=Array.from({length:501},(_,i)=>({shopId:user.shopId,userId:user.id,token:`token${i}`}));
  const store=new MemoryStore(s), batches=[];
  await sendBusinessPush(store,{app:{}},[{shopId:user.shopId,type:'order_new',permission:'prepare',title:'Order',body:'Bàn 1'}],async()=>({sendEachForMulticast:async m=>{
    batches.push(m);
    return {failureCount:m.tokens.includes('token0')?1:0,responses:m.tokens.map(t=>t==='token0'?{error:{code:'messaging/registration-token-not-registered'}}:{success:true})};
  }}));
  assert.deepEqual(batches.map(b=>b.tokens.length),[500,1]);
  assert.equal(batches[0].data.type,'order_new');
  assert.equal(batches[0].data.title,'Bếp — Order');
  assert.equal(batches[0].data.eventId,batches[1].data.eventId);
  assert.equal(batches[0].android.priority,'high');
  assert.equal(batches[0].notification,undefined);
  assert.equal(batches[0].android.collapseKey,undefined);
  assert.equal((await store.read()).pushDevices.length,500);
});

test('local mode does not queue FCM and unchanged snapshot emits nothing',async()=>{
  const s=sampleState(),raw=new MemoryStore(s);
  const store=withBusinessPush(raw,{app:null},()=>assert.fail('unexpected FCM'));
  await store.transact(d=>{d.ingredients[0].stock=0;});
  assert.deepEqual(businessPushEvents(pushSnapshot(s),s),[]);
});

test('QR demo payment triggers push only on matched payment, not duplicate webhook', async () => {
  const { PaymentService } = await import('../src/payment-service.js');
  const { store, run, events, state } = fixture();
  const cashier = state.users.find(u=>u.role==='cashier');
  let o = await run('waiter','order.create',{tableId:'t1',items:[{productId:'p1',quantity:1}]});
  for (const status of ['preparing','ready','served']) {
    o = await run(status==='served'?'waiter':'kitchen','item.status',{orderId:o.id,itemId:o.items[0].id,version:o.version,status});
  }
  const svc=new PaymentService(store,{STORAGE:'demo',PAYMENT_MODE:'demo'});
  const payment=await svc.create(cashier,{orderId:o.id,version:o.version},randomUUID());
  await svc.simulate(cashier,payment.id,'underpaid',randomUUID());
  assert.equal(events.filter(e=>e.type==='payment_paid').length,0);
  await svc.simulate(cashier,payment.id,'matched',randomUUID());
  await svc.simulate(cashier,payment.id,'duplicate',randomUUID());
  assert.equal(events.filter(e=>e.type==='payment_paid').length,1);
});


test('different notifications keep different IDs, chat retries keep the original ID', async () => {
  const {pushPayload} = await import('../src/push-payload.js');
  const base = {type:'shop_chat',shopId:'GH001',title:'Chat — Nhân viên',body:'Xin chào'};
  const a=pushPayload({...base,eventId:'msg-a'}), b=pushPayload({...base,eventId:'msg-b'});
  assert.notEqual(a.data.eventId,b.data.eventId);
  assert.equal(a.data.eventId,pushPayload({...base,eventId:'msg-a'}).data.eventId);
  assert.notEqual(pushPayload(base).data.eventId,pushPayload(base).data.eventId);
  assert.equal(a.notification,undefined);
  assert.equal(a.android.collapseKey,undefined);
  assert.equal(a.apns.payload.aps.alert.title,base.title);
});
