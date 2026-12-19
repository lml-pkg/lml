// Linux host-side throughput harness. There is no automatic CPU selection.
#define _GNU_SOURCE
#include "microbench.h"
#include <errno.h>
#include <inttypes.h>
#include <math.h>
#include <pthread.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define ROUNDS 7
static pthread_barrier_t phase;
struct worker {
  unsigned cpu;
  uint64_t start, stop;
  double sum;
};
static struct worker workers[CPU_SETSIZE];
static unsigned nworkers;
static const char *phase_name = "startup";

static void fail(const char *what) {
  fprintf(stderr, "%s: %s\n", phase_name, what);
  exit(1);
}
static void check(int status) {
  if (status)
    fail(strerror(status));
}
static uint64_t now(void) {
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC_RAW, &t))
    fail(strerror(errno));
  return (uint64_t)t.tv_sec * 1000000000u + t.tv_nsec;
}
static void sync_workers(void) {
  int rc = pthread_barrier_wait(&phase);
  if (rc != PTHREAD_BARRIER_SERIAL_THREAD)
    check(rc);
}
static void *run(void *arg) {
  struct worker *w = arg;
  cpu_set_t pin;
  CPU_ZERO(&pin);
  CPU_SET(w->cpu, &pin);
  check(pthread_setaffinity_np(pthread_self(), sizeof(pin), &pin));
  for (size_t r = 0; r <= ROUNDS; r++) {
    for (size_t i = 0; i < num_kernels; i++) {
      const struct kernel *k = &kernels[(i + r) % num_kernels];
      sync_workers();
      if (sched_getcpu() != (int)w->cpu)
        fail("worker left requested CPU");
      w->start = now();
      double sum = k->run(k->calls);
      w->stop = now();
      w->sum = sum;
      if (!isfinite(sum) || w->stop <= w->start ||
          sched_getcpu() != (int)w->cpu)
        fail("invalid result, clock or CPU");
      sync_workers();
      // The controller consumes all slots before releasing the next start.
    }
  }
  return NULL;
}
static void parse_cpus(int argc, char **argv) {
  cpu_set_t allowed, seen;
  if (sched_getaffinity(0, sizeof(allowed), &allowed))
    fail(strerror(errno));
  CPU_ZERO(&seen);
  for (int i = 1; i < argc; i++) {
    const char *s = argv[i];
    if (!*s || s[strspn(s, "0123456789")])
      fail("pass separate decimal CPU IDs");
    unsigned long id = strtoul(s, NULL, 10);
    if (id >= CPU_SETSIZE || CPU_ISSET(id, &seen) || !CPU_ISSET(id, &allowed))
      fail("invalid, unavailable or duplicate CPU");
    CPU_SET(id, &seen);
    workers[nworkers++].cpu = id;
  }
}
int main(int argc, char **argv) {
  if (argc <= 1) {
    fprintf(stderr, "usage: %s --check | CPU [CPU ...]\n", argv[0]);
    return 2;
  }
  if (!check_results())
    fail("known-answer check failed");
  if (argc == 2 && !strcmp(argv[1], "--check")) {
    for (size_t i = 0; i < num_kernels; i++) {
      double a = kernels[i].run(256), b = kernels[i].run(256);
      if (!isfinite(a) || a == 0 || a != b)
        fail(kernels[i].name);
      printf("check %s %.17g\n", kernels[i].name, a);
    }
    return 0;
  }
  parse_cpus(argc, argv);
  double *expected = calloc(num_kernels, sizeof(*expected));
  if (!expected)
    fail("out of memory");
  pthread_t threads[CPU_SETSIZE];
  check(pthread_barrier_init(&phase, NULL, nworkers + 1));
  phase_name = "measurement";
  for (unsigned t = 0; t < nworkers; t++)
    check(pthread_create(&threads[t], NULL, run, &workers[t]));
  puts("kernel,round,workers,calls_per_worker,elapsed_ns,Mcall_s,checksum");
  for (size_t r = 0; r <= ROUNDS; r++) {
    for (size_t i = 0; i < num_kernels; i++) {
      size_t j = (i + r) % num_kernels;
      const struct kernel *k = &kernels[j];
      sync_workers();
      sync_workers();
      uint64_t first = UINT64_MAX, last = 0;
      if (!r)
        expected[j] = workers[0].sum;
      for (unsigned t = 0; t < nworkers; t++) {
        struct worker *w = &workers[t];
        if (w->sum != expected[j])
          fail("unstable checksum");
        if (w->start < first)
          first = w->start;
        if (w->stop > last)
          last = w->stop;
      }
      if (r)
        printf("%s,%zu,%u,%zu,%" PRIu64 ",%.6f,%.17g\n", k->name, r, nworkers,
               k->calls, last - first,
               1e3 * nworkers * k->calls / (last - first), expected[j]);
    }
  }
  for (unsigned t = 0; t < nworkers; t++)
    check(pthread_join(threads[t], NULL));
  check(pthread_barrier_destroy(&phase));
  free(expected);
  return 0;
}
