# Firefly baseline ESC settings (AM32 2.20x, EEPROM layout 3)

`fireflySettings[192]` in `Src/main.c` is the **seed** for both Firefly targets
(`FIREFLY_G20_F051` PWM and `FIREFLY_G20_F051_CAN` DroneCAN). It is the 2.189
table the pilots flew, translated to the 2.20 EEPROM layout.

## How it is used

At boot `loadEEpromSettings()` reads the EEPROM page (0x08007C00). If byte 1
(`eeprom_version`) is not `EEPROM_VERSION` (3) - blank page, zeroed page, or a
2.189 page (version 2) - bytes 0..175 are replaced by the table and the page is
written back. Bytes 176..191 (CAN node id, esc index, require_arming, rates)
are always kept. Otherwise the page is used as-is.

So the EEPROM page **is** the settings store. Tune from the Firefly configurator
(https://firefly-am32-configurator.vercel.app) or am32.ca; saves persist. To
return a unit to the baseline, erase the page (or flash a `can_config_mN.bin`
from `tools/gen_firefly_can_config.py`) and power cycle.

The CAN image is a dual-input image: PWM/DShot capture and DroneCAN are both
compiled in. A board whose page carries a provisioned CAN node id (1..127) is
treated as a CAN drone: `input_type` is set to DroneCAN in RAM every boot,
which disables the capture interrupt. A board with no node id (0xFF) keeps the
page's input type (Auto by default) and behaves like the plain PWM image.

## Translation from the 2.189 table

| Bytes | 2.189 (layout 2) | 2.20x (layout 3) | Why |
|---|---|---|---|
| 5 | `'F'` (firmware name) | max_ramp 160 (0xA0) | new field; 160 = upstream default, keeps the compiled ramp speeds |
| 6 | `'i'` | minimum_duty_cycle 3 (30) | 2.18 derived min duty = startup_power/3 = 33 |
| 7 | `'r'` | disable_stick_calibration 0 | same behaviour as 2.18 |
| 8 | `'e'` | absolute_voltage_cutoff 0 | only used when low_voltage_cut_off == 2 (ours is 0) |
| 9-11 | `'f','l','y'` | current P/I/D 100/0/100 | upstream defaults; current limit is off (byte 44 = 102) |
| 12 | `' '` | active_brake_power 0 | off |
| 13-16 | `'G','2','0',0` | 0xFF x4 | Firefly tuning levers unset = compiled defaults |
| 23 | advance_level 2 | 26 (0x1A) | layout-3 encoding: (2<<3)+10, still 15 deg |
| 25 | startup_power 100 | 70 (0x46) | 2.20 startup duty = min_duty + startup_power = 30+70 = 100, as before |
| 26-175 | unchanged | unchanged | motor 980KV/14 poles, 25 kHz fixed PWM, comp PWM, auto-advance on, beep 10, servo 1040/1960/1500/50, sine changeover 15, drag 10, driving brake 10, temp limit off, current limit off, sine power 6, input auto |

## Firefly tuning levers (bytes 13-16, from am32-extra-sliders)

| Byte | Field | Meaning | Default |
|---|---|---|---|
| 13 | dead_time_set | centered offset, 128 = compiled DEAD_TIME (24). **On HARDWARE_GROUP_FIREFLY the effective value is floored at DEAD_TIME**; the slider can only add. | 0/0xFF |
| 14 | min_bemf_counts_set | steady-state BEMF confirmations (compiled 3) | 0/0xFF |
| 15 | filter_level_set | extra comparator filter samples, added, clamp 30 | 0/0xFF |
| 16 | desync_sensitivity | desync interval-jump divisor shift 1..4 (1 = /2) | 0/0xFF |

Details: `docs/firefly-sync-tuning.md`.
