import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {seal,unseal,queueDecision} from '../src/sepay-queue-crypto.mjs';
import {createWebhookServer} from '../../sepay-webhook/server.mjs';
import {processInboxEntry} from '../src/sepay-inbox.js';
import {MemoryStore} from '../src/store.js';
import {sampleState} from '../src/data.js';
import {execute} from '../src/domain.js';
import {PaymentService} from '../src/payment-service.js';
import {encryptCredential} from '../src/payment-source.js';
const secret='test-only-'+ 'ab'.repeat(32),shop='gian-hang';
const payload={id:123,accountNumber:'0123456789',content:'KV123',code:null,transferAmount:1000,transferType:'in'};
test('encrypted and authenticated per shop and transaction',()=>{
  const e=seal(shop,payload,secret);assert.ok(!JSON.stringify(e).includes(payload.accountNumber));assert.deepEqual(unseal(shop,123,e,secret),payload);
  assert.throws(()=>unseal('other',123,e,secret));assert.throws(()=>unseal(shop,124,e,secret));assert.throws(()=>unseal(shop,123,e,'x'.repeat(32)));assert.throws(()=>unseal(shop,123,{...e,data:'abc'},secret));
});
test('queue accepts repeated equal delivery but rejects conflicting ID',()=>{
  const e=seal(shop,payload,secret), repeat=seal(shop,payload,secret), bad=seal(shop,{...payload,transferAmount:2000},secret);
  assert.deepEqual(queueDecision(null,e),e);assert.deepEqual(queueDecision(e,repeat),e);assert.equal(queueDecision(e,bad),undefined);
});
test('HTTP checks auth, test payload, durable write, repeat and failure',async t=>{
  const rows=new Map();let fail=false;
  const queue={child:id=>({get:async()=>null,transaction:async fn=>{if(fail)throw Error('offline');const v=fn(rows.get(id)??null);if(v===undefined)return {committed:false};rows.set(id,v);return {committed:true};}})};
  const server=createWebhookServer({shop,secret,queue});server.listen(0,'127.0.0.1');await new Promise(r=>server.once('listening',r));t.after(()=>{server.closeAllConnections();server.close();});
  const base=`http://127.0.0.1:${server.address().port}`;
  const post=(p,key=secret,path=`/webhooks/sepay/${shop}`)=>fetch(base+path,{method:'POST',headers:{authorization:`Apikey ${key}`},body:JSON.stringify(p)});
  assert.equal((await post(payload,'wrong')).status,401);assert.equal((await post(payload,secret,'/webhooks/sepay/other')).status,404);
  assert.equal((await post({id:0})).status,201);assert.equal(rows.size,0);
  assert.equal((await post(payload)).status,201);assert.equal(rows.size,1);assert.equal((await post(payload)).status,201);assert.equal((await post({...payload,transferAmount:2000})).status,409);
  assert.equal((await post({id:2})).status,422);fail=true;assert.equal((await post({...payload,id:2})).status,503);
});
test('does not acknowledge if reconciliation fails',async()=>{
  let removed=false;await assert.rejects(processInboxEntry({shop,id:123,envelope:seal(shop,payload,secret),secret,payments:{receiveTransfer:async()=>{throw Error('SQL unavailable');}},publish:async()=>{},remove:async()=>{removed=true;}}));assert.equal(removed,false);
});
test('real reconciliation service closes exactly one invoice on replay (MemoryStore)',async()=>{
  const env={STORAGE:'sql',PAYMENT_MODE:'sepay_live',PUBLIC_API_URL:'https://example.com',PAYMENT_ENCRYPTION_KEY:'ab'.repeat(32)};
  const state=sampleState();const user=state.users.find(u=>u.role==='manager');state.paymentSettings.push({shopId:shop,accountNumber:payload.accountNumber,bankCode:'BIDV',credentialType:'api_key',credential:encryptCredential(secret,env)});
  const store=new MemoryStore(state), payments=new PaymentService(store,env);
  const run=(cmd,body)=>execute(store,user,cmd,body,randomUUID());let o=await run('order.create',{tableId:'t1',items:[{productId:'p1',quantity:1}]});
  for(const status of ['preparing','ready','served'])o=await run('item.status',{orderId:o.id,version:o.version,itemId:o.items[0].id,status});
  const p=await payments.create(user,{orderId:o.id,version:o.version},randomUUID());const envelope=seal(shop,{...payload,content:p.memo,transferAmount:p.amount},secret);
  let ack=0;const args={shop,id:123,envelope,secret,payments,publish:async()=>{},remove:async()=>{ack++;}};
  assert.equal((await processInboxEntry(args)).status,'paid');assert.equal((await processInboxEntry(args)).duplicate,true);
  const final=await store.read();assert.equal(final.paymentEvents.filter(e=>e.transactionId==='123').length,1);assert.equal(final.invoices.length,state.invoices.length+1);assert.equal(ack,2);
});
