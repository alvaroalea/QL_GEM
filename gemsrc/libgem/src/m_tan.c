/* libgem: tan() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_tan 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_tan
#define trunc_ trunc_tan
#define ksin ksin_tan
#define kcos kcos_tan
#define reduce reduce_tan
#include "math.inc"
