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

#include <isa.h>

/* We use the POSIX regex functions to process regular expressions.
 * Type 'man regex' for more information about POSIX regex functions.
 */
#include <regex.h>
word_t paddr_read(paddr_t addr, int len);

enum {
  TK_NOTYPE = 256, TK_EQ,

  /* TODO: Add more token types */
  TK_FLOAT, TK_HEX_INT, TK_OCT_INT, TK_DEC_INT, TK_IDENT, TK_POW,
  TK_NEQ, TK_AND, TK_REG
  
};

static struct rule {
  const char *regex;
  int token_type;
} rules[] = {

  /* TODO: Add more rules.
   * Pay attention to the precedence level of different rules.
   */

  {" +", TK_NOTYPE},    // spaces
  
  {"==", TK_EQ},        // equal
  {"!=", TK_NEQ},
  {"&&", TK_AND},
  {"([0-9]+\\.[0-9]*|\\.[0-9]+)([eE][+-]?[0-9]+)?", TK_FLOAT},
  {"0[xX][0-9a-fA-F]+", TK_HEX_INT},
  {"0[0-7]+", TK_OCT_INT},
  {"[1-9][0-9]*", TK_DEC_INT},
  {"0", TK_DEC_INT},
  {"\\$[a-zA-Z0-9_]+", TK_REG},
  {"[a-zA-Z_][a-zA-Z0-9_]*", TK_IDENT},
  {"\\*\\*", TK_POW},
  {"\\+", '+'},         // plus
  {"-", '-'},
  {"\\*", '*'},
  {"/", '/'},
  {"%", '%'},
  {"=", '='},
  {"\\(", '('},
  {"\\)", ')'},
  {",", ','}
};

#define NR_REGEX ARRLEN(rules)

static regex_t re[NR_REGEX] = {};

/* Rules are used for many times.
 * Therefore we compile them only once before any usage.
 */
void init_regex() {
  int i;
  char error_msg[128];
  int ret;

  for (i = 0; i < NR_REGEX; i ++) {
    ret = regcomp(&re[i], rules[i].regex, REG_EXTENDED);
    if (ret != 0) {
      regerror(ret, &re[i], error_msg, 128);
      panic("regex compilation failed: %s\n%s", error_msg, rules[i].regex);
    }
  }
}

typedef struct token {
  int type;
  char str[32];
} Token;

static Token tokens[32] __attribute__((used)) = {};
static int nr_token __attribute__((used))  = 0;

static bool make_token(char *e) {
  int position = 0;
  int i;
  regmatch_t pmatch;
  

  nr_token = 0;

  while (e[position] != '\0') {
    /* Try all rules one by one. */
    for (i = 0; i < NR_REGEX; i ++) {
      if (regexec(&re[i], e + position, 1, &pmatch, 0) == 0 && pmatch.rm_so == 0) {
        char *substr_start = e + position;
        int substr_len = pmatch.rm_eo;
        /*
        Log("match rules[%d] = \"%s\" at position %d with len %d: %.*s",
            i, rules[i].regex, position, substr_len, substr_len, substr_start);
        */
        position += substr_len;

        /* TODO: Now a new token is recognized with rules[i]. Add codes
         * to record the token in the array `tokens'. For certain types
         * of tokens, some extra actions should be performed.
         */
        if (substr_len > 31) assert(0);

        if (rules[i].token_type == TK_NOTYPE) {
          break;
        }

        Token *tok = &tokens[nr_token];
        tok->type = rules[i].token_type;
        strncpy(tok->str, substr_start, substr_len);
        tok->str[substr_len] = '\0';
        nr_token++;

        break;
      }
    }

    if (i == NR_REGEX) {
      printf("no match at position %d\n%s\n%*.s^\n", position, e, position, "");
      return false;
    }
  }

  return true;
}


static int match_paren[32];   // -1 表示非括号

bool check_parentheses() {
    int stack[32];
    int top = 0;
    for (int i = 0; i < nr_token; i++) {
        if (tokens[i].type == '(') {
            stack[top++] = i;
        } else if (tokens[i].type == ')') {
            if (top == 0) return false;
            int left = stack[--top];
            match_paren[left] = i;
            match_paren[i] = left;
        }
    }
    return top == 0;   // 栈为空表示完全匹配
}

