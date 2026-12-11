#!/usr/bin/env python3
"""Models for SHRINCS-era capacity tradeoffs. Inputs: measured times from
bench_shrincs.c / bench_schnorr.c on this machine (medians, 2026-12-11)."""
import math, json
from math import exp, log, ceil, floor

# ---- measured (medians of runs recorded in *_output.txt) ----
M = dict(
  schnorr_parse_verify_ns=62753, schnorr_verify_ns=56515,
  comp_sha_ni_ns=100.5, comp_portable_ns=465.0,
  sf_d1_ns=35247, sf_d5_ns=36521, sf_d255_ns=73943,
  sl_min_ns=65000, sl_mean_ns=223990, sl_max_ns=395034,
  sf_d1_port_ns=127439, sl_max_port_ns=1405098,
)
def S(c): return c + 45 - ((c>>8)&15) - ((c>>4)&15) - (c&15)

# ---- exact distribution of stateless verify compressions ----
# c = sum of 32 iid U{0..15}; T = 242 + sum_{j=1..5} S(c_j)
def conv(a,b):
    out=[0.0]*(len(a)+len(b)-1)
    for i,x in enumerate(a):
        if x==0: continue
        for j,y in enumerate(b): out[i+j]+=x*y
    return out
pc=[0.0]*481
d=[1/16]*16; cur=[1.0]
for _ in range(32): cur=conv(cur,d)
for i,p in enumerate(cur): pc[i]=p
ps={}
for c in range(481): ps[S(c)]=ps.get(S(c),0)+pc[c]
svals=sorted(ps); psv=[ps[s] for s in svals]
# distribution of sum of 5 S: convolve over support
dist={0:1.0}
for _ in range(5):
    nd={}
    for v,p in dist.items():
        for s in svals: nd[v+s]=nd.get(v+s,0)+p*ps[s]
    dist=nd
Tdist={242+v:p for v,p in dist.items()}
mean=sum(t*p for t,p in Tdist.items()); var=sum(p*(t-mean)**2 for t,p in Tdist.items())
def quantile(q):
    acc=0
    for t in sorted(Tdist):
        acc+=Tdist[t]
        if acc>=q: return t
def p_ge(x): return sum(p for t,p in Tdist.items() if t>=x)
def exp_max_T(N):  # E[max of N iid draws]
    ts=sorted(Tdist); cdf=0; prev=0; em=0
    for t in ts:
        cdf+=Tdist[t]; em+=t*(cdf**N-prev**N); prev=cdf
    return em
def exp_max_S(N):
    cdf=0; prev=0; em=0
    for s in svals:
        cdf+=ps[s]; em+=s*(cdf**N-prev**N); prev=cdf
    return em
print("== stateless verify compression distribution ==")
print(f"S(c): min {min(svals)} max {max(svals)} mean {sum(s*ps[s] for s in svals):.2f}")
print(f"T: mean {mean:.1f} sd {var**0.5:.1f} min {min(Tdist)} max {max(Tdist)}")
for q in (0.5,0.9,0.99,0.999,0.9999): print(f"  q{q}: {quantile(q)}")
for x in (1800,2000,2200,2400,2600,2792): print(f"  P(T>={x}) = {p_ge(x):.3e}")
SIGN_COMPS=1707229  # spec avg stateless sign compressions
print("valid-sig grinding (per-attempt cost = full sign, spec avg):")
for label,budget in [("1 CPU-hour @10M comp/s",3.6e10),("1 GPU-hour @1 comp/ns",3.6e12),("1 GPU-day @1 comp/ns",8.64e13),("2^50 comps",2**50)]:
    N=budget/SIGN_COMPS
    print(f"  {label}: attempts={N:.3e}  E[max T]={exp_max_T(N):.0f}")
