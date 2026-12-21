/* libgem: log() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_log 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_log
#define trunc_ trunc_log
#define ksin ksin_log
#define kcos kcos_log
#define reduce reduce_log
#include "math.inc"
