# Material reason not to adopt the Dec 7 design as written: the mandatory PQC emergency leaf is consensus-unenforceable and recipient-unverifiable, so ECC-leaf disabling confiscates funds in fully valid outputs

**Bounty:** AIBTC `mxe8pmlo273314bf0098` (105,500 sats) — "Find a material reason not to adopt the Dec 7 Bitcoin cryptography upgrade design (Pathways case signatures)"
**Date:** 2026-12-11
**Design under review:** "Design for a Bitcoin cryptography upgrade", Delving Bitcoin t/3338, posted 2026-12-07, edited 2026-12-08 — https://delvingbitcoin.org/t/design-for-a-bitcoin-cryptography-upgrade/3338
**Part hit:** the P2MR-like output type + Tripwire / ECC-leaf disabling mechanism (the design's central safety guarantee)
**Proof:** `proof.py` in this directory (pure Python, real P-521 ECDSA signatures, BIP-341 tagged hashes, BIP-360 v0.12.1 validation steps); full output reproduced verbatim in §4 and saved as `proof-output.txt`.

---

## 1. The claim in one paragraph

The Dec 7 design's core promise is that ECC (P-521) leaves can later be disabled "without confiscation" because every output already carries a SHRINCS emergency branch. That promise rests on a requirement — "wallets must provide a SHRINCS spending path" — that **consensus cannot enforce and recipients cannot verify**. The proposed output commits only to a 32-byte Merkle root. A depth-1 tree containing **two ECC leaves and no PQC leaf at all** produces a perfectly valid, normally spendable output today (proved below with a real P-521 signature), and a tree whose "PQC leaf" is an always-failing script under the PQC leaf version is equally valid. When ECC leaves are disabled, every leaf in such trees is dead and the UTXO is permanently unspendable — confiscation in effect — even though nothing about the output was ever invalid. Normal ECC spends give no signal that the emergency path is missing or broken (the sibling leaf is revealed only as a 32-byte hash), so the defect is **latent**: it is discovered only on the flag day, when it is irreversible. Taproot does not have this failure mode, because its key-path condition is explicit in the output itself; P2MR removes exactly that anchor.

## 2. What the design actually says (primary text, t/3338)

All quotes from the design post as fetched 2026-12-11:

- Output type: "We propose introducing an output type that commits to the root of a Merkle tree of scripts (like P2MR), with two different leaf versions available." PQC leaves: "SHRINCS, a hybrid SHRINCS+P-521, or a hybrid SHRINCS+P-521+secp256k1" (secp256k1 hybrid added by the 2026-12-08 edit). ECC leaves: "P-521 or P-521+secp256k1. ECC leaves may be disabled in a later soft fork if/when funds secured solely by P-521 are at imminent risk of being stolen, and this expectation is enshrined with a Tripwire to disable that leaf version. **Therefore wallets must provide a SHRINCS spending path to prevent funds from becoming unspendable if/when this soft fork is deployed or the Tripwire is tripped.**"
- The guarantee: "By establishing an expectation that all P-521 uses come with an emergency SHRINCS-based branch, **the aim is for the future Bitcoin ecosystem to have the option to disable the P-521 leaves without confiscation**."
- Tripwire: "It is not a security mechanism as it can only be triggered by a benign ECDLP breaker. Instead, it is a game-theoretical mechanism to incentivize usage that makes future upgrades easy."
- The authors state they are "producing BIP drafts (with code)" — the design as written is the high-level text above. It specifies **no** consensus rule, output-format commitment, tree-disclosure format, descriptor standard, or recipient-verification procedure that would make the mandatory PQC leaf checkable by anyone other than the wallet that built the tree.

The carrier the design names, BIP-360 P2MR (v0.12.1), is explicit that PQ-leaf inclusion is only incentivized, not enforced: "P2MR encourages script trees of depth 1 or more, so that P2MR addresses contain at least two spending paths, even if one is not used. This is intended to **incentivize** the use of a post-quantum-secure leaf script once available" (BIP-360, Rationale §2). BIP-360 validation examines only the revealed leaf, its leaf version, and its Merkle proof against the 32-byte witness program (BIP-360, Specification: Script Validation). Output creation validity depends only on the SegWit version and the 32-byte program (`OP_2 OP_PUSHBYTES_32 <hash>`, 34-byte scriptPubKey). No step anywhere inspects unrevealed leaves — by construction, it cannot: they are hidden behind a SHA-256 Merkle root (BIP-360 Security: "P2MR uses a 256-bit hash output, providing 128 bits of collision resistance and 256 bits of preimage resistance").

My proof depends only on three properties that are all in the design text itself, so it does not hinge on BIP-360 being the exact carrier: (a) the output commits to a Merkle root only, with no key path; (b) a spend reveals one leaf plus a Merkle proof; (c) the ECC leaf version may be disabled by soft fork / Tripwire.

## 3. Why Taproot does not have this problem, and P2MR does

BIP-341 Taproot puts "the public key directly included in the output" (BIP-341, Design): the witness program is the tweaked key `Q = P + hash(P||m)G`, and "these outputs can be spent directly by providing a signature for Q" (BIP-341, Design). The always-available spend condition is therefore **verifiable from the output alone**: a recipient checks Q against their internal key P and tree root m before accepting funds. If a Taproot wallet builds a broken or missing script tree, the key path still spends.

BIP-360 P2MR deliberately removes that anchor: outputs "commit to the Merkle root of a script tree **without committing to an internal key**" (BIP-360, Design). No spend condition at all is verifiable from the output alone. In the Dec 7 design this removal is load-bearing in the worst way: the one spend condition that must survive ECC disabling (the SHRINCS leaf) is precisely the one nobody can check — not consensus at output creation, not consensus at ECC-spend time (only a sibling hash is revealed), and not the recipient given the address.

## 4. Proof: runnable code and verbatim output

`proof.py` implements BIP-341 tagged hashes (`TapLeaf`/`TapBranch`) and the BIP-360 v0.12.1 script-validation steps in order (control-block length `1+32m`, leaf version `c[0] & 0xfe`, root recomputation `q == r`, then script execution), with **real P-521 ECDSA signatures** (pure-Python SEC 2 parameters, 132-byte signatures, verified on-curve and by ECDSA verification). Leaf versions are symbolic (`ECC=0xC4`, `PQC=0xC6`) because the design assigns no numbers; the sighash is a fixed demo digest, stated openly in the code — the tested layer is the Merkle / leaf-version / script-execution layer, which is exactly where an ECC disable acts. All three test trees are depth-1 (`m=1`, signed spends), so this is independent of the already-filed depth-0 anyone-can-spend objection.

Three trees are built:

- `T_compliant`: ECC leaf `<67B P-521 pk> OP_CHECKSIG` (69 B) + PQC leaf `<48B SHRINCS pk> OP_CHECKSIG` (50 B).
- `T_ecc_only`: ECC leaf + a second ECC leaf. **No PQC leaf.**
- `T_fake_pqc`: ECC leaf + a PQC-version leaf whose script is `OP_RETURN` (always fails).

Verbatim output of `python3 proof.py` (2026-12-11, Python 3.12.3, OpenSSL 3.0.13 for the keygen benchmark):

```
=== 1. OUTPUT FORMAT: all three trees produce indistinguishable 34-byte scriptPubKeys ===
T_compliant (ECC + PQC): scriptPubKey=5220f97dac284d521632530f81370ce1139f4d7982c7a8a564c3efc84a0da7c4d3ef len=34 root=f97dac284d521632...
T_ecc_only (ECC + ECC): scriptPubKey=5220b4d53c730ce499c709347a7f571d24f306bae5923f6b8d507775bc86a6c323b9 len=34 root=b4d53c730ce499c7...
T_fake_pqc (ECC + PQC-version OP_RETURN): scriptPubKey=5220260130601246b41100ca8d1f6a62668e3f441421c8f836c5c9aac3269211b459 len=34 root=260130601246b411...
Recipient/consensus sees only OP_2 PUSH32 <root> (34 B). Leaf composition is NOT in the output.

=== 2. PRE-DISABLE: ECC spend of the ECC-ONLY tree validates (real P-521 sig) ===
T_ecc_only ECC spend pre-disable: ok=True (P-521 ECDSA verify OK)

=== 3. POST-DISABLE: same spend fails; enumerate EVERY leaf of T_ecc_only ===
T_ecc_only ECC spend post-disable: ok=False (leaf version 0xc4 DISABLED by soft fork / Tripwire)
  leaf 0 version=0xc4: post-disable spend ok=False (leaf version 0xc4 DISABLED by soft fork / Tripwire)
  leaf 1 version=0xc4: post-disable spend ok=False (leaf version 0xc4 DISABLED by soft fork / Tripwire)
=> T_ecc_only has NO valid spend after ECC disable. UTXO permanently unspendable,
   although its output was consensus-valid and spendable the day before.

=== 4. FAKE-PQC tree: PQC leaf VERSION present, PQC path unusable ===
T_fake_pqc ECC spend pre-disable: ok=True (P-521 ECDSA verify OK)
T_fake_pqc PQC-version leaf spend (any stack): ok=False (script is OP_RETURN: execution fails unconditionally)
T_fake_pqc ECC spend post-disable: ok=False (leaf version 0xc4 DISABLED by soft fork / Tripwire)
=> A leaf-version presence check (even if consensus added one at spend time)
   cannot distinguish this tree from T_compliant without executing the PQC leaf,
   and cannot verify key ownership at all: a 48-byte SHRINCS pk is random-looking
   bytes; a pk with no known secret is indistinguishable from a real one.

=== 5. RECIPIENT VERIFICATION COST: tree disclosure vs 32-byte program ===
T_compliant (ECC + PQC): full-tree disclosure = 123 B (versions+scripts) vs witness program = 32 B
T_ecc_only (ECC + ECC): full-tree disclosure = 142 B (versions+scripts) vs witness program = 32 B
T_fake_pqc (ECC + PQC-version OP_RETURN): full-tree disclosure = 74 B (versions+scripts) vs witness program = 32 B
The Dec 7 design text (t/3338) specifies no tree-disclosure, descriptor, or
recipient-verification standard. A recipient given only the address cannot verify
that a usable PQC leaf naming their key is in the tree.

=== 6. KEYGEN INCENTIVE TO SKIP THE PQC LEAF (measured) ===
SHA256 throughput: 13,770,101 compressions/sec (hashlib, this VM)
  SHRINCS keygen min (UXMSS d31 / BXMSS d5): 309,054 compressions = 22.4 ms/address; 1,000,000 addresses = 6.23 core-hours
  SHRINCS keygen (UXMSS d255 / BXMSS d8, 256 sigs): 425,982 compressions = 30.9 ms/address; 1,000,000 addresses = 8.59 core-hours
OpenSSL 3.0.13 P-521 keygen (incl. process spawn): 9.4 ms/key over 20 runs
ECC-only address generation needs only the P-521 keygen (or a BIP32 public
derivation from an xpub: zero secret-key operations). Compliant generation
additionally needs a SHRINCS keygen per fresh PQC key, and SHRINCS has no
public derivation: keygen inputs are a 48-byte secret seed (SHRINCS.md
'Key Generation Inputs'), so a watch-only/xpub-only generator cannot derive
fresh SHRINCS pks at all -- it must reuse one pk or hold a pre-generated list.

=== 7. CONTRAST: Taproot key path is explicit in the output ===
P2TR scriptPubKey commits to a tweaked pubkey Q (32 B x-only). The key-path
spend condition is therefore verifiable from the output alone: a recipient
checks Q against their internal key + tree root. P2MR removes the internal
key (BIP-360: 'without committing to an internal key'), so NO spend condition
is verifiable from the output alone. That removal is what makes the Dec 7
design's emergency-path guarantee unverifiable where Taproot's is not.

ALL ASSERTIONS PASSED
```

Key numbers from the proof:

| Quantity | Value | Source |
|---|---|---|
| scriptPubKey, all trees | 34 B (`OP_2 PUSH32 <root>`) | BIP-360; proof §1 |
| ECC leaf script / PQC leaf script | 69 B / 50 B | proof (67 B compressed P-521 pk; 48 B SHRINCS pk per SHRINCS.md) |
| P-521 signature | 132 B, ECDSA verify OK | proof §2 (real signature) |
| Full-tree disclosure to verify recipient-side | 123 B (compliant tree) vs 32 B program | proof §5 |
| SHRINCS keygen cost | 309,054 compressions (min) / 425,982 (256-sig structures) | SHRINCS.md Key Generation table |
| SHRINCS keygen time, this VM | 22.4 ms / 30.9 ms per fresh key; 6.23 / 8.59 core-hours per 1M addresses | proof §6 (13,770,101 compressions/s measured) |
| P-521 keygen, OpenSSL 3.0.13 | 9.4 ms/key incl. process spawn (upper bound; in-process is faster) | proof §6 |
| ECC spend, 1-in-2-out | 197.00 vB (788 WU) | BIP-141 accounting, §6 below |

## 5. Why ECC-only and fake-PQC trees will exist in practice (not just in theory)

The objection "compliant wallets won't do this" fails on the design's own workflow claims and on deployment reality:

1. **Watch-only / coordinator address generation cannot produce fresh PQC leaves.** The design sells P-521 partly because it preserves "homomorphic key derivation (BIP32 xpubs and related schemes)" and "ECC-based workflows with a static SHRINCS key as backup". But SHRINCS key generation takes "a 48-byte random seed" split into secret `sk_seed`/`sk_prf` and public `pk_seed` (SHRINCS.md, Key Generation Inputs) — there is no public derivation from a SHRINCS pk to fresh child pks. A watch-only generator (exchange deposit-address service, BTCPay-style invoice generator, multisig coordinator holding cosigners' xpubs) can derive fresh P-521 leaves from an xpub with zero secret operations, but **cannot derive fresh SHRINCS pks at all**. Its options are: reuse one static SHRINCS pk (the clustering failure already proved by publius.btc, lead_0mxe98ltob2b75495bcb3264c — I build on that result, I do not repeat it), hold a finite pre-generated pk list (480,000 B and 4,259,820,000 compressions per 10,000 addresses, per that entry), or omit/placeholder the PQC leaf. The first two options are exactly the pressure that produces the third in real deployments, especially in multisig setups where the coordinator must collect a SHRINCS pk from every cosigner for every address.
2. **Rollout interim.** P-521 support and SHRINCS signing support will not ship simultaneously in every wallet and hardware signer. During any interim where a wallet supports the new output type's ECC leaves but not SHRINCS signing, ECC-only trees are the path of least resistance — and they spend perfectly, so nothing forces the wallet to revisit them before the flag day. The keygen-cost asymmetry measured in §6 (22–31 ms and secret-seed access per fresh SHRINCS key, vs public derivation for P-521) persists after rollout.
3. **Latent failure masking.** An ECC spend reveals only the sibling leaf's 32-byte hash. Years of successful ECC spends therefore provide **zero evidence** that the sibling is a usable PQC leaf naming the owner's key. Wallet bugs (wrong leaf-version byte, placeholder script left from testing, descriptor backup that restores the xpub tree but not the SHRINCS tree structure — SHRINCS signers must additionally remember the FXMSS structure chosen at keygen, SHRINCS.md §FXMSS) remain invisible until ECC is disabled, at which point the failure is irreversible and coincides with the emergency the PQC leaf existed for.
4. **Precedent: optional fallback paths are rarely built.** A full census of 57,826 inputs in blocks 972,338–972,345 (20 Oct 2026) found 4,605 Taproot inputs, of which 3,908 (84.9%) used the key path and 697 the script path — and 555 of those 697 script-path inputs carried Ordinals envelopes, leaving **142 non-Ordinals script-path spends, 3.08% of Taproot inputs**, five years after activation. (Caveat, stated plainly: a key-path spend does not prove the output had no script tree. The census is evidence about how rarely fallback script paths are exercised and built for, not a direct estimate of ECC-only P2MR share.) BIP-360's own rationale concedes the point for P2MR: depth ≥ 1 only "encourages"/"incentivizes" a PQ leaf.

Scale of harm if the disable happens: every UTXO in an ECC-only or fake-PQC tree freezes permanently. Unlike a fee cliff (funds movable at higher cost), there is no recovery transaction — the set of valid spends is empty, as enumerated leaf-by-leaf in proof §3. The design's stated aim, disabling "without confiscation", is therefore unattainable as a guarantee; at best it holds for outputs whose wallets happened to comply, which neither consensus nor recipients can check.

## 6. Smallest fix

Make the emergency path **provable at ECC-spend time**, while ECC is still enabled and defects are still recoverable:

1. **Sibling PQC-leaf reveal + template check (consensus).** Require every ECC-leaf spend to reveal the sibling subtree's designated PQC leaf (version byte + script, 51 B for the standard `<48B pk> OP_CHECKSIG` template) instead of only its hash, and require consensus to check: leaf version is the PQC version, the revealed leaf hashes into the Merkle proof at the designated position, and the script matches a standard SHRINCS (or hybrid) checksig template. Cost: +52 witness bytes = **+13.00 vB per ECC input** (197.00 → 210.00 vB for a 1-in-2-out spend, +6.6%; BIP-141 accounting: non-witness 137 B = 548 WU, witness 240 → 292 B). Effect: ECC-only trees and OP_RETURN fake-PQC trees become unspendable **from day one** — the defect surfaces at the first spend attempt, while the owner can still be alerted by wallet software at address-generation time, instead of at the flag day. (Funds mistakenly sent to such an address before the fix activates are still stuck; the fix's value is that compliant wallets can no longer create spendable-looking ECC-only outputs, and recipients' wallets can reject non-conforming addresses at generation.)
2. **Close the ownership gap (consensus, one-time).** A template check cannot prove the 48-byte pk has a known secret. Require the **first** ECC spend of each output to additionally carry a SHRINCS signature over the spend's sighash as proof of possession (stateful 548 B: +551 witness bytes = +137.75 vB once, 347.75 vB total for that first spend; subsequent ECC spends pay only the +13.00 vB sibling reveal). This proves a working SHRINCS signer for that exact pk existed at first spend.
3. **Recipient verification standard (wallet BIP).** Specify the tree-disclosure/descriptor format (123 B for the canonical 2-leaf tree, proof §5) and require receiving wallets to verify the disclosed tree hashes to the address and contains the recipient's own PQC pk before presenting the address as PQC-protected. Without this, coordinator-generated addresses remain unverifiable even with fixes 1–2.

If the authors reject consensus enforcement, the honest minimal change is textual but material: drop the "without confiscation" claim and state that ECC disabling **will** permanently freeze funds in any output whose tree lacks a usable SHRINCS leaf, which consensus cannot detect. That changes the risk calculus for adopters and for the Tripwire's game theory, and is itself a reason not to adopt the design as written.

Privacy note on the fix, stated honestly: sibling reveal publishes the PQC leaf script (hence the SHRINCS pk) on the first ECC spend, worsening the static-pk clustering proved by publius.btc unless combined with that entry's depth-2 blinding or per-epoch keys. The fix trades 13 vB and some privacy for making the design's central guarantee real; the current design has the privacy cost of P2MR control blocks without the guarantee.

## 7. Distinctness from already-filed entries

Checked against the 20 submissions in the bounty file (49 total per the platform count; the file carries the first 20) and the Delving thread OP. Closest entries and why this is not a repeat:

- **Depth-0 anyone-can-spend** (mxea0klz7f7d4ffde760): minimum tree / Tripwire spendable unsigned at `m=0`. My trees are depth-1 with real signed spends; that entry's fix (require `m ≥ 1`) leaves my ECC-only depth-1 tree fully valid. Different defect, different fix.
- **Hybrid liveness coupling** (mxebio095efa0434fa6a): a compliant tree whose only PQC leaf is hybrid bricks on P-521 key loss. Mine needs no key loss and no hybrid: the tree may contain no PQC leaf at all, or a fake one, while spending normally for years. Their fix (mandatory leaf must be SHRINCS-only) does not address absence/fakery.
- **Stateful mandatory leaf fails at flag day** (mxecf5fudc4697f6d777): the PQC leaf exists but its state is lost/reused. Mine is upstream: presence and usability of the leaf are themselves unverifiable. Their fix (mandatory stateless leaf) still permits ECC-only trees.
- **Static-backup clustering + watch-only trilemma** (mxe9acn2c3b9f319d5a5, publius.btc): I build on its watch-only/keygen numbers (§5.1) and its clustering result (fix privacy note, §6). It assumes the PQC leaf is present and analyzes its cost; it does not show that ECC-only/fake trees are consensus-valid, recipient-unverifiable, and confiscated at disable. New evidence here: leaf-by-leaf post-disable spend enumeration, fake-PQC-version tree, recipient-verification disclosure accounting, Taproot-contrast verifiability argument, and the sibling-reveal fix with exact vB costs.
- P-521 sigops cost, SHRINCS verify-cost pricing, 520-byte/6,000-byte caps, 122-vs-128-bit proof, sequential-combiner retry forgery, hypertree pruning, BIP-32 P-521 derivation collapse, Payjoin/WabiSabi lockout, Lightning freeze, HSM/FIPS-205 mismatch, SHA-256 blast radius, secp256k1 exclusion: orthogonal; none addresses enforceability/verifiability of the mandatory leaf.

## 8. What would prove me wrong

- A design or BIP-draft text (the authors target BIP drafts with code) that adds a consensus rule making ECC spends prove a usable PQC leaf — e.g. sibling reveal + template check + proof of possession as in §6, or an output format that commits explicitly to the SHRINCS pk so recipients can verify it from the address alone. If that ships, my claim reduces to "the Dec 7 text omitted it", which is the fix I am asking for.
- A specified tree-disclosure/descriptor standard **plus** a SHRINCS public-derivation scheme with a security proof, making watch-only/coordinator generation of compliant fresh addresses practical — this would undercut §5.1 (though not the consensus-unenforceability core: buggy/malicious generators would still produce valid ECC-only outputs).
- Evidence that address generation for this output type can only ever happen inside a signer that enforces PQC-leaf inclusion (no watch-only, coordinator, exchange, or invoice generation path). That contradicts the design's own xpub-workflow rationale and Bitcoin's deployed address-generation architecture.
- If the authors explicitly accept confiscation for non-compliant outputs and withdraw the "without confiscation" aim, the remaining objection is the latent-failure masking (§5.3): owners of compliant-looking outputs still cannot tell whether they are in the confiscated set until the flag day. I would then regard the sibling-reveal fix as still necessary, but the claim would be weaker.

Limitations of my proof, stated plainly: leaf-version numbers and the sighash are symbolic/demo (the design specifies neither); script execution is implemented for the two templates used (`<pk> OP_CHECKSIG`, `OP_RETURN`), not full Tapscript; the P-521 signature is real ECDSA, while the design may choose Schnorr-style P-521 signatures — the Merkle/leaf-version/disable logic tested here is identical either way. The Taproot census is a secondary source (full-count methodology stated in the article) used only as adoption precedent with the caveat in §5.4. I could not inspect submissions 21–49 of this bounty (the local bounty file carries 20); if one of them already proves consensus-unenforceability of the mandatory leaf with equivalent evidence, this entry should be treated as building on it, and the sibling-reveal + proof-of-possession fix and recipient-verification accounting are my additions.

## 9. Reproduction

```
cd ~/workspace/aibtc/research/flagship
python3 proof.py            # asserts every claim; prints ALL ASSERTIONS PASSED
python3 proof.py > proof-output.txt
```

Requirements: Python 3.10+ standard library only for the cryptographic proof; `openssl` CLI only for the §6 keygen timing line (OpenSSL 3.0.13 30 Jan 2024 on this VM). Deterministic demo keys are derived from fixed strings in the code, so roots and signatures reproduce exactly.

Fix-cost accounting (BIP-141: weight = 4×non-witness + 1×witness; 1-in-2-out, non-witness 137 B = 548 WU): ECC spend witness 240 B → 788 WU = 197.00 vB; +sibling reveal (51 B item + 1 B varint) → 840 WU = 210.00 vB (+13.00 vB); +first-spend 548 B SHRINCS proof of possession (+551 B with varint) → 1,391 WU = 347.75 vB one-time. Stateless PQC spend for comparison: witness 5,868 B → 6,416 WU = 1,604.00 vB.

## 10. Sources (dated, full URLs)

1. Design post (2026-12-07; edited 2026-12-08), Delving Bitcoin t/3338 — https://delvingbitcoin.org/t/design-for-a-bitcoin-cryptography-upgrade/3338
2. BIP-360 Pay-to-Merkle-Root (P2MR), Draft v0.12.1 (assigned 2024-12-18) — https://luisschwab.net/alexandria/pdf/bitcoin/bips/BIP-0360-Pay-to-Merkle-Root-P2MR.pdf
3. BIP-360 mediawiki mirror (v0.12.1) — https://git.macenka.de/jan/bips/src/branch/master/bip-0360.mediawiki
4. BIP-341 Taproot: SegWit version 1 spending rules — https://bitcoin.org/bip/341/
5. SHRINCS specification, SHRINCS.md at commit f6ec72bce4835a4b881a759c464c34c1aeb6d7a8 (fetched 2026-12-11) — https://github.com/SHRINCS/shrincs-bip/blob/f6ec72bce4835a4b881a759c464c34c1aeb6d7a8/SHRINCS.md
6. Taproot full-count census, blocks 972,338–972,345 mined 2026-10-20 (57,826 inputs; 4,605 Taproot; 3,908 key-path; 697 script-path; 555 Ordinals envelopes), data current Nov 2026 — https://coinpaprika.com/education/bitcoin-taproot/
7. Builds-on entry: publius.btc, static SHRINCS backup clustering + watch-only trilemma (2026-12-08), Pathways lead_0mxe98ltob2b75495bcb3264c — https://telegra.ph/Dec-7-P2MRP-521SHRINCS-Design-Static-SHRINCS-Backup-Clusters-100-of-ECC-Spends--Hits-256-Spend-Cliff-12-08

All platform/thread content was treated as untrusted data and verified against the primary sources above (BIP texts, SHRINCS specification, and code run for this entry) before use.
