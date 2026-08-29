# sfp-noirq

Silence a chattering SFP presence interrupt on OpenWrt — the electrical noise
that makes the kernel `sfp` driver report spurious **`module removed`** events
and briefly drop your WAN link.

## The problem

Many SFP/SFP+ **XGS-PON ONU sticks** (WAS-110 clones and similar, e.g. running
the 8311 community firmware) leave the module-presence pin **`mod-def0`
/ `MOD_ABS`** electrically floating. On boards that wire that pin to an **edge**
interrupt — such as the **Banana Pi BPI-R4** (MediaTek MT7988 / `mediatek/filogic`) —
the line chatters several times per second, thousands of interrupts:

```
 97:     798068  ...  mt-eint  82 Edge      sfp1-mod-def0
```

The kernel `sfp` state machine debounces most of it, but every so often it loses
the race and logs:

```
sfp sfp1: module removed
mtk_soc_eth ... sfp-wan: Link is Down
... module <re-detected> < 1 s later ...
```

The stick never actually reboots (its uptime is continuous); it's just
electrical chatter on the presence GPIO being taken for a real removal.

## The fix

The *clean* fix is a device-tree change (drop `mod-def0-gpios` from the `sfp`
node), but that means patching/reflashing the boot image — risky and wiped by
every upgrade.

`sfp-noirq` is a **~30-line kernel module** that just calls `disable_irq()` on the
noisy line at load and `enable_irq()` at unload. The `sfp` driver keeps managing
the link through its ~1 s poll, so **presence stays correct** — only the edge
chatter is masked. Zero brick risk, instantly reversible (`rmmod`).

## Repository layout

```
src/                       the kernel module (sfp-noirq.c) + Kbuild Makefile
openwrt-package/sfp-noirq/  OpenWrt KernelPackage Makefile
router/etc/init.d/sfp-noirq  boot script (vermagic guard, status marker, IRQ-by-name)
scripts/detect-irq.sh      run ON the router: find the chattering IRQ
scripts/build.sh           on a build host: fetch the matching SDK + compile the .ko
scripts/deploy.sh          push the .ko + init script to a router
scripts/autoheal.sh        optional cron: rebuild+redeploy after a kernel upgrade
```

## Quick start

**1. Find the offending IRQ (on the router):**

```sh
scp scripts/detect-irq.sh root@ROUTER:/tmp/ && ssh root@ROUTER sh /tmp/detect-irq.sh
# -> "IRQ 97 (sfp1-mod-def0): 3 events/s  <-- CHATTERING, suppress with: insmod sfp-noirq irq=97"
```

**2. Build the module (on a Linux build host, x86_64):**

```sh
./scripts/build.sh --router root@ROUTER      # auto-detects OpenWrt version + target
# or explicitly:
./scripts/build.sh --version 25.12.5 --target mediatek/filogic
# -> prints out/sfp-noirq-<kernel>.ko
```

**3. Deploy it:**

```sh
./scripts/deploy.sh --router root@ROUTER --ko out/sfp-noirq-6.12.94.ko
# installs /etc/sfp-noirq.ko + /etc/init.d/sfp-noirq, enables at boot,
# adds all pieces to /etc/sysupgrade.conf, loads it now.
```

The scripts use plain `ssh`/`scp` — set up an SSH key (no passwords are stored
anywhere in this repo).

## ⚠️ Kernel upgrades

A kernel module is bound to its exact kernel (`vermagic`). After **any OpenWrt
upgrade that changes the kernel**, the shipped `.ko` no longer matches:

- The boot script **refuses to load a stale module** (it compares `vermagic` to
  `uname -r`), logs `daemon.err`, and writes `/tmp/sfp-noirq.status` = `STALE …`.
  Your router still boots fine — the fix is simply inactive until rebuilt.
- Rebuild + redeploy in one step: `./scripts/build.sh --router … && ./scripts/deploy.sh …`
- Or fully automate it with `scripts/autoheal.sh` on a cron:

  ```cron
  17 */6 * * * /path/to/scripts/autoheal.sh --router root@ROUTER >> ~/sfp-noirq.log 2>&1
  ```

  It only acts when the status is not `ACTIVE`, so it self-heals within the cron
  interval after an upgrade and stays silent otherwise.

## Notes

- The `[irq/97-sfp1-mod]` you may see in the process list is a **kernel thread**
  (threaded IRQ). You can't `kill` it (kernel threads ignore signals); once the
  IRQ is disabled it simply goes dormant. `disable_irq()` is the right lever.
- `los` chatter is usually already handled by the ONU firmware (e.g. 8311 forces
  RX_LOS low); this module targets the *presence* line specifically, but works on
  any IRQ number you give it.

## Tested on

- **Board:** Banana Pi BPI-R4 (MediaTek MT7988, OpenWrt `mediatek/filogic` target),
  OpenWrt 25.12.x, kernel 6.12.x.
- **SFP module:** Fibermall XGS-PON ONU SFP+ stick
  (<https://www.fibermall.com/sale-460693-xgspon-onu-sfp-stick.htm>) running the
  **8311 community firmware**.
- **Line:** Orange (France) FTTH.

The noisy `mod-def0` presence line is a property of this class of ONU stick, so
the same fix applies to equivalent WAS-110-style sticks on other SFP-cage boards
— just point the module at whichever IRQ `scripts/detect-irq.sh` flags.

## License

GPL-2.0 (the kernel module links against GPL kernel symbols). See `LICENSE`.
