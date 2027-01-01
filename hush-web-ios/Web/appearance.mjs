export const APPEARANCE_KEY='hush-appearance-v1';
export const UI_SIZES=[85,100,115,130,150];
export const WEB_SIZES=[80,100,115,125,150,175,200];
export const UI_FONTS=[['system','System'],['sans','Sans Serif'],['serif','Serif'],['rounded','Rounded'],['mono','Monospace']];
export const WEB_FONTS=[['original','Website default'],...UI_FONTS];
export const defaultAppearance=()=>({uiSize:100,uiFont:'system',webSize:100,webFont:'original'});
export function normalizeAppearance(raw){
 const a=raw&&typeof raw==='object'?raw:{};
 return {uiSize:UI_SIZES.includes(a.uiSize)?a.uiSize:100,uiFont:UI_FONTS.some(([f])=>f===a.uiFont)?a.uiFont:'system',webSize:WEB_SIZES.includes(a.webSize)?a.webSize:100,webFont:WEB_FONTS.some(([f])=>f===a.webFont)?a.webFont:'original'};
}
export function decodeAppearance(raw){try{return normalizeAppearance(JSON.parse(raw))}catch{return defaultAppearance()}}
