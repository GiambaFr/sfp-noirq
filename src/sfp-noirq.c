// SPDX-License-Identifier: GPL-2.0
/*
 * sfp-noirq — disable a single, electrically noisy IRQ line.
 *
 * Some SFP/SFP+ cages (notably XGS-PON ONU sticks used in the Banana Pi BPI-R4
 * and similar boards) leave the module-presence pin (mod-def0 / MOD_ABS)
 * floating, so it chatters thousands of times per second. Because the line is
 * wired to an *edge* interrupt, the kernel `sfp` driver occasionally loses its
 * debounce race and reports a spurious "module removed", briefly dropping the
 * link.
 *
 * The clean fix is a device-tree change (drop mod-def0-gpios from the sfp node),
 * but that needs reflashing. This tiny module is a zero-brick-risk alternative:
 * it calls disable_irq() on the offending line at load time and enable_irq() at
 * unload. The sfp driver keeps managing the link via its ~1 s poll, so presence
 * stays correct; only the chatter is silenced.
 *
 * Usage:  insmod sfp-noirq.ko irq=<N>
 *         (resolve <N> from /proc/interrupts, e.g. the "sfp1-mod-def0" line)
 */
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/interrupt.h>

static int irq = -1;
module_param(irq, int, 0444);
MODULE_PARM_DESC(irq, "IRQ number to disable (e.g. the sfp1-mod-def0 line)");

static bool armed;

static int __init sfpnoirq_init(void)
{
	if (irq < 0) {
		pr_err("sfp-noirq: 'irq' parameter is required (insmod sfp-noirq irq=N)\n");
		return -EINVAL;
	}
	disable_irq(irq);
	armed = true;
	pr_info("sfp-noirq: IRQ %d disabled (presence-line chatter suppressed)\n", irq);
	return 0;
}

static void __exit sfpnoirq_exit(void)
{
	if (armed) {
		enable_irq(irq);
		pr_info("sfp-noirq: IRQ %d re-enabled\n", irq);
	}
}

module_init(sfpnoirq_init);
module_exit(sfpnoirq_exit);
MODULE_LICENSE("GPL");
MODULE_AUTHOR("GiambaFR");
MODULE_DESCRIPTION("Disable a noisy edge IRQ line (e.g. SFP mod-def0 presence chatter)");
