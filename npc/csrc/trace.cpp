#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <dlfcn.h>
#include <capstone/capstone.h>

#include "ftrace.h"
#include "difftest.h"

#define CS_LIB_SUFFIX "so.5"

static bool disasm_ok = false;
static bool itrace_on = false;
static bool ftrace_on = false;
static csh handle;
static size_t (*cs_disasm_dl)(csh, const uint8_t *, size_t, uint64_t, size_t, cs_insn **);
static void (*cs_free_dl)(cs_insn *, size_t);

void set_trace_on(bool on) { itrace_on = on; }
void set_ftrace_on(bool on) { ftrace_on = on; }

void init_disasm(void) {
  const char *nemu_home = getenv("NEMU_HOME");
  char libpath[512];
  if (nemu_home != NULL) {
    snprintf(libpath, sizeof(libpath),
        "%s/tools/capstone/repo/libcapstone.%s", nemu_home, CS_LIB_SUFFIX);
  } else {
    snprintf(libpath, sizeof(libpath),
        "../nemu/tools/capstone/repo/libcapstone.%s", CS_LIB_SUFFIX);
  }

  void *dl_handle = dlopen(libpath, RTLD_LAZY);
  if (dl_handle == NULL) {
    fprintf(stderr, "itrace: cannot open %s (%s)\n", libpath, dlerror());
    return;
  }

  cs_err (*cs_open_dl)(cs_arch, cs_mode, csh *) =
    (cs_err (*)(cs_arch, cs_mode, csh *))dlsym(dl_handle, "cs_open");
  cs_disasm_dl = (size_t (*)(csh, const uint8_t *, size_t, uint64_t, size_t, cs_insn **))
    dlsym(dl_handle, "cs_disasm");
  cs_free_dl = (void (*)(cs_insn *, size_t))dlsym(dl_handle, "cs_free");
  if (cs_open_dl == NULL || cs_disasm_dl == NULL || cs_free_dl == NULL) {
    fprintf(stderr, "itrace: cannot find capstone symbols\n");
    return;
  }

  if (cs_open_dl(CS_ARCH_RISCV, CS_MODE_RISCV32, &handle) != CS_ERR_OK) {
    fprintf(stderr, "itrace: cs_open failed\n");
    return;
  }

  disasm_ok = true;
}

static void disassemble(char *str, int size, uint32_t pc, uint32_t inst) {
  cs_insn *insn;
  size_t count = cs_disasm_dl(handle, (const uint8_t *)&inst, 4, pc, 0, &insn);
  if (count != 1) { snprintf(str, size, "???"); return; }
  int ret = snprintf(str, size, "%s", insn->mnemonic);
  if (insn->op_str[0] != '\0') {
    snprintf(str + ret, size - ret, "\t%s", insn->op_str);
  }
  cs_free_dl(insn, count);
}

/* Fired by the RTL once per instruction, when it enters the execution
 * phase of the multi-cycle core (gated by instr_valid in top.v); pc and
 * inst stay stable for the whole execution window of that instruction.
 * seq is the RTL's per-instruction sequence number, used to tell a
 * re-evaluation/stall of the same dynamic instruction (same seq) from a
 * genuinely new instruction with the same pc/encoding (new seq). */
extern "C" void trace_inst(int pc, int inst, int seq) {
  static int last_seq = -1;
  if (seq == last_seq) return;
  last_seq = seq;

  if (itrace_on) {
    uint32_t uinst = (uint32_t)inst;
    char asm_str[128];
    if (disasm_ok) {
      disassemble(asm_str, sizeof(asm_str), (uint32_t)pc, uinst);
      printf("0x%08x: %02x %02x %02x %02x  %s\n",
          (uint32_t)pc,
          uinst >> 24, (uinst >> 16) & 0xff, (uinst >> 8) & 0xff, uinst & 0xff,
          asm_str);
    } else {
      printf("0x%08x: %08x\n", (uint32_t)pc, uinst);
    }

    if (ftrace_on) {
      uint32_t opcode = uinst & 0x7f;
      if (opcode == 0x6f) {  // jal
        int32_t imm = ((uinst & 0x80000000) ? 0xfff00000 : 0)
          | ((uinst >> 20) & 0x7fe) | ((uinst >> 9) & 0x800) | ((uinst >> 12) & 0xff000);
        if (((uinst >> 7) & 0x1f) == 1) ftrace_call((uint32_t)pc, (uint32_t)pc + (uint32_t)imm);
      } else if (opcode == 0x67) {  // jalr
        if ((((uinst >> 7) & 0x1f) == 0) && (((uinst >> 15) & 0x1f) == 1)) {
          ftrace_ret((uint32_t)pc);
        }
      }
    }
  }

  difftest_step((uint32_t)pc, (uint32_t)inst, (uint32_t)seq);
}
