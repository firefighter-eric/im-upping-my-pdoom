import test from 'node:test';
import assert from 'node:assert/strict';
import {once} from 'node:events';
import {mkdtemp, mkdir, rm, writeFile, symlink} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {createProjectServer} from '../scripts/server.mjs';

async function fixture(t) {
 const root = await mkdtemp(path.join(tmpdir(), 'retired-watch-'));
 t.after(() => rm(root, {recursive: true, force: true}));
 const put = async (name, data) => {
  const file = path.join(root, name);
  await mkdir(path.dirname(file), {recursive:true});
  await writeFile(file, data);
 };
 const register = async (version, to, project = 'test') => {
  const output = {path:'outputs/film.mp4', size_bytes:4};
  if (to) output.retention = {state:'removed-by-user', watch_redirect_version:to};
  await put('versions/'+version+'/manifest.json', JSON.stringify({
   project_id:project, version, variants:[{id:'main', output}]
  }));
 };
 await register('v001.9','v001.10');
 await register('v001.10');
 await put('versions/v001.9/watch.html', 'old');
 await put('versions/v001.10/watch.html', 'new');
 await put('versions/v001.9/compare.html', 'comparison');
 const server = createProjectServer(root);
 server.listen(0, '127.0.0.1');
 await once(server, 'listening');
 t.after(() => new Promise(resolve => server.close(resolve)));
 const base = 'http://127.0.0.1:'+server.address().port+'/versions/';
 const get = (url='v001.9/watch.html',method='GET') => fetch(base+url,{method,redirect:'manual'});
 return {root,put,register,get};
}

test('retired watch links preserve queries, comparison assets and historical media identities',async t=>{
 const {put,get} = await fixture(t);
 await put('versions/v001.10/outputs/film.mp4','clip');
 for (const method of ['GET','HEAD']) {
  const r = await get('v001.9/watch.html?view=review',method);
  assert.equal(r.status,307);
  assert.equal(r.headers.get('location'),'/versions/v001.10/watch.html?view=review');
  assert.equal(r.headers.get('cache-control'),'no-store');
 }
 assert.equal((await get('v001.9/outputs/film.mp4')).status,404);
 assert.equal(await (await get('v001.9/compare.html')).text(),'comparison');
 assert.equal(await (await get('v001.10/watch.html')).text(),'new');
 await put('versions/v001.9/outputs/film.mp4','past');
 assert.equal(await (await get()).text(),'old');
});

test('a redirect requires explicit opt-in, a later same-project version and a complete local file',async t=>{
 const {get,put,register} = await fixture(t);
 const original = async () => assert.equal(await (await get()).text(),'old');
 await original();
 await put('versions/v001.10/outputs/film.mp4','bad');
 await original();
 await put('versions/v001.10/outputs/film.mp4','clip');
 await register('v001.10',null,'another');
 await original();
 await register('v001.10');
 for (const target of [null,'v001.9','v001.8','https://example.org','../v001.10','v001.10#foo']) {
  await register('v001.9',target);
  await original();
 }
 await register('v001.8');
 await put('versions/v001.8/watch.html','earlier');
 await put('versions/v001.8/outputs/film.mp4','clip');
 await register('v001.9','v001.8');
 await original();
});

test('a redirected player cannot use video files outside its version', async t=>{
 const {root,get,put} = await fixture(t);
 await put('outside.mp4','clip');
 await mkdir(path.join(root,'versions/v001.10/outputs'));
 await symlink(path.join(root,'outside.mp4'),path.join(root,'versions/v001.10/outputs/film.mp4'));
 assert.equal(await (await get()).text(),'old');
});
