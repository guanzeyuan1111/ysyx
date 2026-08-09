#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <elf.h>
#include "ftrace.h"

#define FTRACE_MAX_DEPTH 64

typedef struct func_node {
  uint32_t start;              
  uint32_t end;                
  char *name;                  
  struct func_node *next;
} func_node;

static func_node *func_list = NULL;

static func_node *call_stack[FTRACE_MAX_DEPTH];
static int stack_top = 0;
static int call_depth = 0;     


static func_node *func_new(uint32_t start, uint32_t end, const char *name) {
  func_node *node = (func_node *)calloc(1, sizeof(func_node));
  if (node == NULL) return NULL;
  node->start = start;
  node->end = end;
  node->name = strdup(name);
  if (node->name == NULL) { free(node); return NULL; }
  return node;
}

static void func_insert(func_node *node) {
  func_node **pp = &func_list;
  while (*pp != NULL && (*pp)->start <= node->start) {
    pp = &(*pp)->next;
  }
  node->next = *pp;
  *pp = node;
}

static func_node *func_find(uint32_t addr) {
  for (func_node *n = func_list; n != NULL; n = n->next) {
    if (addr >= n->start && addr < n->end) return n;
  }
  return NULL;
}

static void func_free() {
  func_node *n = func_list;
  while (n != NULL) {
    func_node *next = n->next;
    free(n->name);
    free(n);
    n = next;
  }
  func_list = NULL;
}

static void parse_elf(const char *path) {
  FILE *fp = fopen(path, "rb");
  if (fp == NULL) {
    fprintf(stderr, "ftrace: cannot open '%s'\n", path);
    return;
  }

  Elf32_Ehdr ehdr;
  if (fread(&ehdr, sizeof(ehdr), 1, fp) != 1) {
    fprintf(stderr, "ftrace: failed to read ELF header of '%s'\n", path);
    fclose(fp);
    return;
  }

  if (memcmp(ehdr.e_ident, ELFMAG, SELFMAG) != 0 ||
      ehdr.e_ident[EI_CLASS] != ELFCLASS32 ||
      ehdr.e_ident[EI_DATA] != ELFDATA2LSB) {
    fprintf(stderr, "ftrace: '%s' is not a little-endian 32-bit ELF\n", path);
    fclose(fp);
    return;
  }

  Elf32_Shdr *shdr = (Elf32_Shdr *)calloc(ehdr.e_shnum, sizeof(Elf32_Shdr));
  if (shdr == NULL) { fclose(fp); return; }
  fseek(fp, ehdr.e_shoff, SEEK_SET);
  if (fread(shdr, sizeof(Elf32_Shdr), ehdr.e_shnum, fp) != ehdr.e_shnum) {
    fprintf(stderr, "ftrace: failed to read section headers of '%s'\n", path);
    free(shdr);
    fclose(fp);
    return;
  }

  for (int i = 0; i < ehdr.e_shnum; i++) {
    if (shdr[i].sh_type != SHT_SYMTAB) continue;

    Elf32_Shdr *strsh = &shdr[shdr[i].sh_link];
    char *strtab = (char *)malloc(strsh->sh_size);
    if (strtab == NULL) continue;
    fseek(fp, strsh->sh_offset, SEEK_SET);
    if (fread(strtab, strsh->sh_size, 1, fp) != 1) { free(strtab); continue; }

    Elf32_Sym *sym = (Elf32_Sym *)malloc(shdr[i].sh_size);
    if (sym == NULL) { free(strtab); continue; }
    fseek(fp, shdr[i].sh_offset, SEEK_SET);
    if (fread(sym, shdr[i].sh_size, 1, fp) != 1) { free(sym); free(strtab); continue; }

    int count = shdr[i].sh_size / sizeof(Elf32_Sym);
    for (int j = 0; j < count; j++) {
      if (ELF32_ST_TYPE(sym[j].st_info) != STT_FUNC) continue;
      if (sym[j].st_shndx == SHN_UNDEF) continue;
      if (sym[j].st_size == 0) continue;

      func_node *node = func_new(sym[j].st_value, sym[j].st_value + sym[j].st_size,
                                 &strtab[sym[j].st_name]);
      if (node != NULL) func_insert(node);
    }

    free(sym);
    free(strtab);
  }

  free(shdr);
  fclose(fp);
}

static void ftrace_indent() {
  for (int i = 0; i < call_depth; i++) printf("  ");
}

void init_ftrace(const char *elf_file) {
  func_free();
  parse_elf(elf_file);
  stack_top = 0;
  call_depth = 0;
}

void ftrace_call(uint32_t pc, uint32_t dnpc) {
  func_node *f = func_find(dnpc);
  ftrace_indent();
  printf("0x%08x: call [%s@0x%08x]\n", pc, f ? f->name : "???", dnpc);

  if (stack_top < FTRACE_MAX_DEPTH) {
    call_stack[stack_top++] = f;   
    call_depth++;
  }
}

void ftrace_ret(uint32_t pc) {
  const char *name = NULL;

  if (stack_top > 0) {
    func_node *f = call_stack[--stack_top];
    call_depth--;
    if (f != NULL) name = f->name;
  }

  if (name == NULL) {
    func_node *f = func_find(pc);
    name = f ? f->name : "???";
  }

  ftrace_indent();
  printf("0x%08x: ret  [%s]\n", pc, name);
}

