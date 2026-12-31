import test from 'node:test';import assert from 'node:assert/strict';
import {socialPlatforms,address,directOnly,restore} from './navigation.mjs';
import {brandMarkup} from './icons.mjs';
test('social directory has 16 distinct valid HTTPS destinations and local icons',()=>{
 assert.equal(socialPlatforms.length,16);assert.equal(new Set(socialPlatforms.map(v=>v.url)).size,16);
 for(const platform of socialPlatforms){assert.equal(address(platform.url),platform.url);assert(directOnly(platform.url));assert(brandMarkup(new URL(platform.url).hostname).includes('<svg'))}
});
test('existing custom favorites remain unchanged when adding social directory',()=>{
 const custom={title:'My site',url:'https://example.com/'};
 assert.deepEqual(restore(JSON.stringify({tabs:[{history:[''],index:0}],active:0,favorites:[custom]})).favorites,[custom]);
});
