// Every check is independent and reports PASS/FAIL, so one missing feature does not hide the others.
const results = [];
function t(name, fn) { try { const r = fn(); if (r && typeof r.then === 'function') { return r.then(v => ok(name, v), e => bad(name, e)); } ok(name, r); } catch (e) { bad(name, e); } }
function ok(n, v) { results.push([n, true]); console.log('TEST ' + n + ': PASS ' + (v === undefined ? '' : String(v).slice(0, 80))); }
function bad(n, e) { results.push([n, false]); console.log('TEST ' + n + ': FAIL ' + (e && e.stack || e)); }
(async () => {
  await t('process', () => [process.version, process.arch, process.platform, 'v8=' + process.versions.v8].join(' '));
  await t('arith+json', () => JSON.stringify({ a: [1, 2, 3].map(x => x * 2), b: 0.1 + 0.2 }));
  await t('regexp+unicode', () => 'aXbXc'.split(/x/i).join('-') + ' ' + 'é'.normalize('NFD').length);
  await t('buffer', () => Buffer.from('hello').toString('base64'));
  await t('fs', () => { const fs = require('fs'); fs.writeFileSync('/tmp/_t', 'abc'); return fs.readFileSync('/tmp/_t', 'utf8') + fs.statSync('/tmp/_t').size; });
  await t('path+os', () => require('path').join('/a', '../b') + ' ' + require('os').platform());
  await t('timers', () => new Promise(r => setTimeout(() => r('fired'), 50)));
  await t('promises', async () => (await Promise.all([1, 2, 3].map(async x => x + 1))).join());
  await t('events+stream', () => { const { PassThrough } = require('stream'); return new Promise(r => { const p = new PassThrough(); p.on('data', d => r(String(d))); p.end('data!'); }); });
  await t('zlib', () => { const z = require('zlib'); return z.gunzipSync(z.gzipSync('zzz')).toString(); });
  await t('child_process.spawnSync (uv_spawn via posix_spawn)', () => { const r = require('child_process').spawnSync('/bin/echo', ['hi']); if (r.error) throw r.error; return String(r.stdout).trim(); });
  await t('worker_threads', () => new Promise((res, rej) => { const { Worker } = require('worker_threads'); const w = new Worker('require("worker_threads").parentPort.postMessage(7)', { eval: true }); w.on('message', res); w.on('error', rej); }));
  await t('net loopback', () => new Promise((res, rej) => { const net = require('net'); const s = net.createServer(c => c.end('pong')).listen(0, '127.0.0.1', () => { net.connect(s.address().port, '127.0.0.1').on('data', d => { s.close(); res(String(d)); }).on('error', rej); }); s.on('error', rej); }));
  const f = results.filter(r => !r[1]).length; console.log('SUMMARY ' + (results.length - f) + '/' + results.length + ' passed'); process.exit(f ? 1 : 0);
})();
