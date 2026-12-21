/* libgem: asin() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_asin 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_asin
#define trunc_ trunc_asin
#define ksin ksin_asin
#define kcos kcos_asin
#define reduce reduce_asin
#include "math.inc"
