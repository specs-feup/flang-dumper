#define SQUARE(x) ((x) * (x))
program preprocessed
  use iso_fortran_env, only: compiler_version
#include "included.inc"
#if defined(_OPENMP) && defined(__x86_64__) && defined(__linux__) && !defined(__PIC__)
  print *, _OPENMP, __flang_major__, __flang_minor__, __flang_patchlevel__, SQUARE(included)
#else
  this is an error
#endif
  print *, __FILE__, __LINE__, compiler_version()
end program
