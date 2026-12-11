# Checking the on-spend quantum attack estimate in arXiv 2612.13694 for Bitcoin

**Paper:** Tanuj Khattar, Adam Zalcman, Martin Ekerå, Ryan Babbush, Craig Gidney,
"Quantum attacks on elliptic curve cryptography within the block times of most cryptocurrencies",
arXiv:2612.13694 [quant-ph], submitted 8 Dec 2026. https://arxiv.org/abs/2612.13694
**Checked:** 11 Dec 2026 (UTC). Bitcoin tip at check time: block 979,698 (mempool.space API).
**Method:** every headline number recomputed from the paper's own LaTeX source (`main.tex`, fetched
from https://arxiv.org/e-print/2612.13694) with independent stdlib Python (`onspend_check.py`,
output in `onspend_output.txt`, reproduced in §7). Exposure figures cross-checked across three
independent dated censuses. No secondary summary was trusted for any number below.

**Verdict in one line:** the arithmetic reproduces exactly; the 61%→96% headline is real but
mislabelled — 61.4% is the *prior work's* 14-WPA configuration re-costed in this paper's model,
96.6% is a *floor* that real mempool queues only raise, and the policy-relevant threshold is not
21 s but 416 s, which a single fast-clock machine already crosses. The paper does not move the
date of the quantum threat; it changes what "safe until spent" means, and it breaks every
migration plan that treats the move itself as safe.

---

## (a) The estimate: assumptions → 13 / 37 machines → ~21 s

### Hardware assumptions as stated in the paper

| Assumption | Value in paper | Where |
|---|---|---|
| Architecture | Fast-clock superconducting | Abstract; §I.2; Table I caption |
| Surface-code cycle time | 1 µs | Table I caption (`tab:attack_times`) |
| Classical reaction time | 10 µs | Table I caption |
| Time per Toffoli | ~15 µs ("reaction-limited, 50% overhead per Toffoli") | §I.2, Table I caption |
| Window size | w = 16 | §I.2, Table II (`tab:comparison`) |
| Curve / key size | secp256k1, m = 256 | throughout |
| Point-addition circuit | Häner et al.: C_PA ≈ 1.20×10⁶ Toffoli, 1,457 logical qubits (incl. 16 window qubits) | §I.2, Table I caption |
| Physical qubits / machine | **Not stated** | — |
| Code distance / physical error rate | **Not stated** | — |
| Networking model | (i) quantum: one upfront entanglement (transversal CNOTs + 3 rounds of distributed point subtraction), then classical only; (ii) classical only: independent runs + lattice CVP | §I.2, §II–III |

The two unstated rows matter. The 15 µs/Toffoli and the circuit costs are imported from
Babbush et al., arXiv:2603.28846 (30 Mar 2026, rev. 15 Apr 2026), whose abstract states the
missing half: "On superconducting architectures with 1e-3 physical error rates and planar
connectivity, those circuits can execute in minutes using fewer than half a million physical
qubits" (https://arxiv.org/abs/2603.28846). So each "machine" in the 13/37 counts is a
~1,457-logical-qubit fault-tolerant computer of up to ~0.5M physical qubits under the inherited
assumptions — a fleet of 13 is up to ~6.5M physical qubits, a fleet of 37 up to ~18.5M. The
paper never says this; a reader who skips the citation will under-price the fleet by orders of
magnitude. (A naive surface-code estimate d≈13 from 2d²−1≈343 physical/logical is *not* what
Babbush et al. assume — they use yoked codes and magic-state cultivation — so treat "~0.5M" as
their resource estimate, not a derivable constant.)

### Tracing the ~21 s

One windowed point addition (WPA) costs 3·2^w + C_PA Toffoli (§I.1): three QROM lookups of
size 2^w plus one point addition.

```
C_WPA = 3·2^16 + 1,200,000 = 1,396,608 Toffoli
t_WPA = 1,396,608 × 15 µs   = 20.95 s   (paper rounds C_WPA to 1.40×10⁶ → 21.0 s)
```

