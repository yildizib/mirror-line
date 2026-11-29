// Isolated real PostgreSQL + packaged server smoke. Never uses production data.
// Run after: docker build --tag mirrorline-server:key-127-qa apps/server
import {execFileSync} from 'node:child_process';
import {createHash, generateKeyPairSync, randomBytes, randomUUID, sign} from 'node:crypto';
import assert from 'node:assert/strict';

const image = process.env.KEY_QA_IMAGE || 'mirrorline-server:key-127-qa';
const prefix = `mirrorline-key127-${process.pid}`;
const network = `${prefix}-net`, db = `${prefix}-db`, server = `${prefix}-api`;
const docker = (...args) => execFileSync('docker', args, {encoding: 'utf8'});
const sql = statement => execFileSync('docker',
  ['exec', '-i', db, 'psql', '-U', 'mirrorline', '-d', 'mirrorline', '-At', '-v', 'ON_ERROR_STOP=1'],
  {input: statement, encoding: 'utf8'}).trim();
const wait = async (probe, description) => {
  for (let i = 0; i < 120; i++) {
    try { if (await probe()) return; } catch {}
    await new Promise(resolve => setTimeout(resolve, 1000));
  }
  throw new Error(`Startup timeout: ${description}`);
};
const hash = value => createHash('sha256').update(value).digest('hex');
const pair = () => generateKeyPairSync('ed25519');
const raw = publicKey => publicKey.export({format: 'der', type: 'spki'}).subarray(-32);
const encode = bytes => bytes.toString('base64url');
const bytes = fields => Buffer.concat([Buffer.from('mirrorline.key-rotation.v1\0'),
  Buffer.from(JSON.stringify(Object.fromEntries(Object.entries(fields).sort(([a], [b]) =>
    a < b ? -1 : a > b ? 1 : 0))))]);
