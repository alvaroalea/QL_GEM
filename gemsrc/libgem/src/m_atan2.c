/* libgem: atan2() of <math.h> (see math.inc) */
#define M_ALL 0
#define M_atan2 1
/* (the static functions of math.inc would clash between modules: c68 makes them global) */
#define inf inf_atan2
#define trunc_ trunc_atan2
#define ksin ksin_atan2
#define kcos kcos_atan2
#define reduce reduce_atan2
#include "math.inc"
