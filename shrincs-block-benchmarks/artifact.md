# Bigger blocks vs shorter intervals for a SHRINCS-era Bitcoin — benchmarks

**Bounty:** AIBTC `mxgw3doj4cfdb83c3a4a` (Pathways case `tradeoffs`), 10,000 sats, deadline 20 Dec 2026 00:00 WIB.
**Date of measurements:** 2026-12-11 (all benchmarks run this day on the machine below).
**Scripts + raw output:** this directory — `bench_shrincs.c`, `bench_schnorr.c`, `bench_parallel.c`, `sha256_portable.h`, `models.py`; raw outputs in `bench_shrincs_output.txt`, `bench_schnorr_output.txt`, `bench_parallel_output.txt`, `models_output.txt`, `models_addendum.txt`.

## TL;DR verdict

Raise weight modestly, do not shorten the interval. Specifically: ship SHRINCS at today's 4M WU with stateful-first wallets; bundle an **8M WU increase whose extra weight is usable only by post-quantum witness data**, plus a **per-block SHRINCS compression budget**, into the PQ activation; keep 10-minute blocks. 8M WU restores today's payment count for stateful wallets (6,739 vs 6,493 payments/block) at 275 GB/yr and ≤0.50 s worst-case validation on this machine. 42M WU restores stateless capacity but costs 2.07 TB/yr, 39 MB blocks, 12.6 s transfer on a 25 Mbps link, and — if done as a plain weight raise — silently raises the classical Schnorr validation ceiling to ~53 s serial per block. One-minute blocks buy the same capacity for the same bytes/year but multiply the stale rate ~10× (1.27% calibrated, 4–8% under measured p90/stress propagation), hand a 20%-hashrate pool a +1.1% relative revenue edge over small miners, force a hard-fork rewrite of issuance/difficulty/timelock semantics, and still leave a 21 s on-spend attack succeeding 70.5% of the time (83.9% if half of victim transactions queue one extra block). The interval lever only decisively helps the 292 s attack class (61.5% → 0.8%), and defeating the 21 s class needs ~9 s blocks, which is a different chain, not a parameter tweak.

Three findings here that go beyond restating the post:

1. **The stateless "worst case" of 2,792 compressions is not reachable by a valid signer.** The exact distribution of stateless verify cost (derived below, mean 1,577.6, sd 67.6) puts 2,792 at probability 2.2×10⁻¹⁹³. A valid signer grinding randomizers for a full GPU-hour at the spec's own 1-compression/ns GPU assumption reaches an expected maximum of ~1,906 compressions; 2⁵⁰ compressions of grinding reaches ~1,961. But an attacker crafting **invalid** signatures can grind each hypertree layer independently at ~300 compressions/attempt and reach ~2,364 — so the binding worst case for block validation is the *invalid-block* case, not the valid-signer case. Validation budgets should be set against ~2,400, and any budget between 1,961 and 2,364 separates valid from invalid grinding.
2. **A plain weight increase is a classical-DoS increase.** BIP-342's sigop budget (50 + witness bytes, 50 per check) scales with weight: the Schnorr-check ceiling goes 80k → 160k → 840k checks at 4M/8M/42M WU, i.e. 5.0 s → 10.0 s → 52.7 s serial on this machine. SHRINCS itself is 20–40× cheaper per weight unit than that ceiling. Extra weight must be PQ-witness-only, or the weight raise re-opens the validation-DoS problem SegWit/Taproot budgets were designed to close.
3. **At equal capacity the two levers are not stale-equivalent once block size feeds propagation.** With τ(W) = 0.3 s + transfer + ½·validation (measured inputs), a 42M WU stateless block on a 25 Mbps link has τ≈13.6 s and a 2.24% stale rate *at 10-minute intervals* — worse than 4M WU at 1-minute intervals on a 100 Mbps link (0.94%). Stale rate is driven by τ/T, and τ grows with W; the interval lever keeps τ small per block. This cuts in favour of intervals on the narrow stale metric — but the interval lever's other costs (hard-fork semantics, passive centralization, queueing-eroded on-spend benefit) dominate.

---

## 0. Method, hardware, and an honest limitation

**Machine:** AMD EPYC 9D25 (Zen 5, family 26 model 17), 4 vCPUs visible, SHA-NI + AVX-512, Linux 7.0.0-56-generic, gcc 13.3.0, OpenSSL 3.0.13, Python 3.12.3. The VM is CPU-shared (reported clock 1,497 MHz; thread scaling saturates ~1.5×, see §a.4), so absolute times are slower than a bare-metal EPYC; *ratios* (kappa, per-byte, per-WU) are the portable quantities.

