/* libgem: frexp() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_frexp 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_frexp
#define trunc_ trunc_frexp
#define ksin ksin_frexp
#define kcos kcos_frexp
#define reduce reduce_frexp
#include "math.inc"
