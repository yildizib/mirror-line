# V1 pairing contract

[Plan](plan.md) · [Trust boundaries](../../architecture/adr/0002-trust-and-delivery.md)

## First Android slice

The signed-in Primary starts from the Phase 2 home. A separate Android
installation selects Source, creates its device keys locally, and shows a
three-minute pairing QR. Primary scans it and claims the challenge using its
verified account session. Source can read and confirm only its own pending
challenge. Use a separate high-entropy, short-lived Source credential for
that access; it never appears in the QR and cannot access account APIs.

1. Encode the protocol version, opaque challenge identifier, expiry and
   Source public key identity in the QR. The Primary compares the scanned
   key identity with the offer from the server before presenting review.
2. After claim, both devices construct the same transcript: version,
   challenge ID and expiry, public account and device IDs, roles and both
   public key identities. Each derives a comparison code from that
   transcript. Show it on both devices; the user confirms that it matches
   on both. This binds the Primary trust key on the Source even though the
   Source supplied the QR. Do not pin a key received only from the server.
3. Source proves possession by signing the transcript after confirmation.
   Primary verifies that proof, then signs its approval and the resulting
   versioned device authorization. The initial grant is empty. Source
   verifies the Primary signature against the independently confirmed key
   before pinning it and entering the linked state.
4. Persist the resulting device record and consume the challenge in one
   database transaction. Verify the active Primary session again inside
   that transaction. An expired, already-used or mismatched challenge,
   invalid signature, wrong account or concurrently revoked session cannot
   create a record. A duplicate acknowledgement may show the original
   result without creating or granting anything again.

## One Main per Source

The server refuses an approval while the same Source key has a live link,
whichever Main holds it. A suspended link is live. A removed or expired link,
or one retired by a new account authority generation, is not. Approval takes
a transaction lock on the Source key before it checks, so two Mains cannot
both succeed. The refused Main gets the same response as for any other invalid
approval. The unauthenticated offer does not report whether a key is linked.
The Source removes its own link before it pairs with another Main.

## Encoding, authority and freshness

- Use Ed25519 through platform/library adapters. The signed format uses a
  fixed field order and unambiguous length-prefixed UTF-8/binary fields, with
  separate purpose labels for comparison, Source confirmation, Primary
  approval and durable authorization. Define the exact encoding with
  fixtures alongside the first implementation. JSON transports the original
  signed bytes and signatures; verify the original bytes before decoding.
- Keep private keys device-local. Retain the confirmed Primary key,
  authority generation and highest accepted signed revision on Source.
  Reject a lower revision, a conflicting record at the same revision, a
  changed trust key outside the transfer flow, or authority outside its
  signed validity. Operations that need current authorization fail closed
  when current validity cannot be established.
- Server-side revocation is immediate once committed; an offline client
  learns about it on reconnect. A still-valid old signature cannot by
  itself prove that a newer directory was not withheld. Retain expiry and
  authenticated refresh checks, and do not claim immediate offline
  revocation. Phase 4 will use this boundary for event delivery and sync.

## Verification sequence

Start with one valid encoding fixture shared by the server and Android
contracts. Change each key identity, account, expiry or purpose label and
verify that the original signature or comparison no longer matches. Next,
prove on two emulators that a genuine pair produces one linked device with
no grants, while mismatched comparison, replay or competing claim cannot
produce another record. Manual fallback in T3 changes how the same challenge
is found, not what must be verified.

## Manual fallback

Source shows the `XXXX-XXXX` code with the QR. Primary accepts that
format or its unhyphenated equivalent, case-insensitively. Codes use
eight random characters excluding `0`, `O`, `1` and `I`. The server stores
a lookup digest and resolves the code only for a verified Primary session.

Each account can submit at most five well-formed manual codes in a
three-minute window, regardless of installation or address. The HTTP
endpoint also limits requests by address. Manual and QR claims share the
same row lock, expiry and consumption. The manual code locates the challenge;
the independently compared transcript code and signatures establish trust.

## Link lifecycle and Primary transfer

Lifecycle commands bind the Source, enrollment revision, next lifecycle
revision, actor and target status. Primary actions require its current session
and signing key; the Android confirmation flow also requires a device PIN.
A Source can sign only its own removal. Suspension is reversible and retains
consent; removal is terminal. Only a signed removal triggers scoped Source
cleanup. Unavailable or invalid authority blocks sharing.

A replacement Primary creates a three-minute signed request; copying the
request and comparing its key-derived code binds the intended installation.
The current Primary signs the transfer after device authentication. The
server verifies both signatures and replaces the installation and key,
revoking the old access and refresh credentials atomically. The replacement
still signs in with the account credentials. Each linked Source verifies the
sequence of transfers from its pinned enrollment key. A historical Primary
signature remains usable for an unchanged lifecycle state only when the
corresponding transfer proof includes that exact signature.

OTP password reset and account recovery rotate the authority generation.
The old generation immediately loses server access, and its local encrypted
material is preserved for the recovery flow. A fresh mutual enrollment under
the new generation is required before granting any authority.
