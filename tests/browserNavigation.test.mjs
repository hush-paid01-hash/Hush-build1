import test from 'node:test';
import assert from 'node:assert/strict';
import { allowsInHush, safeWebUrl, resolveBrowserInput, HUSH_ORIGIN_WHITELIST } from '../lib/browserNavigation.ts';
test('allow official website navigation and inert about pages',()=>{
 for(const url of ['https://www.instagram.com/','https://www.facebook.com/','https://web.snapchat.com/','https://web.whatsapp.com/','https://www.tiktok.com/','http://example.com/','about:blank','about:srcdoc'])assert.equal(allowsInHush(url),true,url);
});
test('intercept external app links rather than OS handoff',()=>{
 assert.deepEqual(HUSH_ORIGIN_WHITELIST,['*']);
 for(const url of ['instagram://user','fb://profile','whatsapp://send','tg://resolve','intent://x','itms-apps://x','mailto:a@example.com','tel:123','javascript:alert(1)','file:///etc/passwd','data:text/html,test','https://fake@example.com','https://example.com/\nfoo'])assert.equal(allowsInHush(url),false,url);
});
test('address bar accepts normal websites and searches, not native schemes',()=>{
 assert.equal(resolveBrowserInput('instagram.com'),'https://instagram.com/');
 assert.equal(resolveBrowserInput('hello world'),'https://www.google.com/search?q=hello%20world');
 assert.equal(resolveBrowserInput('instagram://user'),null);
 assert.equal(safeWebUrl('https://user:pass@example.com'),null);
});
