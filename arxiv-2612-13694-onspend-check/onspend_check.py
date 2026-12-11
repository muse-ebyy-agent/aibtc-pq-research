"""Independent rederivation for arXiv 2612.13694 (Khattar et al.) - stdlib only."""
import math, random, json, urllib.request

def P(t,T=600.0): return math.exp(-t/T)
def Pk(t,k,T=600.0):
    L=t/T
    return math.exp(-L)*sum(L**j/math.factorial(j) for j in range(k))

print("== (a) WPA arithmetic ==")
C_PA=1_200_000; C_WPA=3*2**16+C_PA
print(f"C_WPA = 3*2^16 + 1,200,000 = {C_WPA:,} Toffoli")
for tau in (15,):
    print(f"  x {tau} us = {C_WPA*tau/1e6:.4f} s  (paper rounds C_WPA to 1.40e6 -> {1.40e6*tau/1e6:.2f} s)")
print(f"13 machines: ceil((256-48)/16) = {math.ceil(208/16)} ; pre-key windows ceil(269/16)={math.ceil(269/16)}")
print(f"37 machines: 37*(16+1) = {37*17} fleet WPAs; cloned <=41 (17 pre + 13 post + 11 PA)")
print(f"single-machine post-key: 13 WPA x {C_WPA*15/1e6:.2f}s = {13*C_WPA*15/1e6:.1f}s ; 14 WPA = {14*C_WPA*15/1e6:.1f}s")

print("\n== (b) Table 1 reproduction P=exp(-t/T) ==")
rows=[("BTC/BCH",600,61.4,96.6),("LTC",150,14.2,87.0),("ZEC",75,2.0,75.7),("DOGE",60,0.8,70.6)]
for name,T,p1,p2 in rows:
    print(f"{name:8s} T={T:4d}  t=292.6 -> {100*P(292.6,T):5.2f}% (paper {p1}) | t=20.95 -> {100*P(20.95,T):5.2f}% (paper {p2})")
print(f"ETH check: exp(-21/12)={100*P(21,12):.1f}% vs paper 9.8% (empirical, different model - confirmed mismatch is intentional)")
print(f"BTC t=272.3 (13 WPA, paper's own single-machine): {100*P(272.3):.2f}%  vs headline baseline 61.4% (14 WPA)")

print("\n== (b) sensitivity: recovery time t (BTC, T=600) ==")
for t in (5,10,21,30,60,120,210,272,293,416,600,900,2100):
    print(f"  t={t:5d}s  P={100*P(t):7.3f}%")
print(f"  50% threshold t* = T ln2 = {600*math.log(2):.1f}s = {600*math.log(2)/20.95:.1f} WPAs")

print("\n== (b) confirmation wait: Erlang-k (victim confirms in k-th block) ==")
for t in (21,272,2100):
    print(f"  t={t}s: " + "  ".join(f"k={k}:{100*Pk(t,k):.3f}%" for k in (1,2,3,4,6)))

print("\n== (b) RBF game ==")
# Victim RBF moves inclusion from block k to block 1 at best; attacker with key can bid up to ~100% of UTXO value.
# Gain to attacker from one extra block of delay (victim fails to bump / attacker bumps own tx into same block):
for t in (21,60,272):
    print(f"  t={t}s: P(k=1)={100*Pk(t,1):.2f}%  P(k=2)={100*Pk(t,2):.2f}%  attacker gain from +1 block = {100*(Pk(t,2)-Pk(t,1)):+.2f} pp")
# Fee floor: attacker tx ~150 vB; at 2 sat/vB fastest fee (live 2026-12-11) cost 300 sats; break-even UTXO for 50% fee burn:
print("  Attacker inclusion cost at 2 sat/vB x 150 vB = 300 sats; victim RBF must outbid attacker's bid capped by UTXO value -> RBF cannot zero the window.")

print("\n== (b) reaction-time sweep: t_WPA = 1,396,608 x tau (tau = us/Toffoli) ==")
for tau in (5,10,15,30,63,100,150,199,300):
    t1=C_WPA*tau/1e6
    print(f"  tau={tau:4d}us  fleet(1 WPA) t={t1:7.1f}s P={100*P(t1):6.2f}% | single(13 WPA) t={13*t1:8.1f}s P={100*P(13*t1):6.3f}%")
print(f"  fleet stays >=50% until tau = {600*math.log(2)/C_WPA*1e6:.1f} us; single-machine until {600*math.log(2)/(13*C_WPA)*1e6:.1f} us")

print("\n== (b) serial throughput + multisig (one fleet, keys attacked sequentially) ==")
t=20.95
for m in (1,2,3,5):
    print(f"  m={m} keys sequential: t_eff={m*t:.1f}s  P={100*P(m*t):.2f}%")
print(f"  keys per mean block window (serial): floor(600/21)={600//21}; per day at 144 blocks: ~{144*600//21:,} key-recoveries max if every window fully used (upper bound, ignores inclusion race)")

print("\n== (b) Monte Carlo validation (Poisson blocks, seed 42, N=200k) ==")
random.seed(42)
for t in (21,272):
    wins=sum(1 for _ in range(200000) if random.expovariate(1/600.0)>t)
    print(f"  t={t}s: MC {100*wins/200000:.2f}% vs analytic {100*P(t):.2f}%")

print("\n== (c) live mempool snapshot (mempool.space) ==")
try:
    tip=urllib.request.urlopen("https://mempool.space/api/blocks/tip/height",timeout=15).read().decode()
    mp=json.loads(urllib.request.urlopen("https://mempool.space/api/mempool",timeout=15).read())
    fees=json.loads(urllib.request.urlopen("https://mempool.space/api/v1/fees/recommended",timeout=15).read())
    print(f"  tip height={tip}  mempool txs={mp['count']:,}  vsize={mp['vsize']:,} vB (~{mp['vsize']/1e6:.1f} blocks at 1M vB/block)  fees={fees}")
    hist=mp['fee_histogram']
    tot=sum(v for _,v in hist); below=sum(v for f,v in hist if f<2.0)
    print(f"  vB below 2 sat/vB (fastestFee): {100*below/tot:.1f}% of mempool vB -> most queued txs wait >=2 blocks: P(k>=2) regime applies")
except Exception as e:
    print("  live fetch failed:",e)

print("\n== (f) logical-error budget ==")
ops=1457*C_WPA  # logical qubit-cycles proxy per WPA (qubits x Toffoli steps)
print(f"  per WPA: 1457 logical qubits x {C_WPA:,} Toffoli = {ops:.3e} qubit-steps; 1% failure budget -> eps_L <= {0.01/ops:.2e} per step")
print(f"  Willow d=7 logical error/cycle 1.43e-3 -> gap = {1.43e-3/(0.01/ops):.1e}x (order-of-magnitude, cycle != Toffoli step; stated as proxy)")
