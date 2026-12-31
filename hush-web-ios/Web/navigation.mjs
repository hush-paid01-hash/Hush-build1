export const MAX_TABS=30,MAX_HISTORY=100,MAX_BOOKMARKS=100,MAX_RECENT=100,MAX_CLOSED=10;
export const ENGINES={duckduckgo:'https://duckduckgo.com/?q=',google:'https://www.google.com/search?q=',bing:'https://www.bing.com/search?q='};
export const SEARCH_ENGINE=ENGINES.duckduckgo;
export const shortcuts=[
 ['Instagram','https://www.instagram.com/','IG'],
 ['Facebook','https://www.facebook.com/','f'],
 ['YouTube','https://www.youtube.com/','▶︎'],
 ['X','https://x.com/','X'],
 ['Wikipedia','https://www.wikipedia.org/','W'],
 ['Google','https://www.google.com/','G'],
];
export const socialPlatforms=[
 ['Instagram','https://www.instagram.com/'],
 ['Facebook','https://www.facebook.com/'],
 ['WhatsApp','https://web.whatsapp.com/'],
 ['TikTok','https://www.tiktok.com/'],
 ['Snapchat','https://web.snapchat.com/'],
 ['YouTube','https://www.youtube.com/'],
 ['X','https://x.com/'],
 ['Threads','https://www.threads.com/'],
 ['Reddit','https://www.reddit.com/'],
 ['Pinterest','https://www.pinterest.com/'],
 ['Telegram','https://web.telegram.org/'],
 ['Discord','https://discord.com/app'],
 ['LinkedIn','https://www.linkedin.com/'],
 ['Twitch','https://www.twitch.tv/'],
 ['Bluesky','https://bsky.app/'],
 ['Tumblr','https://www.tumblr.com/'],
].map(([title,url])=>({title,url}));
export const defaultFavorites=()=>shortcuts.map(([title,url])=>({title,url}));
export function address(input){
 if(typeof input!=='string')return null;let s=input.trim();
 if(!s||s.length>4096||s.startsWith('/')||/[\s\\]/.test(s))return null;
 if(!/^https:\/\//i.test(s)){
  if(/^[a-z][a-z\d+.-]*:/i.test(s)&&!/^([\w-]+\.)+[\w-]+:\d+(?:[/?#]|$)/.test(s))return null;
  if(!s.includes('.')&&!s.startsWith('['))return null;
  s='https://'+s;
 }
 try{const u=new URL(s);return u.protocol==='https:'&&u.hostname&&!u.username&&!u.password?u.href:null}catch{return null}
}
export function resolveInput(input,engine='duckduckgo'){
 const s=String(input??'').trim();if(!s||s.length>4096)return null;
 const url=address(s);if(url)return {url,kind:'url'};
 if(/^[a-z][a-z\d+.-]*:/i.test(s)||s.startsWith('//')||s.includes('://'))return null;
 if(!/\s/.test(s)&&(/[./\\@]/.test(s)))return null;
 return {url:(Object.hasOwn(ENGINES,engine)?ENGINES[engine]:SEARCH_ENGINE)+encodeURIComponent(s),kind:'search'};
}
export function tab(privateMode=false){return {history:[''],index:0,private:privateMode}}
export function visit(t,url){if(t.history[t.index]===url)return;t.history=t.history.slice(0,t.index+1);t.history.push(url);if(t.history.length>MAX_HISTORY)t.history.shift();t.index=t.history.length-1;}
export function move(t,n){t.index=Math.max(0,Math.min(t.history.length-1,t.index+n));}
export function directOnly(url){if(!url)return false;const host=new URL(url).hostname.toLowerCase().replace(/\.$/,'');return ['instagram.com','facebook.com','youtube.com','youtu.be','x.com','twitter.com','duckduckgo.com','google.com','bing.com','whatsapp.com','tiktok.com','snapchat.com','threads.com','threads.net','reddit.com','pinterest.com','telegram.org','discord.com','linkedin.com','twitch.tv','bsky.app','tumblr.com'].some(s=>host===s||host.endsWith('.'+s));}
const validUrl=u=>typeof u==='string'&&address(u)===u;
function safeTab(t){
 if(!t||t.private===true||!Array.isArray(t.history)||!t.history.length||!Number.isInteger(t.index)||t.index<0||t.index>=t.history.length||t.history.some(u=>u!==''&&!validUrl(u)))throw Error();
 const start=Math.max(0,t.index-MAX_HISTORY+1),history=t.history.slice(start,start+MAX_HISTORY);
 return {history,index:t.index-start,private:false};
}
function cleanUrls(v,max){return Array.isArray(v)?[...new Set(v.filter(validUrl))].slice(0,max):[]}
function cleanFavs(v){
 if(!Array.isArray(v))return defaultFavorites();
 const used=new Set();
 return v.filter(f=>f&&validUrl(f.url)&&typeof f.title==='string'&&f.title.trim()).filter(f=>{if(used.has(f.url))return false;used.add(f.url);return true}).slice(0,MAX_BOOKMARKS).map(f=>({url:f.url,title:f.title.trim().slice(0,100)}));
}
export function restore(raw){
 const base={tabs:[tab()],active:0,bookmarks:[],theme:'light',recent:[],favorites:defaultFavorites(),closed:[],engine:'duckduckgo',saveHistory:true,allowExternal:false};
 try{
  const v=JSON.parse(raw);if(!v||!Array.isArray(v.tabs)||!v.tabs.length||v.tabs.length>50||!Number.isInteger(v.active)||v.active<0||v.active>=v.tabs.length)throw Error();
  const tabs=v.tabs.map(safeTab);
  const closed=[];if(Array.isArray(v.closed))for(const t of v.closed.slice(0,MAX_CLOSED)){try{closed.push(safeTab(t))}catch{}}
  return {...base,tabs,active:v.active,bookmarks:cleanUrls(v.bookmarks,MAX_BOOKMARKS),theme:['dark','light','system'].includes(v.theme)?v.theme:'light',
   recent:cleanUrls(v.recent,MAX_RECENT),favorites:cleanFavs(v.favorites),closed,
   engine:Object.hasOwn(ENGINES,v.engine)?v.engine:'duckduckgo',saveHistory:v.saveHistory!==false,allowExternal:v.allowExternal===true};
 }catch{return base}
}
export function persistentState(tabs,active,bookmarks,theme,extra={}){
 const normal=tabs.filter(t=>!t.private),normalIndex=normal.indexOf(tabs[active]);
 return {tabs:normal.length?normal:[tab()],active:normalIndex<0?Math.max(0,tabs.slice(0,active).filter(t=>!t.private).length-1):normalIndex,bookmarks,theme,
   recent:cleanUrls(extra.recent,MAX_RECENT),favorites:cleanFavs(extra.favorites),
   closed:(extra.closed||[]).filter(t=>!t.private).slice(0,MAX_CLOSED).map(safeTab),
   engine:Object.hasOwn(ENGINES,extra.engine)?extra.engine:'duckduckgo',saveHistory:extra.saveHistory!==false,allowExternal:extra.allowExternal===true};
}
export function recordRecent(recent,url,temporary,enabled=true){return !temporary&&enabled&&validUrl(url)?[url,...recent.filter(v=>v!==url)].slice(0,MAX_RECENT):recent}
export function rememberClosed(closed,t){return t.private||!t.history.some(Boolean)?closed:[safeTab(t),...closed].slice(0,MAX_CLOSED)}
