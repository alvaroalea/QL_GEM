/* libgem: ldexp() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_ldexp 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_ldexp
#define trunc_ trunc_ldexp
#define ksin ksin_ldexp
#define kcos kcos_ldexp
#define reduce reduce_ldexp
#include "math.inc"
