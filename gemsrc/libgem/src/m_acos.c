/* libgem: acos() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_acos 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_acos
#define trunc_ trunc_acos
#define ksin ksin_acos
#define kcos kcos_acos
#define reduce reduce_acos
#include "math.inc"