long token_to_int(const Token *tok) {
  switch (tok->type) {
    case TK_HEX_INT:
      return strtol(tok->str, NULL, 16);
    case TK_OCT_INT:
      return strtol(tok->str, NULL, 8);
    case TK_DEC_INT:
      return atol(tok->str);
    default: 
      return 0;
  }
}

int find_lowest_op(int p, int q) {
  int op_pos = -1;
  int min_priority = 999;

  for (int i = p; i <= q; i++) {
    int type = tokens[i].type;

    if (type == '(') {
      i = match_paren[i];
      continue;
    }

    // ============ 一元检测（新增 *）============
    if (type == '+' || type == '-' || type == '*') {
      if (i == p || tokens[i-1].type == '(' ||
          tokens[i-1].type == '+' || tokens[i-1].type == '-' ||
          tokens[i-1].type == '*' || tokens[i-1].type == '/' ||
          tokens[i-1].type == '%' ||
          tokens[i-1].type == TK_EQ || tokens[i-1].type == TK_NEQ ||
          tokens[i-1].type == TK_AND) {
        continue;   // 一元运算符，不作为二元运算符参与优先级比较
      }
    }

    int priority = -1;

    if (type == TK_AND)                    // 新增：优先级最低
      priority = 0;
    else if (type == TK_EQ || type == TK_NEQ)  // 新增：等于/不等于
      priority = 1;
    else if (type == '+' || type == '-')
      priority = 2;
    else if (type == '*' || type == '/' || type == '%')
      priority = 3;

    if (priority != -1 && priority < min_priority) {
      min_priority = priority;
      op_pos = i;
    }
  }
  return op_pos;
}

int eval(int p, int q) {
  if (p > q) return 0;

  
  if (tokens[p].type == '*' && p < q) {
    paddr_t addr = eval(p+1, q);
    return paddr_read(addr, 4);
  }

  // 一元 + -
  if ((tokens[p].type == '+' || tokens[p].type == '-') && p < q) {
    int op = tokens[p].type;
    int val = eval(p+1, q);
    return (op == '-') ? -val : val;
  }

  // 括号
  if (tokens[p].type == '(' && match_paren[p] == q) {
    return eval(p+1, q-1);
  }

  // 二元运算符
  int op_pos = find_lowest_op(p, q);
  if (op_pos != -1) {
    int left  = eval(p, op_pos - 1);
    int right = eval(op_pos + 1, q);
    int op    = tokens[op_pos].type;
    switch (op) {
      case '+':   return left + right;
      case '-':   return left - right;
      case '*':   return left * right;
      case '/':
        if (right == 0) { fprintf(stderr, "Divided by 0\n"); return 0; }
        return left / right;
      case '%':
        if (right == 0) { fprintf(stderr, "Modulo by 0\n"); return 0; }
        return left % right;
      case TK_EQ:  return left == right;    
      case TK_NEQ: return left != right;    
      case TK_AND: return left && right;    
      default:     return 0;
    }
  }

  
  if (p == q) {
    if (tokens[p].type == TK_HEX_INT ||
        tokens[p].type == TK_DEC_INT ||
        tokens[p].type == TK_OCT_INT)
      return token_to_int(&tokens[p]);

    
    if (tokens[p].type == TK_REG) {
      bool success = false;
      // 去掉前缀 '$'：如 "$ra" → "ra"
      word_t val = isa_reg_str2val(tokens[p].str + 1, &success);
      if (!success) {
        fprintf(stderr, "Unknown register: %s\n", tokens[p].str);
      }
      return val;
    }

    fprintf(stderr, "Unexpected token: %s\n", tokens[p].str);
    return 0;
  }

  fprintf(stderr, "Syntax error\n");
  return 0;
}


word_t expr(char *e, bool *success) {
  if (!make_token(e)) {
    *success = false;
    return 0;
  }

  
  if (!check_parentheses()) {
    *success = false;
    fprintf(stderr, "Unmatched parentheses\n");
    return 0;
  }

  *success = true;
  return eval(0, nr_token - 1);
}