print("invalid-sig grinding (per-layer independent; attempt ~17 comps FORS / ~300 comps XMSS layer):")
for label,budget in [("1e9 comps",1e9),("1e12 comps",1e12),("1 GPU-hour 3.6e12",3.6e12)]:
    n_layer=budget/300
    tot=242+5*exp_max_S(n_layer)
    print(f"  {label}: attempts/layer={n_layer:.3e}  E[max S]/layer={exp_max_S(n_layer):.0f}  E[T]={tot:.0f}")

# ---- payment model (1-in-2-out) ----
# non-witness: 4 ver +1 vin_ct +41 vin +1 vout_ct +86 vouts +4 locktime = 137
NW=137
def payment(sig_bytes, script_path=True):
    if not script_path:  # taproot keypath: witness = count1 + len1 + 64
        wit=1+1+64; wu=4*NW+2+wit; by= NW+2+wit
    else:
        sig_item=(3 if sig_bytes>252 else 1)+sig_bytes
        wit=1+sig_item+51+34  # count + sig + script item(1+50) + control item(1+33)
        wu=4*NW+2+wit; by=NW+2+wit
    return wu, by
pay={}
pay['taproot']=payment(64,False)
pay['sf548']=payment(548); pay['sf612_d5']=payment(612); pay['sf4619']=payment(4619); pay['sl5777']=payment(5777)
print("\n== payment sizes ==")
for k,(wu,by) in pay.items(): print(f"  {k}: {wu} WU ({wu/4:.2f} vB), {by} serialized B")

BLOCKS_YR=365.25*24*6
verify_ns={'sf548':M['sf_d1_ns'],'sf612_d5':M['sf_d5_ns'],'sf4619':M['sf_d255_ns'],'sl5777_mean':M['sl_mean_ns'],'sl5777_max':M['sl_max_ns']}
def mix_stats(W, mix):
    # mix: dict paykey->share of payments
    wu_avg=sum(pay[k][0]*s for k,s in mix.items())
    by_avg=sum(pay[k][1]*s for k,s in mix.items())
    n=floor(W/wu_avg)
    bytes_block=n*by_avg+80  # + header approx (coinbase ignored, stated)
    return n, bytes_block
mixes={'all_stateful548':{'sf548':1.0},'all_stateless':{'sl5777':1.0},'50/50':{'sf548':0.5,'sl5777':0.5}}
print("\n== bigger blocks ==")
rows=[]
for W in (4_000_000,8_000_000,42_000_000):
    for mn,mx in mixes.items():
        n,bb=mix_stats(W,mx)
        tps=n/600; gb_yr=bb*BLOCKS_YR/1e9; mb_mo=bb*BLOCKS_YR/12/1e6
        # validation: mean-case and worst-case (stateful depth255 / stateless max)
        def vtime(worst):
            tot=0
            for k,s in mx.items():
                if k=='sf548': t=verify_ns['sf4619'] if worst else verify_ns['sf548']
                else: t=verify_ns['sl5777_max'] if worst else verify_ns['sl5777_mean']
                tot+=n*s*t
            return tot/1e9
        dl_100=bb*8/100e6; dl_25=bb*8/25e6
        sync_yr_h=max(gb_yr*1e9*8/100e6, vtime(False)*BLOCKS_YR)/3600
        rows.append((W,mn,n,tps,bb/1e6,gb_yr,mb_mo,vtime(False),vtime(True),dl_25,sync_yr_h))
        print(f"W={W/1e6:.0f}M {mn:18s} pays={n:6d} tps={tps:5.2f} blockMB={bb/1e6:6.2f} GB/yr={gb_yr:7.1f} MB/mo={mb_mo:6.0f} valid_mean={vtime(False):.2f}s valid_worst={vtime(True):.2f}s dl@25Mbps={dl_25:.1f}s sync1yr@100Mbps={sync_yr_h:.1f}h")
