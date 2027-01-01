import test from 'node:test';
import assert from 'node:assert/strict';
import {derive,newSalt,seal,unseal} from './privacy.mjs';
import {restore,persistentState,tab,MAX_BOOKMARKS} from './navigation.mjs';
import {readBackup,mergeBackup,validateBackupState,summary,duplicateTab} from './backup.mjs';
const pass='synthetic-old-hush-passphrase';
const fixture=()=>({...restore(null),tabs:[tab(),{private:false,history:['','https://tab.example/'],index:1}],bookmarks:['https://bookmark.example/'],recent:['https://history.example/'],favorites:[{title:'Old favorite',url:'https://favorite.example/'}],closed:[{private:false,history:['https://closed.example/'],index:0}]});
test('read v1 export with old passphrase; reject wrong passphrase and modified ciphertext',async()=>{
 const old=fixture(),salt=newSalt(),key=await derive(pass,salt),raw=await seal(key,salt,old);
 assert.deepEqual((await readBackup(raw,pass)).state,old);
 await assert.rejects(readBackup(raw,'wrong-passphrase'));
 const corrupted=JSON.parse(raw);corrupted.cipher=(corrupted.cipher[0]==='A'?'B':'A')+corrupted.cipher.slice(1);
 await assert.rejects(readBackup(JSON.stringify(corrupted),pass));
 await assert.rejects(readBackup('not a backup',pass));
 assert.throws(()=>validateBackupState(JSON.stringify({...old,tabs:[{private:true,history:[''],index:0}]})));
 assert.throws(()=>validateBackupState(JSON.stringify({...old,bookmarks:['javascript:alert(1)']})));
});
test('merge preserves destination data and settings, deduplicates, and can be reencrypted with destination key',async()=>{
 const current={...restore(null),bookmarks:['https://current.example/','https://bookmark.example/'],favorites:[{title:'Keep current name',url:'https://favorite.example/'}],theme:'dark',saveHistory:false};
 const old=fixture(),before=JSON.stringify(current),merged=mergeBackup(current,old);
 assert.equal(JSON.stringify(current),before);assert.equal(merged.theme,'dark');assert.equal(merged.saveHistory,false);assert.equal(merged.favorites[0].title,'Keep current name');
 assert.deepEqual(merged.bookmarks,current.bookmarks);assert.deepEqual(merged.recent,old.recent);assert.equal(merged.tabs.length,2);
 assert.deepEqual(mergeBackup(merged,old),merged);
 const salt=newSalt(),key=await derive('destination-passphrase',salt),cipher=await seal(key,salt,merged);
 assert.deepEqual(JSON.parse((await unseal(cipher,'destination-passphrase')).state),merged);
 await assert.rejects(unseal(cipher,pass));
 assert.equal(summary(merged).bookmarks,2);
});
test('merging over item limit rejects rather than discards data',()=>{
 const current={...restore(null),bookmarks:Array.from({length:MAX_BOOKMARKS},(_,i)=>'https://b'+i+'.example/')},old=fixture();
 assert.throws(()=>mergeBackup(current,old),/Not enough room/);assert.equal(current.bookmarks.length,MAX_BOOKMARKS);
});
test('duplicate copies independent address history and keeps private status',()=>{
 const original={history:['','https://example.com/'],index:1,private:true},copy=duplicateTab(original);
 assert.deepEqual(copy,original);copy.history.push('https://another.example/');assert.equal(original.history.length,2);
 assert.equal(persistentState([original,copy],1,[],'light').tabs.length,1);
});
