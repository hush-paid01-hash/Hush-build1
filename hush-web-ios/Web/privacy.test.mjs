import test from 'node:test';import assert from 'node:assert/strict';
import {derive,seal,unseal,newSalt,cleanTracking,isTracker} from './privacy.mjs';
test('AES-GCM roundtrip, unique IV, wrong passphrase and corruption rejected',async()=>{
 const p='sample test passphrase only',salt=newSalt(),key=await derive(p,salt),state={address:'https://secret.example/path'};
 assert.equal(key.extractable,false);const a=await seal(key,salt,state),b=await seal(key,salt,state);
 assert(!a.includes('secret.example'));assert.notEqual(JSON.parse(a).iv,JSON.parse(b).iv);
 assert.deepEqual(JSON.parse((await unseal(a,p)).state),state);
 await assert.rejects(unseal(a,'incorrect passphrase'));
 const t=JSON.parse(a);t.cipher=(t.cipher[0]==='A'?'B':'A')+t.cipher.slice(1);await assert.rejects(unseal(JSON.stringify(t),p));
});
test('cleans known tracking parameters but preserves other fields and signed links',()=>{
 assert.deepEqual(cleanTracking('https://example.com/?q=space%20science&utm_source=ad&fbclid=xyz#abc'),{url:'https://example.com/?q=space%20science#abc',removed:2});
 assert.equal(cleanTracking('https://example.com/?token=abc&gclid=foo').removed,0);
 assert.equal(cleanTracking('https://example.com/?q=x').removed,0);
 assert(isTracker('https://a.doubleclick.net/'));assert(!isTracker('https://doubleclick.net.example.com/'));
});
