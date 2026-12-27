# The Japanese cup is half its size

**Component:** supplemental data (`convertUnits`).

## Summary

`cup-jp` is 100 mL. A Japanese measuring cup (カップ) is 200 mL, so every conversion to or from it is out by a factor of two.

## Details

Checked at `release-49-1` and at `main` 3d06507974.

`common/supplemental/units.xml` has:

```xml
<convertUnit source='kosaji' baseUnit='cubic-meter' factor='1*5*0.000001' systems="jpsystem"/>
<convertUnit source='osaji' baseUnit='cubic-meter' factor='1*15*0.000001' systems="jpsystem"/>
<convertUnit source='cup-jp' baseUnit='cubic-meter' factor='1*100*0.000001' systems="jpsystem"/>
```

The three are the measures of a Japanese recipe. The two spoons are right: a kosaji is 5 mL and an osaji 15 mL. The cup is 200 mL, as [Cup (unit)](https://en.wikipedia.org/wiki/Cup_(unit)#Japanese_cup) gives it.

The other cup in use in Japan, the one sold with rice cookers, is a gō of about 180 mL, so 100 mL is neither.

The factor has had this value since the units were added in CLDR-15296 (2023-06-05), and ICU 79.1 has the same in `icu4c/source/data/misc/units.txt`. `common/testData/units/unitsTest.txt` is generated from it, and expects 0.0001 cubic meters.

## Proposed fix

```xml
<convertUnit source='cup-jp' baseUnit='cubic-meter' factor='1*200*0.000001' systems="jpsystem"/>
```

`unitsTest.txt` needs to be generated again.

## Localize

Localize converts this unit by CLDR's factor, so it gives 100 mL until this is fixed.
