# Firefly tuning EEPROM levers

Fork addition: four previously compile-time / runtime-computed values are now
driven from EEPROM so they can be tuned from the configurator without
recompiling. Three are sensorless zero-cross levers aimed at high-inductance
motors (e.g. 5215 330KV on 12S) that desync near full power; the fourth is the
power-stage dead time.

## EEPROM byte map

These reuse the previously-unused `reserved_eeprom_3` region (bytes 13–16).
`Inc/eeprom.h`:

| Byte | Field | Meaning | Range |
|------|-------|---------|-------|
| 13 | `dead_time_set` | dead-time **offset**, centered (128 = board default, ±1 per unit) | 88–135 (UI −40..+7) |
| 14 | `min_bemf_counts_set` | steady-state BEMF confirmation count | 1–10 |
| 15 | `filter_level_set` | extra comparator filter samples (added) | 1–20 |
| 16 | `desync_sensitivity` | desync pre-emption interval-jump divisor shift | 1–4 |

## Backward-compatibility rule (important)

Levers 14–16 treat **`0` and `0xFF` as "use the compiled default."** Dead time
(byte 13) uses a **centered** encoding instead: stored `128` = board default
(`DEAD_TIME`), and `0`/`0xFF` (erased/unset) also map to the default. So a stock
or freshly-flashed ESC behaves exactly as upstream until a slider is moved.
**No `EEPROM_VERSION` bump.** (The configurator writes `0xFF` when a field sits
at its default, so untouched fields round-trip to a no-op.)

## Where each lever is applied (`Src/main.c`)

- **min_bemf** — steady-state `else` branch (`zero_crosses >= 5`). Startup
  branches unchanged. Overrides `min_bemf_counts_up/down`.
- **filter_level** — additive boost after all existing `filter_level`
  assignments, clamped to 30.
- **desync_sensitivity** — replaces the hard-coded `>> 1` in the desync
  pre-emption check with `>> firefly_dshift` (1–4; default 1 = ÷2).
- **dead_time** — authoritative final write after the `dead_time_override`
  brake block in `loadEEpromSettings` (runs after `read_flash_bin`, i.e. after
  the `initCorePeripherals` `DEAD_TIME` baseline). Effective value =
  `DEAD_TIME + (dead_time_set - 128)`, clamped `[1, 200]`. Clean per-MCU set:
  `TMR1->brk_bit.dtc` (ARTERY/F421), `LL_TIM_OC_SetDeadTime` (STMICRO/L431).
  Only those two MCU families; others keep `DEAD_TIME`.

## ⚠️ Dead time — floor intentionally removed

Dead time prevents shoot-through (both half-bridge FETs conducting at once → a
short through the FETs). Too-low dead time is **destructive** on a 12S/16S 90A
stage, unlike the sync levers which fail safe.

By **explicit, informed user decision**, the board-default floor was removed so
the value can be tuned *below* `DEAD_TIME` for a fine-tuned motor/ESC stack —
the ESC-damage risk is accepted. The only remaining clamp is an absolute
`[1, 200]` for register/integer safety (never 0/negative). The configurator
exposes a **board-aware** offset slider spanning the full linear register range
(effective 1–127): offset `[1 − DEAD_TIME, 127 − DEAD_TIME]` for the connected
board (−23..+103 on FIREFLY's DEAD_TIME=24, −119..+7 on the DEAD_TIME=120 targets,
−59..+67 on AT32DEV's 60). It shows the live effective dead time and warns when
negative (orange below default; red when effective ≤ ½ default) — advisory only;
the true shoot-through point is hardware-specific. **Each step = 1 `DEAD_TIME`
unit**, so a liked offset bakes in as `#define DEAD_TIME = <connected default> + offset`.

## MCU note (AT32F421 / STM32L431)

The TIM1-CH5 "comparator blanking" lever (STM32 G0/F0) doesn't exist on the
AT32F421 (analog comparator + EXTI) and is disabled on the L431
(`OutputBlankingSource = NONE`). Its software equivalent is `filter_level`.

## Targets

```
make TBS_12S_F421     # 12S, AT32F421 (ARTERY),  DEAD_TIME 120
make TBS_16S_L431     # 16S, STM32L431 (STMICRO), DEAD_TIME 120
make FIREFLY_G20_F051 # internal custom ESC, STM32F051K6U6 (STMICRO), DEAD_TIME 24
```
`FIREFLY_G20_F051` was ported from the internal `AM32-Firefly-2.18` tree: the
target block plus its custom `HARDWARE_GROUP_FIREFLY` pin map (in `Inc/targets.h`)
— note its phase A/C drive pins are swapped vs the stock `HARDWARE_GROUP_F0_B`,
so it is not interchangeable with a stock F0 group. The build auto-discovers it
(`get_targets` greps `FILE_NAME … _F051`), no makefile change needed. Its
`DEAD_TIME=24` means the dead-time slider centers on 24, not 120 — the
configurator help is worded generically (`= your target's default + offset`).

Toolchain installs locally (no sudo) via `make arm_sdk_install`.
Verified: all three build clean (F421 ~80% flash, L431 ~41%, F051 ~81%).
