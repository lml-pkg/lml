// Optional Linux host tool; not part of any package or compiler binary.
#ifndef LML_MICROBENCH_H
#define LML_MICROBENCH_H
#include <stddef.h>
#include <stdint.h>

struct kernel {
  const char *name;
  size_t calls;
  double (*run)(size_t count);
};
extern const struct kernel kernels[];
extern const size_t num_kernels;
extern int check_results(void);
#endif
