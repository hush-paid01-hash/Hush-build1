import {socialPlatforms,address,resolveInput,visit,move,tab,restore,persistentState,directOnly,defaultFavorites,recordRecent,rememberClosed,MAX_TABS,MAX_BOOKMARKS,ENGINES} from './navigation.mjs';
import {svg,icon,brandMarkup} from './icons.mjs';
import {KEY,LEGACY,derive,seal,unseal,newSalt,cleanTracking,isTracker} from './privacy.mjs';
import {readBackup,mergeBackup,summary,duplicateTab,MAX_BACKUP_BYTES} from './backup.mjs';
import {APPEARANCE_KEY,UI_SIZES,WEB_SIZES,UI_FONTS,WEB_FONTS,defaultAppearance,decodeAppearance,normalizeAppearance} from './appearance.mjs';
const $=id=>document.getElementById(id);
let appearance=defaultAppearance();try{appearance=decodeAppearance(localStorage.getItem(APPEARANCE_KEY))}catch{}
function applyAppearance(){document.documentElement.dataset.uiSize=String(appearance.uiSize);document.documentElement.dataset.uiFont=appearance.uiFont}
applyAppearance();
document.querySelectorAll('[data-icon]').forEach(e=>icon(e,e.dataset.icon));
let {tabs,active,bookmarks,theme,recent,favorites,closed,engine,saveHistory,allowExternal}=restore(null);
let key=null,salt=null,baseline=null,saveChain=Promise.resolve(),guestMode=false,unlocked=false,lastSnapshot='',storageProblem=false;
let loadedUrl='',loadedTab=null;
const sessionIds=new WeakMap();let nextSessionId=0;function sessionId(t){if(!sessionIds.has(t))sessionIds.set(t,'tab-'+(++nextSessionId));return sessionIds.get(t)}
function closeNativeSession(t){window.webkit?.messageHandlers?.hushSession?.postMessage({action:'close',id:sessionId(t)})}const cur=()=>tabs[active];const url=()=>cur().history[cur().index];const status=t=>{$('status').textContent=t};
const snapshot=()=>persistentState(tabs,active,bookmarks,theme,{recent,favorites,closed,engine,saveHistory,allowExternal});
function applyState(raw){({tabs,active,bookmarks,theme,recent,favorites,closed,engine,saveHistory,allowExternal}=restore(raw))}
function persist(){
 if(!unlocked||guestMode||!key)return;
 const state=snapshot(),serialized=JSON.stringify(state);if(serialized===lastSnapshot)return;
 lastSnapshot=serialized;
 saveChain=saveChain.then(async()=>{
  if(storageProblem)return;
  const encrypted=await seal(key,salt,state);
  if(localStorage.getItem(KEY)!==baseline)throw Error('Session changed in another window');
  localStorage.setItem(KEY,encrypted);baseline=encrypted;
 }).catch(()=>{storageProblem=true;status('Encrypted session could not be saved. Lock and reopen before continuing.')});
}
function openBrowser(raw,guest=false){guestMode=guest;unlocked=true;applyState(raw);$('gate').hidden=true;$('main').hidden=false;$('chrome').hidden=false;render()}
let savedVault=null,legacyRaw=null,resetting=false,busy=false;
try{savedVault=localStorage.getItem(KEY);legacyRaw=localStorage.getItem(LEGACY)}catch{storageProblem=true}
function gateMode(reset=false){
 resetting=reset;
 const existing=savedVault!==null;
 const making=!existing||reset;
 $('gateTitle').textContent=reset?'Reset HUSH passphrase':existing?'Unlock HUSH':'Protect your HUSH session';
 $('gateInfo').textContent=reset?'Choose a new passphrase to start a new encrypted session.':existing?'Enter your passphrase to decrypt tabs, history, bookmarks and favorites on this device.':'Your tabs, history, bookmarks and favorites stay encrypted on this device. Choose a strong passphrase; HUSH cannot recover it.';
 $('passphrase').autocomplete=making?'new-password':'current-password';
 $('passphrase').minLength=making?12:1;
 $('confirmField').hidden=!making;$('confirmPassphrase').required=making;
 $('resetConsent').hidden=!reset;$('resetConfirm').required=reset;$('resetConfirm').checked=false;
 $('gateSubmit').textContent=reset?'Reset and create new session':existing?'Unlock HUSH':'Encrypt and open HUSH';
 $('resetToggle').hidden=!existing;$('resetToggle').textContent=reset?'Cancel reset':'Forgot passphrase? Reset';
 $('exportBackup').hidden=!reset;
 $('restoreFirst').hidden=reset||existing||legacyRaw!==null;
 $('passphrase').value='';$('confirmPassphrase').value='';$('gateError').textContent='';
}
gateMode();
const unavailable=storageProblem||!globalThis.crypto?.subtle;
if(unavailable){$('gateError').textContent='Secure storage is unavailable. You may browse without saving.';$('gateSubmit').disabled=true;$('resetToggle').disabled=true;$('restoreFirst').disabled=true}
$('resetToggle').onclick=()=>{if(!busy&&!unavailable)gateMode(!resetting)};
$('exportBackup').onclick=()=>{
 if(busy||!resetting||savedVault===null)return;
 try{
  if(window.webkit?.messageHandlers?.hushBackup){window.webkit.messageHandlers.hushBackup.postMessage(savedVault);$('gateError').textContent='Encrypted backup ready to share.';return}
  const url=URL.createObjectURL(new Blob([savedVault],{type:'application/json'}));
  const link=document.createElement('a');link.href=url;link.download='HUSH-encrypted-session-backup.json';document.body.append(link);link.click();link.remove();setTimeout(()=>URL.revokeObjectURL(url),60000);
  $('gateError').textContent='Encrypted backup download requested. Keep it somewhere safe; your original passphrase is still required.';
 }catch{$('gateError').textContent='Backup download unavailable on this device. Reset only if you accept losing the old session.'}
};
$('gateForm').onsubmit=async e=>{
 e.preventDefault();if(busy||unavailable)return;
 const pass=$('passphrase').value,reset=resetting;
 $('gateError').textContent='';
 if((savedVault===null||reset)&&(pass.length<12||pass!==$('confirmPassphrase').value)){ $('gateError').textContent='Use at least 12 characters and confirm the same passphrase.';return}
 if(reset&&!$('resetConfirm').checked){$('gateError').textContent='Confirm that you understand the old session will be replaced.';return}
 busy=true;for(const id of ['gateSubmit','guest','resetToggle','exportBackup','restoreFirst'])$(id).disabled=true;
 try{
  if(reset){
   // Encrypt an empty session before touching storage. Never erase on cancellation or failure.
   const newSession=restore(null),nextSalt=newSalt(),nextKey=await derive(pass,nextSalt);
   const encrypted=await seal(nextKey,nextSalt,newSession);
   if(localStorage.getItem(KEY)!==savedVault||localStorage.getItem(LEGACY)!==legacyRaw)throw Error('Session changed');
   if(!$('resetConfirm').checked)throw Error('Confirmation withdrawn');
   localStorage.setItem(KEY,encrypted); // One atomic replacement, no remove/empty interval.
   key=nextKey;salt=nextSalt;baseline=encrypted;lastSnapshot=JSON.stringify(newSession);
   if(legacyRaw!==null){try{localStorage.removeItem(LEGACY)}catch{}}
   openBrowser(JSON.stringify(newSession));
   status('Passphrase reset. A new encrypted session is ready.');
  }else if(savedVault!==null){
   const result=await unseal(savedVault,pass);key=result.key;salt=result.salt;baseline=savedVault;
   if(localStorage.getItem(KEY)!==baseline)throw Error('Session changed');
   if(localStorage.getItem(LEGACY)!==null)localStorage.removeItem(LEGACY);
   openBrowser(result.state);
  }else{
   if(localStorage.getItem(KEY)!==null||localStorage.getItem(LEGACY)!==legacyRaw)throw Error('Session changed');
   salt=newSalt();key=await derive(pass,salt);applyState(legacyRaw);
   const encrypted=await seal(key,salt,snapshot());
   if(localStorage.getItem(KEY)!==null||localStorage.getItem(LEGACY)!==legacyRaw)throw Error('Session changed');
   localStorage.setItem(KEY,encrypted);baseline=encrypted;
   localStorage.removeItem(LEGACY);openBrowser(JSON.stringify(snapshot()));
  }
 }catch{key=null;salt=null;$('gateError').textContent=reset?'Unable to reset. Reload HUSH and try again; the previous session was not intentionally deleted.':'Could not unlock or save the encrypted session. Check your passphrase and storage; existing data has not been reset.'}
 finally{busy=false;$('passphrase').value='';$('confirmPassphrase').value='';for(const id of ['gateSubmit','guest','resetToggle','exportBackup','restoreFirst'])$(id).disabled=false}
};
$('guest').onclick=()=>{ $('passphrase').value='';$('confirmPassphrase').value='';openBrowser(null,true)};
async function lockSession(){dismiss();await saveChain;window.webkit?.messageHandlers?.hushSession?.postMessage({action:'clear'});location.reload()}
window.addEventListener('storage',e=>{if(unlocked&&!guestMode&&e.key===KEY&&e.newValue!==baseline){storageProblem=true;status('Session changed in another HUSH window. Lock and reopen to prevent conflicts.')}});
function applyTheme(){const effective=theme==='system'?(matchMedia('(prefers-color-scheme:light)').matches?'light':'dark'):theme;document.documentElement.dataset.theme=effective;document.querySelector('meta[name="theme-color"]').content=effective==='light'?'#f9f7f7':'#101720'}
function button(label,fn,cls,ic){const b=document.createElement('button');b.type='button';b.textContent=label;b.onclick=fn;if(cls)b.className=cls;if(ic)icon(b,ic);return b}
function text(tag,value,cls){const e=document.createElement(tag);e.textContent=value;if(cls)e.className=cls;return e}
function hideSuggestions(){$('suggestions').hidden=true;$('go').hidden=true}
function closeScreens(){for(const name of ['bookmarks','history','settings']){const panel=$(name+'Panel');if(panel.open)panel.close()}}
function dismiss(){if($('sheet').open)$('sheet').close();closeScreens();hideSuggestions()}
function show(title){closeScreens();hideSuggestions();$('sheetTitle').textContent=title;$('sheetContent').replaceChildren();if(!$('sheet').open)$('sheet').showModal();return $('sheetContent')}
function closeTab(i){closeNativeSession(tabs[i]);closed=rememberClosed(closed,tabs[i]);tabs.splice(i,1);if(!tabs.length)tabs.push(tab());if(i<active)active--;active=Math.min(active,tabs.length-1);render()}
function newTab(privateMode=false){if(tabs.length>=MAX_TABS){status('Close a tab before opening another.');return}tabs.push(tab(privateMode));active=tabs.length-1;dismiss();render()}
function switchTab(i){active=i;dismiss();render();openNativePage()}
function saveAppearance(next){appearance=normalizeAppearance(next);applyAppearance();if(!guestMode&&!cur().private){try{localStorage.setItem(APPEARANCE_KEY,JSON.stringify(appearance))}catch{status('Appearance could not be saved.')}}}
window.hushNativeTypography=(size,font)=>{if(unlocked&&!guestMode&&!cur().private)saveAppearance({...appearance,webSize:size,webFont:font})};
function openNativePage(){const u=url();if(u&&!isTracker(u))window.webkit?.messageHandlers?.hushBrowse?.postMessage({url:cleanTracking(u).url,temporary:guestMode||cur().private,id:sessionId(cur()),textSize:appearance.webSize,font:appearance.webFont})}
window.hushNativeClosed=function(u){const t=address(u);if(t&&!isTracker(t)&&t!==url()){visit(cur(),cleanTracking(t).url);recent=recordRecent(recent,cleanTracking(t).url,cur().private,saveHistory);render()}};
window.hushNativeBookmark=function(raw){
 const u=address(raw);if(!unlocked||guestMode||cur().private||!u||isTracker(u))return 'Bookmark unavailable in temporary browsing';
 const cleaned=cleanTracking(u).url;if(bookmarks.includes(cleaned))return 'Already bookmarked';
 if(bookmarks.length>=MAX_BOOKMARKS)return 'Bookmark limit reached';
 bookmarks.push(cleaned);render();return 'Bookmark added';
};
async function backupCurrent(){
 if(guestMode||cur().private||!key)return;
 await saveChain;
 if(storageProblem){status('Cannot export: encrypted session was not saved.');return}
 try {
 const encrypted=localStorage.getItem(KEY);
 if(!encrypted||encrypted!==baseline)throw Error('Session changed');
 if(window.webkit?.messageHandlers?.hushBackup){dismiss();window.webkit.messageHandlers.hushBackup.postMessage(encrypted);return}
 const href=URL.createObjectURL(new Blob([encrypted],{type:'application/json'}));
 const a=document.createElement('a');a.href=href;a.download='HUSH-encrypted-session-backup.json';a.click();setTimeout(()=>URL.revokeObjectURL(href),60000);
 }catch{status('Encrypted backup could not be exported.')}
}

