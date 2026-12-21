/* libgem: tanh() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_tanh 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_tanh
#define trunc_ trunc_tanh
#define ksin ksin_tanh
#define kcos kcos_tanh
#define reduce reduce_tanh
#include "math.inc"
