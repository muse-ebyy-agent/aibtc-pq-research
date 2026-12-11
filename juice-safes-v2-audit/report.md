# Juice safes v2 audit — paid sends, STX/USDCx fee caps, -now-with-fee (new code only)

Bounty: `mx5mggpy8d684633930c` (4,000 sats, deadline 16 Dec 2026 07:00 WIB)
Contracts: `SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.juice-savings-v2`, `.juice-trading-v2`, `.juice-safe-auth-helpers-v4` (v1 `.juice-savings` / `.juice-trading` for diffing)
Method: Hiro mainnet source fetch + v1→v2 diff, full read of all new code, live read-only hash/state verification, and a Clarinet mainnet-fork simnet PoC with real P-256 WebAuthn signatures against a freshly onboarded instance of the live v2 code. Zero spend: read-only chain access + local fork only, no mainnet transactions.

## Verdict

**One novel, verified finding** (Low–Medium): a withheld passkey `stx-transfer-with-fee` authorization converts from a vetoable pending op into an immediate single-key execution when the spent-period resets, bypassing the pending-op veto window and the second-key confirmation that applied at signing time. No prior entry demonstrates or claims this queue→direct conversion; the two closest entries (reverted-signature double payment, auth-id reuse) require a reverted submission plus a re-signed replacement and produce a double payment, a different precondition and a different violated property. Details, fork reproduction, and the dedupe distinction are below. Everything else in scope was checked and is either already claimed by prior entries (credited in the dedupe table, not re-claimed) or verified clean.

---

## Finding F1 (Low–Medium): withheld paid-transfer authorization bypasses the veto window / second-key confirmation via spent-period reset

### Where

- `juice-savings-v2` L967 `stx-transfer-with-fee`; threshold branch L1020 `(if (would-exceed-stx-threshold amount) …queue… …direct…)`. Identical code in `juice-trading-v2` (L980; new-code blocks verified byte-identical between the two safes).
- `would-exceed-stx-threshold` L715–722: `(> (+ (get stx spent) amount) (get stx-threshold config))` where `spent = (get-current-spent)`.
- `get-current-spent` L99–119: returns zeroed buckets once `burn-block-height > period-start + cooldown-period`.
- `juice-safe-auth-helpers-v4` L10 `build-stx-transfer-paid-hash`: binds `{auth-id, amount, recipient, memo, fee, fee-to}` under a wallet-bound SIP-018 domain. It binds **no** expiry height, **no** spent/threshold state, and **no** queue-vs-direct outcome.
- `consume-signature` L1654: replay protection is keyed only by message-hash and assertion-id; nothing expires or state-binds a paid authorization.
- Pending-op safety net that is bypassed: `create-pending-operation` L633 (execute-after = burn + cooldown), `veto-operation` L667.

The sBTC analogue exists by code symmetry: `sip010-transfer-with-fee` L1042, threshold branch L1119 `(if (and is-sbtc (would-exceed-sbtc-threshold amount)) …)`, hash at helpers-v4 L31.

### Mechanism

Whether a passkey-signed paid transfer queues as a pending op (cooldown + admin veto window + second-key execution) or executes immediately is decided **at submission time** from live `spent.stx`, not at signing time. A signature created while `spent + amount > threshold` (so submission then would queue) remains fully valid after the period resets (`spent` reads zero). Submitted then, the identical bytes execute directly: no pending op is created, `veto-operation` never has anything to veto, and no second key ever confirms. The signed `fee-to` relayer is the only party who needs to act — withholding is passive; no key compromise, no reverted first submission, and no re-signed replacement are required.

Preconditions: `amount <= stx-threshold` but `spent.stx + amount > stx-threshold` at signing time (the normal state after any earlier same-period spend); the signed fee-to (relayer/sponsor) withholds submission until `period-start + cooldown` passes (144–4032 burn blocks, ≈1–28 days). The amount, recipient, fee and fee-to executed are exactly the signed ones — the loss is the admin's veto / second-key confirmation control over that transfer, i.e. the 2FA rule the bounty lists as in scope ("Bypassing a cap, the cooldown or the 2FA rule"). There is also no on-chain cancellation for an outstanding paid authorization: the admin's only lever, `toggle-token-lock`, merely delays execution while locked (verified below); after unlock the same bytes execute.

### Reproduction (Clarinet mainnet-fork simnet, live v2 code, real WebAuthn signatures)