const signature = (key, fields) => encode(sign(null, bytes(fields), key.privateKey));
const resources = [];
try {
  assert.equal(docker('image', 'inspect', image, '--format', '{{.Config.User}}').trim(), 'mirrorline');
  docker('run', '--rm', '--entrypoint', '/bin/sh', image, '-c',
    'test "$(id -u)" -ne 0 && test -r /app/app.jar');
  docker('network', 'create', network); resources.push(['network', 'rm', network]);
  const password = randomBytes(32).toString('hex');
  docker('run', '-d', '--name', db, '--network', network,
    '-e', 'POSTGRES_USER=mirrorline', '-e', 'POSTGRES_DB=mirrorline',
    '-e', `POSTGRES_PASSWORD=${password}`, 'postgres:18-alpine');
  resources.push(['rm', '-f', db]);
  await wait(() => docker('exec', db, 'pg_isready', '-U', 'mirrorline').includes('accepting'), 'PostgreSQL');
  docker('run', '-d', '--name', server, '--network', network,
    '-p', '127.0.0.1::8080',
    '-e', `SPRING_DATASOURCE_URL=jdbc:postgresql://${db}:5432/mirrorline`,
    '-e', 'SPRING_DATASOURCE_USERNAME=mirrorline',
    '-e', `SPRING_DATASOURCE_PASSWORD=${password}`,
    '-e', 'MIRRORLINE_PAIRING_CODE_HMAC_KEY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    image);
  resources.push(['rm', '-f', server]);
  const address = docker('port', server, '8080/tcp').trim();
  const base = `http://${address}`;
  await wait(async () => (await fetch(`${base}/actuator/health`)).ok, 'server health');
  const health = await (await fetch(`${base}/actuator/health`)).json();
  assert.equal(health.status, 'UP');
  assert.equal(sql("SELECT count(*) FROM flyway_schema_history WHERE version='5' AND success"), '1');
  const migrationCount = sql('SELECT count(*) FROM flyway_schema_history WHERE success');
  console.log('PASS packaged non-root runtime; PostgreSQL; Flyway V5; HTTP health UP');

  const userId = randomUUID(), mainId = randomUUID(), peerId = randomUUID();
  const main = pair(), peer = pair(), next = pair(), emergency = pair();
  const agreement = () => encode(raw(generateKeyPairSync('x25519').publicKey));
  const token = randomBytes(32).toString('base64url'), peerToken = randomBytes(32).toString('base64url');
  sql(`INSERT INTO users(user_id) VALUES ('${userId}');`);
  for (const [id, role, key, bearer] of [[mainId, 'MAIN', main, token], [peerId, 'SOURCE', peer, peerToken]]) {
    sql(`INSERT INTO devices(device_id,user_id,role,status,platform,app_version,display_name)
      VALUES ('${id}','${userId}','${role}','ACTIVE','android','smoke','Smoke device');
      INSERT INTO device_key_versions(user_id,device_id,key_version,status,signing_public_key,
        encryption_public_key,certificate_binding_material,key_fingerprint,activated_at)
      VALUES ('${userId}','${id}',1,'ACTIVE',decode('${raw(key.publicKey).toString('hex')}','hex'),
        decode('${raw(generateKeyPairSync('x25519').publicKey).toString('hex')}','hex'),
        decode('${'00'.repeat(32)}','hex'),'smoke',CURRENT_TIMESTAMP);
      UPDATE devices SET active_key_version=1 WHERE device_id='${id}';
      INSERT INTO sessions(user_id,device_id,session_fingerprint,access_token_hash,access_expires_at,
        refresh_token_hash,refresh_expires_at,expires_at)
      VALUES ('${userId}','${id}','${randomUUID()}',decode('${hash(bearer)}','hex'),
        CURRENT_TIMESTAMP + INTERVAL '1 hour',decode('${hash(randomBytes(32))}','hex'),
        CURRENT_TIMESTAMP + INTERVAL '1 day',CURRENT_TIMESTAMP + INTERVAL '1 day');`);
  }
  const pairingId = sql(`INSERT INTO pairing_sessions(initiator_user_id,initiator_device_id,initiator_public_key,expires_at)
    VALUES ('${userId}','${mainId}',decode('${raw(main.publicKey).toString('hex')}','hex'),
    CURRENT_TIMESTAMP + INTERVAL '5 minutes') RETURNING pairing_session_id;`).split('\n')[0];
  sql(`INSERT INTO pairings(pairing_session_id,main_user_id,main_device_id,source_user_id,source_device_id,source_public_key)
    VALUES ('${pairingId}','${userId}','${mainId}','${userId}','${peerId}',
      decode('${raw(peer.publicKey).toString('hex')}','hex'));`);
  const call = async (path, method, body, expected, bearer = token) => {
    const response = await fetch(`${base}${path}`, {method,
      headers: {'content-type': 'application/json', ...(bearer ? {authorization: `Bearer ${bearer}`} : {})},
      body: body ? JSON.stringify(body) : undefined});
    const value = await response.json();
    assert.equal(response.status, expected, `${method} ${path}: ${value.code || 'unexpected status'}`);
    return value;
  };
  const p = {protocolVersion: 1, rotationId: randomUUID(), userId, deviceId: mainId,
    previousKeyVersion: 1, nextKeyVersion: 2, signingPublicKey: encode(raw(next.publicKey)),
    encryptionPublicKey: agreement(), reason: 'MANUAL'};
  const request = {proposal: p, oldSignature: signature(main, p), newSignature: signature(next, p)};
  assert.equal((await call('/v1/keys', 'GET', null, 401, null)).code, 'AUTH_SESSION_EXPIRED');
  assert.equal((await call('/v1/key-rotations', 'POST', {...request, privateKey: 'forbidden'}, 400)).code, 'VALIDATION_FAILED');
  assert.equal((await call('/v1/key-rotations', 'POST',
    {...request, newSignature: request.oldSignature}, 409)).code, 'KEY_CONTINUITY_INVALID');
  assert.equal((await call('/v1/key-rotations', 'POST', request, 200)).rotation.state, 'PENDING');
  const ack = (proposal, trustConfirmed) => {
    const fields = {operation: 'acknowledge', protocolVersion: 1, rotationId: proposal.rotationId,
      proposalDigest: createHash('sha256').update(bytes(proposal)).digest('base64url'),
      userId, deviceId: mainId, peerDeviceId: peerId, peerKeyVersion: 1,
      nextKeyVersion: proposal.nextKeyVersion, trustConfirmed};
    return {peerKeyVersion: 1, nextKeyVersion: proposal.nextKeyVersion, trustConfirmed,
      signature: signature(peer, fields)};
  };
  const path = `/v1/key-rotations/${p.rotationId}/acknowledgements`;
  const validAck = ack(p, false);
  assert.equal((await call(path, 'POST', {...validAck, nextKeyVersion: 1}, 409, peerToken)).code, 'KEY_VERSION_INVALID');
  assert.equal((await call(path, 'POST', validAck, 200, peerToken)).rotation.state, 'ACTIVE');
  assert.equal((await call('/v1/key-rotations', 'POST', request, 200)).rotation.state, 'ACTIVE');
  assert.deepEqual((await call('/v1/keys', 'GET', null, 200)).keys.map(k => k.status), ['RETIRING', 'ACTIVE']);
  console.log('PASS HTTP auth/private-field/dual-proof/stale-ACK rejections; signed ACK activation; exact retry; overlap state');

  const ep = {...p, rotationId: randomUUID(), previousKeyVersion: 2, nextKeyVersion: 3,
    signingPublicKey: encode(raw(emergency.publicKey)), encryptionPublicKey: agreement(), reason: 'EMERGENCY'};
  await call('/v1/key-rotations', 'POST', {proposal: ep,
    oldSignature: signature(next, ep), newSignature: signature(emergency, ep)}, 200);
  assert.deepEqual((await call('/v1/keys', 'GET', null, 200)).keys.map(k => k.status),
    ['REVOKED', 'REVOKED', 'PENDING']);
  const epPath = `/v1/key-rotations/${ep.rotationId}/acknowledgements`;
  assert.equal((await call(epPath, 'POST', ack(ep, false), 409, peerToken)).code, 'KEY_RECOVERY_REQUIRED');
  assert.equal((await call(epPath, 'POST', ack(ep, true), 200, peerToken)).rotation.state, 'ACTIVE');
  assert.equal((await call('/v1/keys', 'GET', null, 200)).recoveryRequired, false);
  const events = sql(`SELECT event_type || ':' || result::text FROM security_audit_events
    WHERE user_id='${userId}' AND event_type LIKE 'KEY_%' ORDER BY audit_event_id`);
  assert.match(events, /KEY_ROTATION_EMERGENCY:SUCCESS/);
  assert.match(events, /KEY_ROTATION_RECOVERY_REQUIRED:SUCCESS/);
  assert.match(events, /KEY_ROTATION_RECOVERY_CONFIRMED:SUCCESS/);
  assert.match(events, /KEY_ROTATION_REJECTED:DENIED/);
  console.log('PASS emergency old-key invalidation; explicit signed recovery; redacted lifecycle audit');
  const logs = docker('logs', server);
  assert.match(logs, /Started MirrorLineServerApplication/);
  assert.ok(logs.includes(`Successfully applied ${migrationCount} migrations`));
  assert.doesNotMatch(logs, /ERROR/);
  console.log('PASS runtime logs inspected: successful startup/migrations; no ERROR entries');
} finally {
  for (const args of resources.reverse()) {
    try { docker(...args); } catch { console.error(`Cleanup failed for ${args.at(-1)}`); }
  }
  console.log('Cleaned only this smoke run’s named containers/network.');
}
