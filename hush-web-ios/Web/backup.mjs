// Explicit import of HUSH's existing encrypted v1 export. No network access.
import {unseal} from './privacy.mjs';
import {address,MAX_TABS,MAX_HISTORY,MAX_BOOKMARKS,MAX_RECENT,MAX_CLOSED,ENGINES} from './navigation.mjs';
export const MAX_BACKUP_BYTES=5_000_000;
const url=u=>typeof u==='string'&&address(u)===u;
const tab=t=>t&&t.private===false&&Array.isArray(t.history)&&t.history.length>0&&t.history.length<=MAX_HISTORY&&t.history.every(u=>u===''||url(u))&&Number.isInteger(t.index)&&t.index>=0&&t.index<t.history.length;
const list=(x,max,fn)=>Array.isArray(x)&&x.length<=max&&x.every(fn);
export function validateBackupState(raw){
 const s=JSON.parse(raw);
 if(!s||!list(s.tabs,MAX_TABS,tab)||!s.tabs.length||!Number.isInteger(s.active)||s.active<0||s.active>=s.tabs.length||
 !list(s.bookmarks,MAX_BOOKMARKS,url)||!list(s.recent,MAX_RECENT,url)||!list(s.favorites,MAX_BOOKMARKS,f=>f&&url(f.url)&&typeof f.title==='string'&&f.title.trim()===f.title&&f.title.length>0&&f.title.length<=100)||
 !list(s.closed,MAX_CLOSED,tab)||!['light','dark','system'].includes(s.theme)||!Object.hasOwn(ENGINES,s.engine)||typeof s.saveHistory!=='boolean'||typeof s.allowExternal!=='boolean')throw Error('Unsupported session data');
 const cleanTab=t=>({history:[...t.history],index:t.index,private:false});
 return {tabs:s.tabs.map(cleanTab),active:s.active,bookmarks:[...s.bookmarks],theme:s.theme,recent:[...s.recent],favorites:s.favorites.map(f=>({url:f.url,title:f.title})),closed:s.closed.map(cleanTab),engine:s.engine,saveHistory:s.saveHistory,allowExternal:false};
}
export async function readBackup(raw,passphrase){
 if(typeof raw!=='string'||new TextEncoder().encode(raw).length>MAX_BACKUP_BYTES)throw Error('Backup too large');
 const result=await unseal(raw,passphrase);
 return {...result,state:validateBackupState(result.state)};
}
function union(a,b,max,id){
 const next=a.slice(),seen=new Set(a.map(id));
 for(const item of b){const k=id(item);if(!seen.has(k)){next.push(item);seen.add(k)}}
 if(next.length>max)throw Error('Not enough room to merge. No data was changed.');
 return next;
}
const tabKey=t=>JSON.stringify([t.history,t.index]);
export function mergeBackup(current,old){
 return {...current,
 tabs:union(current.tabs,old.tabs.filter(t=>t.history.some(Boolean)),MAX_TABS,tabKey),
 bookmarks:union(current.bookmarks,old.bookmarks,MAX_BOOKMARKS,x=>x),
 recent:union(current.recent,old.recent,MAX_RECENT,x=>x),
 favorites:union(current.favorites,old.favorites,MAX_BOOKMARKS,x=>x.url),
 closed:union(current.closed,old.closed,MAX_CLOSED,tabKey),
 allowExternal:false};
}
export function summary(s){return {tabs:s.tabs.length,bookmarks:s.bookmarks.length,recent:s.recent.length,favorites:s.favorites.length,closed:s.closed.length}}
export function duplicateTab(t){return {history:[...t.history],index:t.index,private:t.private===true}}
