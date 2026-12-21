/* libgem: sqrt() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_sqrt 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_sqrt
#define trunc_ trunc_sqrt
#define ksin ksin_sqrt
#define kcos kcos_sqrt
#define reduce reduce_sqrt
#include "math.inc"
