#ifndef __WATCHPOINT_H__
#define __WATCHPOINT_H__

#include "sdb.h"

typedef struct watchpoint {
  int NO;
  struct watchpoint *next;
  char expr[101];
  word_t old_val;
} WP;

void init_wp_pool();
WP* new_wp();
void free_wp(WP *wp);
void delete_wp(int N);
void print_watchpoint();

#endif