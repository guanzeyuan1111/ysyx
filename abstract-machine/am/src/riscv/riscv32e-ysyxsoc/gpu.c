#include <am.h>

#define VGA_FB 0x21000000u
#define VGA_WIDTH 640
#define VGA_HEIGHT 480

void __am_gpu_config(AM_GPU_CONFIG_T *cfg) {
  *cfg = (AM_GPU_CONFIG_T) {
    .present = true,
    .has_accel = false,
    .width = VGA_WIDTH,
    .height = VGA_HEIGHT,
    .vmemsz = VGA_WIDTH * VGA_HEIGHT * sizeof(uint32_t),
  };
}

void __am_gpu_status(AM_GPU_STATUS_T *status) {
  status->ready = true;
}

void __am_gpu_fbdraw(AM_GPU_FBDRAW_T *ctl) {
  if (!ctl->pixels || ctl->w <= 0 || ctl->h <= 0)
    return;

  int left = ctl->x < 0 ? 0 : ctl->x;
  int top = ctl->y < 0 ? 0 : ctl->y;
  int64_t right = (int64_t)ctl->x + ctl->w;
  int64_t bottom = (int64_t)ctl->y + ctl->h;
  if (right > VGA_WIDTH) right = VGA_WIDTH;
  if (bottom > VGA_HEIGHT) bottom = VGA_HEIGHT;
  if (left >= right || top >= bottom)
    return;

  volatile uint32_t *fb = (volatile uint32_t *)VGA_FB;
  const uint32_t *pixels = ctl->pixels;
  for (int y = top; y < bottom; y++) {
    const uint32_t *src = pixels + (size_t)(y - ctl->y) * ctl->w + (left - ctl->x);
    volatile uint32_t *dst = fb + y * VGA_WIDTH + left;
    for (int x = left; x < right; x++)
      *dst++ = *src++;
  }
}