// Restore requires the backup's own passphrase. Existing encrypted data is
// merged atomically under the CURRENT key, never replaced or reset.
let restoreMode=null,restoreCandidate=null,restoreBusy=false;
const restoreDialog=$('restoreDialog');
function restorePreviewReset(){
 restoreCandidate=null;$('restorePreview').textContent='';$('restoreCommit').hidden=true;
}
function resetRestoreForm(){
 restorePreviewReset();$('restoreFile').value='';$('restorePassword').value='';$('restoreError').textContent='';
}
function setRestoreBusy(flag){
 restoreBusy=flag;for(const id of ['restoreFile','restorePassword','restoreInspect','restoreCancel','restoreCommit'])$(id).disabled=flag;
}
function beginRestore(mode){
 if(busy||restoreBusy||unavailable||storageProblem)return;
 if(mode==='fresh'&&(unlocked||savedVault!==null||legacyRaw!==null||localStorage.getItem(KEY)!==null||localStorage.getItem(LEGACY)!==null))return;
 if(mode==='merge'&&(!unlocked||guestMode||!key||tabs.some(t=>t.private)))return;
 restoreMode=mode;dismiss();resetRestoreForm();
 $('restoreHeading').textContent=mode==='fresh'?'Restore encrypted backup':'Merge encrypted backup';
 $('restoreHelp').textContent=mode==='fresh'?'Select the encrypted HUSH JSON from Files. Use the original backup passphrase; it will unlock this restored session.':'Select your previous HUSH backup and enter its original passphrase. Existing items are kept; imported data will use your current HUSH passphrase.';
 restoreDialog.showModal();
}
$('restoreFirst').onclick=()=>beginRestore('fresh');
$('restoreCancel').onclick=()=>{if(!restoreBusy){resetRestoreForm();restoreMode=null;restoreDialog.close()}};
restoreDialog.addEventListener('cancel',e=>{if(restoreBusy)e.preventDefault()});
restoreDialog.addEventListener('close',()=>{if(!restoreDialog.open){resetRestoreForm();restoreMode=null}});
$('restoreFile').onchange=restorePreviewReset;
$('restorePassword').oninput=restorePreviewReset;
$('restoreForm').onsubmit=async e=>{
 e.preventDefault();if(restoreBusy||!restoreMode)return;
 restorePreviewReset();$('restoreError').textContent='';
 const mode=restoreMode,file=$('restoreFile').files?.[0],pass=$('restorePassword').value;
 if(!file||file.size>MAX_BACKUP_BYTES||!pass){$('restoreError').textContent='Choose a HUSH backup under 5 MB and enter its original passphrase.';return}
 setRestoreBusy(true);
 try{
  const decoded=await readBackup(await file.text(),pass);
  let proposed=decoded.state,baseState=null,baseVault=null;
  if(mode==='merge'){
   await saveChain;if(storageProblem||!key||localStorage.getItem(KEY)!==baseline)throw Error('Current session cannot be safely merged.');
   baseState=JSON.stringify(snapshot());baseVault=baseline;proposed=mergeBackup(JSON.parse(baseState),decoded.state);
  }
  // Decrypted content remains in memory only until review or cancellation.
  if(!restoreDialog.open||restoreMode!==mode)throw Error('Restore closed');
  restoreCandidate={state:proposed,baseState,baseVault,key:mode==='fresh'?decoded.key:key,salt:mode==='fresh'?decoded.salt:salt,mode};
  const c=summary(decoded.state),p=summary(proposed);
  $('restorePreview').textContent='Backup contains '+c.bookmarks+' bookmarks, '+c.favorites+' favorites, '+c.tabs+' tabs and '+c.recent+' history entries. '+(mode==='merge'?'After merging: '+p.bookmarks+' bookmarks, '+p.favorites+' favorites, '+p.tabs+' tabs and '+p.recent+' history entries. Existing items stay.':'Ready to restore. Your original passphrase will still be required.');
  $('restoreCommit').textContent=mode==='merge'?'Merge saved browsing data':'Restore and unlock HUSH';$('restoreCommit').hidden=false;
 }catch{$('restoreError').textContent='Could not read or merge this backup. Check the passphrase, file format and available item limits. Nothing was changed.'}
 finally{$('restorePassword').value='';setRestoreBusy(false)}
};
$('restoreCommit').onclick=async()=>{
 const candidate=restoreCandidate;if(restoreBusy||!candidate||restoreMode!==candidate.mode)return;
 setRestoreBusy(true);$('restoreError').textContent='';
 try{
  const {state,mode,baseState,baseVault}=candidate;
  const unchanged=()=>mode==='fresh'?!unlocked&&savedVault===null&&legacyRaw===null&&localStorage.getItem(KEY)===null&&localStorage.getItem(LEGACY)===null:unlocked&&!guestMode&&!storageProblem&&!tabs.some(t=>t.private)&&baseline===baseVault&&localStorage.getItem(KEY)===baseVault&&JSON.stringify(snapshot())===baseState;
  if(!unchanged())throw Error('Data changed');
  const encrypted=await seal(candidate.key,candidate.salt,state);
  if(!unchanged())throw Error('Data changed');
  localStorage.setItem(KEY,encrypted); // Atomic write; no remove/clear or unencrypted storage.
  key=candidate.key;salt=candidate.salt;baseline=encrypted;savedVault=encrypted;lastSnapshot=JSON.stringify(state);
  resetRestoreForm();restoreMode=null;restoreDialog.close();openBrowser(lastSnapshot);
  status(mode==='fresh'?'Encrypted backup restored.':'Encrypted backup merged. Existing data was kept.');
 }catch{$('restoreError').textContent='Could not save the restored session. No data was intentionally replaced. Reopen HUSH and try again.'}
 finally{setRestoreBusy(false)}
};

