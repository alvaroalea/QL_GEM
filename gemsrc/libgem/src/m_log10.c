/* libgem: log10() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_log10 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_log10
#define trunc_ trunc_log10
#define ksin ksin_log10
#define kcos kcos_log10
#define reduce reduce_log10
#include "math.inc"
