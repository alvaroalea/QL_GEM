/* libgem: floor() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_floor 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_floor
#define trunc_ trunc_floor
#define ksin ksin_floor
#define kcos kcos_floor
#define reduce reduce_floor
#include "math.inc"
