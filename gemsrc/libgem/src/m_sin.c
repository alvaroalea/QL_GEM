/* libgem: sin() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_sin 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_sin
#define trunc_ trunc_sin
#define ksin ksin_sin
#define kcos kcos_sin
#define reduce reduce_sin
#include "math.inc"
