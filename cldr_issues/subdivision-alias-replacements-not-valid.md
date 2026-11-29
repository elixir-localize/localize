# Two subdivision aliases are replaced by codes CLDR does not know

**Component:** supplemental data (`subdivisionAlias`), validity.

## Summary

`cn15` is replaced by `cnmn` and `cz611` by `cz663`, but neither replacement is a subdivision in CLDR's validity data or has a name in `common/subdivisions/en.xml`. The intended replacements are `cnnm` (Inner Mongolia) and `cz631` (Havlíčkův Brod).

## Details

Checked at `release-49`.

`common/supplemental/supplementalMetadata.xml` has:

```xml
<subdivisionAlias type="cn15" replacement="cnmn" reason="deprecated"/> <!-- ??? => ??? -->
<subdivisionAlias type="cz611" replacement="cz663" reason="deprecated"/> <!-- ??? => ??? -->
```

Both comments name no subdivision, where every alias around them does (`cn11` ⇒ `cnbj` Beijing, `cz612` ⇒ `cz632` Jihlava). `common/validity/subdivision.xml` lists `cnnm` but no `cnmn`, and `cz631~5` but no `cz663`. The pattern of the neighbouring aliases gives the intended values:

* **`cn15`** — the GB/T 2260 code of Inner Mongolia, after `cn11` Beijing to `cn14` Shanxi; its ISO 3166-2 code is `CN-NM`, CLDR's `cnnm`. `cnmn` looks like a transposition.

* **`cz611`** — Havlíčkův Brod, the first district of the old Vysočina region `cz61`, whose others are replaced in order: `cz612` ⇒ `cz632`, `cz613` ⇒ `cz633`, `cz614` ⇒ `cz634`, `cz615` ⇒ `cz635`. So `cz611` ⇒ `cz631`; `cz663` follows no pattern.

TR35 Annex C replaces a subdivision alias in a `-u-rg-` or `-u-sd-` value by its replacement, so `en-u-sd-cn15` becomes `en-u-sd-cnmn`, an identifier that is not valid. ICU 79 does so.

## Proposed fix

```xml
<subdivisionAlias type="cn15" replacement="cnnm" reason="deprecated"/> <!-- ??? => Inner Mongolia -->
<subdivisionAlias type="cz611" replacement="cz631" reason="deprecated"/> <!-- ??? => Havlíčkův Brod -->
```

A test that every `subdivisionAlias` replacement is a valid subdivision or region would catch others.

## Localize

Localize replaces a subdivision alias only by a valid subdivision, so it keeps `cn15` and `cz611`, both still valid as deprecated codes, until this is fixed.