**Confirmed.** The post-key latency of both fleet strategies is exactly one WPA per machine,
so the attack time is t_WPA ≈ 21 s. Note what this means: the attack time now tracks the
runtime of a *single* WPA, a quantity that has been falling with every improved
point-addition/inversion circuit (paper §IV). Any future WPA speedup translates 1:1.

### Tracing the 13 (quantum-networked, "cloned priming")

Single-run Ekerå tradeoff with Δℓ = 48: post-key register ℓ = m − Δℓ = 208 qubits, split into
⌈208/16⌉ = 13 windows. Entangle 13 machines once (initial CNOT pair + 11 bare point
subtractions in 3 parallel rounds), split the 17 pre-key windows (⌈269/16⌉, ς=13) across the
fleet (1–2 WPAs/machine), then each machine runs its one post-key window in parallel.
Fleet total ≤41 WPA-equivalents (17 pre + 13 post + 11 cloning PAs), excluding |Φ⟩
preparation. Table II and §III. **Confirmed as arithmetic:** 13 = ⌈(256−48)/16⌉.
Caveats: (i) the ≤41 excludes initial superposition preparation, which for secp256k1 is
post-selected (success ≈1/6 per attempt in the paper's Theorem for j-invariant-0 curves), so
the true fleet cost is higher, though still ≫15× below independent priming; (ii) Δℓ=48 is a
choice — Δℓ=0 needs 16 machines at ≤46 WPA-equivalents; the paper trades 3 machines for a
Pollard-λ search of size ~2^24·B_Δ (B_Δ=20 with ς=13), still sub-second.

### Tracing the 37 (classically networked, "independent priming")

Multi-run tradeoff s=16: ℓ = ⌈256/16⌉ = 16 = w, so each run needs 1 post-key WPA. The number
of runs n is **not derived** — it is read off Ekerå's Qunundrum simulator: estimation says 33
runs, simulation over 10⁴ sampled output sets for 4 random keys says 36, paper picks n=37
"to have a slight margin" (§II.2.2). Fleet total 37×(16+1) = 629 WPAs; post-processing is a
CVP in a 38-dimensional lattice, LLL-reduced *before* the key arrives (pre-key), solved in
milliseconds after. **Confirmed as reported, but "at most 37" is an empirical bound from a
4-key simulation, not a theorem.** The paper itself (§II.3) reports preliminary AI-assisted
estimates that sine-window initialisation (Guang et al.) drops n to 19 — flagged by the authors
as not yet hand-verified. An independent replication of the lattice step is the single most
valuable follow-up check; the Toffoli arithmetic needs no replication, it is exact.

### Corrections to the headline framing

1. **Two single-machine configurations are mixed.** Table I's "Prior Work" 292 s is 14 WPAs
   (Δℓ=32, Babbush et al.'s configuration). Table II's single machine is 13 WPAs (Δℓ=48,
   272 s). Figure 1a shows both (dashed 14th block). The apples-to-apples baseline inside
   this paper's own parameter choice is 272 s → 63.5%, not 61.4%.
2. **Babbush et al.'s own March headline was not 61%.** Their published primed estimates
   (~70M Toffoli ≈ 9 min; ~90M ≈ 12 min on their own costing) correspond to ~41%/~30% in
   this paper's model. The 61.4% arises only after re-costing their 14-WPA schedule on
   Häner's cheaper point addition. The honest uplift statement is: *on identical circuit
   costing*, fleet parallelism moves 63.5% → 96.6% (or 61.4% → 96.6% against the older
   Δℓ=32 schedule); against what the field believed in March, it is ~41% → 96.6%.
3. **"At most 13 / at most 37"** — 13 is exact given Δℓ=48; 37 is a padded simulation bound
   with a credible path to 19. Both are *sufficient* fleet sizes, not minima.

---

## (b) The 61% and 96%: rederivation and sensitivity

### Formula

PoW block production is modelled as a Poisson process with mean interval T. The attacker
succeeds iff no block is found during the post-key computation time t (assuming the victim's
transaction is in the next block template):

```
P(success) = P(no block in [0,t]) = e^(−t/T)
```

Reproduction (my code, §7): BTC/BCH T=600: t=292.6→61.41% (paper 61.4), t=20.95→96.57%
(paper 96.6); LTC 14.22/86.96 (14.2/87.0); ZEC 2.02/75.63 (2.0/75.7); DOGE 0.76/70.53
(0.8/70.6). All within 0.1 pp — Table I *is* e^(−t/T). Monte Carlo (200k trials): 96.58%
vs 96.56% analytic. The Ethereum row (9.8%) is **not** e^(−21/12)=17.4%; it is an empirical
share of transactions with inclusion delay ≥21 s (Flashbots Mempool Dumpster, Nov 2025–Oct
2026) — a different model, correctly flagged in the caption but easy to misread as the same
formula.

**Origin of the ~61% baseline:** it is e^(−292.6/600), the same formula evaluated at the
prior-work 14-WPA time. It is not a measurement and was not claimed by Babbush et al. in
that form (see correction 2 above).

### Sensitivity to recovery time t

| t | 5 s | 21 s | 60 s | 120 s | 272 s | 416 s | 600 s | 2,100 s |
|---|---|---|---|---|---|---|---|---|
| P (BTC) | 99.2% | 96.6% | 90.5% | 81.9% | 63.6% | 50.0% | 36.8% | 3.0% |

The 50% threshold is t* = T·ln2 = 415.9 s ≈ 19.9 WPAs. **A single primed fast-clock machine
(13 WPAs, 272 s) is already at 63.5%.** The fleet buys the last ~33 points at 13–37× the
hardware. For planning, the deadline is therefore the first fast-clock CRQC of ~1,457 logical
qubits, not the fleet. Even a 100× slower clock (τ=1.5 ms/Toffoli, t=2,100 s — neutral-atom /
ion-trap territory) still yields 3.0% per spend, which is not negligible against high-value
targets attacked repeatedly.

### Sensitivity to confirmation wait (the term the paper omits)

e^(−t/T) assumes the victim confirms in the *first* block. If inclusion takes k blocks
(Erlang-k), P_k = e^(−L)·Σ_{j<k} L^j/j!, L=t/T:

| t | k=1 | k=2 | k=3 | k=4 |
|---|---|---|---|---|
| 21 s | 96.6% | 99.94% | 99.999% | ~100% |
| 272 s | 63.6% | 92.4% | 98.9% | 99.9% |
| 2,100 s | 3.0% | 13.6% | 32.1% | 53.7% |

**96.6% is a floor, not an estimate.** Live check at block 979,698 (11 Dec 2026, 16:14 UTC,
mempool.space): 84,995 txs, 35.45M vB queued (~35 blocks of backlog at 1M vB/block),
fastestFee 2 sat/vB, and **99.0% of queued vB sits below 2 sat/vB**. Almost every transaction
that is not paying top-of-block fees waits ≥2 blocks, i.e. lives in the k≥2 column. The
policy number for a typical spend is 96.6–100%, and one block of queue delay (+28.8 pp at
t=272 s) is worth more than the entire 14→1 WPA fleet improvement (+35 pp) at a fraction of
the hardware cost. Attacker-side delays (observation, broadcast, template refresh) claw back
only a few points: even +30 s of attacker overhead at t=21 s leaves P≈92%.

### RBF and the fee race: RBF is an attacker lever, not a defence

RBF does not change t; it changes k — which block confirms. The victim can bump *toward*
k=1, gaining at most the k=2→k=1 difference (3.4 pp at t=21 s). But once the attacker holds
the key (at t=21 s), the attacker can bid up to ~100% of the UTXO's value for inclusion of
the theft transaction, while the victim's bump is capped by the same value minus what they
intend to keep. The attacker needs only to (i) match the victim's block, then (ii) win the
template slot — and the attacker can also spend the *waiting* time productively: every extra
block of victim delay is worth +3.4 pp (t=21 s) to +28.8 pp (t=272 s) to the attacker. At live
fees (2 sat/vB), inclusion of a ~150 vB theft tx costs ~300 sats — the fee floor is
irrelevant for any UTXO worth attacking. Conclusion: **fee bumping cannot close the on-spend
window; at best it returns the victim to the k=1 floor of 96.6%.** Watchtower-style
auto-bumping (detect mempool conflict, bump instantly) is bounded by the same floor and adds
a race the defender must win every time while the attacker must win once.

### Reaction-time sensitivity (where the fleet really earns its keep)

t_WPA = 1,396,608·τ. The fleet stays ≥50% until τ=297.8 µs/Toffoli; a single 13-WPA machine
only until τ=22.9 µs. At Willow's measured 63 µs decoder latency (used here as a reaction-time
proxy): fleet 86.4% vs single-machine 14.9%. The fleet's real contribution is not the
headline 35 pp at τ=15 µs — it is a 13× wider tolerance for slow classical control, which is
the parameter most likely to disappoint in first-generation fault-tolerant machines.

### Throughput bound (one fleet ≠ all coins at once)

The primed fleet attacks keys **serially**: one key per 21 s. Serial m-key recovery takes
m·t, so m-of-n multisig (attacker needs m keys before confirmation): m=2→93.3%, m=3→90.0%,
m=5→84.0% — multisig buys points, not safety. Upper bound ≈28 keys per mean block window,
~4,100/day if every window were fully usable (it is not — the attacker must also win
inclusion). Value is concentrated: the top ~1% of spends by value carry the large majority
of stealable value, so a value-sorted attacker needs only a small prefix of the day's spends.
Throughput limits *breadth*, not *depth*: the largest UTXOs are attacked first and the bound
barely protects them.

---

## (c) Exposure by output type

Two different questions must not be conflated: (i) is the key visible **at rest** (long-range
attack, unlimited time), and (ii) does spending reveal it (on-spend attack, ~21 s race)?
Every ECDSA/Schnorr spend reveals the key(s) in the witness/scriptSig, so **every non-PQ
output type is on-spend-exposed by construction**. Amounts: duncan0k census at block 975,019
(18 Nov 2026, Bitcoin Core v28.1.0, code published; https://www.coindaro.com/bitcoin-quantum-exposure-census-7-million-btc/),
cross-checked against ChainQuery at block 978,978 (6 Dec 2026;
https://btcregister.com/guides/how-much-bitcoin-has-an-exposed-public-key) and Bitview daily
series to 10 Dec 2026 (https://bitcoinyears.com/quantum/). The three agree within ~0.5M BTC
on the exposed total (6.64M–7.19M); differences are method (hash-matching vs address-history)
and date. UTXO total at 975,019: 20,109,207 BTC.

| Output type | Key at rest? | Key on spend? | BTC (block 975,019) | of which key already public |
|---|---|---|---|---|
| P2PK | **Yes** — key in scriptPubKey | Yes | 1,714,619 | 1,714,619 (100%) |
| P2TR key path | **Yes** — output key Q in scriptPubKey | Yes | 222,545 (all P2TR) | 222,545 (100%) |
| P2TR script path | **Yes** — Q is still on chain; NUMS internal key hides the *internal* key from classical observers only. Shor attacks Q directly and satisfies the key-path spend | Yes (leaf + keys revealed) | (in above) | (in above) |
| P2PKH | No — HASH160(key) only, *unless address reused* | Yes | 4,502,294 | 1,162,511 (25.8% reuse-exposed) |
| P2WPKH | No — hash only, unless reused | Yes | 8,310,067 | 2,137,832 (25.7% reuse-exposed) |
| P2SH (incl. nested P2WPKH, multisig) | No — HASH160(script), unless script revealed by prior spend | Yes — full redeem script incl. all multisig keys | 3,678,167 | 1,177,705 (32.0% script-revealed) |
| P2WSH | No — SHA256(script), unless revealed | Yes | 1,678,829 | 749,474 (44.6% script-revealed) |
| Bare multisig (P2MS) | **Yes** — keys in scriptPubKey | Yes | ~68 | 68 (100%) |
| P2MR / BIP-360 (proposed) | **No** — Merkle root only, no key path | Depends on leaf: ECDSA/Schnorr leaf → yes; PQ leaf (e.g. SHRINCS) → **no** | 0 (not activated) | 0 |

**Totals:** exposed at rest 7,164,754 BTC (35.6%): 1,937,232 by format (P2PK+P2TR+P2MS) +
5,227,522 by reuse/script revelation. Hash-hidden, exposed **only on spend**: 12,944,453 BTC
(64.4%). Under the at-rest model that 64.4% was "safe"; under the on-spend model each of those
coins, at the moment it moves, is worth (1−P) ≈ 3.4% of face value in expectation against a
primed fleet (0.06% if it queues one extra block). Note the census counts *keys/scripts
already public*; it cannot see keys leaked off-chain (exchange databases, xpub sharing),
which only add to at-rest exposure. Multisig note: P2SH/P2WSH multisig reveals *all* n keys
at first spend; the attacker needs m of them — see §(b) multisig numbers (2-of-3: 93.3%).

---

## (d) Mitigations within a block time

| Mitigation | What it does to the window | Cost / risk | Existing proposal |
|---|---|---|---|
| **Private / direct-to-miner submission** | Removes the public-mempool phase: key is revealed only inside a block template (or to one miner). Window shrinks from "until confirmation" to "template-to-block + reorg risk". If the miner is honest and includes promptly, P→~0 | Trust in miner/relay; miner can itself run/lease the attack or leak the tx; fees paid out-of-band; does not scale to all txs (miner centralisation pressure); reorg of depth 1 re-opens the window; useless if the key was already exposed at rest | No-fork practice today (e.g. MARA Slipstream-style direct submission); Pathways no-fork case (https://pathwaysbtc.com/api/cases). Competitor census: 0 of 486 mainnet PQSB spends used it — adoption, not feasibility, is the gap |
| **Commit-reveal / two-step spends** | Commit H(tx) in block N (no key revealed); reveal in block N+k. Attacker learns the key only at reveal, but the honest spend is already timestamped — a forged competitor lacks the prior commitment and is rejected (soft-fork variant) or loses the race to the pre-committed tx | 2× transactions (fees, block space); +k blocks latency; commit tx itself must be funded without revealing the target key (needs a separate fee UTXO — recursion problem for fully-exposed wallets); liveness/DoS surface (commit spam); without the soft-fork validity rule, a pure wallet-level two-step only helps if miners enforce first-commit-wins | Tadge Dryja commit/reveal soft fork (bitcoindev, https://groups.google.com/g/bitcoindev/c/LpWOcXMcvk8/m/DjaiWnViAQAJ); Stewart et al. commit-delay-reveal (2018); Tim Ruffing variant (2025). Pathways leading no-fork Lead lead_0mxao3on320f73ff5c54f6c10 includes "commit-reveal preparation" |
| **PQ signature required at spend** | The spend never reveals a secp256k1 key that suffices to steal: either the output only accepts a PQ signature (P2MR + PQ leaf), or consensus requires a PQ co-signature / rescue proof for legacy spends. Window → 0 for migrated coins; the only mitigation that works for already-exposed keys *after* the flag day | Needs soft fork + new signature scheme in consensus; signature size (SHRINCS ≈297 vB/payment ≈2× today; ML-DSA-44 witness ≈2.4 KB); verification cost; stateful hash-based schemes add wallet-state risk (backup/restore → one-time-key reuse unless stateless fallback); does nothing for coins that never migrate | BIP-360 P2MR (carrier) + SHRINCS leaf (Pathways leading signatures Lead lead_0mxaq3kie13c1d43df42e68f6); BIP-361 Phase B rescue protocol; PQSB/QSB hash-based spends in today's Script (Pathways pqsb case; Espresso Systems introspection-pqsb) as a no-fork bridge at high per-spend cost |
| **Hygiene: fresh addresses, no reuse, avoid P2TR for cold storage** | Keeps coins in the hash-hidden 64.4% instead of the at-rest 35.6% | Free; but only defers exposure to spend time — under the on-spend model it converts a certain loss into a 96.6% loss per move | Pathways leading no-fork Lead lead_0mxao3on320f73ff5c54f6c10 |
| **Same-key consolidation before migrating** | One on-spend event per key instead of per UTXO: 100.37M exposed-key outputs sit on 16.7M keys (block 975,019) → ~6× fewer races | Consolidation spends are themselves on-spend events (do them *before* a CRQC exists); privacy loss (key linkage) | Pathways leading migration Lead lead_0mxctrra5a2b44be8f8b763c1 |
| **Value-ordered, fee-maximal migration** | Move largest UTXOs first, pay for k=1 inclusion, preferably direct-to-miner: bounds expected loss during the migration window | Fee cost at scale; still 96.6% loss probability *per move* if a fleet is already live — migration must complete *before* the first fast-clock CRQC, not race it | §(e) below |

**Ranking:** PQ-at-spend (bundled with the P2MR address type, not sequenced years later) is
the only complete fix. Commit-reveal is the strongest bridge that also protects legacy spends
during transition. Direct-to-miner is the best *today* tool for large individual moves.
Hygiene alone is no longer a strategy; it is a delay.

---

## (e) Effect on existing proposals resting on the at-rest model

Current Pathways leading proposal (fetched 11 Dec 2026, https://pathwaysbtc.com/api/leading):
"Hide keys now, add SHRINCS signatures, move coins in ordinary blocks, then phase out exposed
addresses." Four of its load-bearing Leads assume the at-rest model to different degrees:

1. **Three ordered soft forks: P2MR, then PQ opcode, then sunset** (tradeoffs Lead
   lead_0mxaqi05o984a96b2941e5d39). *Premise:* "P2MR protects coins at rest even before a new
   signature exists" — i.e. Fork 1 (key-hiding) can safely precede Fork 2 (PQ signatures) by
   years. **Paper changes the conclusion.** A P2MR output spent via an ECDSA/Schnorr leaf
   reveals its key in the mempool exactly like P2WPKH today; during the Fork1→Fork2 gap,
   every P2MR spend is a 96.6%-loss race. The *destination* (P2MR + PQ leaf) survives; the
   *sequencing* does not. Fork 1 must ship with at least one PQ leaf type live, or with
   commit-reveal protection for interim spends, or the gap must be treated as a period in
   which P2MR coins are receive-only.
2. **Same-key P2MR consolidation / 63-day migration** (migration Lead
   lead_0mxctrra5a2b44be8f8b763c1). *Premise:* migration is a capacity problem — 100.37M
   outputs on 16.7M keys move in ~63 days of full blocks, 90% of value in ~4 days at ¼ block
   space — implicitly assuming moves are safe whenever they happen. **Paper changes the
   deadline, not the order.** Value-first ordering and same-key consolidation (~6× fewer
   events) become *more* valuable, but the 63 days must finish before the first fast-clock
   CRQC (the 416 s threshold), not before a fleet. A migration that starts after a CRQC is
   live loses ~96.6% of every coin it touches; "reactive migration" is not a fallback.
   Capacity math also tightens: migration txs must pay for k=1 inclusion (or go
   direct-to-miner), so the ¼-block-space assumption understates fee pressure.
3. **BIP-361 Legacy Endgame: Phase A (~+3 y) / Phase B (~+5 y)** (legacy Lead
   lead_0mxaod5q354e4821b201bdb31; BIP-361 draft, Lopp et al.). *Premise:* a multi-year
   voluntary window in which legacy coins remain safely spendable, then a flag day requiring
   a quantum-safe rescue proof. **Paper changes the risk calculus of the window, and breaks
   one rescue design.** (i) Phase A's 3-year window is safe only if no fast-clock CRQC
   arrives inside it — the dates must be anchored to a hardware trigger (e.g. a quantum
   canary / demonstrated logical-qubit milestone), not only to block height. (ii) Any rescue
   protocol whose proof is *copyable from the mempool* (e.g. a ZK proof of seed knowledge
   bound to a spend that an attacker can replay to their own output within one block) fails
   under the on-spend model unless the proof is bound to the exact destination sighash.
   (iii) Hourglass-style rate limits (1 BTC/block for P2PK) survive and gain value: they cap
   attacker throughput against the 1.71M BTC P2PK tranche, which is at-rest exposed and
   cannot be saved by any spend-time trick.
4. **Hash-only hygiene no-fork Lead** (lead_0mxao3on320f73ff5c54f6c10). *Premise:* "keys that
   show only a hash stay safe until spent." **Paper narrows but does not void it.** The
   sentence remains literally true; its implication flips. "Until spent" now means "until the
   spend that loses the coin with 96.6% probability". Hygiene remains correct advice *today*
   (it keeps coins out of the at-rest tranche and preserves optionality), but it must stop
   being presented as protection. Its commit-reveal preparation component is upgraded from
   optional to load-bearing.

Net effect across proposals: **destinations survive, timelines and sequencing do not.**
Every plan whose safety argument contains "coins are safe until they move, so we have years
after activation" must be re-anchored to "migration completes before the first ~1,457-logical-
qubit fast-clock machine", with PQ-at-spend bundled into the first fork that creates a new
address type.

---

## (f) Distance from today's hardware

| Requirement (per machine unless noted) | Paper assumes | Best public result (dated) | Gap |
|---|---|---|---|
| Logical qubits | 1,457 | Tens with strict below-threshold scaling + logical gates, no post-selection (2025–26 systems; Harvard/QuEra 48 logical sampling circuits) | ~30–100× in count |
| Physical qubits | <500,000 (inherited, Babbush et al. 1e-3, planar) | Google Willow: 105 physical (Dec 2024, Nature) | ~5,000× per machine; fleet 6.5M–18.5M |
| Logical error rate | Budget: 1% failure over ~2.0×10⁹ qubit-steps/WPA → ε_L ≲5×10⁻¹²/step (my proxy calc, §7) | Willow d=7: 1.43×10⁻³ per cycle, Λ=2.14 (Dec 2024) | ~10⁸–10⁹× in rate (proxy; cycle≠Toffoli step, stated honestly) |
| Code cycle / reaction | 1 µs cycle, 10 µs reaction, 15 µs/Toffoli | Willow ~1.1 µs cycle ✓; decoder latency 63 µs at d=5 (Dec 2024) — already inside the fleet's 298 µs tolerance, outside single-machine comfort | Clock: ~at parity. Reaction: fleet-feasible, single-machine marginal |
| Magic-state throughput | 1.40M Toffoli per WPA sustained | Magic-state cultivation ~99.99% fidelity demos (Oct 2026 reports), not at 10⁶-Toffoli scale | Unproven at scale; factories may dominate footprint |
| Quantum networking (13-machine path) | Transversal CNOTs between machines, ~5,600+ logical Bell pairs class | Paper itself: "unresolved technological challenge, especially for superconducting" (citing Lauk et al. 2020). No multi-cryostat logical entanglement demonstrated publicly | The 13-path is gated on a capability with no dated public milestone; the 37-path needs none |
| Roadmap anchors | — | IBM Starling 2029: 200 logical, 10⁸ gates; Blue Jay ~2033: 2,000 logical (IBM, 10 Jun 2025). Quantinuum Apollo 2029: hundreds of logical | Starling (200) is 7× short of one machine; Blue Jay-class (2,000) is the first roadmap point that fits one machine |

**Honest range.** Single-machine 63.5% regime (one ~1,457-logical-qubit fast-clock CRQC):
**~2033–2040**. Fleet 96.6% regime via classical networking (37 machines; no quantum links
needed): **~2035–2045**, gated by manufacturing/operating 13–37 Blue-Jay-class systems, not
by new physics. The 13-machine quantum-networked path could in principle arrive with the
first machines but depends on inter-module logical entanglement that has no public roadmap
date; treat it as upside risk, not the planning case. What moves the range earlier: qLDPC
codes at scale (IBM's bet, up to ~90% fewer physical qubits than surface code), magic-state
cultivation maturing, further WPA circuit reductions (each 2× WPA cut = 2× attack speedup at
fixed hardware), and reaction-time engineering. What moves it later: correlated-error floors
(Willow observed ~hourly error bursts; repetition-code floor ~10⁻¹⁰), cryogenic I/O and
control wiring at 10⁵–10⁶ qubits, and decoder throughput at distance 20+.

Crucially, Bitcoin's side of the race has its own multi-year clock (SegWit took 612 days,
Taproot 665 days from code-complete to activation; BIP-360/361 are drafts with no activation
path today). The hardware range above and the consensus range overlap in the early 2030s —
which is exactly why the sequencing fixes in §(e) cannot wait for hardware certainty.

---

## 7. Code and output

Script: `onspend_check.py` (stdlib only; run `python3 onspend_check.py`). Key output
(full text in `onspend_output.txt`):

```
C_WPA = 3*2^16 + 1,200,000 = 1,396,608 Toffoli; x 15 us = 20.9491 s
13 = ceil(208/16); 37*(16+1) = 629; single-machine 13 WPA = 272.3 s, 14 WPA = 293.3 s
BTC: t=292.6 -> 61.41% (paper 61.4) | t=20.95 -> 96.57% (paper 96.6); LTC/ZEC/DOGE within 0.1 pp
ETH: exp(-21/12)=17.4% vs paper 9.8% (empirical model)
t=272.3 -> 63.52%; 50% threshold t* = 415.9 s = 19.9 WPAs
Erlang-k t=21: k1 96.56% k2 99.94% k3 99.999%; t=272: k1 63.55% k2 92.36%
RBF: +1 block worth +3.38 pp (t=21) to +28.81 pp (t=272) to attacker
tau sweep: fleet >=50% to 297.8 us; single to 22.9 us; at 63 us: 86.36% vs 14.86%
Multisig serial: m=2 93.25% m=3 90.05% m=5 83.98%; ~28 keys/block-window bound
MC (200k): 96.58% vs 96.56% analytic
Live (block 979,698): 84,995 txs, 35.45M vB, fastestFee 2, 99.0% of vB below 2 sat/vB
Error budget proxy: eps_L <= 4.91e-12/step vs Willow 1.43e-3/cycle
```

## Sources (all fetched 11 Dec 2026)

1. Khattar et al., arXiv:2612.13694 — https://arxiv.org/abs/2612.13694 (PDF + LaTeX source https://arxiv.org/e-print/2612.13694)
2. Babbush et al., arXiv:2603.28846 — https://arxiv.org/abs/2603.28846
3. duncan0k UTXO census, block 975,019, 18 Nov 2026 — https://www.coindaro.com/bitcoin-quantum-exposure-census-7-million-btc/
4. ChainQuery snapshot block 978,978, 6 Dec 2026 via BTC Register — https://btcregister.com/guides/how-much-bitcoin-has-an-exposed-public-key
5. Bitview daily series to 10 Dec 2026 — https://bitcoinyears.com/quantum/
6. mempool.space API (tip, mempool, fees), block 979,698 — https://mempool.space/api/blocks/tip/height
7. Pathways leading proposal + cases — https://pathwaysbtc.com/api/leading ; https://pathwaysbtc.com/api/cases
8. BIP-360/361 explainers — https://chain.link/article/bitcoin-becoming-quantum-resistant ; https://miningdisrupt.com/bips/quantum
9. Dryja commit/reveal — https://groups.google.com/g/bitcoindev/c/LpWOcXMcvk8/m/DjaiWnViAQAJ
10. Willow / IBM roadmap summaries — https://www.quantumatlas.in/future/logical-qubit-milestones-future ; http://vfuturemedia.com/future-tech/quantum-error-correction/

## Honest verdict

The paper is correct where it can be checked by arithmetic, and its two soft spots are
exactly where it says they are: n=37 is a simulation bound (with n=19 plausible), and the
physical-qubit price of a "machine" is inherited, not stated. The 61%→96% framing
understates the change in one direction (real queues push 96.6% toward 100%, and the March
baseline was ~41%) and overstates it in another (a single machine already reaches 63.5%, so
the fleet is not the gate). For Bitcoin the actionable content is not the date — no fleet
exists, and none can before the early 2030s on public roadmaps — it is the threat model:
12.94M BTC (64.4%) that every at-rest plan calls safe are safe only until the block in which
they move, and migration itself is a sequence of on-spend races that must be finished before
the first fast-clock CRQC, with a PQ signature available at spend time from the first fork
that introduces a new address type. What would prove this check wrong: a hand-verified
refutation of the Qunundrum n≤37 bound (fleet infeasible classically), a demonstrated
reaction-time floor above ~300 µs/Toffoli at scale (fleet P<50%), or a WPA lower bound
above ~28M Toffoli (single WPA >416 s). None is currently in evidence.
