import {test} from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {readFileSync} from 'node:fs';
const source=readFileSync(new URL('../HushPage.swift',import.meta.url),'utf8');
const script=source.match(/static let diagnosticScript = #"""([\s\S]*?)"""#/)[1];
function fixture(){
  const listeners={};
  const c=vm.createContext({URL, document:{baseURI:'https://example.com/',readyState:'complete'},window:{addEventListener:(name,handler)=>listeners[name]=handler}});
  vm.runInContext(script,c);
  return {listeners,health:()=>JSON.parse(JSON.stringify(c.hushPageHealth()))};
}
test('counts failed HTTPS resources without storing URLs or secrets',()=>{
  const {listeners,health}=fixture();
  listeners.error({target:{tagName:'SCRIPT',src:'https://user:pass@cdn.example.com/main.js?token=secret#private'}});
  listeners.error({target:{tagName:'SCRIPT',src:'https://cdn.example.com/main.js?secret=2'}});
  listeners.error({target:{tagName:'IMG',src:'data:image/png;base64,SECRET'}});
  const result=health();
  assert.equal(result.failed['script cdn.example.com'],2);
  assert.equal(result.errors,0);
  assert.equal(Object.keys(result.failed).length,1);
  assert.ok(!JSON.stringify(result).includes('secret'));
  assert.ok(!JSON.stringify(result).includes('pass'));
});
test('counts errors and bounds resource host tracking',()=>{
  const {listeners,health}=fixture();
  listeners.error({target:{}});
  listeners.unhandledrejection({reason:'secret'});
  for(let i=0;i<20;i++)listeners.error({target:{tagName:'LINK',href:'https://h'+i+'.example.com/test.css'}});
  assert.equal(health().errors,2); assert.equal(Object.keys(health().failed).length,12);
  assert.equal(health().overflow,8);
});
test('retry preserves privacy policy and uses origin revalidation',()=>{
  assert.match(source,/page\.reloadFromOrigin\(\)/);
  assert.match(source,/space\.proxyType != nil/);
  assert.match(source,/space\.host\.caseInsensitiveCompare\(s\.host\)/);
  assert.match(source,/space\.port == Int\(s\.port\)/);
  assert.match(source,/challenge\.previousFailureCount == 0/);
  assert.ok(!source.includes('UIApplication.shared.open'));
});
