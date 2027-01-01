// Local WebKit content-world typography. No network, no reading/submitting page data.
// Text-only adjustments; icons, SVGs, code and editable fields retain the site's styles.
(() => {
 const sizes=[80,100,115,125,150,175,200];
 const fonts={original:'',system:'-apple-system, sans-serif',sans:'Helvetica Neue, Arial, sans-serif',serif:'Georgia, serif',rounded:'ui-rounded, -apple-system, sans-serif',mono:'Menlo, monospace'};
 let size=100,font='original',observer=null,timer=null,changed=[];
 const excludes='script,style,noscript,svg,math,canvas,pre,code,kbd,samp,textarea,input,select,[contenteditable]:not([contenteditable="false"]),[aria-hidden="true"],[role="img"]';
 function restore(){
  for(const [el,props] of changed)for(const p of props){
   if(el.style.getPropertyValue(p.name)===p.set&&el.style.getPropertyPriority(p.name)==='important'){
    if(p.old)el.style.setProperty(p.name,p.old,p.priority);else el.style.removeProperty(p.name);
   }
  }changed=[];
 }
 function apply(){
  timer=null;restore();if(size===100&&font==='original'||!document.body)return;
  const walk=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT);
  const parents=new Set(),candidates=[];let node,scanned=0;
  while((node=walk.nextNode())&&scanned++<8000&&candidates.length<2000){
   if(!node.nodeValue?.trim())continue;const el=node.parentElement;
   if(!el||parents.has(el)||el.closest(excludes))continue;parents.add(el);
   const css=getComputedStyle(el);
   if(css.display==='none'||css.visibility==='hidden'||/icon|awesome|material symbols/i.test(css.fontFamily))continue;
   const fs=parseFloat(css.fontSize);if(!Number.isFinite(fs)||fs<1)continue;
   candidates.push([el,fs]);
  }
  // Read all original computed sizes before changing any parent, so nested text
  // scales once, not repeatedly through CSS inheritance.
  for(const [el,fs] of candidates){
   const props=[];const set=(name,value)=>{
    const old=el.style.getPropertyValue(name),priority=el.style.getPropertyPriority(name);
    el.style.setProperty(name,value,'important');props.push({name,old,priority,set:el.style.getPropertyValue(name)});
   };
   if(size!==100)set('font-size',Math.max(6,Math.min(200,fs*size/100))+'px');
   if(font!=='original')set('font-family',fonts[font]);
   if(props.length)changed.push([el,props]);
  }
 }
 function schedule(){if(timer!==null)return;timer=setTimeout(apply,450)}
 globalThis.hushApplyTypography=(nextSize,nextFont)=>{
  size=sizes.includes(nextSize)?nextSize:100;font=Object.hasOwn(fonts,nextFont)?nextFont:'original';
  observer?.disconnect();observer=null;if(timer!==null)clearTimeout(timer);timer=null;
  apply();if(document.body&&(size!==100||font!=='original')){observer=new MutationObserver(schedule);observer.observe(document.body,{childList:true,subtree:true,characterData:true})}
  return {size,font,changed:changed.length};
 };
})();
