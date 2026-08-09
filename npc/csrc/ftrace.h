#ifndef __FTRACE_H__
#define __FTRACE_H__

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

void init_ftrace(const char *elf_file);

void ftrace_call(uint32_t pc, uint32_t dnpc);

void ftrace_ret(uint32_t pc);

#ifdef __cplusplus
}
#endif

#endif