Setup (`poc/poc2.mjs`, output `poc/poc2-output.txt`): fork at Stacks height 9698002 / burn 979701, epoch 4.0; deployed the unmodified `juice-savings-v2` source as `SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7.juice-savings-v2-instance` (Clarity 6), onboarded with a fresh P-256 passkey (threshold u100000000 = 100 STX, cooldown u144; `register-wallet` hash check passed against mainnet `fakfun-wallet-core-v2`), funded with 1,000 STX. Off-chain hash computation was first verified byte-for-byte against live mainnet `build-stx-transfer-paid-hash` read-only calls (see Coverage). Principal shorthand: R = recipient, F = signed fee-to relayer, A = admin.

1. Passkey spends 50 STX direct (`stx-transfer-with-fee` amount u50000000, fee u0) → `(ok true)`, `spent.stx = 50 STX`, R = 50,000,000 µSTX.
2. Control — identical transfer parameters submitted **now**: passkey signs amount u90000000 (90 STX), fee u100000, fee-to F (auth-id 9) and F submits immediately → `(ok true)` but **queued**: `get-pending-operation u0` returns op-type `"stx-transfer"`, amount u90000000, passkey-created `true`, execute-after = burn+144; R unchanged (50,000,000), F +100,000 fee. A then vetoes op0 → `(ok true)`. The veto window demonstrably exists for this transfer at this state.
3. Attack — passkey signs the same economic transfer (auth-id 10, same amount/recipient/fee/fee-to; hash `982c37f7d866a4f9e3328803661ed60f6900a62b20ff161cec90f88e397f3a39`) while `spent.stx = 50` (50+90 > 100, would queue). F **withholds** it. Mine 146 burn blocks (period expires).
4. F submits the withheld bytes → `(ok true)`, **direct**: `get-pending-operation u1` = `none` (no op created), R = 140,000,000 µSTX (50M + 90M), F = 200,000. No veto opportunity, no second-key confirmation.
5. Controls: exact replay of the withheld bytes → `(err u4006)` (signature replay); fresh signature submitted by a non-fee-to sender → `(err u4002)` (fee-to binding holds); fee u1000001 → `(err u4015)` (per-tx cap holds).
6. No-cancellation check: a second withheld signature (auth-id 12, signed at `spent.stx = 90`) submitted while A has token-lock enabled → `(err u4019)`; after A disables the lock and the period resets, the same bytes execute direct → `(ok true)`, R = 230,000,000. Token-lock delays but cannot cancel.

Fork output excerpts (`poc/poc2-output.txt`):

```
control T0 90STX now (expect ok, queued) => {"type":"bool","value":true}
after T0: recip: 50000000 (expect 50000000) feeTo: 100000 (expect 100000)
admin veto op0 => {"type":"bool","value":true}
withheld T1 after reset (expect ok, DIRECT) => {"type":"bool","value":true}
pending op1 (expect none) => null
after T1: recip: 140000000 (expect 140000000) feeTo: 200000 (expect 200000)
replay T1 (expect err u4006) => {"type":"uint","value":"4006"}
fee-to mismatch sender=OTHER (expect err u4002) => {"type":"uint","value":"4002"}
T3 while locked (expect err u4019) => {"type":"uint","value":"4019"}
T3 after unlock+reset (expect ok DIRECT) => {"type":"bool","value":true}
```

### Impact and severity rationale

Bypasses the cooldown + veto + second-key execution path for a transfer that required it at signing time, using only passive relayer delay. Bounds: amount must be ≤ threshold (larger amounts queue at any spent state); executed amount/recipient/fee are exactly the signed ones, so this is a 2FA/veto bypass, not principal theft beyond the signed transfer. The admin cannot cancel the outstanding authorization on-chain. Rated Low–Medium: the relayer must be the signed fee-to and must wait out one period; a compromised passkey gains nothing extra (it could sign fresh after reset), so the harmed party is the admin veto holder facing an honest-but-withheld or transiently-obtained signature.

### Fix

Bind paid authorizations to time/state: add a `valid-until` burn height (and/or a per-safe monotonic auth-id nonce enforced in `consume-signature`) to `build-stx-transfer-paid-hash` / `build-sip010-transfer-paid-hash`, or bind the queue-vs-direct outcome (e.g. sign `spent` snapshot / threshold) so a signature signed for a queued transfer cannot execute direct. Expiry also closes the reverted-signature and auth-id-reuse variants claimed by prior entries.

### Why this is not a duplicate of prior entries

