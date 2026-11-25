import test from 'node:test';
import assert from 'node:assert/strict';
import { MemoryStore } from '../src/store.js';
import { emptyState } from '../src/data.js';
import { registerShop } from '../src/onboarding.js';
import { execute } from '../src/domain.js';

async function fixture() {
  const store = new MemoryStore(emptyState());
  const {owner} = await registerShop(store, {shopCode:'COUNT-TEST', shopName:'Test kho', shopType:'cafe', shopPassword:'TestShop@123',ownerName:'Test',username:'manager',password:'TestUser@123'});
  const cmd = (name, body, key) => execute(store, owner, name, body, key);
  const a = await cmd('catalog.save',{kind:'ingredients',data:{name:'Sữa',unit:'ml',threshold:0}},'ingredient-a');
  const b = await cmd('catalog.save',{kind:'ingredients',data:{name:'Ly giấy',unit:'cái',threshold:0}},'ingredient-b');
  await cmd('stock.document',{kind:'receipt',reference:'PN-001',note:'Nhập hàng',lines:[{ingredientId:a.id,quantity:500},{ingredientId:b.id,quantity:20}]},'receipt-0001');
  return {store,cmd,a,b};
}

test('multi-item count updates stock and records differences, including zero',async()=>{
  const {store,cmd,a,b}=await fixture();
  const body={kind:'count',reference:'KK-001',note:'Kiểm kê',lines:[{ingredientId:a.id,quantity:480,expectedStock:500},{ingredientId:b.id,quantity:0,expectedStock:20}]};
  const result=await cmd('stock.document',body,'count-000001');
  assert.deepEqual(result.items.map(x=>[x.previousQty,x.changeQty,x.newQty]),[[500,-20,480],[20,-20,0]]);
  const after=await store.read();
  assert.equal(after.ingredients.find(x=>x.id===a.id).stock,480);
  assert.equal(after.ingredients.find(x=>x.id===b.id).stock,0);
  await cmd('stock.document',body,'count-000001');
  assert.deepEqual(await store.read(),after);
});

test('stale count rejects whole document and rolls back previous lines',async()=>{
  const {store,cmd,a,b}=await fixture();
  await cmd('stock.adjust',{ingredientId:b.id,delta:-1,reason:'Xuất ly'},'adjust-00001');
  const before=await store.read();
  await assert.rejects(cmd('stock.document',{kind:'count',reference:'KK-002',note:'Kiểm kê',lines:[{ingredientId:a.id,quantity:490,expectedStock:500},{ingredientId:b.id,quantity:20,expectedStock:20}]},'count-000002'),e=>e.status===409);
  assert.deepEqual(await store.read(),before);
});