# weight needed to restore today's taproot payment count
n_today=floor(4_000_000/pay['taproot'][0])
print(f"\ntoday taproot payments/block={n_today}")
for mn,mx in mixes.items():
    wu_avg=sum(pay[k][0]*s for k,s in mx.items())
    print(f"  {mn}: WU to restore = {n_today*wu_avg/1e6:.2f}M")
print(f"  sf4619: {n_today*pay['sf4619'][0]/1e6:.2f}M")

# ---- sigop / adversarial validation frontier ----
print("\n== validation DoS frontier (per-WU) ==")
# BIP342: budget = 50 + witness bytes; each CHECKSIG costs 50 -> max sigs per input ~ (50+wit)/50.
# Witness-minimal tapscript input packing many CHECKSIGADD: each sig 64B + pubkey in script 33B...
# Upper bound: sigs per WU <= ~1/50 per witness byte (budget) -> per 4M WU block: ~80000 sigs (matches legacy 80k weighted sigops scale)
for W in (4_000_000,8_000_000,42_000_000):
    max_schnorr=W//50
    t=max_schnorr*M['schnorr_parse_verify_ns']/1e9
    print(f"  W={W/1e6:.0f}M: max Schnorr checks by BIP342 budget ~{max_schnorr}, serial time {t:.1f}s")
# per-WU verify cost
print(f"  Schnorr: {M['schnorr_parse_verify_ns']/50:.0f} ns/WU at budget bound (50 WU/sig)")
print(f"  SHRINCS sf548: {M['sf_d1_ns']/pay['sf548'][0]:.1f} ns/WU (whole-tx weight); per sig-byte {M['sf_d1_ns']/548:.1f} ns/B")
print(f"  SHRINCS sl max: {M['sl_max_ns']/pay['sl5777'][0]:.1f} ns/WU; per sig-byte {M['sl_max_ns']/5777:.1f} ns/B")
print(f"  SHRINCS sl mean: {M['sl_mean_ns']/pay['sl5777'][0]:.1f} ns/WU")
print(f"  Schnorr per sig-byte: {M['schnorr_parse_verify_ns']/64:.0f} ns/B")
print(f"  kappa sha-ni (parse+verify/comp): {M['schnorr_parse_verify_ns']/M['comp_sha_ni_ns']:.0f}; portable: {M['schnorr_parse_verify_ns']/M['comp_portable_ns']:.0f}")
print(f"  per-byte ratio sf sha-ni: {(M['schnorr_parse_verify_ns']/64)/(M['sf_d1_ns']/548):.1f}x; sl-max: {(M['schnorr_parse_verify_ns']/64)/(M['sl_max_ns']/5777):.1f}x")
print(f"  per-byte ratio sf portable: {(M['schnorr_parse_verify_ns']/64)/(M['sf_d1_port_ns']/548):.1f}x; sl-max portable: {(M['schnorr_parse_verify_ns']/64)/(M['sl_max_port_ns']/5777):.1f}x")
# kappa threshold for 6x: need kappa > 6 * (comps/byte)*64
for name,comps,by in [('sf548',255,548),('sf4619',509,4619),('sl-max',2792,5777),('sl-mean',mean,5777)]:
    print(f"  6x threshold kappa for {name}: > {6*comps/by*64:.0f}")

# ---- shorter intervals: stale, selfish, data ----
print("\n== intervals ==")
# pooled stale 2024-2026 (ex BIP110 branch): 49+93+56 of 53473+53082+48813
r_obs=(49+93+56)/(53473+53082+48813); tau=-600*log(1-r_obs)
print(f"pooled stale rate 2024-26: {r_obs*100:.3f}% -> tau_eff={tau:.2f}s")
for T in (600,300,120,60):
    for tname,tv in [('tau_obs',tau),('tau=2.5s(p90 KIT)',2.5),('tau=5s(stress)',5.0)]:
        r=1-exp(-tv/T)
        print(f"  T={T:3d}s {tname:18s} stale={r*100:.2f}%  races/yr={r*365.25*86400/T:.0f}")