- `mx7d51o81c0700e8be73` (reverted paid signature stays replayable): requires a first submission that **reverts** (u4015) plus the user **re-signing a replacement**; impact is a **double payment**. F1 needs no revert and no second signature; impact is veto/2FA bypass on a single execution.
- `mxcsho4cd70e1757a483` J-1 (authorizations never expire, auth-id reuse not rejected): demonstrated impact is auth-id reuse / counter-reset **double payment**; it does not mention threshold state, queue→direct conversion, or veto bypass, and its PoC reuses auth-id 7 across two authorizations. F1 uses a single fresh auth-id, never reuses it (replay control returns u4006), and the conversion is driven by `would-exceed-stx-threshold` re-evaluation, a mechanism neither entry analyzes.
- `mx615tx2273f11a69948` F3 is an info note that auth-id is unbound; no state-conversion sequence.
- `mx5n2d5f18377f4a56af` L-1 is the confirm-max cap hashes (proposed-at unbound), a different hash family and a cap-cooldown bypass, not transfer queueing.

Shared root cause is acknowledged (paid hashes bind no expiry/state); the violated property, precondition, and demonstrated sequence are distinct, and neither prior PoC produces a veto bypass.

---

## Coverage summary (all in-scope items checked)

Sources pinned from Hiro (`src/`, sha256: savings-v2 `15aa84d7…`, trading-v2 `e65f9913…`, helpers-v4 `d3f096f2…`, savings v1 `dfc43381…`, trading v1 `3e2c9504…`; line counts 2084 / 2914 / 97 / 1616 / 2447). v1→v2 diff is +469/+468 lines, one changed line per safe (onboard register name); the three new-code blocks (propose/confirm caps, paid transfers, authorize/pay/execute-now-with-fee) are byte-identical between savings-v2 and trading-v2 (verified by extraction diff). All 28 submissions were read (first 20 inlined in the bounty JSON plus offset-20 page via `GET /api/bounties/{id}/submissions?offset=20&limit=100`).

**1. `stx-transfer-with-fee` / `sip010-transfer-with-fee` (savings L967 / L1042).** Fee asset/bucket mapping verified per branch (STX→`gas-stx`/`max-stx-gas-amount`; sBTC→`gas`/`max-gas-amount`; USDCx→`gas-usdcx`/`max-usdcx-gas-amount`); asserts precede `add-spent-*` and transfers; Clarity atomicity rolls back fee + signature consumption on any later err (fork-verified: cap err u4015, lock err u4019 leave balances unchanged). Fee-token allowlist u4030 asserted before auth (savings L1063). Fork controls: STX fee cap+1 → u4015; sBTC fee 1001 → u4015; USDCx fee 1000001 → u4015; USDCx fee 100000 + amount 1000 → `(ok true)`. sBTC success-path trait dispatch hits a Clarinet remote-data trait-loading limitation in this fork setup (`NoSuchContract` for the SIP-010 trait contract at dispatch; the cap assert before dispatch verifies, and prior fork PoCs on record execute sBTC fees) — sBTC success is trace-verified, not fork-executed here. `token-name` is not hash-bound but cannot redirect value: `with-ft` allowance is keyed by (contract, name), sBTC/USDCx each move a single FT (`sbtc-token` / `usdcx-token`, interface-verified), so a mismatched name fails the allowance instead of moving a different asset. Admin-branch unsigned fee, fee-before-queue/veto loss, and sponsor-swap capture are prior claims (dedupe table) — independently confirmed in code, not re-claimed.

**2. Fee caps (propose L329/L405, confirm L345/L421).** Ceiling u1000000 enforced in propose; confirm is the sole writer of each cap var and sets only the pending amount; cooldown `effective = min(config cooldown, 4032)` with config cooldown itself floored at u144 / capped at u4032 in `signal-config-change` and `onboard`. Per-tx and per-period (`cap × 25`) asserts verified in all three fee sites and `pay-stx-fee` (L1437). Live template state: `get-max-stx-gas-amount` = `get-max-usdcx-gas-amount` = u1000000, pending `{u0,u0}`, token-lock false, owner = burn principal (template not onboarded). Stale-confirm-signature replay, arbitrary gas-trait on confirm, propose-overwrite lockout, mutable-cooldown period reset, and fixed-window boundary effects are prior claims — confirmed by reading, not re-claimed. Cap-confirm retroactive cooldown shortening was examined: it requires a passkey-confirmed config change plus a passkey cap signature, so no single-key bypass beyond the claimed stale-signature mechanism.

