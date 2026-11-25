import test from 'node:test';
import assert from 'node:assert/strict';
import { MemoryStore } from '../src/store.js';
import { sampleState } from '../src/data.js';
import { execute } from '../src/domain.js';

function fixture() {
  const s = sampleState();
  // Một gian hàng khác có mã số cao hơn; mã UUID lịch sử vẫn phải giữ.
  s.stockDocs.push({id:'PK000003', shopId:'other', items:[{id:'CTPK005'}]}, {id:'e3346041-2bb1-48f3-9e03-41ba1f3af56e', shopId:'gian-hang', items:[{id:'legacy-line'}]});
  s.movements.push({id:'BDK005',shopId:'other'}, {id:'1e5fbe5f-94fd-482e-ac27-8d5b0618943a',shopId:'gian-hang'});
  const store = new MemoryStore(s);
  const manager = s.users.find(x=>x.role==='manager');
  const run = (name,body,key) => execute(store,manager,name,body,key);
  return {store,run};
}
test('stock IDs continue existing numeric codes across shops and preserve legacy UUIDs',async()=>{
  const {store,run}=fixture();
  const body={kind:'count', reference:'KK-TEST',note:'Test',lines:[{ingredientId:'g1',quantity:4900},{ingredientId:'g2',quantity:2900}]};
  const doc=await run('stock.document',body,'count-key-001');
  assert.equal(doc.id,'PK000004');
  assert.deepEqual(doc.items.map(x=>x.id),['CTPK006','CTPK007']);
  const state=await store.read();
  assert.deepEqual(state.movements.slice(-2).map(x=>x.id),['BDK006','BDK007']);
  assert.ok(state.stockDocs.some(x=>x.id==='e3346041-2bb1-48f3-9e03-41ba1f3af56e'));
  assert.equal((await run('stock.document',body,'count-key-001')).id,doc.id);
  assert.deepEqual(await store.read(),state);
});
test('parallel documents and preparation use next movement IDs',async()=>{
  const {store,run}=fixture();
  const body={kind:'receipt',note:'Nhap',lines:[{ingredientId:'g1',quantity:1}]};
  const docs=await Promise.all([run('stock.document',{...body,reference:'NK-A'},'receipt-key-a'),run('stock.document',{...body,reference:'NK-B'},'receipt-key-b')]);
  assert.deepEqual(docs.map(d=>d.id),['PK000004','PK000005']);
  const order=await run('order.create',{tableId:'t1',items:[{productId:'p1',quantity:1}]},'order-key-01');
  await run('item.status',{orderId:order.id,itemId:order.items[0].id,version:order.version,status:'preparing'},'prepare-key-1');
  const state=await store.read();
  const codes=state.movements.filter(x=>x.shopId==='gian-hang' && /^BDK/.test(x.id)).map(x=>x.id);
  assert.ok(codes.length>2);
  assert.deepEqual(codes,codes.map((_,i)=>`BDK${String(i+6).padStart(3,'0')}`));
  assert.equal(new Set(state.movements.map(x=>x.id)).size,state.movements.length);
});
