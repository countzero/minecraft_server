# Hardware

Read when choosing settings that depend on the machine, or when replacing it.

## Why This Machine

The alternative was the QNAP TBS-464 NAS, whose Celeron N5105 is about 70%
faster per core. The ZBOX won because it is dedicated and portable: it can be
carried to another home without taking the NAS and its data along, and game
load never slows the NAS. If the ZBOX proves too slow, an N100 or N150 mini PC
is the upgrade path, which is why names, roles and host names in this
repository say `minecraft`, never the hardware.

## Specifications

| Part    | Value                                                                   | Source |
| ------- | ----------------------------------------------------------------------- | ------ |
| Model   | Zotac ZBOX CI540 nano (`ZBOX-CI540NANO-BE`), fanless, 127 × 127 × 45 mm | [1]    |
| CPU     | Intel Core i5-4210Y, Haswell, 2 cores / 4 threads, 1.5-1.9 GHz, 11.5 W  | [2]    |
| ISA     | SSE4.2, AVX2                                                            | [2]    |
| RAM     | Kingston HyperX Impact HX316LS9IB/8, 8 GB DDR3L-1600, the only slot     | [1]    |
| Disk    | Samsung 850 EVO 120 GB (MZ-75E120B/EU), SATA, rated 75 TBW / 5 years    | [3]    |
| LAN     | Realtek RTL8111/8168, driver `r8169`, one Gigabit port                  | [4]    |
| Wi-Fi   | Intel Dual Band Wireless-AC 3160, driver `iwlwifi`, Bluetooth 4.0       | [4]    |
| USB     | 4 × USB 3.0, 2 × USB 2.0                                                | [1]    |
| Power   | 19 V / 40 W adapter; about 8 W idle, 23-24 W at full load               | [1][5] |
| BIOS    | B213P104, 2014-09-11; UEFI by default                                   | [4][6] |
| Sensors | `coretemp`: package and both cores, high and critical at 100 °C         | [4]    |

## Performance

| Benchmark (PassMark [8]) | i5-4210Y | Celeron N5105 | N100  |
| ------------------------ | -------- | ------------- | ----- |
| Single thread            | 878      | 1,492         | 1,879 |
| CPU Mark (all cores)     | 1,532    | 3,987         | 5,305 |

Minecraft's main loop runs on one core, so the single-thread row decides.
No TPS or MSPT measurement for this CPU was found anywhere; *Measurements* holds
the first one.

## Known Limits

- **Heat:** 96 °C in a CPU-only Prime95 run at 21 °C room temperature, no
  throttling detected. With the GPU also loaded, clocks fell to 0.6-1.0 GHz. A
  server without a display doesn't load the GPU. [5]
- **Thermal pad:** press samples shipped with the protective film still on the
  pad and idled near 80 °C; Zotac said only preproduction units were affected. [7]
- **Firmware:** the newest BIOS found is from 2014. Intel ended servicing for the
  CPU on 2021-06-30, so new CPU flaws get no microcode fix. [2]
- **Disk:** launched 2014, out of warranty. Treat it as disposable.

## SSD Health

Recorded before the server first ran.

| Attribute               | Value                                                     |
| ----------------------- | --------------------------------------------------------- |
| 177 Wear_Leveling_Count | Normalized 94, raw 108 (2026-12-15, 3,020 power-on hours) |
| 241 Total_LBAs_Written  | 23,110,632,485, about 11.8 TB of the rated 75 TBW         |
| Long self-test          | Completed without error (2026-12-15)                      |

## Measurements

A dash marks what has not been measured yet; the dashboards record it when two
players explore (`docs/operations.md` → *Dashboards*).

| Measurement                            | Value                                                     |
| -------------------------------------- | --------------------------------------------------------- |
| Chunky, 1,500-block radius: duration   | 27:17 for 35,721 chunks, about 22 chunks/s                |
| MSPT, two players exploring            | -                                                         |
| Server memory, two players exploring   | -                                                         |
| CPU package temperature, pregeneration | Average 55 °C, peak 60 °C, no throttling, 1.6 GHz average |
| CPU package temperature, play          | -                                                         |

### Load Test

