/* libgem: fabs() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_fabs 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_fabs
#define trunc_ trunc_fabs
#define ksin ksin_fabs
#define kcos kcos_fabs
#define reduce reduce_fabs
#include "math.inc"
