/* libgem: modf() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_modf 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_modf
#define trunc_ trunc_modf
#define ksin ksin_modf
#define kcos kcos_modf
#define reduce reduce_modf
#include "math.inc"
