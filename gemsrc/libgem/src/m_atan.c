/* libgem: atan() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_atan 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_atan
#define trunc_ trunc_atan
#define ksin ksin_atan
#define kcos kcos_atan
#define reduce reduce_atan
#include "math.inc"
