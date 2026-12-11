// BIP-340 Schnorr verify benchmark with libsecp256k1 (schnorrsig module).
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
#include <secp256k1.h>
#include <secp256k1_schnorrsig.h>
#include <secp256k1_extrakeys.h>
static double now_s(void){ struct timespec ts; clock_gettime(CLOCK_MONOTONIC,&ts); return ts.tv_sec+ts.tv_nsec*1e-9; }
int main(void){
  secp256k1_context* ctx = secp256k1_context_create(SECP256K1_CONTEXT_SIGN|SECP256K1_CONTEXT_VERIFY);
  unsigned char seckey[32]={0}; seckey[31]=7;
  secp256k1_keypair kp; if(!secp256k1_keypair_create(ctx,&kp,seckey)){printf("keypair fail\n");return 1;}
  secp256k1_xonly_pubkey xpk; secp256k1_keypair_xonly_pub(ctx,&xpk,NULL,&kp);
  unsigned char pk32[32]; secp256k1_xonly_pubkey_serialize(ctx,pk32,&xpk);
  unsigned char msg[32]; memset(msg,0x11,32);
  unsigned char sig[64]; unsigned char aux[32]={0};
  if(!secp256k1_schnorrsig_sign32(ctx,sig,msg,&kp,aux)){printf("sign fail\n");return 1;}
  if(!secp256k1_schnorrsig_verify(ctx,sig,msg,32,&xpk)){printf("verify fail\n");return 1;}
  int N=200000; volatile int ok=0;
  double t0=now_s(); for(int i=0;i<N;i++) ok+=secp256k1_schnorrsig_verify(ctx,sig,msg,32,&xpk); double t1=now_s();
  printf("schnorr verify (parsed pubkey): %.1f ns/verify ok=%d\n",(t1-t0)*1e9/N,ok);
  t0=now_s(); ok=0;
  for(int i=0;i<N;i++){ secp256k1_xonly_pubkey p; secp256k1_xonly_pubkey_parse(ctx,&p,pk32); ok+=secp256k1_schnorrsig_verify(ctx,sig,msg,32,&p); }
  t1=now_s();
  printf("schnorr parse+verify: %.1f ns/verify ok=%d\n",(t1-t0)*1e9/N,ok);
  return 0;
}
