import test from 'node:test';
import assert from 'node:assert/strict';
import { RequestError } from '../.test-build/api.js';
import { discoverPlayerAuth, playerJoinCredentials } from '../.test-build/serverAuth.js';

test('connection info selects passwordless mode only when the server says so', async () => {
  assert.equal(await discoverPlayerAuth('https://server', async () => ({ playerAuth: 'passwordless' })), 'passwordless');
  assert.equal(await discoverPlayerAuth('https://server', async () => ({ playerAuth: 'password_required' })), 'password_required');
});

test('old alpha servers fall back to the existing access-code flow', async () => {
  assert.equal(await discoverPlayerAuth('https://server', async () => {
    throw new RequestError('not_found', 404);
  }), 'legacy_password');
});

test('failed or unknown discovery never assumes passwordless mode', async () => {
  await assert.rejects(
    discoverPlayerAuth('https://server', async () => { throw new RequestError('timeout'); }),
    error => error.code === 'timeout',
  );
  await assert.rejects(
    discoverPlayerAuth('https://server', async () => ({ playerAuth: 'unknown' })),
    error => error.code === 'connection_info_invalid',
  );
});

test('player credentials follow discovered server policy', () => {
  assert.deepEqual(playerJoinCredentials('passwordless', ''), {});
  assert.deepEqual(playerJoinCredentials('password_required', 'secret'), { password: 'secret' });
  assert.deepEqual(playerJoinCredentials('legacy_password', ' old-code '), { code: 'old-code' });
});

test('explicit shared and direct are distinguished; older servers keep legacy flows', async () => {
  const { discoverServerAccess } = await import('../.test-build/serverAuth.js');
  const get = info => discoverServerAccess('https://server', async () => info);
  assert.deepEqual(await get({roomMode:'direct',playerAuth:'passwordless'}), {roomMode:'direct',playerAuth:'passwordless'});
  assert.deepEqual(await get({roomMode:'shared',playerAuth:'passwordless'}), {roomMode:'shared',playerAuth:'passwordless'});
  assert.deepEqual(await get({playerAuth:'passwordless'}), {roomMode:'legacy',playerAuth:'passwordless'});
  assert.deepEqual(await get({playerAuth:'password_required'}), {roomMode:'legacy',playerAuth:'password_required'});
  for (const info of [{roomMode:'future',playerAuth:'passwordless'}, {roomMode:'direct',playerAuth:'password_required'}]) {
    await assert.rejects(get(info), error => error.code === 'connection_info_invalid');
  }
});
