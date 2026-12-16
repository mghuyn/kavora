import test from 'node:test';
import assert from 'node:assert/strict';
import { attachDetails } from '../src/state-joins.js';
import { Realtime } from '../src/realtime.js';
import { NotificationService } from '../src/notification-service.js';

test('indexed grouping preserves row order, empty groups and invoice IDs', () => {
  const parents = [{id:'A'}, {id:'B'}, {id:'C'}];
  const details = [{id:'B:2',invoiceId:'B'}, {id:'A:1',invoiceId:'A'}, {id:'B:3',invoiceId:'B'}, {id:'D:4',invoiceId:'D'}];
  const fn = ({invoiceId,id,...row}, parent) => ({...row,id:id.slice(parent.id.length+1)});
  assert.deepEqual(attachDetails(parents,details,'invoiceId',fn),parents.map(p=>({...p,items:details.filter(d=>d.invoiceId===p.id).map(d=>fn(d,p))})));
  assert.equal(details[0].id,'B:2');
});
test('startup snapshot without pending outbox does not open write transaction',async()=>{
  const store = {read:async()=>({revision:7,shops:[{id:'GH001'}],orders:[],tables:[],chatMessages:[],outbox:[]}),transact:async()=>{throw Error('unexpected write')}};
  const rt=new Realtime(store,{}); rt.needsSnapshot=true;
  const written=[];rt.ref={child:path=>({set:async value=>written.push([path,value])})};
  await rt.flush();assert.equal(written.length,1);assert.equal(rt.lastPublished,7);assert.equal(rt.lastError,null);
});
test('SQL skips unused legacy notification queue without touching transaction',async()=>{
  const service=new NotificationService({supportsNotificationQueue:false,transact:async()=>{throw Error('unexpected write')}},{});
  await service.flush();
});
test('demo notification queue still processes a pending job',async()=>{
  const state={notifications:[{id:'N1',status:'pending',attempts:0,shopId:'GH001',message:'hello'}]};
  const service=new NotificationService({transact:async fn=>fn(state)},{});
  await service.flush();assert.equal(state.notifications[0].status,'demo');assert.equal(state.notifications[0].attempts,1);
});
