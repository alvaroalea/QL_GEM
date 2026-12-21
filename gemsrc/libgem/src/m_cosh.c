/* libgem: cosh() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_cosh 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_cosh
#define trunc_ trunc_cosh
#define ksin ksin_cosh
#define kcos kcos_cosh
#define reduce reduce_cosh
#include "math.inc"
