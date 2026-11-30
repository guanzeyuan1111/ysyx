#include "perf.h"

#include <VysyxSoCFull__Dpi.h>
#include <cinttypes>
#include <cstdio>

// Keep these IDs in the same order as instr_class in decode.v.
enum DecodeClass { Compute, Load, Store, Control, Csr, System, Other, ClassCount };

struct LsuCycles {
  uint64_t request;
  uint64_t response;
};

struct FetchLatency {
  uint64_t requests;
  uint64_t completed;
  uint64_t cycles;
};

static struct {
  uint64_t cycles;
  uint64_t fetched;
  uint64_t fetch_wait;
  uint64_t fetch_ar_wait;
  uint64_t ifu_reads;
  uint64_t raw_wait;
  uint64_t mem_wait;
  uint64_t redirects;
  uint64_t traps;
  FetchLatency icache_hits;
  FetchLatency icache_misses;
  FetchLatency icache_bypasses;
  FetchLatency *pending_fetch;
  uint64_t fetch_start;
  uint64_t ifu_ar_beats;
  uint64_t ifu_r_beats;
  uint64_t ifu_bursts;
  uint64_t decoded[ClassCount];
  uint64_t retired[ClassCount];
  uint64_t executed;
  uint64_t load_data;
  uint64_t store_response;
  LsuCycles load_cycles;
  LsuCycles store_cycles;
  LsuCycles pending_lsu;
} counters;

static void sample_fetch(bool fetched, bool hit, bool miss, bool bypass) {
  FetchLatency *access = hit ? &counters.icache_hits :
                        miss ? &counters.icache_misses :
                        bypass ? &counters.icache_bypasses : nullptr;
  if (access) {
    ++access->requests;
    counters.pending_fetch = access;
    counters.fetch_start = counters.cycles;
  }

  // The request and response may handshake on the same edge for a cache hit.
  if (fetched && counters.pending_fetch) {
    ++counters.pending_fetch->completed;
    counters.pending_fetch->cycles += counters.cycles - counters.fetch_start + 1;
    counters.pending_fetch = nullptr;
  }
}

extern "C" void npc_perf_sample(svBit fetched, svBit fetch_pending,
                                svBit icache_hit, svBit icache_miss, svBit icache_bypass,
                                svBit ifu_arvalid, svBit ifu_arready, unsigned int ifu_ar_beats,
                                svBit ifu_r_beat,
                                svBit decoded, unsigned int decode_class, svBit executed,
                                svBit committed, unsigned int commit_class, svBit trap,
                                svBit raw_wait, svBit mem_wait, svBit redirected,
                                svBit load_data, svBit store_response,
                                svBit lsu_request, svBit lsu_response) {
  ++counters.cycles;
  counters.fetched += fetched;
  counters.fetch_wait += fetch_pending && !fetched;
  counters.fetch_ar_wait += ifu_arvalid && !ifu_arready;
  sample_fetch(fetched, icache_hit, icache_miss, icache_bypass);
  counters.ifu_reads += ifu_ar_beats != 0;
  counters.ifu_ar_beats += ifu_ar_beats;
  counters.ifu_r_beats += ifu_r_beat;
  counters.ifu_bursts += ifu_ar_beats > 1;
  counters.raw_wait += raw_wait;
  counters.mem_wait += mem_wait;
  counters.redirects += redirected;
  counters.traps += trap;
  if (decoded) ++counters.decoded[decode_class];
  if (committed) ++counters.retired[commit_class];
  counters.executed += executed;
  counters.load_data += load_data;
  counters.store_response += store_response;

  counters.pending_lsu.request += lsu_request;
  counters.pending_lsu.response += lsu_response;
  if (load_data || store_response) {
    LsuCycles &total = load_data ? counters.load_cycles : counters.store_cycles;
    total.request += counters.pending_lsu.request;
    total.response += counters.pending_lsu.response;
    counters.pending_lsu = {};
  }
}

static void print_ratio(uint64_t numerator, uint64_t denominator, bool percent = false) {
  if (denominator == 0) {
    printf("n/a");
    return;
  }
  const double ratio = static_cast<double>(numerator) / denominator;
  printf(percent ? "%.2f%%" : "%.2f", percent ? ratio * 100 : ratio);
}

static void print_lsu_latency(const char *name, uint64_t count, LsuCycles cycles) {
  printf("  %-5s %" PRIu64 " completions, avg request through response ",
      name, count);
  print_ratio(cycles.request + cycles.response, count);
  printf(", avg request cycles ");
  print_ratio(cycles.request, count);
  printf(", avg accepted request to response ");
  print_ratio(cycles.response, count);
  printf("\n");
}

static void print_fetch_latency(const char *label, uint64_t cycles, uint64_t completed) {
  printf("  %-36s ", label);
  print_ratio(cycles, completed);
  printf(" cycles (%" PRIu64 " cycles / %" PRIu64 " completed)\n", cycles, completed);
}

