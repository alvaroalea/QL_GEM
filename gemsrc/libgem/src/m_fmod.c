/* libgem: fmod() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_fmod 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_fmod
#define trunc_ trunc_fmod
#define ksin ksin_fmod
#define kcos kcos_fmod
#define reduce reduce_fmod
#include "math.inc"
