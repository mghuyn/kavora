import http from 'node:http';
import { pathToFileURL } from 'node:url';
import { equal, normalize, seal, queueDecision, shopValid, secretValid } from './queue-crypto.mjs';
export function createWebhookServer({shop, secret, queue}) {
  if(!shopValid(shop)||!secretValid(secret)) throw Error('Configure SEPAY_SHOP_ID and SEPAY_WEBHOOK_API_KEY (32+ characters)');
  return http.createServer({requestTimeout:15000,headersTimeout:10000},async(req,res)=>{
    const reply=(status,body)=>{if(!res.writableEnded){res.writeHead(status,{'content-type':'application/json','cache-control':'no-store'});res.end(JSON.stringify(body));}};
    if(req.method==='GET' && req.url==='/health'){return reply(200,{ok:true,service:'kavora-sepay-webhook'});}
    if(req.method!=='POST'||req.url!==`/webhooks/sepay/${shop}`){req.resume();return reply(404,{success:false});}
    const match=/^apikey\s+(.+)$/i.exec(String(req.headers.authorization??'').trim());
    if(!match||!equal(match[1].trim(),secret)){req.resume();return reply(401,{success:false});}
    let timer;
    try {
      const parts=[];let length=0;
      for await(const c of req){length+=c.length;if(length>128*1024){return reply(413,{success:false});}parts.push(c);}
      let payload;
      try{payload=normalize(JSON.parse(Buffer.concat(parts).toString('utf8')));}catch{return reply(422,{success:false});}
      // Test only checks reachability/auth/database, never writes a payment.
      const work=payload.id===0 ? queue.child('_health').get() : (()=>{const envelope=seal(shop,payload,secret);return queue.child(String(payload.id)).transaction(current=>queueDecision(current,envelope));})();
      const result=await Promise.race([work,new Promise((_,reject)=>{timer=setTimeout(()=>reject(Error('Firebase timeout')),18000);})]);
      if(payload.id!==0&&!result.committed)return reply(409,{success:false});
      return reply(201,{success:true,status:payload.id===0?'webhook_ready':'queued'});
    }catch{console.error('Webhook queue unavailable');return reply(503,{success:false});}finally{clearTimeout(timer);}
  });
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
  const { initializeApp, cert }=await import('firebase-admin/app');
  const { getDatabase }=await import('firebase-admin/database');
  const shop=process.env.SEPAY_SHOP_ID??'GH001',secret=process.env.SEPAY_WEBHOOK_API_KEY??'';
  if(!shopValid(shop)||!secretValid(secret)||!process.env.FIREBASE_DATABASE_URL||!process.env.FIREBASE_SERVICE_ACCOUNT_JSON) throw Error('Missing Render environment variables');
  const app=initializeApp({credential:cert(JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT_JSON)),databaseURL:process.env.FIREBASE_DATABASE_URL});
  const queue=getDatabase(app).ref(`sepayInbox/v1/${shop}`);
  createWebhookServer({shop,secret,queue}).listen(Number(process.env.PORT??10000),'0.0.0.0',()=>console.log('Kavora SePay webhook ready'));
}
