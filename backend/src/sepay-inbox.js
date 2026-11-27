import { decryptCredential } from './payment-source.js';
import { unseal, shopValid, equal } from './sepay-queue-crypto.mjs';
// Only a verified queue envelope may reach the existing SQL reconciliation service.
export async function processInboxEntry({shop,id,envelope,secret,payments,remove,publish}) {
  const payload=unseal(shop,id,envelope,secret);
  const outcome=await payments.receiveTransfer(payload,'sepay_live',shop);
  await publish();
  await remove(envelope.fingerprint); // acknowledge only after durable SQL commit
  return outcome;
}
export function startSepayInbox(services,realtime,env=process.env) {
  if(env.SEPAY_INBOX_ENABLED!=='true') return ()=>{};
  const shop=env.SEPAY_SHOP_ID??'GH001';
  if(env.STORAGE!=='sql'||env.PAYMENT_MODE!=='sepay_live'||!realtime.ref||!shopValid(shop)){
    console.error('SePay inbox disabled: requires SQL, sepay_live, Firebase and valid shop ID.');return ()=>{};
  }
  const queue=realtime.ref.root.child(`sepayInbox/v1/${shop}`);
  let busy=false, stopped=false, cursor=null, timer;
  async function tick(){
    if(busy||stopped)return;busy=true;
    try{
      let query=queue.orderByKey();if(cursor!==null)query=query.startAfter(cursor);
      const snapshot=await query.limitToFirst(50).get();const entries=[];
      snapshot.forEach(child=>{entries.push(child);});
      cursor=entries.length===50?entries.at(-1).key:null;
      if(!entries.length)return;
      const state=await services.store.read();
      const source=state.paymentSettings.find(row=>row.shopId===shop);
      if(!source?.credential||source.credentialType!=='api_key'||!state.shops.some(row=>row.id===shop&&row.active)){
        console.warn('SePay inbox: configure active shop API Key first.');return;
      }
      const secret=decryptCredential(source.credential,env);
      for(const child of entries){
        if(stopped)break;
        try{
          const outcome=await processInboxEntry({shop,id:child.key,envelope:child.val(),secret,payments:services.payments,
            publish:async()=>{const current=await services.store.read();const home=current.shops.find(row=>row.id===shop);for(const id of home?.chainId?current.shops.filter(row=>row.chainId===home.chainId).map(row=>row.id):[shop])realtime.notify(current.revision,id);services.notifications.kick();},
            remove:fp=>child.ref.transaction(current=>current&&equal(current.fingerprint,fp)?null:undefined)});
          console.log(`SePay inbox: transaction ${child.key} ${outcome.status}${outcome.duplicate?' (duplicate)':''}`);
        }catch(error){console.warn(`SePay inbox: transaction ${child.key} retained for retry/review`,error.status??error.code??'invalid_or_unavailable');}
      }
    }catch(error){console.warn('SePay inbox read failed:',error.code??'unavailable');}finally{busy=false;}
  }
  timer=setInterval(()=>void tick(),5000);timer.unref();void tick();
  console.log(`SePay Firebase inbox enabled: ${shop}`);
  return ()=>{stopped=true;clearInterval(timer);};
}
