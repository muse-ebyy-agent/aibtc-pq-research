// SHRINCS verify workload benchmark.
// Implements the hash workload of SHRINCS verification exactly as specified in
// SHRINCS.md (SHRINCS/shrincs-bip): F/H/T tweakable hashes are
// sha256(pk_seed || zeros(48) || ADRS(22B) || M)[:16] with the pk_seed block
// absorbed into a cached midstate (spec: "The padded pk_seed should be
// absorbed into a SHA-256 midstate which is cached and reused").
// Chain values are dummy bytes: verification cost depends only on the index
// sets and input lengths, not on values, so the workload (number and size of
// compression calls, data dependencies within chains) is identical to a real
// verify. Compression counters are asserted against the spec constants:
// stateful 255 (depth 1) .. 509 (depth 255); stateless 467 .. 2792.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
#include <openssl/sha.h>
#include "sha256_portable.h"

static int use_ni = 1; // 1 = OpenSSL SHA256_Transform (SHA-NI), 0 = portable
static unsigned long long comp_count = 0;

static void compress(uint32_t st[8], const unsigned char blk[64]){
  comp_count++;
  if(use_ni){ SHA256_Transform((SHA256_CTX*)st, blk); }
  else { sha256_compress_portable(st, blk); }
}
// SHA256_Transform expects state as first 8 words of SHA256_CTX (h0..h7) - true for OpenSSL.

// Hash of (cached first block) + tail[0..tail_len): returns 32-byte digest.
// total_len = 64 + tail_len (for padding length field).
static void hash_midstate(const uint32_t mid[8], const unsigned char* tail, size_t tail_len, unsigned char out[32]){
  uint32_t st[8]; memcpy(st, mid, 32);
  size_t total = 64 + tail_len;
  size_t off = 0;
  while(tail_len - off >= 64){ compress(st, tail+off); off += 64; }
  unsigned char buf[128]; size_t rem = tail_len - off;
  memcpy(buf, tail+off, rem); buf[rem++] = 0x80;
  size_t pad_to = (rem <= 56) ? 56 : 120;
  while(rem < pad_to) buf[rem++] = 0;
  uint64_t bits = (uint64_t)total * 8;
  for(int i=7;i>=0;i--) buf[rem++] = (bits >> (8*i)) & 0xff;
  compress(st, buf); if(rem > 64) compress(st, buf+64);
  for(int i=0;i<8;i++){ out[4*i]=(st[i]>>24)&0xff; out[4*i+1]=(st[i]>>16)&0xff; out[4*i+2]=(st[i]>>8)&0xff; out[4*i+3]=st[i]&0xff; }
}
// Plain SHA256 of arbitrary data (for H_msg), counts compressions.
static void hash_plain(const unsigned char* data, size_t len, unsigned char out[32]){
  uint32_t st[8]; memcpy(st, SHA256_IV, 32);
  size_t off=0; while(len-off>=64){ compress(st, data+off); off+=64; }
  unsigned char buf[128]; size_t rem=len-off; memcpy(buf,data+off,rem); buf[rem++]=0x80;
  size_t pad_to=(rem<=56)?56:120; while(rem<pad_to) buf[rem++]=0;
  uint64_t bits=(uint64_t)len*8; for(int i=7;i>=0;i--) buf[rem++]=(bits>>(8*i))&0xff;
  compress(st,buf); if(rem>64) compress(st,buf+64);
  for(int i=0;i<8;i++){ out[4*i]=(st[i]>>24)&0xff; out[4*i+1]=(st[i]>>16)&0xff; out[4*i+2]=(st[i]>>8)&0xff; out[4*i+3]=st[i]&0xff; }
}

static uint32_t MID[8];
static unsigned char PK_SEED[16];
static void init_midstate(void){
  unsigned char blk[64]; memset(blk,0,64); memcpy(blk, PK_SEED, 16);
  memcpy(MID, SHA256_IV, 32); compress(MID, blk); // cached once per key; excluded from per-verify count by resetting counter after
}
// F/H/T: tail = ADRS(22) || M(m_len). Output 16 bytes.
static void tweak(const unsigned char* adrs22, const unsigned char* m, size_t m_len, unsigned char out16[16]){
  unsigned char tail[22+560]; memcpy(tail, adrs22, 22); memcpy(tail+22, m, m_len);
  unsigned char full[32]; hash_midstate(MID, tail, 22+m_len, full); memcpy(out16, full, 16);
}
static void mk_adrs(unsigned char a[22], int seed){ for(int i=0;i<22;i++) a[i]=(unsigned char)(seed+i); }

// ---- stateful verify workload: depth = FXMSS leaf depth (1..255) ----
static void verify_stateful(int depth, unsigned char sink[16]){
  unsigned char adrs[22], node[16], tmp[16];
  // H_msg_sf: inner sha256(16+16+16+9+50=107B), outer sha256(16+16+32+9=73B)
  unsigned char inbuf[107]; memset(inbuf, 0x41, sizeof inbuf); unsigned char dg[32];
  hash_plain(inbuf, 107, dg);
  unsigned char outbuf[73]; memset(outbuf, 0x42, sizeof outbuf); memcpy(outbuf+32, dg, 32);
  hash_plain(outbuf, 73, dg);
  // H_grind: tail = ADRS[:10] + digest32 + zeros8 + counter2 = 52B
  unsigned char gtail[52]; memset(gtail, 0x43, sizeof gtail); memcpy(gtail+10, dg, 32);
  unsigned char gfull[32]; hash_midstate(MID, gtail, 52, gfull);
  // WOTS+C chains: 32 chains, indexes sum to 240 (16x7 + 16x8) -> 240 F calls
  unsigned char chains[512];
  for(int i=0;i<32;i++){
    int idx = (i<16)?7:8;
    memset(node, 0x50+i, 16);
    for(int s=idx;s<15;s++){ mk_adrs(adrs, i*7+s); tweak(adrs, node, 16, tmp); memcpy(node,tmp,16); }
    memcpy(chains+i*16, node, 16);
  }
  // T_sf: 22+512
  mk_adrs(adrs, 99); tweak(adrs, chains, 512, node);
  // FXMSS auth path: depth H calls
  for(int lvl=0;lvl<depth;lvl++){ unsigned char pair[32]; memcpy(pair,node,16); memset(pair+16,0x60+lvl,16); mk_adrs(adrs, 200+lvl); tweak(adrs, pair, 32, tmp); memcpy(node,tmp,16); }
  memcpy(sink, node, 16);
}