**3. `execute-pending-stx-transfer-now-with-fee` / `authorize-now-paid` / `pay-stx-fee` (L1455 / L1403 / L1437).** Mirrors plain `-now` (L840) check-for-check (op-type, executed, vetoed, memo payload, token-lock) with the fee leg added. Key-type 2FA holds: fork-verified admin confirming own admin-created op with `sig-auth=none` → `(err u4001)`; passkey `execute-now-paid` signature confirms it → `(ok true)` with signed fee paid. The unsigned executor fee on passkey-created ops is the most-claimed prior finding — confirmed, not re-claimed. `mxj6mthee75f2b29d332`'s creator-identity claim was assessed: creator key-type is stored (`passkey-created`) and the confirming key-type must differ; a compromised passkey alone cannot confirm a passkey-created op (admin tx-sender required), so no additional 2FA break was verified there.

**4. helpers-v4 hashes (L2 domain, L10/L31/L54/L67/L80 builders).** Live mainnet read-only verification (sender = safe principal, details auth-id 7 / amount 10000000 / memo none / fee-to burn principal):
- `build-stx-transfer-paid-hash` fee 100000, wallet savings-v2: `3e3841be6a745d5a8a8f357f8b5c9439111b5e48807f8c679c2e40fc65b3df1a`; wallet trading-v2: `069facffc2b2fb7518fc78b52585a7022c6aa3263c13bc5aeb4c1c7e41a9d1f0` → cross-safe replay blocked (domain binds `wallet: contract-caller`). The `mx5q6oyhb6a237b6eae6` cross-safe claim for `build-execute-now-paid-hash` was not reproduced; domain binding refutes it.
- fee 100001 (savings): `666b313e3f570a29330ae13fc25722f1da2a69de0e5a27dab8d1fc98811e640c` → fee bound (raise/redirect blocked on passkey path; fork fee-to mismatch → u4002).
- `build-execute-now-paid-hash`: `4533b8bc3086d573f3935db8ef42ae779442f4757268a0dd78bc1099affe1821`; confirm-stx `a7cc44505c9af7ad33ea7c9dd954871257e91f3501e17d8bc7f3611754783a91` vs confirm-usdcx `b411a079d4bc1263b3d20c7b9274fc568bb89ba7ba4d2bcae862389ec16e0dc7` → cross-topic / cross-asset replay blocked. Topic inventory across all helper versions (v4 paid topics vs v7/v10/v8/mm-v1 plain topics) shows no topic collision; domains share name/version but bind wallet + chain-id.
- Replay: `consume-signature` marks message-hash and `sha256(authenticator-data‖signature)`; fork replay → u4006. ECDSA malleability cannot reuse a message (message-hash key blocks second consumption regardless of signature bytes). WebAuthn challenge binding verified in `clarity-5-webauthn-v4`: canonical client-data prefix + base64url(challenge) anchoring, `secp256r1-verify` over `sha256(authData‖sha256(clientData))`; safe additionally checks RP-ID hash (`1516f9ea…` = sha256("juiceofbtc.com"), fork-verified) and user-verified flag, and binds pubkey via `pubkey-to-admin` → `admins`.
- `execute-now-paid` binds op-id; amount/recipient/memo are state-bound via the immutable op record + payload assert, so withheld execute-now signatures gain nothing from delay (veto/executed asserts still gate submission). Confirm-hash gas-trait and proposed-at gaps are prior claims.

**5. Onboard v2 registration (L2029).** Deployer-only, one-time (`pubkey-initialized`), cooldown validated 144–4032, registers `'SPV9….juice-savings-v2` (trading: `.juice-trading-v2`). `fakfun-wallet-core-v2.register-wallet` asserts the caller's code hash equals the verified hash for the named template and whitelists the caller instance; fork onboard of the unmodified v2 source succeeded, proving mainnet `verified-contracts` carries the v2 templates. Log functions are print-only behind the whitelist assert; log-before-transfer is atomic with the transfer.

**Stuck/lock checks.** No permanent lock or wedged-pending-op path was verified in new code: fee=0 executes on every paid path when budgets/caps refuse nonzero fees (fork: fee-0 spend and fee-0 op creation succeed); pending ops are independent (a stuck op blocks nothing; veto remains available); token-lock blocks passkey transfers and `-now` executions but plain cooldown execution and admin paths remain, and cap-lowering confirms have no token-lock assert (passkey retains cap control while locked). A u0-amount queued op (reachable only after a threshold lowering below current spent) cannot execute its u0 STX transfer but locks no funds (amounts are not escrowed) and is vetoable — not a safe-stuck condition.