void perf_report(bool completed) {
  const uint64_t fetched = counters.fetched;
  uint64_t committed = 0;
  for (uint64_t count : counters.retired) committed += count;
  printf("\nNPC performance counters\n");
  printf("  Active cycles: %" PRIu64 "\n", counters.cycles);
  printf("  IFU instructions received: %" PRIu64 "\n", fetched);
  printf("  LSU load data received:     %" PRIu64 "\n", counters.load_data);
  printf("  LSU store responses:        %" PRIu64 "\n", counters.store_response);
  printf("  EXU results accepted:       %" PRIu64 "\n", counters.executed);
  printf("  Dynamic instructions committed: %" PRIu64 "\n", committed);
  printf("  Synchronous exceptions: %" PRIu64 "\n", counters.traps);
  printf("  CPI: ");
  print_ratio(counters.cycles, committed);
  printf("\n  IPC: ");
  print_ratio(committed, counters.cycles);
  printf("\n");

  const FetchLatency &hits = counters.icache_hits;
  const FetchLatency &misses = counters.icache_misses;
  const FetchLatency &bypasses = counters.icache_bypasses;
  const uint64_t cache_cycles = hits.cycles + misses.cycles;
  const uint64_t cache_completed = hits.completed + misses.completed;
  const uint64_t fetch_cycles = cache_cycles + bypasses.cycles;
  const uint64_t fetch_completed = cache_completed + bypasses.completed;

  printf("\nI-cache counters\n");
  printf("  Hits:             %" PRIu64 "\n", hits.requests);
  printf("  Misses:           %" PRIu64 "\n", misses.requests);
  printf("  Bypasses:         %" PRIu64 "\n", bypasses.requests);
  printf("  AXI fetch reads:  %" PRIu64 "\n", counters.ifu_reads);
  printf("  AXI fetch bursts: %" PRIu64 "\n", counters.ifu_bursts);
  printf("  AXI fetch R beats: %" PRIu64 "\n", counters.ifu_r_beats);
  printf("  Hit rate (hits / (hits + misses)): ");
  print_ratio(hits.requests, hits.requests + misses.requests, true);
  printf("\n");

  printf("\nFetch latency (request through response, completed accesses only)\n");
  print_fetch_latency("I-cache AMAT (cacheable fetches)", cache_cycles, cache_completed);
  print_fetch_latency("Hit latency", hits.cycles, hits.completed);
  print_fetch_latency("Miss latency", misses.cycles, misses.completed);
  printf("  %-36s ", "Miss penalty (miss minus hit)");
  if (hits.completed && misses.completed) {
    printf("%.2f cycles\n", static_cast<double>(misses.cycles) / misses.completed -
                           static_cast<double>(hits.cycles) / hits.completed);
  } else {
    printf("n/a\n");
  }
  print_fetch_latency("Bypass latency", bypasses.cycles, bypasses.completed);
  print_fetch_latency("IFU average (including bypasses)", fetch_cycles, fetch_completed);

  static const char *const names[ClassCount] = {
    "compute", "load", "store", "control flow", "CSR", "system", "other"
  };
  printf("\nInstruction classes\n");
  for (int i = 0; i < ClassCount; ++i) {
    printf("  %-12s issued %" PRIu64 ", committed %" PRIu64 ", share ",
        names[i], counters.decoded[i], counters.retired[i]);
    print_ratio(counters.retired[i], committed, true);
    printf("\n");
  }

  printf("\nPipeline events (wait cycles can overlap)\n");
  printf("  Fetch response wait: %" PRIu64 " cycles\n", counters.fetch_wait);
  printf("  Fetch AXI AR wait:   %" PRIu64 " cycles\n", counters.fetch_ar_wait);
  printf("  ID RAW wait:         %" PRIu64 " cycles\n", counters.raw_wait);
  printf("  MEM response wait:   %" PRIu64 " cycles\n", counters.mem_wait);
  printf("  Redirects:           %" PRIu64 "\n", counters.redirects);
  printf("  Outstanding IFU AXI beats at stop: %" PRIu64 "\n",
      counters.ifu_ar_beats - counters.ifu_r_beats);

  printf("\nLSU access latency (cycles, completed accesses only)\n");
  const LsuCycles all_lsu = {
    counters.load_cycles.request + counters.store_cycles.request,
    counters.load_cycles.response + counters.store_cycles.response
  };
  print_lsu_latency("Load", counters.load_data, counters.load_cycles);
  print_lsu_latency("Store", counters.store_response, counters.store_cycles);
  print_lsu_latency("All", counters.load_data + counters.store_response, all_lsu);

  if (!completed) printf("  Simulation ended before EBREAK commit.\n");
}
