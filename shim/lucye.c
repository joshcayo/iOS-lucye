/*
 * LG G6 H870 (lucye, live board-id 0xc08) first-stage shim.
 * Keep display disabled; write stage diagnostics to the live ramoops console
 * zone, then reset for a safe test cycle. An XNU payload is opt-in at build
 * time and is not required to exercise this shim-only milestone.
 */
#include <stdint.h>
#include "console.h"
#include "loader.h"
#include "pstore.h"

#define PSCI_SYSTEM_RESET	0x84000009UL
#define APSS_WDT		0x09830000UL	/* live qcom,wdt node; 32768 Hz ticks */
#define WDT_RST			0x04
#define WDT_EN			0x08
#define WDT_BARK		0x10
#define WDT_BITE		0x14

#ifndef WDT_SECS
#define WDT_SECS		120
#endif

#define rsr(r) ({ uint64_t _v; __asm__ volatile("mrs %0, " r : "=r"(_v)); _v; })

static inline uint32_t rd32(uintptr_t a) { return *(volatile uint32_t *)a; }
static inline void wr32(uintptr_t a, uint32_t v) { *(volatile uint32_t *)a = v; }

static void __attribute__((noreturn)) psci_reset(void)
{
	register uint64_t x0 __asm__("x0") = PSCI_SYSTEM_RESET;
	__asm__ volatile("dsb sy; smc #0" : "+r"(x0) : : "memory");
	for (;;)
		__asm__ volatile("wfe");
}

static void delay_ms(unsigned ms)
{
	uint64_t end = rsr("cntpct_el0") + rsr("cntfrq_el0") / 1000 * ms;
	while (rsr("cntpct_el0") < end)
		;
}

extern char _end[];

void shim_main(uint64_t dtb)
{
	/* Stop the bootloader watchdog before touching ramoops or loading XNU. */
	uint32_t wdt_en = rd32(APSS_WDT + WDT_EN);
	uint32_t wdt_bite = rd32(APSS_WDT + WDT_BITE);
	wr32(APSS_WDT + WDT_EN, 0);
	__asm__ volatile("dsb sy" ::: "memory");

	plog_init();
	plog_str("LUCYE H870 SHIM: stage1\n");
	plog_hex("WDT_EN was", wdt_en);
	plog_hex("WDT_BITE was", wdt_bite);
	plog_hex("DTB", dtb);
	plog_hex("PAYLOAD", (uintptr_t)_end);

	/* Initialize framebuffer console */
	con_clear(BLUE);
	con_str("LUCYE H870", "display test");
	con_hex("FB_BASE", FB_BASE);
	con_hex("FB_W", FB_W);
	con_hex("FB_H", FB_H);
	con_hex("FB_STRIDE", FB_STRIDE);
	con_flush();

#if WDT_SECS
	/* A hung XNU test gets a warm reset, preserving the pstore log. */
	plog_hex("watchdog re-armed, secs", WDT_SECS);
	wr32(APSS_WDT + WDT_BARK, WDT_SECS * 32768);
	wr32(APSS_WDT + WDT_BITE, WDT_SECS * 32768);
	wr32(APSS_WDT + WDT_RST, 1);
	wr32(APSS_WDT + WDT_EN, 1);
#endif

#ifdef LUCYE_PAYLOAD
	const char *why = loader_boot_rd((uintptr_t)_end, dtb);
	plog_str("LOADER: ");
	plog_str(why);
	plog_str("\n");
#else
	plog_str("shim-only image; no XNU payload\n");
#endif

	plog_str("reset in 60s\n");
	delay_ms(60000);
	// psci_reset();
}

void secondary_main(uint64_t idx)
{
	(void)idx;
}

void exc_handler(uint64_t slot, uint64_t *regs)
{
	(void)regs;
	plog_hex("EXC slot", slot);
	plog_hex("ESR", rsr("esr_el1"));
	plog_hex("FAR", rsr("far_el1"));
	plog_hex("ELR", rsr("elr_el1"));
	// psci_reset();
}