# selfish threshold with honest-stale disadvantage: alpha_eff = a/(a+(1-a)(1-r)) = 0.25 (gamma=0.5)
for T in (600,300,120,60):
    r=1-exp(-tau/T)
    a_star=0.25*(1-r)/(1-0.25*r)
    r5=1-exp(-5.0/T); a5=0.25*(1-r5)/(1-0.25*r5)
    print(f"  T={T:3d}s selfish threshold gamma=0.5: {a_star*100:.2f}% (tau_obs), {a5*100:.2f}% (tau=5s); gamma=0: {100/3*(1-r)/(1-r/3):.2f}%")
# passive advantage: stale prob of miner with share h (0xB10C model): P_stale(h) approx (1-exp(-(1-h)tau/T))*(1-h) + ... use revenue share approx: share_eff = h(1-Ps(h))/sum
def p_stale(h,tv,T):
    # Before: other found block within tau before us, then next block not ours
    p_before=(1-exp(-(1-h)*tv/T))*(1-h)
    # After: other finds block within tau after us, then following block is theirs (approx (1-h)^2 * (1-exp(-(1-h)tv/T)))? use 0xB10C simplified: P_after=(1-exp(-(1-h)*tv/T))*(1-h)^2 /(?) -> approximate with (1-h)^2 factor
    p_after=(1-exp(-(1-h)*tv/T))*(1-h)**2
    return p_before+p_after
for T in (600,60):
    for h in (0.01,0.05,0.20,0.40):
        ps=p_stale(h,tau,T)
        # network avg stale for small miners ~ p_stale(0)
        ps0=p_stale(0.0,tau,T)
        gain=(1-ps)/(1-ps0)
        print(f"  T={T} pool h={h:.0%}: stale={ps*100:.2f}% vs small-miner {ps0*100:.2f}% -> revenue factor {gain:.4f} (+{(gain-1)*100:.2f}pp relative)")
# extra data/yr at 4M WU
for T in (600,300,120,60):
    bpy=365.25*86400/T
    print(f"  T={T:3d}s blocks/yr={bpy:.0f} headers={bpy*80/1e6:.1f} MB/yr; full 4M blocks (sf mix ~3.26MB) -> {bpy*3.26e6/1e9:.0f} GB/yr")

# joint: tau grows with block bytes (transfer at link rate) + validation
print("\n== joint stale: tau(W,T) = tau0 + bytes/link + valid_time ==")
for W in (4_000_000,8_000_000,42_000_000):
    for mn,mx in mixes.items():
        n,bb=mix_stats(W,mx)
        vt=sum(n*s*(verify_ns['sf548'] if k=='sf548' else verify_ns['sl5777_mean']) for k,s in mx.items())/1e9
        for link in (25e6,100e6):
            tv=0.3+bb*8/link+vt*0.5  # 0.3s base relay + transfer + half validation (compact-block reconstruction overlaps)
            r600=1-exp(-tv/600)
            print(f"  W={W/1e6:.0f}M {mn:18s} link={link/1e6:.0f}Mbps tau={tv:.2f}s stale@600s={r600*100:.2f}% stale@60s={(1-exp(-tv/60))*100:.2f}%")

# ---- on-spend ----
print("\n== on-spend Poisson ==")
for t in (21,292):
    for T in (600,300,120,60):
        p1=exp(-t/T); p2=exp(-t/T)*(1+t/T)
        print(f"  t={t:3d}s T={T:3d}s next={p1*100:.2f}% second={p2*100:.2f}%")
for target in (0.5,0.1,0.01):
    print(f"  T for P_next(21s)<{target}: {21/-log(target):.1f}s ; for 292s: {292/-log(target):.0f}s")
for dtau in (1,5):
    print(f"  t=21+{dtau}s relay, T=60: next={exp(-(21+dtau)/60)*100:.1f}%")
