/* libgem: sinh() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_sinh 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_sinh
#define trunc_ trunc_sinh
#define ksin ksin_sinh
#define kcos kcos_sinh
#define reduce reduce_sinh
#include "math.inc"
