#include "sdb.h"

#include <readline/readline.h>
#include <readline/history.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include <VysyxSoCFull.h>
#include <verilated.h>
#include <verilated_fst_c.h>

#ifdef NPC_USE_NVBOARD
#include <nvboard.h>
#endif

extern bool ebreak_flag;

static VysyxSoCFull *s_top;
static VerilatedContext *s_ctx;
static VerilatedFstC *s_tfp;
static bool s_wave_on = true;

void sdb_init(VysyxSoCFull *top, VerilatedContext *ctx, VerilatedFstC *tfp) {
  s_top = top;
  s_ctx = ctx;
  s_tfp = tfp;
}

void sdb_set_wave(bool on) { s_wave_on = on; }

static void exec_once(void) {
  s_ctx->timeInc(1);
  s_top->clock = 0; s_top->eval();
  if (s_wave_on && s_tfp != NULL) s_tfp->dump(s_ctx->time());
  s_ctx->timeInc(1);
  s_top->clock = 1; s_top->eval();
  if (s_wave_on && s_tfp != NULL) s_tfp->dump(s_ctx->time());
#ifdef NPC_USE_NVBOARD
  nvboard_update();
#endif
}

void cpu_exec(uint64_t n) {
  for (uint64_t i = 0; i < n && !ebreak_flag; i++) exec_once();
}

static char *rl_gets(void) {
  static char *line_read = NULL;
  if (line_read) { free(line_read); line_read = NULL; }
  line_read = readline("(npc) ");
  if (line_read && *line_read) add_history(line_read);
  return line_read;
}

static int cmd_c(char *args)   { cpu_exec(-1); return 0; }

static int cmd_si(char *args)  {
  cpu_exec(args == NULL ? 1 : (uint64_t)strtoul(args, NULL, 10));
  return 0;
}

static int cmd_q(char *args)   { return -1; }

static int cmd_info(char *args) {
  if (args != NULL && strcmp(args, "r") == 0) isa_reg_display();
  return 0;
}

static int cmd_x(char *args) {
  if (args == NULL) { printf("Usage: x N EXPR\n"); return 0; }
  char *arg1 = strtok(args, " ");
  char *arg2 = strtok(NULL, " ");
  int n = atoi(arg1);
  uint32_t addr = (uint32_t)strtoul(arg2, NULL, 0);
  for (int i = 0; i < n; i++) {
    printf("0x%08x: 0x%08x\n", addr + 4 * i, pmem_word_read(addr + 4 * i));
  }
  return 0;
}

static int cmd_help(char *args);

static struct {
  const char *name;
  const char *description;
  int (*handler)(char *);
} cmd_table[] = {
  { "help", "Display information about all supported commands", cmd_help },
  { "c",    "Continue the execution of the program",             cmd_c },
  { "q",    "Exit NPC",                                          cmd_q },
  { "si",   "si [N] Execute N instructions in single-step mode", cmd_si },
  { "info", "info r Print register values",                      cmd_info },
  { "x",    "x N EXPR Print memory at address EXPR",             cmd_x },
};
#define NR_CMD (sizeof(cmd_table) / sizeof(cmd_table[0]))

static int cmd_help(char *args) {
  char *arg = strtok(args, " ");
  if (arg == NULL) {
    for (size_t i = 0; i < NR_CMD; i++)
      printf("%s - %s\n", cmd_table[i].name, cmd_table[i].description);
  }
  return 0;
}

void sdb_mainloop(void) {
  for (char *str; (str = rl_gets()) != NULL; ) {
    char *str_end = str + strlen(str);
    char *cmd = strtok(str, " ");
    if (cmd == NULL) continue;
    char *args = cmd + strlen(cmd) + 1;
    if (args >= str_end) args = NULL;

    size_t i;
    for (i = 0; i < NR_CMD; i++) {
      if (strcmp(cmd, cmd_table[i].name) == 0) {
        if (cmd_table[i].handler(args) < 0) return;
        break;
      }
    }
    if (i == NR_CMD) printf("Unknown command '%s'\n", cmd);
  }
}
