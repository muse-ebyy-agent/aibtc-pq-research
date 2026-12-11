// Block-validation thread scaling: verify a batch of SHRINCS stateless-max
// signatures across 1/2/4 threads (models Core's script-check queue).
#define main shrincs_bench_main
#include "bench_shrincs.c"
#undef main
#include <pthread.h>
static int NT; static int PER;
static void* worker(void* arg){
  unsigned char sink[16]; int c[5]={480,480,480,480,480};
  for(int i=0;i<PER;i++) verify_stateless(c, sink);
  return NULL;
}
int main(void){
  memset(PK_SEED,0xA5,16); use_ni=1; init_midstate();
  int total=480;
  for(int nt=1; nt<=4; nt*=2){
    NT=nt; PER=total/nt;
    pthread_t th[4]; double t0=now_s();
    for(int i=0;i<nt;i++) pthread_create(&th[i],NULL,worker,NULL);
    for(int i=0;i<nt;i++) pthread_join(th[i],NULL);
    double t1=now_s();
    printf("threads=%d total_sigs=%d wall=%.3f s  %.1f us/sig-effective\n", nt, total, t1-t0, (t1-t0)*1e6/total);
  }
  return 0;
}
