self.onfetch=ev=>{const r=ev.request;if(r.method!='GET'||new URL(r.url).origin!=location.origin)return;
ev.respondWith(caches.open('nc').then(async c=>{const old=await c.match(r);const net=fetch(r).then(n=>{if(n.ok)c.put(r,n.clone());return n});
if(old){net.catch(()=>{});return old}return net}))};
