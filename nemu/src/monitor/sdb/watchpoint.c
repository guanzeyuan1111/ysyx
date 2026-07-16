/***************************************************************************************
* Copyright (c) 2014-2024 Zihao Yu, Nanjing University
*
* NEMU is licensed under Mulan PSL v2.
* You can use this software according to the terms and conditions of the Mulan PSL v2.
* You may obtain a copy of Mulan PSL v2 at:
*          http://license.coscl.org.cn/MulanPSL2
*
* THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
* EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
* MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
*
* See the Mulan PSL v2 for more details.
***************************************************************************************/

#include "watchpoint.h"
#include <cpu/cpu.h>

#define NR_WP 32
/*
typedef struct watchpoint {
  int NO;
  struct watchpoint *next;
  char expr[101];
  word_t old_val;
} WP;
*/
static WP wp_pool[NR_WP] = {};
static WP *head = NULL, *free_ = NULL;

void init_wp_pool() {
  int i;
  for (i = 0; i < NR_WP; i ++) {
    wp_pool[i].NO = i;
    wp_pool[i].next = (i == NR_WP - 1 ? NULL : &wp_pool[i + 1]);
  }

  head = NULL;
  free_ = wp_pool;
}

/* TODO: Implement the functionality of watchpoint */

WP* new_wp() {
  assert(free_ != NULL);          

  WP *wp = free_;                 
  free_ = free_->next;            

  wp->next = head;                
  head = wp;

  return wp;
}

void free_wp(WP *wp) {
  
  if (head == wp) {
    head = head->next;            
  } else {
    WP *prev = head;
    while (prev != NULL && prev->next != wp) {
      prev = prev->next;          // 遍历找到 wp 的前驱
    }
    assert(prev != NULL);         
    prev->next = wp->next;        
  }

  
  wp->next = free_;
  free_ = wp;
}

void delete_wp(int N) {
  WP *wp = head;
  while (wp != NULL) {
    if (wp->NO == N) {
      free_wp(wp);
      return;
    }
    wp = wp->next;
  }
  printf("No watchpoint number %d\n", N);
}

void check_watchpoint() {
  WP *wp = head;
  while (wp != NULL) {
    bool success = false;
    word_t new_val = expr(wp->expr, &success);

    if (!success) {
      printf("Watchpoint %d: failed to evaluate expression '%s'\n", wp->NO, wp->expr);
      wp = wp->next;
      continue;
    }

    if (new_val != wp->old_val) {
      printf("Hit watchpoint %d: %s\n", wp->NO, wp->expr);
      printf("Old value = " FMT_WORD "\n", wp->old_val);
      printf("New value = " FMT_WORD "\n", new_val);
      wp->old_val = new_val;          // 更新旧值，允许继续触发
      nemu_state.state = NEMU_STOP;   
    }

    wp = wp->next;
  }
}

void print_watchpoint() {
  if (head == NULL) {
    printf("No watchpoints\n");
    return;
  }

  printf("%-8s%-24s%s\n", "Num", "Expr", "Value");
  WP *wp = head;
  while (wp != NULL) {
    printf("%-8d%-24s", wp->NO, wp->expr);
    printf(FMT_WORD "\n", wp->old_val);
    wp = wp->next;
  }
}