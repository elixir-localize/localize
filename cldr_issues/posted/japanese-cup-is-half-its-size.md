# The Japanese cup is half its size

**Status:** filed as [CLDR-19992](https://unicode-org.atlassian.net/browse/CLDR-19992), 2026-12-27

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

The three are the measures of a Japanese recipe. The two spoons are right: a kosaji is 5 mL and an osaji 15 mL. The cup is 200 mL:

* **[Kagawa Nutrition University, 味のものさし](https://www.eiyo.ac.jp/resources/ajinomonosashi.pdf)** — the university whose founder, Aya Kagawa (香川綾), devised the standard cup and spoons. Page 2 says that in 1948 she had a 200 cc cup made, with spoons of 30, 15 and 5 cc; page 5 gives the three sizes together: 計量カップ200ml, 大さじ15ml, 小さじ5ml.

* **[Hiroshima City, a sheet on measures](https://www.city.hiroshima.lg.jp/_res/projects/default_project/_page_/001/007/300/122404.pdf)** — one cup is 200 cc, a tablespoon 15 cc and a teaspoon 5 cc, with the cup for rice apart at 180 cc.

* **[National Institute of Health and Nutrition, 重量目安表 (2009)](https://www.nibn.go.jp/eiken/chosa/pdf/jyuryomeyasuhyo2009_2013ver.pdf)** — the table of weights for Japan's National Health and Nutrition Survey. Its measuring cups, MC1 and MC2, are 200 mL (page 4 of the PDF).

The other cup in use in Japan, the one sold with rice cookers, is a gō of about 180 mL, so 100 mL is neither.

The factor has had this value since the units were added in CLDR-15296 (2023-06-05), and ICU 79.1 has the same in `icu4c/source/data/misc/units.txt`. `common/testData/units/unitsTest.txt` is generated from it, and expects 0.0001 cubic meters.

## Proposed fix

```xml
<convertUnit source='cup-jp' baseUnit='cubic-meter' factor='1*200*0.000001' systems="jpsystem"/>
```

`unitsTest.txt` needs to be generated again.

## Localize

Localize converts this unit by CLDR's factor, so it gives 100 mL until this is fixed.
