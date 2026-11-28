#include "perf.h"

#include <VysyxSoCFull__Dpi.h>
#include <cinttypes>
#include <cstdio>

// Keep these IDs in the same order as perf_decode_class in idu.v.
enum DecodeClass { Compute, Load, Store, Control, Csr, System, Other, ClassCount };

// Keep these IDs in the same order as perf_ifu_phase in ysyx_23112027.v.
enum IfuPhase { Fetched, ArWait, ArAccepted, RWait, LsuWait, Commit, Unclassified, PhaseCount };

struct LsuCycles {
  uint64_t request;
  uint64_t response;
};

static struct {
  uint64_t cycles;
  uint64_t ifu[PhaseCount];
  uint64_t icache_hits;
  uint64_t icache_misses;
  uint64_t icache_bypasses;
  uint64_t decoded[ClassCount];
  uint64_t retired[ClassCount];
  uint64_t execute_cycles[ClassCount];
  uint64_t instruction_cycles[ClassCount];
  uint64_t execute_start;
  uint64_t last_commit;
  uint64_t executed;
  uint64_t load_data;
  uint64_t store_response;
  LsuCycles load_cycles;
  LsuCycles store_cycles;
  LsuCycles pending_lsu;
} counters;

extern "C" void npc_perf_sample(unsigned int ifu_phase, svBit decoded, unsigned int decode_class,
                                svBit executed, svBit load_data, svBit store_response,
                                svBit lsu_request_phase, svBit lsu_response_phase,
                                svBit committed, svBit icache_hit, svBit icache_miss,
                                svBit icache_bypass) {
  ++counters.cycles;
  ++counters.ifu[ifu_phase];
  counters.icache_hits += icache_hit;
  counters.icache_misses += icache_miss;
  counters.icache_bypasses += icache_bypass;
  if (decoded) {
    ++counters.decoded[decode_class];
    counters.execute_start = counters.cycles;
  }
  counters.executed += executed;
  counters.load_data += load_data;
  counters.store_response += store_response;

  counters.pending_lsu.request += lsu_request_phase;
  counters.pending_lsu.response += lsu_response_phase;
  if (load_data || store_response) {
    LsuCycles &total = load_data ? counters.load_cycles : counters.store_cycles;
    total.request += counters.pending_lsu.request;
    total.response += counters.pending_lsu.response;
    counters.pending_lsu = {};
  }

  if (committed) {
    ++counters.retired[decode_class];
    // In this core, the cycle after a commit starts the next instruction's fetch.
    counters.execute_cycles[decode_class] += counters.cycles - counters.execute_start + 1;
    counters.instruction_cycles[decode_class] += counters.cycles - counters.last_commit;
    counters.last_commit = counters.cycles;
  }
}