function go(input){const t=resolveInput(input,engine);if(!t){status('Enter a valid HTTPS address or search phrase.');return}if(isTracker(t.url)){status('Known tracker address blocked.');return}const cleaned=cleanTracking(t.url);visit(cur(),cleaned.url);recent=recordRecent(recent,cleaned.url,cur().private,saveHistory);dismiss();render();if(cleaned.removed)status('Removed '+cleaned.removed+' tracking parameter(s).');$('address').blur();openNativePage()}
function clearPreview(){if(loadedUrl||$('frame').getAttribute('src'))$('frame').removeAttribute('src');$('frame').hidden=true;loadedUrl='';loadedTab=null}
function displayName(u){return u?new URL(u).hostname.replace(/^www\./,''):'Start Page'}
function favoriteButton(f,social=false){const b=button('',()=>go(f.url),'favorite');b.setAttribute('aria-label',(social?'Social: ':'')+f.title);const mark=text('span','','favoriteIcon');const logo=brandMarkup(new URL(f.url).hostname);if(logo)mark.innerHTML=logo;else mark.textContent=f.title.slice(0,1).toUpperCase();b.append(mark,text('span',f.title,'favoriteLabel'));return b}
function row(label,onClick,action,actionLabel){const r=document.createElement('div');r.className='listRow';const b=button(label,onClick);r.append(b);if(action){const a=button('×',action);a.setAttribute('aria-label',actionLabel||'Remove '+label);r.append(a)}return r}
function renderStart(){
 const old=$('privacyBadge');if(old)old.remove();
 const badge=button(guestMode?'Guest session · Not saved':'Encrypted session · Privacy settings',()=>openSettings(),'privacyBadge','lock');badge.id='privacyBadge';$('start').insertBefore(badge,$('favorites').previousElementSibling);

 $('quickActions').replaceChildren();
 const tools=[
 ['Private tab','lock',()=>newTab(true)],
 ['Bookmarks','book',()=>openBookmarks()],
 ['History','clock',()=>openHistory()],
 ['Settings','gear',()=>openSettings()]
 ];
 for(const [name,ic,action] of tools){
  const b=button('',action,'quickAction');b.setAttribute('aria-label',name);
  const mark=text('span','','quickIcon');icon(mark,ic==='shield'?'lock':ic);b.append(mark,text('span',name,'quickLabel'));$('quickActions').append(b);
 }
 $('favorites').replaceChildren();$('social').replaceChildren();$('recent').replaceChildren();
 for(const f of socialPlatforms)$('social').append(favoriteButton(f,true));
 const list=cur().private?defaultFavorites():favorites;
 for(const f of list)$('favorites').append(favoriteButton(f));
 $('addFavorite').disabled=cur().private;$('manageFavorites').disabled=cur().private;
 if(cur().private||!recent.length){const empty=text('div','','emptyRecent');icon(empty,'clock');empty.append(text('strong',cur().private?'Temporary browsing':'No recently visited sites'),text('small',cur().private?'HUSH will not save addresses from this tab.':'Sites you visit will appear here.'));$('recent').append(empty)}
 else for(const u of recent.slice(0,3)){$('recent').append(row(displayName(u),()=>go(u)))}
}
function render(){
 const t=cur(),u=url();persist();applyTheme();hideSuggestions();
 $('address').value=u;$('tabCount').textContent=tabs.length;$('back').disabled=t.index===0;$('forward').disabled=t.index===t.history.length-1;$('newTab').disabled=tabs.length>=MAX_TABS;$('share').disabled=false;
 $('mode').hidden=!t.private;$('start').hidden=!!u;$('page').hidden=!u;
 $('bookmark').disabled=!u||t.private;$('bookmark').textContent=!t.private&&bookmarks.includes(u)?'Remove bookmark':'Save bookmark';icon($('bookmark'),'star');$('saveFavorite').disabled=!u||t.private||favorites.some(f=>f.url===u);
 const blocked=!!u&&isTracker(u),mayPreview=!!u&&!blocked;if(loadedUrl!==u||loadedTab!==t||!mayPreview)clearPreview();
 if(u){$('siteName').textContent=displayName(u);$('external').hidden=true;if(!blocked)$('external').href=cleanTracking(u).url;else $('external').removeAttribute('href');$('pageExplanation').textContent=blocked?'Known tracker address blocked.':'Open this website inside HUSH’s native browser.'}
 $('preview').hidden=!mayPreview||!!loadedUrl;renderStart();status(storageProblem&&!guestMode?'Encrypted session not saved. Lock and reopen.':guestMode?'Guest session: changes are not saved.':'');
}
function actions(root,items){const div=text('div','','rowActions');for(const b of items)div.append(b);root.append(div)}
function tabOverview(){
 const root=show('Tabs');actions(root,[button('+ New tab',()=>newTab(),'primary'),button('Temporary tab',()=>newTab(true),'secondary','lock')]);
 const dupe=button('Duplicate current tab',()=>{if(tabs.length>=MAX_TABS){status('Close a tab before duplicating.');return}tabs.push(duplicateTab(cur()));active=tabs.length-1;dismiss();render();openNativePage()},'secondary','tabs');dupe.disabled=tabs.length>=MAX_TABS;root.append(dupe);
 const grid=text('div','','tabGrid');
 tabs.forEach((t,i)=>{const card=text('div','','tabCard'+(i===active?' active':''));let u=t.history[t.index];const open=button((t.private?'Temporary · ':'')+displayName(u),()=>switchTab(i),'open',t.private?'lock':u?'globe':'home');open.setAttribute('aria-label','Switch to '+(t.private?'temporary ':'')+displayName(u)+' tab '+(i+1));const close=button('Close',()=>{closeTab(i);tabOverview()},'close');close.setAttribute('aria-label','Close tab '+(i+1));card.append(open,close);grid.append(card)});root.append(grid);
 if(closed.length&&!cur().private){root.append(text('h3','Recently closed','sheetTitle'));for(let i=0;i<closed.length;i++){const t=closed[i],u=t.history[t.index];root.append(row(displayName(u),()=>{if(tabs.length>=MAX_TABS){status('Close a tab before reopening another.');return}tabs.push(closed.splice(i,1)[0]);active=tabs.length-1;dismiss();render()}))}}
 root.append(text('p','Temporary tabs use separate nonpersistent website storage until closed.','sheetNote'));
}
function favoriteEditor(index=null,preset=''){
 const old=index===null?null:favorites[index];const root=show(old?'Edit favorite':'Add favorite');
 const title=text('label','Name','field'),titleInput=document.createElement('input');titleInput.maxLength=100;titleInput.value=old?.title||(preset?displayName(preset):'');titleInput.placeholder='Favorite name';titleInput.required=true;title.append(titleInput);
 const field=text('label','HTTPS website','field'),input=document.createElement('input');input.type='text';input.inputMode='url';input.autocapitalize='none';input.autocomplete='off';input.value=old?.url||preset;input.placeholder='https://example.com';field.append(input);
 const error=text('p','','sheetNote');root.append(title,field,error,button('Save favorite',()=>{
  const u=address(input.value),name=titleInput.value.trim();if(!u||!name){error.textContent='Enter a name and valid HTTPS website.';return}if(favorites.some((f,i)=>i!==index&&f.url===u)){error.textContent='That website is already a favorite.';return}
  if(index===null){if(favorites.length>=MAX_BOOKMARKS){error.textContent='Favorite limit reached.';return}favorites.push({title:name,url:u})}else favorites[index]={title:name,url:u};render();manageFavorites();
 },'primary'));
}
function manageFavorites(){
 const root=show('Manage favorites');actions(root,[button('+ Add favorite',()=>favoriteEditor(),'primary'),button('Settings',()=>openSettings(),'secondary','gear')]);
 if(!favorites.length)root.append(text('p','No favorites yet. Add one above.','sheetNote'));
 favorites.forEach((f,i)=>root.append(row(f.title,()=>favoriteEditor(i),()=>{favorites.splice(i,1);render();manageFavorites()},'Remove favorite '+f.title)));
 root.append(button('Restore default favorites',()=>{if(confirm('Replace your favorites with the six default websites?')){favorites=defaultFavorites();render();manageFavorites()}},'secondary'));
}
function showScreen(name){
 dismiss();const panel=$(name+'Panel');panel.showModal();panel.scrollTop=0;return $(name+'Content');
}
function collectionEmpty(root,iconName,title,note){
 const e=text('div','','panelEmpty');icon(e,iconName);e.append(text('strong',title),text('p',note));root.append(e);
}
function collectionRow(u,onRemove){
 const row=text('div','','collectionRow'),open=button('',()=>go(u),'collectionOpen');
 const mark=text('span','','collectionMark'),logo=brandMarkup(new URL(u).hostname);
 if(logo)mark.innerHTML=logo;else mark.append(text('span',displayName(u).slice(0,1).toUpperCase(),'genericMark'));
 const labels=text('span','','collectionText');labels.append(text('strong',displayName(u)),text('small',u));open.append(mark,labels);
 const remove=button('',onRemove,'collectionRemove','close');remove.setAttribute('aria-label','Remove '+displayName(u));row.append(open,remove);return row;
}
function renderCollection(name){
 const isBookmarks=name==='bookmarks',root=$(name+'Content'),search=$(name+'Search');
 root.replaceChildren();search.disabled=cur().private;if(isBookmarks)$('bookmarkSort').disabled=cur().private;
 if(cur().private){collectionEmpty(root,'lock','Temporary browsing','Saved websites are hidden while this temporary tab is active.');return}
 const items=isBookmarks?bookmarks:recent,query=search.value.trim().toLowerCase();
 let shown=items.filter(u=>u.toLowerCase().includes(query));
 if(isBookmarks&&$('bookmarkSort').value==='alphabetical')shown=shown.slice().sort((a,b)=>displayName(a).localeCompare(displayName(b))||a.localeCompare(b));
 if(isBookmarks&&$('bookmarkSort').value==='newest')shown=shown.slice().reverse();
 if(!shown.length)collectionEmpty(root,isBookmarks?'book':'clock',query?'No matches':isBookmarks?'No bookmarks yet':'No history yet',query?'Try another search.':isBookmarks?'Save a page using Add bookmark in Page tools.':'Visited websites will appear here when saving history is enabled.');
 else{
  const card=text('div','','collectionCard');for(const u of shown)card.append(collectionRow(u,()=>{
   if(isBookmarks)bookmarks=bookmarks.filter(v=>v!==u);else recent=recent.filter(v=>v!==u);
   render();renderCollection(name);
  }));root.append(card);
 }
 if(items.length){
  const clear=button(isBookmarks?'Clear all bookmarks':'Clear browsing history',()=>{
   const message=isBookmarks?'Remove all saved bookmarks? Favorites and history will stay.':'Clear HUSH’s recently visited websites? Bookmarks, open tabs and website login cookies will stay.';
   if(confirm(message)){if(isBookmarks)bookmarks=[];else recent=[];render();search.value='';renderCollection(name)}
  },'secondary danger panelAction');root.append(clear);
 }
 if(!isBookmarks)root.append(text('p','History lists recently visited addresses. Temporary tabs are never included. Open tabs may retain their addresses separately.','sheetNote'));
}
function openBookmarks(){showScreen('bookmarks');$('bookmarksSearch').value='';renderCollection('bookmarks')}
function openHistory(){showScreen('history');$('historySearch').value='';renderCollection('history')}
function settingGroup(root,title,children){
 const group=text('section','','settingsGroup');group.append(text('h2',title));const card=text('div','','settingsCard');card.append(...children);group.append(card);root.append(group);
}
function openSettings(){
 const root=showScreen('settings');root.replaceChildren();
 const themeLabel=text('label','Theme','field'),themeSelect=document.createElement('select');
 for(const t of ['light','dark','system']){const opt=text('option',t[0].toUpperCase()+t.slice(1));opt.value=t;themeSelect.append(opt)}
 themeSelect.value=theme;themeSelect.onchange=()=>{theme=themeSelect.value;render()};themeLabel.append(themeSelect);
 const engineLabel=text('label','Search engine','field'),select=document.createElement('select');
 for(const [key,label] of [['duckduckgo','DuckDuckGo'],['google','Google'],['bing','Bing']]){const opt=text('option',label);opt.value=key;select.append(opt)}
 select.value=engine;select.onchange=()=>{engine=select.value;persist()};engineLabel.append(select);
 const disabled=guestMode||cur().private;
 const preview=text('p','Aa · The quick brown fox jumps over the lazy dog.','typePreview');
 const updatePreview=()=>{preview.textContent='Aa · '+appearance.uiSize+'% · The quick brown fox jumps over the lazy dog.'};
 const selectAppearance=(id,label,options,field,numeric=false)=>{
  const lab=text('label',label,'field'),picker=document.createElement('select');picker.id=id;
  for(const [value,name] of options){const opt=text('option',name);opt.value=String(value);picker.append(opt)}
  picker.value=String(appearance[field]);picker.disabled=disabled;
  picker.onchange=()=>{saveAppearance({...appearance,[field]:numeric?Number(picker.value):picker.value});updatePreview()};lab.append(picker);return lab;
 };
 const resetStyle=button('Reset text and fonts',()=>{saveAppearance(defaultAppearance());openSettings()},'secondary');resetStyle.disabled=disabled;updatePreview();
 settingGroup(root,'Appearance',[themeLabel,selectAppearance('uiTextSize','HUSH text size',UI_SIZES.map(v=>[v,v+'%']),'uiSize',true),selectAppearance('uiFont','HUSH font',UI_FONTS,'uiFont'),preview,selectAppearance('webTextSize','Website text size',WEB_SIZES.map(v=>[v,v+'%']),'webSize',true),selectAppearance('webFont','Website font',WEB_FONTS,'webFont'),resetStyle,text('p','Website styling adjusts readable text without zooming images. Some sites use custom rendering; Page tools lets you adjust text or zoom while browsing.','sheetNote')]);
 settingGroup(root,'General',[engineLabel,button('Manage favorites',manageFavorites,'secondary','star')]);
 const backupAction=button('Export encrypted backup',backupCurrent,'secondary','share');backupAction.disabled=guestMode||cur().private;
 const restoreAction=button('Restore encrypted backup',()=>beginRestore('merge'),'secondary','lock');restoreAction.disabled=guestMode||tabs.some(t=>t.private); 
 const lock=button(guestMode?'Exit guest mode':'Lock encrypted session',lockSession,'secondary','lock');
 settingGroup(root,'Privacy & security',[
  text('p',guestMode?'Guest mode · Changes are not persisted.':'Encrypted HUSH session · AES-256-GCM. Passphrase required after reopening.','sheetNote'),
  lock,backupAction,restoreAction,
  text('p','Restore transfers HUSH saved addresses, not website login cookies, passwords, VPN or proxy settings. Close temporary tabs before merging.','sheetNote'),
  text('p','Known tracker destinations and common tracking parameters are filtered. The in-app browser blocks a limited list of third-party trackers. External app navigation remains blocked.','sheetNote'),
  text('p','Ordinary website cookies are not encrypted by the HUSH passphrase. Temporary and guest tabs use nonpersistent website storage.','sheetNote')
 ]);
 const network=window.webkit?.messageHandlers?.hushSettings;
 if(network)settingGroup(root,'Connections',[
  button('VPN settings',()=>network.postMessage('vpn'),'secondary','lock'),
  button('Proxy settings',()=>network.postMessage('proxy'),'secondary','globe'),
  text('p','Optional. A VPN requires compatible signing entitlements and provider settings. Proxy mode never falls back to a direct route.','sheetNote')
 ]);
 const toggle=text('label','Save recently visited websites','toggleRow'),check=document.createElement('input');
 check.type='checkbox';check.checked=saveHistory;check.onchange=()=>{saveHistory=check.checked;render()};toggle.append(check);
 settingGroup(root,'Browsing data',[
  text('p',guestMode?'Guest browsing: no persistent data saved.':cur().private?'Saved data summary hidden in temporary browsing.':(function(){const c=summary(snapshot());return c.tabs+' saved tabs · '+c.bookmarks+' bookmarks · '+c.favorites+' favorites · '+c.recent+' history entries';})(),'dataSummary'),
  toggle,text('p','This controls History, not open tabs. Manage or clear visited websites on the separate History screen.','sheetNote'),
  button('Clear open tabs and history',()=>{if(confirm('Clear all HUSH tabs, recently closed tabs and entered-address history? Favorites and bookmarks will remain.')){window.webkit?.messageHandlers?.hushSession?.postMessage({action:'clear'});tabs=[tab()];active=0;recent=[];closed=[];clearPreview();dismiss();render()}},'secondary danger')
 ]);
 settingGroup(root,'About',[text('p','HUSH Web Browser v0.9.7 · iPhone','sheetNote'),text('p','Your browser data is stored on this device.','sheetNote')]);
}
window.hushOpenPanel=function(name){if(!unlocked)return false;if(name==='bookmarks')openBookmarks();else if(name==='history')openHistory();else if(name==='settings')openSettings();else return false;return true};
document.querySelectorAll('[data-close-screen]').forEach(b=>b.onclick=dismiss);
$('bookmarksSearch').oninput=()=>renderCollection('bookmarks');$('bookmarkSort').onchange=()=>renderCollection('bookmarks');
$('historySearch').oninput=()=>renderCollection('history');
function suggestions(){
 const q=$('address').value.trim().toLowerCase();$('go').hidden=!q;
 const wrap=$('suggestions');wrap.replaceChildren();if(!q||cur().private){wrap.hidden=true;return}
 const matches=[...new Set([...favorites.map(f=>f.url),...bookmarks,...recent])].filter(u=>u.toLowerCase().includes(q)).slice(0,5);
 for(const u of matches)wrap.append(row(displayName(u),()=>go(u)));wrap.hidden=!matches.length;
}
$('form').onsubmit=e=>{e.preventDefault();go($('address').value)};
$('address').oninput=suggestions;$('address').onfocus=()=>{$('go').hidden=false};$('address').onkeydown=e=>{if(e.key==='Escape'){hideSuggestions();$('address').blur()}};
document.addEventListener('pointerdown',e=>{if(!e.target.closest('#form,#suggestions'))hideSuggestions()});
$('tabCount').onclick=tabOverview;$('tabOverview').onclick=tabOverview;$('newTab').onclick=()=>newTab();
$('back').onclick=()=>{move(cur(),-1);render();openNativePage()};$('forward').onclick=()=>{move(cur(),1);render();openNativePage()};$('home').onclick=()=>{visit(cur(),'');render()};
$('openBookmarks').onclick=openBookmarks;$('openHistory').onclick=openHistory;$('openSettings').onclick=openSettings;$('dismiss').onclick=dismiss;
$('addFavorite').onclick=()=>favoriteEditor();$('manageFavorites').onclick=manageFavorites;
$('saveFavorite').onclick=()=>favoriteEditor(null,url());
$('bookmark').onclick=()=>{const u=url();if(!u||cur().private)return;if(bookmarks.includes(u))bookmarks=bookmarks.filter(v=>v!==u);else if(bookmarks.length<MAX_BOOKMARKS)bookmarks.push(u);else{status('Bookmark limit reached.');return}render()};
$('loadPreview').onclick=openNativePage;
$('reload').onclick=openNativePage;
$('share').onclick=async()=>{const u=url()||location.href;try{if(navigator.share){await navigator.share({title:displayName(u),url:u});return}if(navigator.clipboard){await navigator.clipboard.writeText(u);status('Website link copied.');return}}catch(e){if(e?.name==='AbortError')return}const root=show('Share website'),label=text('label','Copy this website link','field'),input=document.createElement('input');input.readOnly=true;input.value=u;label.append(input);root.append(label);input.focus();input.select()};
matchMedia('(prefers-color-scheme:light)').addEventListener?.('change',applyTheme);
window.addEventListener('keydown',e=>{if((e.ctrlKey||e.metaKey)&&e.key==='l'){e.preventDefault();dismiss();$('address').focus();$('address').select()}});

