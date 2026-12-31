// Browser-local encryption. The passphrase and nonextractable key stay in memory.
export const KEY='hush-encrypted-session-v1', LEGACY='hush-session';
const ITER=600000, enc=new TextEncoder(), dec=new TextDecoder('utf-8',{fatal:true});
const b64=bytes=>{let out='';const a=new Uint8Array(bytes);for(let i=0;i<a.length;i+=8192)out+=String.fromCharCode(...a.subarray(i,i+8192));return btoa(out)};
const from64=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0));
const random=n=>crypto.getRandomValues(new Uint8Array(n));
const aad=enc.encode('HUSH browser local session v1');
export async function derive(passphrase,salt){
 if(typeof passphrase!=='string'||passphrase.length>1024||salt.length!==16)throw Error('Invalid key input');
 const material=await crypto.subtle.importKey('raw',enc.encode(passphrase),'PBKDF2',false,['deriveKey']);
 return crypto.subtle.deriveKey({name:'PBKDF2',salt,iterations:ITER,hash:'SHA-256'},material,{name:'AES-GCM',length:256},false,['encrypt','decrypt']);
}
export async function seal(key,salt,state){
 const iv=random(12),cipher=await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:aad,tagLength:128},key,enc.encode(JSON.stringify(state)));
 return JSON.stringify({v:1,kdf:'PBKDF2-SHA256',iterations:ITER,salt:b64(salt),iv:b64(iv),cipher:b64(cipher)});
}
export async function unseal(raw,passphrase){
 const obj=JSON.parse(raw);
 if(obj?.v!==1||obj.kdf!=='PBKDF2-SHA256'||obj.iterations!==ITER||typeof obj.salt!=='string'||typeof obj.iv!=='string'||typeof obj.cipher!=='string')throw Error('Invalid saved session');
 const salt=from64(obj.salt),iv=from64(obj.iv),cipher=from64(obj.cipher);
 if(salt.length!==16||iv.length!==12||cipher.length<16)throw Error('Invalid saved session');
 const key=await derive(passphrase,salt);
 const plain=await crypto.subtle.decrypt({name:'AES-GCM',iv,additionalData:aad,tagLength:128},key,cipher);
 return {key,salt,state:dec.decode(plain)};
}
export function newSalt(){return random(16)}
const trackingFields=new Set(['fbclid','gclid','dclid','msclkid','twclid','ttclid','igshid','mc_cid','mc_eid','yclid','_ga','_gl','gbraid','wbraid']);
export function cleanTracking(url){
 const u=new URL(url),before=u.href;
 // Preserve original query encoding/order and avoid modifying signed or authenticated URLs.
 if([...u.searchParams.keys()].some(k=>/^(?:sig|signature|token|auth|code|x-amz-.+|x-goog-.+)$/i.test(k)))return {url:before,removed:0};
 const parts=u.search.slice(1).split('&');let removed=0;
 const kept=parts.filter(part=>{let k;try{k=decodeURIComponent(part.split('=')[0].replace(/\+/g,' ')).toLowerCase()}catch{return true}if(k.startsWith('utm_')||trackingFields.has(k)){removed++;return false}return true});
 if(removed)u.search=kept.length?'?'+kept.join('&'):'';
 return {url:u.href,removed};
}
const trackerHosts=['doubleclick.net','google-analytics.com','googlesyndication.com','adservice.google.com','pixel.facebook.com','connect.facebook.net','analytics.tiktok.com'];
export function isTracker(url){const h=new URL(url).hostname.toLowerCase().replace(/\.$/,'');return trackerHosts.some(x=>h===x||h.endsWith('.'+x))}
