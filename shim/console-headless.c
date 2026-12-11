/*
 * Milestone 1: no framebuffer writes on H870 until the live splash mapping,
 * format, and stride are verified. Shim diagnostics go to ramoops instead.
 */
#include <stdint.h>
#include "console.h"

volatile uint32_t *con_fb;

void con_clear(uint32_t bg)
{
	(void)bg;
}

void con_flush(void)
{
}

void con_skip(void)
{
}

void con_str(const char *label, const char *s)
{
	(void)label;
	(void)s;
}

void con_hex(const char *label, uint64_t v)
{
	(void)label;
	(void)v;
}

void con_hex2(const char *label, const char *a, uint32_t va,
	      const char *b, uint32_t vb)
{
	(void)label;
	(void)a;
	(void)va;
	(void)b;
	(void)vb;
}