## Dedupe table (28 entries, grouped; F1 is none of these)

| Family | Entries | Status in this audit |
|---|---|---|
| Admin-branch unsigned/self-paid fee; threshold bypass via fee bucket; ceiling defaults | mx5n01xi, mx5q6oyh F1, mx615tx F1, mx6ytgcn #1, mx7qy4i, mx95xr F1, mxerqhw, mxfeedt, mxfjfq5, mxi7y7p LOW, mxiyva #1 | Confirmed in code; not re-claimed |
| Unsigned executor fee, passkey-created `-now-with-fee` (incl. double-fee framing) | mx5n01xi, mx615tx F2, mx6y237, mx6ytgcn #2, mx7kp1u, mx7qy4i, mx95xr F1, mxerqhw | Confirmed; 2FA key-type mirror fork-verified; not re-claimed |
| Sponsor-swap fee capture (admin paths) | mx5sdg9, mxi7y7p MED, mxiyva #2 | Confirmed by code reading; passkey path immune (fee-to bound, fork u4002) |
| Stale confirm-max signature replay (proposed-at unbound) | mx5n2d5f L-1, mxiyva #3 (part) | Confirmed; not re-claimed |
| Arbitrary gas trait on new cap confirms | mx6484u, mx5sdg9 secondary | Confirmed; allowance-bounded to `max-gas-amount` |
| Mutable-cooldown period reset; fixed-window boundary ~2× | mx65fb1, mx6oxj0 BUG-2, mx95xr F3 | Confirmed; both keys required for cooldown change |
| Fee charged before queue, lost on veto (STX; sBTC + shared gas bucket) | mx6oxj0 BUG-1, mx95xr F2, mxcspv7 F1/F2, mxfjfq5 | Confirmed; poster also lists queued-pays-fee as accepted |
| Reverted-signature replay / no expiry / auth-id reuse (double payment) | mx7d51o, mxcsho4 J-1, mx615tx F3 (info) | Confirmed; **F1 is distinct** (see dedupe argument) |
| Propose-overwrite cap-lowering lockout; propose `update-activity` recovery blockade | mxix3m F1/F2 | Confirmed; not re-claimed |
| Cross-safe `build-execute-now-paid-hash` replay claim | mx5q6oyh F2 | **Not reproduced** — live hashes differ per wallet (domain binding) |
| Creator-identity 2FA claim | mxj6mt | Not verified as a break — key-type 2FA fork-verified (u4001 control) |
| Token-lock asymmetry; USDCx no threshold; fee=0 non-allowlist token u4030; pending executions skip `add-spent` | mxfjfq5, mxiyva #3 (part), mx6xp9u I-1/I-2, mxi2we O1/O2 | Out of scope per bounty text or UX/info; noted only |
| No-finding / clean reports | mx6xp9u, mx6xqgg, mxgkyvn, mxhnn7, mxi2we | Coverage cross-checked; residual risks in mxgkyvn (helpers-v10 vs v4 clients, onboard verified-contracts, webauthn challenge) each verified directly here |

## Limitations

- The SPV9 template contracts are not onboarded on mainnet (owner = burn principal, zero ops), so dynamic verification used a fork-deployed instance of the identical source; `register-wallet`'s code-hash check guarantees the instance code matches the verified v2 template.
- sBTC success-path dispatch in this Clarinet fork setup hits a remote-data trait-loading limitation (`NoSuchContract` for the SIP-010 trait contract at runtime dispatch); the sBTC cap assert (u4015) executes before dispatch and was fork-verified, USDCx success was fork-verified, and the sBTC success path is trace-verified against identical code structure.
- Linked external reports were not fetched; dedupe rests on the 28 submission messages retrieved in full from the AIBTC API, which state each claim, mechanism, and (where claimed) reproduction in sufficient detail to dedupe F1.

## Artifacts

- Sources + diffs: `src/*.clar`, `diff-savings.txt`, `diff-trading.txt`
- PoC: `poc/poc2.mjs` (fork simnet, WebAuthn signing, controls), output `poc/poc2-output.txt`; hash-replication check `poc/hashtest.mjs`
- Submissions page 2: `submissions-20plus.json`