On 2026-12-16, SoulFire 2.10.10 bots joined a copy of the world in offline mode
from a Windows PC over the box's 2.4 GHz Wi-Fi, one every 2.5 minutes up to 20,
each asking for a render distance of 8 and walking 20 to 60 blocks every 5 to
15 seconds inside the pregenerated area. Power is the CPU package from RAPL,
without the adapter, board, SSD and Wi-Fi.

| Bots | MSPT, 10 s average | Slowest tick in 10 s, 95th percentile | CPU package power | CPU package peak |
| ---- | ------------------ | ------------------------------------- | ----------------- | ---------------- |
| 0    | 0.2 ms             | 0.5 ms                                | 2.4 W             | 42 °C            |
| 1    | 5.5 ms             | 24 ms                                 | 2.8 W             | 44 °C            |
| 5    | 11.5 ms            | 41 ms                                 | 3.0 W             | 46 °C            |
| 10   | 16.3 ms            | 61 ms                                 | 3.1 W             | 49 °C            |
| 15   | 21.5 ms            | 98 ms                                 | 3.4 W             | 50 °C            |
| 20   | 26.7 ms            | 121 ms                                | 3.7 W             | 53 °C            |

The average stays below the 50 ms of a 20 TPS tick at 20 bots and grows about
1.1 ms per bot, but single ticks over 100 ms, a visible stutter, appear from 3
bots on and reach 120 to 170 ms from 11 bots on. The CPU never throttled, and
at 20 bots the Wi-Fi carried 5.9 Mbit/s with nothing queued. Bots generate no
terrain, build nothing and fight nothing, so real players reach these numbers
with fewer people online.

### GC Tuning

The same bots, 10 at a time, for 8 minutes per run, with a GC log and spark's
tick monitor at 100 ms. Under G1's defaults most ticks over 100 ms contained a
young collection: G1 may grow the young generation as long as a pause stays
under 200 ms, while the heap held only 500 to 700 MB of live objects.

| Run                                           | MSPT    | Slowest tick in 10 s, median / p90 | Ticks over 100 ms | GC pauses, longest |
| --------------------------------------------- | ------- | ---------------------------------- | ----------------- | ------------------ |
| Build 249, G1 defaults                        | 14.1 ms | 35 / 114 ms                        | 4                 | 14, 113 ms         |
| Build 249, pause goal 50 ms, compact headers  | 20.0 ms | 56 / 81 ms                         | 2                 | 76, 59 ms          |
| Build 277, G1 defaults                        | 17.5 ms | 30 / 103 ms                        | 8                 | 18, 101 ms         |
| Build 277, pause goal 100 ms, compact headers | 16.8 ms | 29 / 68 ms                         | 0                 | 16, 73 ms          |

A goal of 50 ms traded the long pauses for five times as many short ones and a
higher average; 100 ms kept the count and the average and removed the ticks over
100 ms. One run of each, so a single tick either way is within the noise.

## Sources

1. Zotac CI540 nano product page (archived):
   https://web.archive.org/web/20230717010412/https://www.zotac.com/us/product/mini_pcs/ci540-nano
2. Intel ARK, Core i5-4210Y:
   https://www.intel.com/content/www/us/en/products/sku/76611/intel-core-i54210y-processor-3m-cache-up-to-1-90-ghz/specifications.html
3. Samsung 850 EVO data sheet:
   https://download.semiconductor.samsung.com/resources/data-sheet/Samsung_SSD_850_EVO_Data_Sheet_Rev_3_1.pdf
4. Debian 13 hardware probe of a CI540 nano: https://linux-hardware.org/?probe=0627aaec47
5. SilentPCReview, CI540 nano power and thermals (archived):
   https://web.archive.org/web/2015/http://www.silentpcreview.com/article1417-page4.html
6. Zotac FAQ, C series UEFI install: https://www.zotac.com/faq/ci320-non-uefi-os-installation
7. TechPowerUp, CI540 nano thermal pad:
   https://www.techpowerup.com/202349/zotac-zbox-ci540-nano-production-flaw-unearthed
8. PassMark: https://www.cpubenchmark.net/cpu.php?cpu=Intel+Core+i5-4210Y+%40+1.50GHz,
   https://www.cpubenchmark.net/cpu.php?cpu=Intel+Celeron+N5105+%40+2.00GHz,
   https://www.cpubenchmark.net/cpu.php?cpu=Intel+N100&id=5157
