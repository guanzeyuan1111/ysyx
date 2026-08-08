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


int vsprintf(char *out, const char *fmt, va_list ap) {
  char *p = out;

  for (; *fmt; fmt++) {
    if (*fmt != '%') {
      *p++ = *fmt;               
      continue;
    }

    fmt++;                        // 跳过 '%'
    switch (*fmt) {
    case 's': {                   // %s: 字符串
      const char *s = va_arg(ap, const char *);
      while (*s) *p++ = *s++;
      break;
    }
    case 'd':                     // %d: 有符号十进制整数
      p = itoa_dec(p, va_arg(ap, int));
      break;
    case 'u':                     // %u: 无符号十进制整数
      p = utoa_dec(p, va_arg(ap, unsigned int));
      break;
    case 'x':                     // %x: 十六进制整数（小写）
      p = utoa_hex(p, va_arg(ap, unsigned int));
      break;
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