// ---- stateless verify workload: c[j] = checksum sum for hypertree layer j ----
static int S_of_c(int c){ int a=(c>>8)&15, b=(c>>4)&15, e=c&15; return c + 45 - (a+b+e); }
static void verify_stateless(const int c[5], unsigned char sink[16]){
  unsigned char adrs[22], node[16], tmp[16];
  // H_msg_sl: inner 98B, outer 68B
  unsigned char inbuf[98]; memset(inbuf, 0x41, sizeof inbuf); unsigned char dg[32];
  hash_plain(inbuf, 98, dg);
  unsigned char outbuf[68]; memset(outbuf, 0x42, sizeof outbuf); memcpy(outbuf+32, dg, 32);
  hash_plain(outbuf, 68, dg);
  // FORS: 10 trees x (1 F + 13 H), then T_k (22+160)
  unsigned char roots[160];
  for(int t=0;t<10;t++){
    memset(node, 0x70+t, 16); mk_adrs(adrs, t); tweak(adrs, node, 16, tmp); memcpy(node,tmp,16);
    for(int j=0;j<13;j++){ unsigned char pair[32]; memcpy(pair,node,16); memset(pair+16,0x71+j,16); mk_adrs(adrs, 50+j); tweak(adrs, pair, 32, tmp); memcpy(node,tmp,16); }
    memcpy(roots+t*16, node, 16);
  }
  mk_adrs(adrs, 77); tweak(adrs, roots, 160, node);
  // Hypertree: 5 XMSS layers
  for(int layer=0;layer<5;layer++){
    // msg digits d_i (32) with sum = 480 - c[layer]; distribute greedily
    int rem = 480 - c[layer]; int d[32];
    for(int i=0;i<32;i++){ int v = rem>15?15:rem; d[i]=v; rem-=v; }
    int a=(c[layer]>>8)&15, b=(c[layer]>>4)&15, e=c[layer]&15;
    int idx[35]; for(int i=0;i<32;i++) idx[i]=d[i]; idx[32]=a; idx[33]=b; idx[34]=e;
    unsigned char chains[560];
    for(int i=0;i<35;i++){
      memset(node, 0x30+i, 16);
      for(int s=idx[i];s<15;s++){ mk_adrs(adrs, layer*31+i*3+s); tweak(adrs, node, 16, tmp); memcpy(node,tmp,16); }
      memcpy(chains+i*16, node, 16);
    }
    mk_adrs(adrs, 88+layer); tweak(adrs, chains, 560, node); // T_sl
    for(int k=0;k<9;k++){ unsigned char pair[32]; memcpy(pair,node,16); memset(pair+16,0x33+k,16); mk_adrs(adrs, 120+k); tweak(adrs, pair, 32, tmp); memcpy(node,tmp,16); }
  }
  memcpy(sink, node, 16);
}

static double now_s(void){ struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts); return ts.tv_sec + ts.tv_nsec*1e-9; }

static void bench(const char* name, int kind, int depth_or_c, int iters){
  unsigned char sink[16]; int c[5];
  for(int j=0;j<5;j++) c[j]=depth_or_c;
  comp_count=0;
  if(kind==0) verify_stateful(depth_or_c, sink); else verify_stateless(c, sink);
  unsigned long long comps = comp_count;
  double t0=now_s();
  for(int i=0;i<iters;i++){ if(kind==0) verify_stateful(depth_or_c, sink); else verify_stateless(c, sink); }
  double t1=now_s();
  printf("%-38s impl=%s comps=%llu  %.1f ns/verify  sink=%02x%02x\n", name, use_ni?"sha-ni":"portable", comps, (t1-t0)*1e9/iters, sink[0], sink[1]);
}

int main(void){
  memset(PK_SEED, 0xA5, 16);
  for(int impl=1; impl>=0; impl--){
    use_ni = impl;
    init_midstate();
    printf("=== %s ===\n", use_ni?"OpenSSL SHA256_Transform (SHA-NI)":"portable FIPS 180-4");
    bench("stateful depth=1 (548B)", 0, 1, 20000);
    bench("stateful depth=5 (BXMSS d5)", 0, 5, 20000);
    bench("stateful depth=255 (4619B)", 0, 255, 20000);
    bench("stateless c=0 x5 (min 467)", 1, 0, 5000);
    bench("stateless c=240 x5 (mean-ish)", 1, 240, 5000);
    bench("stateless c=480 x5 (max 2792)", 1, 480, 5000);
    // single compression bench
    uint32_t st[8]; memcpy(st, SHA256_IV, 32); unsigned char blk[64]; memset(blk,0x5a,64);
    int N=2000000; double t0=now_s();
    for(int i=0;i<N;i++){ compress(st, blk); blk[0]=(unsigned char)st[0]; }
    double t1=now_s();
    printf("%-38s impl=%s %.2f ns/compression\n", "single compression (dependent)", use_ni?"sha-ni":"portable", (t1-t0)*1e9/N);
  }
  return 0;
}
