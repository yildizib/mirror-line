// Public deterministic interoperability vector. These fixed seeds are test-only.
import {createPrivateKey, createPublicKey, createHash, sign} from 'node:crypto';
import {writeFileSync} from 'node:fs';

const key = (value, x = false) => createPrivateKey({
  key: Buffer.concat([
    Buffer.from(x ? '302e020100300506032b656e04220420' :
      '302e020100300506032b657004220420', 'hex'),
    Buffer.alloc(32, value),
  ]),
  type: 'pkcs8', format: 'der',
});
const publicKey = k => createPublicKey(k).export({
  type: 'spki', format: 'der',
}).subarray(-32).toString('base64url');
const bytes = p => Buffer.concat([
  Buffer.from('mirrorline.key-rotation.v1\0'),
  Buffer.from(JSON.stringify(Object.fromEntries(
    Object.entries(p).sort(([a], [b]) => a.localeCompare(b, 'en')),
  ))),
]);
const old = key(1), next = key(2), peer = key(3);
const proposal = {
  rotationId: '11111111-1111-4111-8111-111111111111',
  userId: '22222222-2222-4222-8222-222222222222',
  deviceId: '33333333-3333-4333-8333-333333333333',
  previousKeyVersion: 1, nextKeyVersion: 2,
  signingPublicKey: publicKey(next),
  encryptionPublicKey: publicKey(key(4, true)),
  reason: 'MANUAL', protocolVersion: 1,
};
const proposalBytes = bytes(proposal);
const acknowledgement = {
  operation: 'acknowledge', protocolVersion: 1,
  rotationId: proposal.rotationId,
  proposalDigest: createHash('sha256').update(proposalBytes).digest('base64url'),
  userId: proposal.userId, deviceId: proposal.deviceId,
  peerDeviceId: '44444444-4444-4444-8444-444444444444',
  peerKeyVersion: 1, nextKeyVersion: 2, trustConfirmed: false,
};
writeFileSync(new URL('../protocol-fixtures/key-rotation-v1.json', import.meta.url),
  JSON.stringify({
    description: 'Test-only public continuity and acknowledgement vector; no production secrets.',
    oldSigningPublicKey: publicKey(old),
    peerSigningPublicKey: publicKey(peer),
    proposal,
    proposalBytesHex: proposalBytes.toString('hex'),
    oldSignature: sign(null, proposalBytes, old).toString('base64url'),
    newSignature: sign(null, proposalBytes, next).toString('base64url'),
    acknowledgement,
    acknowledgementBytesHex: bytes(acknowledgement).toString('hex'),
    acknowledgementSignature: sign(null, bytes(acknowledgement), peer).toString('base64url'),
  }, null, 2) + '\n');
