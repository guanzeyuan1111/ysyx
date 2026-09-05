#include <am.h>
#include <klib.h>
#include <klib-macros.h>
#include <stdarg.h>

#if !defined(__ISA_NATIVE__) || defined(__NATIVE_USE_KLIB__)

static char *utoa_dec(char *p, unsigned int val) {
  char buf[11];          
  int i = 0;
  do {
    buf[i++] = '0' + (val % 10);
    val /= 10;
  } while (val > 0);
  while (i > 0) *p++ = buf[--i];    
  return p;
}


static char *utoa_hex(char *p, uintptr_t val) {
  char buf[17];                // 64 位指针最多 16 个十六进制位 + '\0'
  int i = 0;
  do {
    int d = val & 0xf;
    buf[i++] = (d < 10) ? '0' + d : 'a' + d - 10;
    val >>= 4;
  } while (val > 0);
  while (i > 0) *p++ = buf[--i];
  return p;
}


static char *itoa_dec(char *p, int val) {
  if (val < 0) {
    *p++ = '-';
    val = -val;
  }
  return utoa_dec(p, (unsigned int)val);
}

static char *lutoa_dec(char *p, unsigned long val) {
  char buf[21];
  int i = 0;
  do {
    buf[i++] = '0' + (val % 10);
    val /= 10;
  } while (val > 0);
  while (i > 0) *p++ = buf[--i];
  return p;
}


static char *ltoa_dec(char *p, long val) {
  if (val < 0) {
    *p++ = '-';
    val = -val;
  }
  return lutoa_dec(p, (unsigned long)val);
}


static char *pad_zeros(char *start, char *end, int width) {
  char *ins = (start[0] == '-') ? start + 1 : start;
  int len = end - ins;
  while (len < width) {
    char *q = end;
    while (q > ins) { q[0] = q[-1]; q--; }
    ins[0] = '0';
    end++;
    len++;
  }
  return end;
}


int vsprintf(char *out, const char *fmt, va_list ap) {
  char *p = out;

  for (; *fmt; fmt++) {
    if (*fmt != '%') {
      *p++ = *fmt;               
      continue;
    }

    fmt++;                        // 跳过 '%'
    int width = 0;
    int zero_pad = 0;
    if (*fmt == '0') { zero_pad = 1; fmt++; }
    while (*fmt >= '0' && *fmt <= '9') {
      width = width * 10 + (*fmt - '0');
      fmt++;
    }
    int is_long = 0;
    while (*fmt == 'l') { is_long = 1; fmt++; }
    switch (*fmt) {
    case 's': {                   // %s: 字符串
      const char *s = va_arg(ap, const char *);
      while (*s) *p++ = *s++;
      break;
    }
    case 'd': {                   // %0Nld: 有符号十进制整数
      char *b = p;
      if (is_long) p = ltoa_dec(p, va_arg(ap, long));
      else p = itoa_dec(p, va_arg(ap, int));
      if (zero_pad) p = pad_zeros(b, p, width);
      break;
    }
    case 'u': {                   // %0Nlu: 无符号十进制整数
      char *b = p;
      if (is_long) p = lutoa_dec(p, va_arg(ap, unsigned long));
      else p = utoa_dec(p, va_arg(ap, unsigned int));
      if (zero_pad) p = pad_zeros(b, p, width);
      break;
    }
    case 'x': {                   // %0Nlx: 十六进制整数（小写）
      char *b = p;
      if (is_long) p = utoa_hex(p, va_arg(ap, unsigned long));
      else p = utoa_hex(p, va_arg(ap, unsigned int));
      if (zero_pad) p = pad_zeros(b, p, width);
      break;
    }
    case 'p':                     // %p: 指针地址
      *p++ = '0';
      *p++ = 'x';
      p = utoa_hex(p, (uintptr_t)va_arg(ap, void *));
      break;
    case 'c':                     // %c: 单个字符（char 被提升为 int）
      *p++ = (char)va_arg(ap, int);
      break;
    case '%':                     // %%: 字面量百分号
      *p++ = '%';
      break;
    case '\0':                    // 遇到 "%\0" 这种格式串尾部
      goto done;
    default:                      // 不认识的格式符，跳过
      break;
    }
  }

done:
  *p = '\0';
  return p - out;
}


int printf(const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  char buf[512];
  int ret = vsprintf(buf, fmt, ap);
  va_end(ap);
  putstr(buf);
  return ret;
}



int sprintf(char *out, const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  int ret = vsprintf(out, fmt, ap);
  va_end(ap);
  return ret;
}

int vsnprintf(char *out, size_t n, const char *fmt, va_list ap) {
  if (n == 0) return 0;

  char buf[2048];                          
  int total = vsprintf(buf, fmt, ap);      

  
  size_t i;
  for (i = 0; i < n - 1 && buf[i]; i++) {
    out[i] = buf[i];
  }
  out[i] = '\0';

  return total;                            
}

int snprintf(char *out, size_t n, const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  int ret = vsnprintf(out, n, fmt, ap);
  va_end(ap);
  return ret;
}

#endif
