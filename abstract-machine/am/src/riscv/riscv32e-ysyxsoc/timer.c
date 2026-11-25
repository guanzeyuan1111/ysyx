#include <am.h>
#include <riscv/riscv.h>

#define CLINT_BASE 0x02000000
#define CLINT_FREQ_MHZ 500

void __am_timer_init() {
}

void __am_timer_uptime(AM_TIMER_UPTIME_T *uptime) {
  uint64_t mtime = (uint64_t)inl(CLINT_BASE + 4) << 32 | inl(CLINT_BASE);
  uptime->us = mtime / CLINT_FREQ_MHZ;
}

void __am_timer_rtc(AM_TIMER_RTC_T *rtc) {
  rtc->second = 0;
  rtc->minute = 0;
  rtc->hour   = 0;
  rtc->day    = 0;
  rtc->month  = 0;
  rtc->year   = 1900;
}
