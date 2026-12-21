/* libgem: pow() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_pow 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_pow
#define trunc_ trunc_pow
#define ksin ksin_pow
#define kcos kcos_pow
#define reduce reduce_pow
#include "math.inc"