**SHRINCS implementation used — limitation stated plainly.** The SHRINCS reference repository (SHRINCS/shrincs-bip) was cloned into this workspace but **failed this environment's execution-risk check, so its code was not run, built, or imported**. Instead I read `SHRINCS.md` as text and implemented the verification *hash workload* from the spec's own definitions (`bench_shrincs.c`): F/H/T tweakable hashes as `sha256(pk_seed‖zeros(48)‖ADRS‖M)[:16]` with the pk_seed block absorbed into a cached midstate (the spec's stated optimization: "The padded pk_seed should be absorbed into a SHA-256 midstate which is cached and reused. This doubles performance."), WOTS+C/WOTS-TW chain iteration, FORS and hypertree structure with the spec's parameters (WOTS_C_CHAIN_COUNT=32, constant sum 240; WOTS_TW len1=32/len2=3, d=5, h′=9, FORS k=10/a=13). Chain *values* are dummy bytes; verification cost depends only on index sets and input lengths, so the compression workload — count, sizes, and intra-chain dependencies — is identical to a real verify. The implementation's compression counters reproduce the spec's published constants **exactly** (255 / 509 / 467 / 2,792; §a.1 derives them from first principles), which is the validation that the workload is the right one. What this does *not* measure: non-hash overhead of a full verifier (parsing, address arithmetic) and acceptance behaviour. Hashing dominates SHRINCS verify by design ("performance … is dominated by hash function calls" — spec), but a full-verifier benchmark could differ by the overhead share; §f lists this as a falsifier. Schnorr numbers are from real libsecp256k1 (commit `813a75e`, schnorrsig + extrakeys modules, Release build).

**Commands:**
```
git clone https://github.com/bitcoin-core/secp256k1.git  # 813a75e
cmake -S . -B build -DSECP256K1_ENABLE_MODULE_SCHNORRSIG=ON -DSECP256K1_ENABLE_MODULE_EXTRAKEYS=ON -DCMAKE_BUILD_TYPE=Release
gcc -O3 -march=native -o bench_shrincs bench_shrincs.c -lcrypto
gcc -O3 -march=native -I secp256k1/include -o bench_schnorr bench_schnorr.c -L secp256k1/build/lib -lsecp256k1
gcc -O3 -march=native -o bench_parallel bench_parallel.c -lcrypto -lpthread
python3 models.py
```

---

## a. Verification cost

### a.1 Compression counts derived from the spec (and reproduced by the benchmark)

With the pk_seed midstate cached, each F/H call costs 1 compression (tails are 38 B and 54 B), T_sf costs 9 (22+512 B tail), T_sl costs 10 (22+560 B), T_k costs 3 (22+160 B). For a 32-byte message and empty context (the spec's performance assumptions):

- **Stateful:** H_msg_sf = 4 (inner 107 B → 2, outer 73 B → 2) + H_grind 1 + WOTS+C chains Σ(15−dᵢ) = 480−240 = **240, constant for every valid signature** (the constant-sum property makes stateful verify fixed-work) + T_sf 9 + FXMSS path `depth`. Total = 254 + depth: **255** at depth 1 (548 B sig) to **509** at depth 255 (4,619 B sig). ✓ matches spec table.
- **Stateless:** H_msg_sl = 4 + FORS 10×(1+13) + T_k 3 = 147 + hypertree 5×(S(cⱼ)+10+9), where cⱼ = Σ(15−dᵢ) ∈ [0,480] is layer j's checksum sum and S(c) = c + 45 − (digit sum of c in base 16). Total = 242 + Σⱼ S(cⱼ): **467** (all c=0) to **2,792** (all c=480, S=510). ✓ matches spec table.

### a.2 Measured times (this machine, medians)

| verify | comps | SHA-NI | portable C | ns/B (SHA-NI) | ns/B (portable) |
|---|---|---|---|---|---|
| BIP-340 Schnorr, parse+verify (libsecp256k1) | — | 62.8 µs | 62.8 µs | 981 | 981 |
| BIP-340 Schnorr, verify only | — | 56.5 µs | — | 883 | — |
| SHRINCS stateful 548 B (depth 1) | 255 | 35.2 µs | 127.4 µs | 64.3 | 232.6 |
| SHRINCS stateful 612 B (BXMSS depth 5) | 259 | 36.5 µs | 128.2 µs | 59.7 | 209.5 |
| SHRINCS stateful 4,619 B (depth 255) | 509 | 73.9 µs | 265.6 µs | 16.0 | 57.5 |
| SHRINCS stateless, min (c=0×5) | 467 | 65.0 µs | 243.6 µs | 11.3 | 42.2 |
| SHRINCS stateless, mean (c=240×5, T=1,592) | 1,592 | 224.0 µs | 824.5 µs | 38.8 | 142.8 |
| SHRINCS stateless, max (c=480×5) | 2,792 | 395.0 µs | 1,405.1 µs | 68.4 | 243.2 |
| single SHA-256 compression (dependent chain) | 1 | 100.5 ns | 465 ns | — | — |

Raw output (`bench_shrincs_output.txt`, `bench_schnorr_output.txt`):
```
stateful depth=1 (548B)                impl=sha-ni comps=255  35372.6 ns/verify
stateful depth=255 (4619B)             impl=sha-ni comps=509  73943.4 ns/verify
stateless c=0 x5 (min 467)             impl=sha-ni comps=467  64999.7 ns/verify
stateless c=240 x5 (mean-ish)          impl=sha-ni comps=1592  223989.9 ns/verify
stateless c=480 x5 (max 2792)          impl=sha-ni comps=2792  391953.1 ns/verify
single compression (dependent)         impl=sha-ni 100.47 ns/compression
stateful depth=1 (548B)                impl=portable comps=255  127438.5 ns/verify
stateless c=480 x5 (max 2792)          impl=portable comps=2792  1405098.1 ns/verify
single compression (dependent)         impl=portable 451.52 ns/compression
schnorr parse+verify: 62540.8 ns/verify
```

**Per signature:** stateful SHRINCS (35.2 µs) is *cheaper than Schnorr* (62.8 µs parse+verify) on SHA-NI hardware; stateless mean is 3.6× Schnorr, theoretical max 6.3×. On portable SHA-256, stateful is 2.0× Schnorr and stateless max 22×.

**Per byte — the ">6× cheaper" claim:** kappa (Schnorr parse+verify ÷ one compression) = **624** with SHA-NI, **135** with portable SHA-256 (close to the spec's cited 127, which used libsecp256k1's portable SHA-256). Per-byte ratios vs Schnorr's 981 ns/B: SHA-NI — stateful 548 B **15.2×**, stateless max **14.3×**, stateless mean 25×. Portable — stateful **4.2×**, stateless max **4.0×**. **The claim holds on SHA-NI hardware and fails on portable SHA-256.** The threshold is kappa > 179 (stateful 548 B) and kappa > 186 (stateless max): 6 × (comps/byte) × 64. Any node class whose SHA-256 is slow relative to its secp256k1 (portable C, some ARM without crypto extensions in scalar mode) does not get 6×; it gets ~4×. The claim as stated in the post is therefore a hardware-conditional statement, true for the SHA-NI/ARMv8-Crypto fleet that most full nodes run, false as a universal.

### a.3 The signer-chosen worst case: exact distribution and grinding reachability

cⱼ is a sum of 32 iid uniform digits, so the distribution of T = 242 + ΣS(cⱼ) is exact by convolution (`models.py`): **mean 1,577.6, sd 67.6**, median 1,577, q0.99 = 1,742, q0.9999 = 1,832, P(T≥2,000) = 4.3×10⁻¹², P(T≥2,792) = 2.2×10⁻¹⁹³. The theoretical maximum requires all five layers to hit c=480 (every message digit zero), which no grinding budget reaches:

| grinding budget | valid signer E[max T] | invalid-sig crafter E[T] |
|---|---|---|
| 1 CPU-hour @10M comp/s | 1,850 (2.1×10⁴ attempts) | — |
| 1 GPU-hour @1 comp/ns | 1,906 (2.1×10⁶ attempts) | 2,364 |
| 2⁵⁰ compressions | 1,961 | — |
| 10¹² compressions | — | 2,349 |

Valid-signer attempts cost a full signature each (spec average 1,707,229 compressions), because every layer's digits depend on the FORS/hypertree computation below it. An invalid-signature crafter faces no such coupling: each layer's message is a hash of attacker-chosen bytes below it, resamplable at ~17 compressions (FORS root + T_k) to ~300 compressions (one XMSS layer), so layers grind independently and their maxima add. **Consequence for §b:** worst-case *valid*-block validation should use T≈1,900 (270 µs/sig SHA-NI here), worst-case *invalid*-block validation T≈2,360 (334 µs/sig), and 2,792 (395 µs) is a bound no attacker reaches. A per-block compression budget set anywhere in (1,961, 2,364] per-signature-equivalent terms would bind invalid grinding before valid grinding — a free DoS margin the theoretical-max framing hides.

Stateful signatures have no such variance: WOTS+C's constant sum fixes chain work at 240 compressions for every valid signature; the only signer choice is tree depth (255→509 total), paid for in signature bytes (548→4,619 B), so cost per byte *falls* with depth.

### a.4 Parallel validation

480 stateless-max verifies: 1 thread 0.188 s, 2 threads 0.133 s, 4 threads 0.123 s (1.54× — this VM's shared-CPU quota, not a SHRINCS property; chains within a signature are sequential but signatures are independent, so block validation parallelizes across signatures exactly as Core's script-check queue does). Block-validation figures below are serial single-core; divide by the node's real core count for wall-clock.

---

## b. Bigger blocks

Payment model (1-in-2-out, derived byte-by-byte in `models.py`): Taproot keypath 616 WU / 205 B serialized; SHRINCS stateful 548 B sig → 1,187 WU / 776 B (post says ~298 vB; I get 296.75 vB with a 1-node control block — same model); BXMSS depth-5 stateful (612 B sig) → 1,251 WU; stateful max 4,619 B → 5,258 WU / 4,847 B; stateless → 6,416 WU / 6,005 B (1,604 vB). Note the witness discount hides most PQ bytes from the *weight* number but not from disk/bandwidth: a stateless payment is 1,604 vB but 6,005 serialized bytes.

Full blocks, 52,596 blocks/yr, validation at measured SHA-NI rates (mean-case = stateful depth-1 / stateless T=1,592; worst-case = stateful depth-255 / stateless theoretical max; reachable-worst in text):

| WU | mix | pays/block | TPS | block MB | GB/yr | MB/mo | valid mean | valid worst | transfer @25 Mbps | 1-yr sync @100 Mbps |
|---|---|---|---|---|---|---|---|---|---|---|
| 4M | stateful | 3,369 | 5.62 | 2.61 | 137.5 | 11,459 | 0.12 s | 0.25 s | 0.8 s | 3.1 h |
| 4M | stateless | 623 | 1.04 | 3.74 | 196.8 | 16,398 | 0.14 s | 0.25 s | 1.2 s | 4.4 h |
| 4M | 50/50 | 1,052 | 1.75 | 3.57 | 187.6 | 15,634 | 0.14 s | 0.25 s | 1.1 s | 4.2 h |
| 8M | stateful | 6,739 | 11.23 | 5.23 | 275.1 | 22,921 | 0.24 s | 0.50 s | 1.7 s | 6.1 h |
| 8M | stateless | 1,246 | 2.08 | 7.48 | 393.5 | 32,795 | 0.28 s | 0.49 s | 2.4 s | 8.7 h |
| 8M | 50/50 | 2,104 | 3.51 | 7.13 | 375.2 | 31,267 | 0.27 s | 0.49 s | 2.3 s | 8.3 h |
| 42M | stateful | 35,383 | 58.97 | 27.46 | 1,444 | 120,345 | 1.25 s | 2.62 s | 8.8 s | 32.1 h |
| 42M | stateless | 6,546 | 10.91 | 39.31 | 2,068 | 172,291 | 1.47 s | 2.59 s | 12.6 s | 45.9 h |
| 42M | 50/50 | 11,048 | 18.41 | 37.46 | 1,970 | 164,180 | 1.43 s | 2.59 s | 12.0 s | 43.8 h |

(Sync = max(download at stated rate, serial validation) for one year of full PQ blocks on the reference machine class above; excludes UTXO-set growth and historical chain. Bandwidth per node: download = GB/yr column; a relaying node additionally uploads each block to its peers — at 8 outbound peers the 42M stateless case is ~16.5 TB/yr upload. Monthly download at 42M stateless, 172 GB/mo, exceeds common 1.2 TB/mo ISP caps within the year when combined with normal household use and relay upload.)

Weight needed to restore today's 6,493 Taproot payments/block: stateful 548 B → **7.71M WU**; 50/50 → 24.68M; stateless → **41.66M** (the post's "~42M"); stateful depth-255 → 34.14M. Capacity at 4M WU falls to 52% (stateful) / 9.6% (stateless) of today — the post's "50–90% cut" checks out.

**Worst-case validation, three ways** (serial, this machine):
- *Valid blocks, reachable worst case* (T≈1,906): 42M stateless = 1.77 s; 8M stateful (all depth-255) = 0.50 s.
- *Invalid blocks, craftable worst case* (T≈2,364): 42M stateless = 2.19 s.
- *Low-end node without SHA acceleration* (portable rates): 42M stateless mean = 5.40 s, max = 9.20 s; 42M all-depth-255 stateful = 9.40 s; 8M stateful = 0.86 s. Validation binds only on no-SHA-NI hardware at 42M; at 8M it does not bind anywhere measured.
- *The classical trap:* a plain weight raise scales BIP-342's budget. Max Schnorr checks ≈ W/50: 4M → 80,000 checks = 5.0 s; 8M → 10.0 s; 42M → 840,000 = **52.7 s** serial. Per weight unit, budget-bound Schnorr costs 1,255 ns/WU vs SHRINCS 30–62 ns/WU. The worst-case block at 42M is not a SHRINCS block at all — it is a classical sigop block that the weight raise accidentally legalized. Any weight increase must restrict the *incremental* weight to PQ witness data (or equivalently freeze the classical sigop budget at its 4M-era value).

**Relay ceiling:** every 8M/42M block above exceeds Bitcoin Core's `MAX_PROTOCOL_MESSAGE_LENGTH` (4,000,000 bytes, `src/net.h`): a weight raise also needs a P2P message-size raise, and compact-block reconstruction must move up to ~39 MB of missing-transaction data when mempools diverge — the failure mode 0xB10C measured on Signet, where slow-to-validate blocks pushed median peer validation from 176 ms to ~20 s (far-from-worst-case blocks). Bigger blocks are a relay-protocol change, not just a consensus constant.

---

## c. Shorter intervals

### c.1 Stale rate from cited propagation measurements

Two independent anchors, both cited in §g: (i) the bitcoin-data/stale-blocks dataset as tabulated per year — pooled 2024–2026 (excluding the Aug 2026 BIP-110 minority-branch blocks): 198 stale / 155,368 mined = **0.127%**, giving an effective propagation delay τ = −600·ln(1−r) = **0.77 s**; (ii) KIT DSN mainnet monitoring (Oct 2026): ~50% of announcements within ~0.8 s of first, 90% within ~2.5 s, slowest 1% >10 s; 0xB10C's Signet measurement: median ~200 ms, p90 ~600 ms for small normal blocks. Stale rate r = 1 − exp(−τ/T):

| T | τ=0.77 s (calibrated) | τ=2.5 s (KIT p90) | τ=5 s (stress) | races/yr @τ=0.77 |
|---|---|---|---|---|
| 600 s | 0.13% | 0.42% | 0.83% | 67 |
| 300 s | 0.25% | 0.83% | 1.65% | 268 |
| 120 s | 0.64% | 2.06% | 4.08% | 1,671 |
| 60 s | 1.27% | 4.08% | 8.00% | 6,664 |

The stale dataset is a lower bound (unseen stale blocks are missing), so τ=0.77 s is if anything optimistic; the p90 column is the relevant one for the marginal miner, since races are lost by whoever is slow.

**Joint effect (new):** τ is not constant across the two levers. τ(W) ≈ 0.3 s + transfer(bytes/link) + ½·validation: 42M stateless on 25 Mbps → τ=13.6 s → 2.24% stale even at 600 s, 20.3% at 60 s; 8M stateful on 100 Mbps → τ=0.84 s → 0.14% at 600 s. At *equal annual bytes*, 42M/600 s and 4M/60 s have similar stale rates on fast links, but the big-block version concentrates its τ into fewer, larger propagation events whose tail (slow links, divergent mempools) is worse. The interval lever's stale cost is real but it is not uniquely a short-interval disease — it is a τ/T disease, and 42M blocks raise τ.

### c.2 Selfish-mining threshold and passive centralization

Eyal–Sirer threshold α* = (1−γ)/(3−2γ): 33.3% at γ=0, 25% at γ=0.5. Honest miners additionally lose the stale fraction r of their blocks while a well-connected attacker timing releases does not, so the attacker's effective share is α/(α+(1−α)(1−r)). Solving for the threshold: at γ=0.5, α* falls 24.98% (600 s) → 24.76% (60 s, τ=0.77) → **23.47%** (60 s, τ=5 s). The *threshold* barely moves; the *passive* effect is larger. Using 0xB10C's stale-probability model (P_stale(h) from before/after race probabilities), a pool's revenue factor relative to a small miner: at 600 s, a 20% pool gains +0.11%, a 40% pool +0.18%; at 60 s, **+1.10% and +1.85%** respectively. Short intervals pay large pools a standing ~1–2% relative subsidy, forever, with no strategy required — a centralization pressure that compounds through pool consolidation. Bigger blocks create the same pressure only via τ(W) on slow links (2.24% stale at 42M/25 Mbps implies a similar-order pool edge), which is an argument for capping W by propagation measurements, not for 42M.

### c.3 Extra data per year (4M WU, full blocks)

| T | blocks/yr | headers | stateful GB/yr | stateless GB/yr | 50/50 GB/yr |
|---|---|---|---|---|---|
| 600 s | 52,596 | 4.2 MB | 138 | 197 | 188 |
| 300 s | 105,192 | 8.4 MB | 275 | 394 | 375 |
| 120 s | 262,980 | 21.0 MB | 688 | 984 | 938 |
| 60 s | 525,960 | 42.1 MB | 1,375 | 1,968 | 1,876 |

At equal capacity, annual bytes are identical to the weight lever (8M/600 s ≈ 4M/300 s ≈ 275 GB/yr stateful) — the levers differ in *per-block* size (relay/validation latency, τ) and in consensus-semantics blast radius, not in annual data.

### c.4 What must change (issuance, difficulty, timelocks)

All of these are hard-fork changes; none is a soft-forkable parameter tweak:

- **Issuance:** `nSubsidyHalvingInterval = 210000` (`src/kernel/chainparams.cpp`, subsidy in `GetBlockSubsidy`, `src/validation.cpp`). At 60 s blocks unchanged, the remaining schedule issues 10× faster (next halving in ~0.4 yr instead of ~4 yr; 21M cap reached ~10× sooner). Preserving the schedule requires 2,100,000-block halvings *and* a subsidy rescale decision for the transition era — a monetary-policy change, not a refactor.
- **Difficulty:** `nPowTargetSpacing = 600`, `nPowTargetTimespan = 14 days` → retarget every 2,016 blocks. At 60 s: either keep 2,016 blocks (retarget every 1.4 days — 10× noisier, 4× clamp binds more often, timestamp-manipulation surface grows because MTP windows shrink in wall time) or raise the interval to 20,160 blocks. Either way the retarget's statistical properties change; BIP-113 median-time-past (11 blocks) spans 11 min instead of 110 min, weakening the timestamp rules that BIP-65/68 time-based locks rely on.
- **Height timelocks:** BIP-65 CLTV and BIP-68/112 CSV in *block-height* form tick 10× faster in wall time. BIP-68's 16-bit block value caps at 65,535 blocks: 455 days today → **45.5 days** at 60 s — every existing height-based lock (inheritance vaults, Lightning `to_self_delay` and HTLC expiries denominated in blocks, `COINBASE_MATURITY = 100` → 100 min instead of ~16.7 h) silently changes meaning at the fork height, including locks already on-chain in open Lightning channels whose dispute windows shrink 10×. Time-based (512 s granularity) BIP-68 locks are unaffected in form but their MTP basis compresses. Fee-estimation horizons in Core are block-denominated (e.g. 144-block targets) and would need rescaling throughout wallet/Lightning software.
- **Weight lever, for contrast:** `MAX_BLOCK_WEIGHT` raise + `MAX_PROTOCOL_MESSAGE_LENGTH` raise + sigop-budget freeze for classical checks. Also a hard fork, but it changes no existing lock's meaning and no monetary schedule.

---

## d. On-spend timing (Poisson model of arXiv:2612.13694)

Attack succeeds if it finishes before the victim transaction confirms. Next-block confirmation: P = exp(−t/T). Second-block (queueing): the window is the arrival of the second block, Erlang-2: P = exp(−t/T)(1+t/T).

| attack | T=600 | T=300 | T=120 | T=60 |
|---|---|---|---|---|
| 21 s, next block | 96.56% | 93.24% | 83.95% | **70.47%** |
| 21 s, second block | 99.94% | 99.77% | 98.64% | **95.13%** |
| 292 s, next block | 61.47% | 37.78% | 8.77% | 0.77% |
| 292 s, second block | 91.38% | 74.56% | 30.13% | 4.52% |

**Post's figures checked:** 70.5% and 95.1% at 1-minute blocks reproduce exactly — both are the **21 s** attack, next-block and second-block respectively. The paper's own 96.6%/61.4% are exp(−21/600) and exp(−292/600). ✓

Two refinements the post's framing omits:

1. **Queueing is not a corner case.** If a victim transaction misses the next block with probability q (fee competition), success probability is the geometric mixture Σ qᵏ(1−q)·Erlangₖ₊₁. At T=60, t=21 s: q=0.3 → 78.3%, q=0.5 → **83.9%** (vs 70.5% at q=0). PQ-era blocks under capacity pressure are exactly when q rises — the capacity problem and the on-spend problem are coupled, and bigger blocks *reduce* q while shorter intervals do not reduce it at equal capacity... they do reduce q at equal weight (more blocks = more chances), but at equal *capacity* (8M/600 s vs 4M/300 s) q is comparable and the interval lever's on-spend edge is only the T in the exponent.
2. **The 21 s class is out of reach of any sane interval.** P_next(21 s) < 50% needs T < 30.3 s; < 10% needs T < 9.1 s; < 1% needs T < 4.6 s — at which point τ/T ≥ 8% stale even at τ=0.77 s and the chain is a different system. Conversely the 292 s (single-machine) class is already <10% at T=120 s and <1% at 60 s. So the interval lever is a bet on which CRQC arrives first: it decisively defeats single-machine attacks and barely dents fleet attacks. Adding attacker relay time (the competing transaction must also propagate and be mined) helps modestly: t=26 s at T=60 → 64.8%.

Note the scope limit: on-spend attacks only threaten spends that *reveal* a classical public key. Once a UTXO sits in a PQ output, no interval matters. The on-spend window is a *migration-era* risk — it prices how fast legacy spends must move — which argues for treating interval shortening, if ever, as a temporary migration measure with a sunset, not a permanent parameter.

---

## e. Verdict

| criterion | 8M WU (PQ-only increment) | 42M WU | 1-min blocks (4M WU) |
|---|---|---|---|
| Capacity (stateful / stateless) | 11.2 / 2.1 TPS — restores today for stateful | 59 / 10.9 TPS — restores today for stateless | 56 / 10.4 TPS — same bytes/yr as ~42M |
| Node cost | 275–394 GB/yr; 5–7 MB blocks; ≤0.50 s worst valid | 1.4–2.1 TB/yr; 27–39 MB blocks; 2.6 s SHA-NI / 9.4 s portable worst | 1.4–2.0 TB/yr; 42 MB/yr headers; per-block cost unchanged |
| Mining centralization | stale 0.14–0.47% (τ(W) at 100/25 Mbps) | stale 0.69–2.24% at 600 s; pool edge grows on slow links | stale 1.27–8.0%; 20% pool +1.10% standing edge; α* 25%→23.5% stress |
| Security | no semantic change; needs sigop freeze + compression budget | same, plus relay redesign at 39 MB scale | hard-fork rewrite of issuance/difficulty/timelocks; breaks open height-locks |
| On-spend | no change (96.6%/61.5% at 21 s/292 s) | no change | 21 s: 70.5% (83.9% queued); 292 s: 0.8% |

**Which deserves a separate proposal?** The weight lever, in its 8M PQ-only form — and arguably not even separate: bundle it with the PQ activation so the capacity cliff never materializes. Neither 42M nor any interval change should be proposed now. The stateless-capacity problem that 42M solves is a *wallet-state* problem: stateful signatures are 5.4× smaller, cheaper to verify than Schnorr per signature on modern hardware, and fixed-work. Every stateless signature on-chain is a wallet that lost state; the fix is state management (backups of the FXMSS counter, BXMSS depth-5 trees at 612 B), not 39 MB blocks. If stateless share nonetheless dominates in practice, that is measurable telemetry that would justify revisiting — see falsifiers.

**Smallest safe step (in order):**
1. Ship SHRINCS at 4M WU / 600 s. Make stateful (BXMSS depth ≥5) the wallet default; treat stateless as restore-only.
2. In the same activation, define a **per-block SHRINCS compression budget** (count compressions like sigops; cap ≈ 2×10⁶/block ≈ 0.28 s SHA-NI / ~1 s portable serial) and freeze the classical BIP-342 budget at its 4M-era scale. This caps invalid-block grinding (T≈2,364/sig) with margin above the valid reachable worst case (T≈1,906).
3. Pre-commit the 8M WU PQ-only weight increment + `MAX_PROTOCOL_MESSAGE_LENGTH` raise to activate if measured PQ-block fullness exceeds ~80% sustained — restoring stateful capacity (11.2 TPS) at 275 GB/yr with worst-case validation 0.50 s.
4. No interval change. Revisit only on CRQC evidence (§f), and then as a time-boxed migration measure at 120 s (292 s-class → 8.8%) rather than 60 s, with the full §c.4 semantic rewrite costed in.

## f. What would prove me wrong

1. **Full-verifier overhead.** If a complete SHRINCS verifier (reference implementation, acceptance-tested) measures >2× my workload times on comparable hardware — i.e. non-hash overhead dominates — my validation margins shrink and the 42M portable-node case (9.4 s) becomes binding at 8M too. My workload is compression-exact but value-dummy; this is the first thing to check.
2. **Propagation at scale.** If mainnet measurements at 8M-scale block sizes show τ ≤ 0.3 s at p90 including slow nodes (e.g. via compact-block v2 + relay improvements), the stale argument against both levers weakens and 42M's node-cost case improves.
3. **Stateful adoption failure.** If wallet telemetry shows >50% of PQ spends are stateless (state loss is routine, not exceptional), 8M restores only ~2 TPS and the 42M question reopens despite its costs.
4. **CRQC timeline.** A demonstrated 21 s-class fleet attack (or credible evidence one exists) before migration completes would flip the on-spend calculus — but note it would argue for *faster migration and PQ-output defaults*, and only secondarily for intervals, since even 60 s leaves 70.5%.
5. **Stale-rate calibration.** If the true stale rate (including unobserved stale blocks) is ≥2× the dataset's 0.127%, τ≈1.5 s and every stale figure here roughly doubles at short intervals — strengthening, not weakening, the verdict; the reverse (τ<0.4 s) would soften §c.2's centralization numbers.

## g. Sources (accessed 2026-12-11)

- SHRINCS draft BIP (spec, parameters, compression tables): https://github.com/SHRINCS/shrincs-bip/blob/main/SHRINCS.md
- BIP-340 (Schnorr): via libsecp256k1 @813a75e, https://github.com/bitcoin-core/secp256k1
- BIP-342 (tapscript sigop budget = 50 + witness bytes, 50/check): https://github.com/bitcoin/bips/blob/master/bip-0342.mediawiki?plain=1
- BIP-68 (relative lock-time, 65,535-block cap): https://github.com/bitcoin/bips/blob/master/bip-0068.mediawiki
- Khattar et al., *Quantum attacks on elliptic curve cryptography within the block times of most cryptocurrencies*, arXiv:2612.13694v1 (8 Dec 2026): https://arxiv.org/abs/2612.13694v1
- Stale-block dataset (bitcoin-data/stale-blocks), per-year tabulation: https://www.asicprofit.com/blog/orphaned-blocks-and-reorgs ; dataset discussion: https://github.com/zawy12/difficulty-algorithms/issues/83
- KIT DSN propagation percentiles (Oct 2026: p50 ~0.8 s, p90 ~2.5 s): https://www.learnbitcoin.com/glossary/block-propagation
- 0xB10C, Signet block propagation/validation measurement (median ~200 ms, p90 ~600 ms normal blocks; slow blocks ~20 s median validation): https://mirror.b10c.me/bnoc-xyz/2026-04-15-block-propagation-and-validation-duration-during-slow-to-validate-blocks-on-signet-id117.html
- 0xB10C, propagation delay and mining centralization (stale model): https://mirror.b10c.me/delvingbitcoin-org/2025-11-17-propagation-delay-and-mining-centralization-modeling-stale-rates-id2110.html
- Bitcoin Core constants (`nPowTargetSpacing`, `nSubsidyHalvingInterval`, retarget): https://synapsetrading.com/what-is-bitcoin-mining/ and https://deepbluealpha.io/learn/the-four-year-cycle-and-the-halving (both citing `src/kernel/chainparams.cpp` / `src/validation.cpp`)
- Bounty text and competing entries: AIBTC bounty `mxgw3doj4cfdb83c3a4a` (local copy `../bounties/mxgw3doj4cfdb83c3a4a.json`). This entry builds on the field's consensus (weight over interval) and adds: exact stateless-cost distribution with valid-vs-invalid grinding reachability, the BIP-342 classical-DoS scaling of a plain weight raise, joint τ(W,T) stale modeling, queueing-mixture on-spend probabilities, and portable-SHA-256 low-end-node validation bounds.

## h. Raw benchmark output (verbatim)

`bench_shrincs_output.txt`:
```
=== OpenSSL SHA256_Transform (SHA-NI) ===
stateful depth=1 (548B)                impl=sha-ni comps=255  35372.6 ns/verify  sink=d750
stateful depth=5 (BXMSS d5)            impl=sha-ni comps=259  36520.8 ns/verify  sink=0374
stateful depth=255 (4619B)             impl=sha-ni comps=509  73943.4 ns/verify  sink=42d2
stateless c=0 x5 (min 467)             impl=sha-ni comps=467  64999.7 ns/verify  sink=292c
stateless c=240 x5 (mean-ish)          impl=sha-ni comps=1592  223989.9 ns/verify  sink=5111
stateless c=480 x5 (max 2792)          impl=sha-ni comps=2792  391953.1 ns/verify  sink=24c6
single compression (dependent)         impl=sha-ni 100.47 ns/compression
=== portable FIPS 180-4 ===
stateful depth=1 (548B)                impl=portable comps=255  127438.5 ns/verify  sink=d750
stateful depth=5 (BXMSS d5)            impl=portable comps=259  128212.5 ns/verify  sink=0374
stateful depth=255 (4619B)             impl=portable comps=509  265631.7 ns/verify  sink=42d2
stateless c=0 x5 (min 467)             impl=portable comps=467  243604.4 ns/verify  sink=292c
stateless c=240 x5 (mean-ish)          impl=portable comps=1592  824493.5 ns/verify  sink=5111
stateless c=480 x5 (max 2792)          impl=portable comps=2792  1405098.1 ns/verify  sink=24c6
single compression (dependent)         impl=portable 451.52 ns/compression
```

`bench_schnorr_output.txt` (3 runs; medians used): parse+verify 62,541 / 63,941 / 62,753 ns; verify-only 56,515 / 57,878 / 53,226 ns.

`bench_parallel_output.txt`:
```
threads=1 total_sigs=480 wall=0.188 s  392.1 us/sig-effective
threads=2 total_sigs=480 wall=0.133 s  277.5 us/sig-effective
threads=4 total_sigs=480 wall=0.123 s  255.4 us/sig-effective
```

`models_output.txt` and `models_addendum.txt`: full model tables (distribution, grinding, capacity, stale/selfish, joint τ(W,T), on-spend) — reproduced in the sections above; run `python3 models.py` to regenerate.
