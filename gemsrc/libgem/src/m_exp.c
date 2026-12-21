/* libgem: exp() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_exp 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_exp
#define trunc_ trunc_exp
#define ksin ksin_exp
#define kcos kcos_exp
#define reduce reduce_exp
#include "math.inc"
