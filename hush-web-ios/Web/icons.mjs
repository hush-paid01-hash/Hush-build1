const paths={
 back:'<path d="m15 3-9 9 9 9"/>',forward:'<path d="m9 3 9 9-9 9"/>',plus:'<path d="M12 4v16M4 12h16"/>',search:'<circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 4.5 4.5"/>',
 share:'<path d="M12 14V2m-4 4 4-4 4 4M7 9H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-9a2 2 0 0 0-2-2h-2"/>',
 book:'<path d="M12 5c-3-3-8-3-10-1v16c3-2 7-2 10 1 3-3 7-3 10-1V4c-2-2-7-2-10 1v16"/>',
 tabs:'<rect x="7" y="7" width="14" height="14" rx="2"/><path d="M17 7V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h2"/>',
 clock:'<circle cx="12" cy="12" r="9"/><path d="M12 7v6h5"/>',gear:'<circle cx="12" cy="12" r="3"/><path d="m9 2-1 3-3 1-3 3 2 3-1 3 3 3 3-1 3 3 3-2 3 1 3-3-1-3 2-3-3-3-3 1-1-3z"/>',
 chevron:'<path d="m9 5 7 7-7 7"/>',globe:'<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c5 5 5 13 0 18-5-5-5-13 0-18"/>',
 home:'<path d="m3 11 9-8 9 8M5 10v10h14V10M9 20v-6h6v6"/>',reload:'<path d="M20 8a8 8 0 1 0 0 8M20 3v6h-6"/>',
 external:'<path d="M13 4h7v7M20 4l-9 9M18 13v7H4V6h7"/>',star:'<path d="m12 3 2.7 5.5 6.1.9-4.4 4.3 1 6.1-5.4-2.9-5.4 2.9 1-6.1-4.4-4.3 6.1-.9z"/>',
 lock:'<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 1 1 8 0v3"/>',close:'<path d="m6 6 12 12M18 6 6 18"/>',
};
export function svg(name){return '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false">'+(paths[name]||paths.globe)+'</svg>'}
export function icon(el,name){el.insertAdjacentHTML('afterbegin',svg(name))}
export function brandMarkup(host){
 const h=host.replace(/^www\./,'');
 const wrap=body=>'<svg viewBox="0 0 48 48" aria-hidden="true">'+body+'</svg>';
 if(h==='instagram.com')return wrap('<defs><linearGradient id="ig" x1="0" y1="1" x2="1" y2="0"><stop stop-color="#ffc500"/><stop offset=".49" stop-color="#e4006b"/><stop offset="1" stop-color="#8527dd"/></linearGradient></defs><rect x="5" y="5" width="38" height="38" rx="11" fill="none" stroke="url(#ig)" stroke-width="4"/><circle cx="24" cy="24" r="9" fill="none" stroke="#e4006b" stroke-width="4"/><circle cx="35" cy="13" r="2.8" fill="#a327cc"/>');
 if(h==='facebook.com')return wrap('<circle cx="24" cy="24" r="21" fill="#087bfa"/><path d="M26 44V27h6l1-7h-7v-4c0-3 1-4 4-4h3V6h-5c-7 0-10 4-10 10v4h-5v7h5v17" fill="white"/>');
 if(h==='youtube.com')return wrap('<rect x="3" y="10" width="42" height="28" rx="8" fill="#ff0033"/><path d="m20 17 12 7-12 7z" fill="#fff"/>');
 if(h==='x.com')return wrap('<path d="M8 6h9l23 36h-9zM35 7 10 41" stroke="currentColor" stroke-width="3" fill="currentColor"/>');
 if(h==='web.whatsapp.com')return wrap('<circle cx="24" cy="24" r="20" fill="#25d366"/><path d="M12 38l2-8a13 13 0 1 1 6 5.6L12 38z" fill="none" stroke="white" stroke-width="2.7"/><path d="M19 17l-3 3c0 6 8 12 13 12l3-3-5-4-2 2c-3-1-5-3-6-6l2-2z" fill="#fff"/>');
 if(h==='tiktok.com')return wrap('<path d="M25 8v23a7 7 0 1 1-8-7v-6a13 13 0 1 0 14 13V18c3 3 6 4 10 4v-7c-6 0-10-3-10-7z" fill="#ff2b65" transform="translate(2 1)"/><path d="M25 8v23a7 7 0 1 1-8-7v-6a13 13 0 1 0 14 13V18c3 3 6 4 10 4v-7c-6 0-10-3-10-7z" fill="#25e7dc" transform="translate(-2 -1)"/><path d="M25 8v23a7 7 0 1 1-8-7v-6a13 13 0 1 0 14 13V18c3 3 6 4 10 4v-7c-6 0-10-3-10-7z" fill="currentColor"/>');
 if(h==='web.snapchat.com')return wrap('<rect x="3" y="3" width="42" height="42" rx="11" fill="#ffef00"/><path d="M24 10c-8 0-10 8-10 14 0 3-3 5-6 7 0 2 5 4 7 4l1 3c5-1 7 2 8 2s3-3 8-2l1-3c2 0 7-2 7-4-3-2-6-4-6-7 0-6-2-14-10-14z" fill="white" stroke="#202020" stroke-width="1.5"/>');
 if(h==='threads.com'||h==='threads.net')return wrap('<path d="M36 16c-2-8-10-11-17-8C7 11 6 30 16 38c7 5 19 2 21-8 3-13-20-13-20-4 0 6 9 6 12 0 4-11-5-16-11-10" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round"/>');
 if(h==='reddit.com')return wrap('<circle cx="24" cy="24" r="21" fill="#ff4500"/><ellipse cx="24" cy="27" rx="15" ry="10" fill="white"/><circle cx="10" cy="24" r="4" fill="white"/><circle cx="38" cy="24" r="4" fill="white"/><path d="m24 18 3-9 10 2" fill="none" stroke="white" stroke-width="2"/><circle cx="37" cy="11" r="3" fill="white"/><circle cx="18" cy="26" r="2.3" fill="#ff4500"/><circle cx="30" cy="26" r="2.3" fill="#ff4500"/><path d="M18 31q6 5 12 0" fill="none" stroke="#ff4500" stroke-width="1.7"/>');
 if(h==='pinterest.com')return wrap('<circle cx="24" cy="24" r="21" fill="#e60023"/><path d="M18 38 22 17c1-5 8-5 8 1 0 5-3 10-7 8 3 6 12 3 14-3 3-11-7-17-15-15-10 2-13 12-8 17" fill="none" stroke="white" stroke-width="4" stroke-linecap="round"/>');
 if(h==='web.telegram.org')return wrap('<circle cx="24" cy="24" r="21" fill="#299bd8"/><path d="m8 23 31-12-6 26-10-8-5 5 1-9 14-10-18 9z" fill="white"/>');
 if(h==='discord.com')return wrap('<rect x="3" y="3" width="42" height="42" rx="11" fill="#5865f2"/><path d="m12 16 7-3 2 3h6l2-3 7 3c4 7 5 12 4 16l-9 4-2-4h-10l-2 4-9-4c-1-4 0-9 4-16z" fill="white"/><ellipse cx="18" cy="25" rx="3" ry="4" fill="#5865f2"/><ellipse cx="30" cy="25" rx="3" ry="4" fill="#5865f2"/>');
 if(h==='linkedin.com')return wrap('<rect x="4" y="4" width="40" height="40" rx="6" fill="#0a66c2"/><text x="10" y="35" font-size="29" font-weight="bold" font-family="Arial,sans-serif" fill="white">in</text>');
 if(h==='twitch.tv')return wrap('<path d="M7 5h36v25L31 42H21v-7H10V13z" fill="#9146ff"/><path d="M13 10h25v18l-8 8h-6v-7H13z" fill="white"/><path d="M22 15v10m8-10v10" stroke="#9146ff" stroke-width="3"/>');
 if(h==='bsky.app')return wrap('<path d="M24 23C18 9 4 4 4 13c0 9 8 14 15 14C8 27 10 37 17 39c5 1 7-5 7-8 0 3 2 9 7 8 7-2 9-12-2-12 7 0 15-5 15-14 0-9-14-4-20 10z" fill="#1185fe"/>');
 if(h==='tumblr.com')return wrap('<rect x="4" y="4" width="40" height="40" rx="8" fill="#35465c"/><text x="24" y="37" font-size="39" font-weight="bold" text-anchor="middle" font-family="Georgia,serif" fill="white">t</text>');
 if(h==='wikipedia.org')return wrap('<text x="24" y="34" font-family="Georgia,serif" font-size="38" font-weight="bold" text-anchor="middle" fill="currentColor">W</text>');
 if(h==='google.com')return wrap('<path d="M41 24a17 17 0 1 1-5-12" fill="none" stroke="#4285F4" stroke-width="7"/><path d="M11 12a17 17 0 0 1 25 0" fill="none" stroke="#EA4335" stroke-width="7"/><path d="M8 16a17 17 0 0 0 0 16" fill="none" stroke="#FBBC05" stroke-width="7"/><path d="M10 34a17 17 0 0 0 25 4" fill="none" stroke="#34A853" stroke-width="7"/><path d="M24 24h18" fill="none" stroke="#4285F4" stroke-width="7"/>');
 return '';
}
