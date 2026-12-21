/* libgem: ceil() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_ceil 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_ceil
#define trunc_ trunc_ceil
#define ksin ksin_ceil
#define kcos kcos_ceil
#define reduce reduce_ceil
#include "math.inc"