static void check_count(const char *relation, uint64_t actual, uint64_t expected) {
  printf("  %s: %s (%" PRIu64 " == %" PRIu64 ")\n",
      actual == expected ? "PASS" : "FAIL", relation, actual, expected);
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

void perf_report(bool completed) {
  const uint64_t fetched = counters.ifu[Fetched];
  uint64_t committed = 0;
  for (uint64_t count : counters.retired) committed += count;
  printf("\nNPC performance counters\n");
  printf("  Active cycles: %" PRIu64 "\n", counters.cycles);
  printf("  IFU instructions received: %" PRIu64 "\n", fetched);
  printf("  LSU load data received:     %" PRIu64 "\n", counters.load_data);
  printf("  LSU store responses:        %" PRIu64 "\n", counters.store_response);
  printf("  EXU results accepted:       %" PRIu64 "\n", counters.executed);
  printf("  Dynamic instructions committed: %" PRIu64 "\n", committed);
  printf("  CPI: ");
  print_ratio(counters.cycles, committed);
  printf("\n");

  printf("\nI-cache counters\n");
  printf("  Hits:             %" PRIu64 "\n", counters.icache_hits);
  printf("  Misses:           %" PRIu64 "\n", counters.icache_misses);
  printf("  Bypasses:         %" PRIu64 "\n", counters.icache_bypasses);
  printf("  AXI fetch reads:  %" PRIu64 "\n", counters.ifu[ArAccepted]);
  printf("  Hit rate (hits / (hits + misses)): ");
  print_ratio(counters.icache_hits, counters.icache_hits + counters.icache_misses, true);
  printf("\n");

  static const char *const names[ClassCount] = {
    "compute", "load", "store", "control flow", "CSR", "system", "other"
  };
  printf("\nInstruction classes (average cycles per committed instruction)\n");
  uint64_t decoded_total = 0;
  uint64_t execute_total = 0;
  uint64_t instruction_total = 0;
  for (int i = 0; i < ClassCount; ++i) {
    printf("  %-12s decoded %" PRIu64 ", committed %" PRIu64 ", share ",
        names[i], counters.decoded[i], counters.retired[i]);
    print_ratio(counters.retired[i], committed, true);
    printf(", avg execute ");
    print_ratio(counters.execute_cycles[i], counters.retired[i]);
    printf(", avg fetch through commit ");
    print_ratio(counters.instruction_cycles[i], counters.retired[i]);
    printf("\n");
    decoded_total += counters.decoded[i];
    execute_total += counters.execute_cycles[i];
    instruction_total += counters.instruction_cycles[i];
  }
  printf("  IDU total:   %" PRIu64 "\n", decoded_total);

  static const char *const ifu_reasons[PhaseCount] = {
    "Instruction received", "Waiting for AR ready", "AR request accepted",
    "Waiting for final R beat", "Current instruction waiting for LSU",
    "Current instruction committing", "Unclassified"
  };
  const uint64_t no_fetch = counters.cycles - fetched;
  printf("\nIFU cycles (share of all cycles, share of cycles with no instruction received)\n");
  for (int i = 0; i < PhaseCount; ++i) {
    printf("  %-36s %" PRIu64 " cycles, ", ifu_reasons[i], counters.ifu[i]);
    print_ratio(counters.ifu[i], counters.cycles, true);
    if (i != Fetched) {
      printf(", ");
      print_ratio(counters.ifu[i], no_fetch, true);
    }
    printf("\n");
  }

  printf("\nLSU access latency (cycles, completed accesses only)\n");
  const LsuCycles all_lsu = {
    counters.load_cycles.request + counters.store_cycles.request,
    counters.load_cycles.response + counters.store_cycles.response
  };
  print_lsu_latency("Load", counters.load_data, counters.load_cycles);
  print_lsu_latency("Store", counters.store_response, counters.store_cycles);
  print_lsu_latency("All", counters.load_data + counters.store_response, all_lsu);

  if (!completed) {
    printf("  Simulation ended before EBREAK commit. Final consistency checks skipped.\n");
    return;
  }

  printf("\nConsistency checks\n");
  check_count("IDU total == IFU fetches", decoded_total, fetched);
  check_count("IFU fetches == commits", fetched, committed);
  check_count("IDU loads == LSU load data", counters.decoded[Load], counters.load_data);
  check_count("IDU stores == LSU store responses",
      counters.decoded[Store], counters.store_response);
  check_count("EXU results == IDU compute + control flow + loads + stores",
      counters.executed, counters.decoded[Compute] + counters.decoded[Control] +
                         counters.decoded[Load] + counters.decoded[Store]);
  check_count("Hits + misses + bypasses == IFU fetches",
      counters.icache_hits + counters.icache_misses + counters.icache_bypasses, fetched);
  check_count("Misses + bypasses == IFU AR handshakes",
      counters.icache_misses + counters.icache_bypasses, counters.ifu[ArAccepted]);
  check_count("Unclassified IFU cycles == 0", counters.ifu[Unclassified], 0);
  check_count("Execute cycles == IFU LSU wait + commit cycles", execute_total,
      counters.ifu[LsuWait] + counters.ifu[Commit]);
  check_count("Fetch-through-commit cycles == active cycles", instruction_total, counters.cycles);
  check_count("Load execution cycles == LSU load request + response cycles",
      counters.execute_cycles[Load], counters.load_cycles.request + counters.load_cycles.response);
  check_count("Store execution cycles == LSU store request + response cycles",
      counters.execute_cycles[Store], counters.store_cycles.request + counters.store_cycles.response);
}
