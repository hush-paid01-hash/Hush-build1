import test from 'node:test';
import assert from 'node:assert/strict';
import {defaultAppearance,normalizeAppearance,decodeAppearance} from './appearance.mjs';
test('valid independent font and size preferences survive roundtrip',()=>{const a={uiSize:130,uiFont:'rounded',webSize:175,webFont:'serif'};assert.deepEqual(decodeAppearance(JSON.stringify(a)),a)});
test('invalid appearance input is reduced to defaults',()=>{assert.deepEqual(normalizeAppearance({uiSize:-1,uiFont:'url(unsafe)',webSize:10000,webFont:'invalid'}),defaultAppearance());assert.deepEqual(decodeAppearance('bad json'),defaultAppearance())});
