/* libgem: cos() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_cos 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_cos
#define trunc_ trunc_cos
#define ksin ksin_cos
#define kcos kcos_cos
#define reduce reduce_cos
#include "math.inc"
