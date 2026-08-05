/***************************************************************************************
* elfsym: parse a riscv32 ELF file, extract FUNC symbols from the symbol table
*         and string table, keep them in a linked list, then print them to terminal
*
* Usage: ./elfsym <riscv32-elf-file>
***************************************************************************************/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <elf.h>

#define Assert(cond, ...) \
  do { \
    if (!(cond)) { \
      fprintf(stderr, "elfsym: "__VA_ARGS__); \
      fprintf(stderr, "\n"); \
      exit(1); \
    } \
  } while (0)

/* linked list node: one FUNC symbol */
typedef struct func_node {
  Elf32_Addr start;             /* entry address (st_value)        */
  Elf32_Addr end;               /* address after the last byte     */
  char *name;                   /* function name from .strtab      */
  struct func_node *next;
} func_node;

static func_node *func_list = NULL;

static func_node *func_new(Elf32_Addr start, Elf32_Addr end, const char *name) {
  func_node *node = calloc(1, sizeof(func_node));
  Assert(node != NULL, "calloc failed");
  node->start = start;
  node->end = end;
  node->name = strdup(name);
  Assert(node->name != NULL, "strdup failed");
  return node;
}

/* insert into the list, keeping it sorted by start address */
static void func_insert(func_node *node) {
  func_node **pp = &func_list;
  while (*pp != NULL && (*pp)->start <= node->start) {
    pp = &(*pp)->next;
  }
  node->next = *pp;
  *pp = node;
}

static void func_print() {
  printf("%-11s %-11s %s\n", "start", "end", "name");
  for (func_node *n = func_list; n != NULL; n = n->next) {
    printf("0x%08x 0x%08x %s\n", n->start, n->end, n->name);
  }
}

static void func_free() {
  func_node *n = func_list;
  while (n != NULL) {
    func_node *next = n->next;
    free(n->name);
    free(n);
    n = next;
  }
}

static void parse_elf(const char *path) {
  FILE *fp = fopen(path, "rb");
  Assert(fp != NULL, "cannot open '%s'", path);

  Elf32_Ehdr ehdr;
  size_t ret = fread(&ehdr, sizeof(ehdr), 1, fp);
  Assert(ret == 1, "failed to read ELF header");

  /* sanity check: must be a little-endian 32-bit RISC-V ELF */
  Assert(memcmp(ehdr.e_ident, ELFMAG, SELFMAG) == 0, "'%s' is not an ELF file", path);
  Assert(ehdr.e_ident[EI_CLASS] == ELFCLASS32, "'%s' is not a 32-bit ELF file", path);
  Assert(ehdr.e_ident[EI_DATA] == ELFDATA2LSB, "'%s' is not a little-endian ELF file", path);
  Assert(ehdr.e_machine == EM_RISCV, "'%s' is not a RISC-V ELF file (machine=%u)", path, ehdr.e_machine);

  /* read the whole section header table */
  Elf32_Shdr *shdr = calloc(ehdr.e_shnum, sizeof(Elf32_Shdr));
  Assert(shdr != NULL, "calloc failed");
  fseek(fp, ehdr.e_shoff, SEEK_SET);
  ret = fread(shdr, sizeof(Elf32_Shdr), ehdr.e_shnum, fp);
  Assert(ret == ehdr.e_shnum, "failed to read section headers");

  for (int i = 0; i < ehdr.e_shnum; i++) {
    if (shdr[i].sh_type != SHT_SYMTAB) continue;

    /* sh_link points to the string table (.strtab) of this symbol table */
    Elf32_Shdr *strsh = &shdr[shdr[i].sh_link];
    char *strtab = malloc(strsh->sh_size);
    Assert(strtab != NULL, "malloc failed");
    fseek(fp, strsh->sh_offset, SEEK_SET);
    ret = fread(strtab, strsh->sh_size, 1, fp);
    Assert(ret == 1, "failed to read string table");

    Elf32_Sym *sym = malloc(shdr[i].sh_size);
    Assert(sym != NULL, "malloc failed");
    fseek(fp, shdr[i].sh_offset, SEEK_SET);
    ret = fread(sym, shdr[i].sh_size, 1, fp);
    Assert(ret == 1, "failed to read symbol table");

    int count = shdr[i].sh_size / sizeof(Elf32_Sym);
    for (int j = 0; j < count; j++) {
      /* keep defined FUNC symbols only */
      if (ELF32_ST_TYPE(sym[j].st_info) != STT_FUNC) continue;
      if (sym[j].st_shndx == SHN_UNDEF) continue;
      if (sym[j].st_size == 0) continue;

      func_insert(func_new(sym[j].st_value, sym[j].st_value + sym[j].st_size,
                           &strtab[sym[j].st_name]));
    }

    free(sym);
    free(strtab);
  }

  free(shdr);
  fclose(fp);
}

int main(int argc, char *argv[]) {
  if (argc != 2) {
    fprintf(stderr, "Usage: %s <riscv32-elf-file>\n", argv[0]);
    return 1;
  }

  parse_elf(argv[1]);
  func_print();
  func_free();
  return 0;
}
