# TR35 and ICU disagree on when an RBNF rule gives way to the rule before it

A spelled-out number is sometimes written with the rule before the one its size selects. TR35 and ICU use different conditions for this. No number formatted with CLDR's current rules is affected, but someone writing new rules, or implementing TR35, gets a different result from ICU.

All references are to CLDR `main` at `10396d06bab94d47ec94e06c95cc5d8f7d38ec24` (2026-12-28).

## Why the rule exists

These two rules spell hundreds:

```
100: << hundred;
101: << hundred and >>;
```

The number 200 selects the second rule, which would give "two hundred and zero". So the formatter goes back to the first rule and writes "two hundred".

## The two conditions

`docs/ldml/tr35-numbers.md`, lines 1789 to 1792:

> If that rule has two substitutions, its base value is not an even multiple of its divisor, and the number *is* an even multiple of the rule's divisor, use the rule that precedes it in the rule list.

ICU does not count substitutions. It asks whether the rule has one that writes the remainder, such as `>>` (`NFRule::shouldRollBack` in ICU4C, `NFRule.shouldRollBack` in ICU4J). The other two conditions are the same.

The results differ in two cases. This is 200 in ICU4J 79.1, where `=#,##0=` writes the number itself in digits:

| Rules | Substitutions in the second rule | ICU | By TR35 |
|---|---|---|---|
| `100: hundred;` `101: hundred and >>;` | One, a remainder | "hundred" | "hundred and zero" |
| `100: << hundred;` `101: << hundred or =#,##0=;` | Two, neither a remainder | "2 hundred or 200" | "2 hundred" |

## ICU's condition is the right one

The purpose is to avoid writing a remainder of zero, so what matters is whether the rule writes a remainder.

TR35's condition also makes two ways of writing the same rules give different results. By TR35's description of brackets, `100: hundred[ and >>];` spells 200 as "hundred". The same rules written out in full, as in the first row of the table, give "hundred and zero".

## Suggested fix to the specification

Replace "If that rule has two substitutions" with "If that rule has a substitution that formats the remainder (`>>`, `>>>`, or either with a descriptor between its token characters)".

ICU's API documentation for `RuleBasedNumberFormat` has the same sentence as TR35, in both ICU4C and ICU4J, and needs the same change.

## No CLDR data changes

The files in `common/rbnf` have 337 rules with a remainder as their only substitution and a base value that is not a multiple of the divisor. Only two of them cover a multiple of their divisor: the last rules of `%%cyrillic-lower-final` and `%%hebrew-0-99` in `root.xml`, both `91`, which would have to be given 100. Every rule that uses those two sets gives them a number below 100. No rule has the second row's shape.

[CLDR-18421](https://unicode-org.atlassian.net/browse/CLDR-18421), "Flesh out RBNF documentation", is accepted for CLDR 50, and this could be part of it.
