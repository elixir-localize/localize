# The Japanese length units are computed from an area

**Status:** filed as [CLDR-19991](https://unicode-org.atlassian.net/browse/CLDR-19991), 2026-12-27

**Component:** supplemental data (`unitConstants`, `convertUnits`).

## Summary

`shaku_to_m` is 4/121, which is the size in square meters of the area unit 勺 (shaku), not the length in meters of 尺 (shaku). A shaku is 10/33 of a meter, so all seven Japanese length units convert to a length 9.17 times too small: a `shaku-length` is 3.3 cm where it should be 30.3 cm.

## Details

Checked at `release-49-1` and at `main` 3d06507974.

`common/supplemental/units.xml` has:

```xml
<unitConstant constant="tsubo_to_m2" value="400/121" description="https://en.wikipedia.org/wiki/Japanese_units_of_measurement"/>
<unitConstant constant="shaku_to_m" value="4/121" description="https://en.wikipedia.org/wiki/Japanese_units_of_measurement"/>
```

The [page both constants cite](https://en.wikipedia.org/wiki/Japanese_units_of_measurement) lists two units romanized as "shaku" that differ in kanji:

* **尺, in the table of lengths** — 10/33 m, 30.30 cm.

* **勺, in the table of areas** — a hundredth of a tsubo, 4/121 m², 330.6 cm².

CLDR has the second value for the first unit.

CLDR's own data shows the same. A tsubo is a square whose side is one ken, and a ken is six shaku. With 10/33 a square `ken` is (60/33)² = 400/121 m², exactly `tsubo_to_m2`. With 4/121 it is 0.039 m², where `bu-jp`, the same area as a tsubo, is 3.306 m².

Every unit with `shaku_to_m` in its factor is affected:

| Unit | Meters in CLDR | Correct meters | Exact |
|---|---|---|---|
| `rin` | 0.0000331 | 0.000303 | 1/3300 |
| `sun` | 0.00331 | 0.0303 | 1/33 |
| `shaku-length` | 0.0331 | 0.303 | 10/33 |
| `shaku-cloth` | 0.0413 | 0.379 | 25/66 |
| `ken` | 0.198 | 1.818 | 20/11 |
| `jo-jp` | 0.331 | 3.030 | 100/33 |
| `ri-jp` | 428.4 | 3927.3 | 43200/11 |

The Japanese areas and volumes use `tsubo_to_m2` and `sho_to_m3`, and are not affected.

The constant has had this value since the units were added in CLDR-15296 (2023-06-05). ICU builds from the same data, and `icu4c/source/data/misc/units.txt` in ICU 79.1 has `shaku_to_m{"4/121"}`.

`common/testData/units/unitsTest.txt` is generated from the same constant, so its seven rows for these units expect the wrong lengths, and an implementation that agrees with it is wrong too.

## Proposed fix

```xml
<unitConstant constant="shaku_to_m" value="10/33" description="https://en.wikipedia.org/wiki/Japanese_units_of_measurement"/>
```

The factors that use the constant are right as they are. `unitsTest.txt` needs to be generated again.

A test that a square `ken` equals a `bu-jp` would have caught this.

## Localize

Localize converts these units by CLDR's factors, so it gives the same lengths until this is fixed.
