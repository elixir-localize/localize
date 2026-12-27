// Formats what each line of a file asks for with ICU, for the conformance
// tests to compare with Localize (`Localize.Test.Icu`).
//
//   icu_format REQUESTS ANSWERS
//
// A request is a line of fields separated by tabs, the kind first, then the
// locale as BCP 47. Its answer is the same line of the other file: "=" and
// the text, or "!" and ICU's name for the error.
//
//   number    LOCALE  NUMBER-SKELETON  NUMBER
//   range     LOCALE  NUMBER-SKELETON  FROM  TO
//   style     LOCALE  DATE-STYLE  TIME-STYLE  MILLISECONDS
//   skeleton  LOCALE  SKELETON  MILLISECONDS
//   pattern   LOCALE  SKELETON
//   formats   LOCALE  ID=PATTERN|ID=PATTERN...
//   matched   LOCALE  SKELETON  MILLISECONDS
//   interval  LOCALE  SKELETON  FROM  TO
//   list      LOCALE  TYPE  WIDTH  ITEM|ITEM...
//   relative  LOCALE  STYLE  NUMERIC-OR-AUTO  UNIT  OFFSET
//   plural    LOCALE  "cardinal" or "ordinal"  NUMBER-SKELETON  NUMBER
//
//   known     LOCALE
//   calendar  LOCALE NAMES CONTEXT WIDTH
//   display   LOCALE TYPE CODE
//   currency  LOCALE CODE NAME
//   week      LOCALE
//   region    CODE
//   delimit   LOCALE
//   measure   LOCALE
//   collate   LOCALE STRING STRING
//   collation LOCALE
//   ruled     FILE STRING STRING
//   unit      LOCALE UNIT CASE NUMBER
//   gender    LOCALE UNIT
//   preferred LOCALE UNIT USAGE NUMBER
//   used      LOCALE UNIT USAGE NUMBER
//
// NAMES are "months", "days", "quarters", "eras" or "ampm", answered with "|"
// between them; TYPE is "language", "script", "region" or "variant"; NAME is
// "symbol", "narrow", "name" or a plural category. "week" is the first day,
// the days of a first week and each day's part in the weekend; "region" the
// regions a region holds and its other codes; "delimit" the quotation marks;
// "collate" -1, 0 or 1 for the order of the two strings, and "collation" the
// locale whose rules ICU collates with; "ruled" is "collate" by the rules in a
// file, for those ICU has no data for. "unit" is a number of a unit at full
// width in a grammatical case, and "gender" the unit's own, empty for none.
// "preferred" is the unit the locale prefers for the usage, by its identifier,
// and "used" the number written in it.
//
// The answer to "plural" is the category, and to "known" is "yes" where ICU
// has data for the locale itself.
//
// "matched" is "skeleton" with the skeleton matched against the patterns the
// last "formats" gave and no others: ICU's own generator adds the patterns of
// the standard formats, which Localize does not (guides/icu_divergences.md).
//
// Times are written in UTC. Styles are "full", "long", "medium", "short" and
// "none"; list types "and", "or" and "units"; widths and relative styles
// "wide" or "long", "short" and "narrow".

#include <unicode/calendar.h>
#include <unicode/coll.h>
#include <unicode/datefmt.h>
#include <unicode/dtfmtsym.h>
#include <unicode/dtitvfmt.h>
#include <unicode/dtptngen.h>
#include <unicode/listformatter.h>
#include <unicode/locdspnm.h>
#include <unicode/measunit.h>
#include <unicode/numberformatter.h>
#include <unicode/numberrangeformatter.h>
#include <unicode/plurrule.h>
#include <unicode/region.h>
#include <unicode/reldatefmt.h>
#include <unicode/smpdtfmt.h>
#include <unicode/timezone.h>
#include <unicode/ucurr.h>
#include <unicode/udisplayoptions.h>
#include <unicode/tblcoll.h>
#include <unicode/ulocdata.h>
#include <unicode/uversion.h>

#include <cstdlib>
#include <fstream>
#include <iostream>
#include <map>
#include <memory>
#include <sstream>
#include <string>
#include <vector>

using namespace icu;

typedef std::vector<std::string> Fields;

static UnicodeString text(const std::string &s) { return UnicodeString::fromUTF8(s); }

static Locale locale(const std::string &tag, UErrorCode &e) {
  return Locale::forLanguageTag(tag, e);
}

static DateFormat::EStyle date_style(const std::string &s) {
  if (s == "full") return DateFormat::kFull;
  if (s == "long") return DateFormat::kLong;
  if (s == "medium") return DateFormat::kMedium;
  if (s == "short") return DateFormat::kShort;
  return DateFormat::kNone;
}

static number::LocalizedNumberFormatter &formatter(const Fields &f, UErrorCode &e) {
  static std::map<std::string, number::LocalizedNumberFormatter> cache;
  std::string key = f[1] + "\t" + f[2];
  auto found = cache.find(key);
  if (found != cache.end()) return found->second;
  if (cache.size() > 64) cache.clear();
  auto made = number::NumberFormatter::forSkeleton(text(f[2]), e).locale(locale(f[1], e));
  return cache.emplace(key, made).first->second;
}

static DateTimePatternGenerator *generator(const std::string &tag, UErrorCode &e) {
  static std::string last;
  static std::unique_ptr<DateTimePatternGenerator> kept;
  if (tag != last || !kept) {
    kept.reset(DateTimePatternGenerator::createInstance(locale(tag, e), e));
    last = tag;
  }
  return kept.get();
}

static UnicodeString one_number(const Fields &f, UErrorCode &e) {
  return formatter(f, e).formatDecimal(f[3], e).toString(e);
}

static UnicodeString range(const Fields &f, UErrorCode &e) {
  auto each = number::NumberFormatter::forSkeleton(text(f[2]), e);
  auto both = number::NumberRangeFormatter::withLocale(locale(f[1], e)).numberFormatterBoth(each);
  Formattable from(StringPiece(f[3]), e), to(StringPiece(f[4]), e);
  return both.formatFormattableRange(from, to, e).toString(e);
}

static UnicodeString known(const Fields &f, UErrorCode &e) {
  int32_t count = 0;
  const Locale *all = Locale::getAvailableLocales(count);
  for (int32_t i = 0; i < count; i++) {
    if (all[i].toLanguageTag<std::string>(e) == f[1]) return "yes";
  }
  return "no";
}

static UnicodeString plural(const Fields &f, UErrorCode &e) {
  UPluralType type = f[2] == "ordinal" ? UPLURAL_TYPE_ORDINAL : UPLURAL_TYPE_CARDINAL;
  std::unique_ptr<PluralRules> rules(PluralRules::forLocale(locale(f[1], e), type, e));
  if (U_FAILURE(e)) return UnicodeString();
  auto formatter = number::NumberFormatter::forSkeleton(text(f[3]), e).locale(locale(f[1], e));
  return rules->select(formatter.formatDecimal(f[4], e), e);
}

static UnicodeString style(const Fields &f, UErrorCode &e) {
  UnicodeString out;
  std::unique_ptr<DateFormat> d(DateFormat::createDateTimeInstance(
      date_style(f[2]), date_style(f[3]), locale(f[1], e)));
  if (!d) { e = U_MISSING_RESOURCE_ERROR; return out; }
  d->adoptTimeZone(TimeZone::createTimeZone("Etc/UTC"));
  return d->format(std::atof(f[4].c_str()), out);
}

static UnicodeString pattern(const Fields &f, UErrorCode &e) {
  DateTimePatternGenerator *g = generator(f[1], e);
  if (U_FAILURE(e)) return UnicodeString();
  return g->getBestPattern(text(f[2]), e);
}

static std::unique_ptr<DateTimePatternGenerator> given;

// Everything but the patterns is the locale's own.
static UnicodeString formats(const Fields &f, UErrorCode &e) {
  DateTimePatternGenerator *g = generator(f[1], e);
  given.reset(DateTimePatternGenerator::createEmptyInstance(e));
  if (U_FAILURE(e)) return UnicodeString();
  const UDateFormatStyle styles[] = {UDAT_FULL, UDAT_LONG, UDAT_MEDIUM, UDAT_SHORT};
  for (UDateFormatStyle s : styles) given->setDateTimeFormat(s, g->getDateTimeFormat(s, e), e);
  given->setDecimal(g->getDecimal());
  for (int i = 0; i < UDATPG_FIELD_COUNT; i++) {
    UDateTimePatternField field = (UDateTimePatternField)i;
    given->setAppendItemFormat(field, g->getAppendItemFormat(field));
    given->setAppendItemName(field, g->getAppendItemName(field));
  }
  // ICU starts every generator from the fields alone.
  for (const char *field : {"G", "y", "Q", "M", "w", "W", "E", "d", "D", "F", "a", "H", "m", "s", "S", "v"}) {
    UnicodeString conflict;
    given->addPattern(text(field), false, conflict, e);
  }
  std::stringstream s(f[2]);
  for (std::string item; std::getline(s, item, '|');) {
    size_t at = item.find('=');
    UnicodeString id = text(item.substr(0, at)), pattern = text(item.substr(at + 1)), conflict;
    given->addPatternWithSkeleton(pattern, id, true, conflict, e);
  }
  return UnicodeString();
}

// The empty generator has no hour cycle of its own for a "j".
static UnicodeString matched_pattern(const Fields &f, UErrorCode &e) {
  DateTimePatternGenerator *g = generator(f[1], e);
  if (U_FAILURE(e) || !given) return UnicodeString();
  UDateFormatHourCycle cycle = g->getDefaultHourCycle(e);
  const char *hour = cycle == UDAT_HOUR_CYCLE_11   ? "K"
                     : cycle == UDAT_HOUR_CYCLE_12 ? "h"
                     : cycle == UDAT_HOUR_CYCLE_24 ? "k"
                                                   : "H";
  UnicodeString skeleton = text(f[2]);
  skeleton.findAndReplace("j", hour);
  return given->getBestPattern(skeleton, e);
}

static UnicodeString with_pattern(const UnicodeString &p, const Fields &f, UErrorCode &e) {
  UnicodeString out;
  if (U_FAILURE(e)) return out;
  SimpleDateFormat d(p, locale(f[1], e), e);
  if (U_FAILURE(e)) return out;
  d.adoptTimeZone(TimeZone::createTimeZone("Etc/UTC"));
  return d.format(std::atof(f[3].c_str()), out);
}

static UnicodeString skeleton(const Fields &f, UErrorCode &e) {
  return with_pattern(pattern(f, e), f, e);
}

static UnicodeString matched(const Fields &f, UErrorCode &e) {
  return with_pattern(matched_pattern(f, e), f, e);
}

static UnicodeString interval(const Fields &f, UErrorCode &e) {
  static std::string last;
  static std::unique_ptr<DateIntervalFormat> kept;
  UnicodeString out;
  std::string key = f[1] + "\t" + f[2];
  if (key != last || !kept) {
    kept.reset(DateIntervalFormat::createInstance(text(f[2]), locale(f[1], e), e));
    last = key;
    if (U_FAILURE(e)) return out;
    kept->adoptTimeZone(TimeZone::createTimeZone("Etc/UTC"));
  }
  DateInterval both(std::atof(f[3].c_str()), std::atof(f[4].c_str()));
  FieldPosition ignored(FieldPosition::DONT_CARE);
  return kept->format(&both, out, ignored, e);
}

static UnicodeString list(const Fields &f, UErrorCode &e) {
  UListFormatterType type = f[2] == "or"      ? ULISTFMT_TYPE_OR
                            : f[2] == "units" ? ULISTFMT_TYPE_UNITS
                                              : ULISTFMT_TYPE_AND;
  UListFormatterWidth width = f[3] == "short"    ? ULISTFMT_WIDTH_SHORT
                              : f[3] == "narrow" ? ULISTFMT_WIDTH_NARROW
                                                 : ULISTFMT_WIDTH_WIDE;
  std::unique_ptr<ListFormatter> l(ListFormatter::createInstance(locale(f[1], e), type, width, e));
  UnicodeString out;
  if (U_FAILURE(e)) return out;
  std::vector<UnicodeString> items;
  std::stringstream s(f[4]);
  for (std::string item; std::getline(s, item, '|');) items.push_back(text(item));
  return l->format(items.data(), (int32_t)items.size(), out, e);
}

static URelativeDateTimeUnit relative_unit(const std::string &s) {
  if (s == "year") return UDAT_REL_UNIT_YEAR;
  if (s == "quarter") return UDAT_REL_UNIT_QUARTER;
  if (s == "month") return UDAT_REL_UNIT_MONTH;
  if (s == "week") return UDAT_REL_UNIT_WEEK;
  if (s == "day") return UDAT_REL_UNIT_DAY;
  if (s == "hour") return UDAT_REL_UNIT_HOUR;
  if (s == "minute") return UDAT_REL_UNIT_MINUTE;
  if (s == "mon") return UDAT_REL_UNIT_MONDAY;
  if (s == "tue") return UDAT_REL_UNIT_TUESDAY;
  if (s == "wed") return UDAT_REL_UNIT_WEDNESDAY;
  if (s == "thu") return UDAT_REL_UNIT_THURSDAY;
  if (s == "fri") return UDAT_REL_UNIT_FRIDAY;
  if (s == "sat") return UDAT_REL_UNIT_SATURDAY;
  if (s == "sun") return UDAT_REL_UNIT_SUNDAY;
  return UDAT_REL_UNIT_SECOND;
}

static UnicodeString relative(const Fields &f, UErrorCode &e) {
  static std::string last;
  static std::unique_ptr<RelativeDateTimeFormatter> kept;
  UnicodeString out;
  std::string key = f[1] + "\t" + f[2];
  if (key != last || !kept) {
    UDateRelativeDateTimeFormatterStyle s = f[2] == "short"    ? UDAT_STYLE_SHORT
                                            : f[2] == "narrow" ? UDAT_STYLE_NARROW
                                                               : UDAT_STYLE_LONG;
    kept.reset(new RelativeDateTimeFormatter(locale(f[1], e), nullptr, s,
                                             UDISPCTX_CAPITALIZATION_NONE, e));
    last = key;
  }
  if (U_FAILURE(e)) return out;
  double offset = std::atof(f[5].c_str());
  URelativeDateTimeUnit unit = relative_unit(f[4]);
  return f[3] == "numeric" ? kept->formatNumeric(offset, unit, out, e)
                           : kept->format(offset, unit, out, e);
}

static UnicodeString joined(const UnicodeString *names, int32_t from, int32_t count) {
  UnicodeString out;
  for (int32_t i = from; i < count; i++) {
    if (i > from) out.append(u'|');
    out.append(names[i]);
  }
  return out;
}

// The names a request asks for, and how many. The count is an argument of the
// calls that set it, so it is read only once they have returned: C++ leaves
// the order of a call's own arguments open.
static const UnicodeString *names_of(const DateFormatSymbols *names, const Fields &f,
                                     int32_t &count) {
  auto context = f[3] == "format" ? DateFormatSymbols::FORMAT : DateFormatSymbols::STANDALONE;
  auto width = f[4] == "wide"     ? DateFormatSymbols::WIDE
               : f[4] == "narrow" ? DateFormatSymbols::NARROW
               : f[4] == "short"  ? DateFormatSymbols::SHORT
                                  : DateFormatSymbols::ABBREVIATED;
  if (f[2] == "months") return names->getMonths(count, context, width);
  if (f[2] == "days") return names->getWeekdays(count, context, width);
  if (f[2] == "quarters") return names->getQuarters(count, context, width);
  if (f[2] == "ampm") return names->getAmPmStrings(count);
  if (f[4] == "wide") return names->getEraNames(count);
  if (f[4] == "narrow") return names->getNarrowEras(count);
  return names->getEras(count);
}

static UnicodeString calendar(const Fields &f, UErrorCode &e) {
  SimpleDateFormat d(text("y"), locale(f[1], e), e);
  if (U_FAILURE(e)) return UnicodeString();
  int32_t count = 0;
  const UnicodeString *names = names_of(d.getDateFormatSymbols(), f, count);
  // The weekdays are numbered from one.
  return joined(names, f[2] == "days" ? 1 : 0, count);
}

static UnicodeString display(const Fields &f, UErrorCode &e) {
  static std::string last;
  static std::unique_ptr<LocaleDisplayNames> kept;
  UnicodeString out;
  if (f[1] != last || !kept) {
    kept.reset(LocaleDisplayNames::createInstance(locale(f[1], e), ULDN_DIALECT_NAMES));
    last = f[1];
  }
  if (f[2] == "language") return kept->languageDisplayName(f[3].c_str(), out);
  if (f[2] == "script") return kept->scriptDisplayName(f[3].c_str(), out);
  if (f[2] == "region") return kept->regionDisplayName(f[3].c_str(), out);
  return kept->variantDisplayName(f[3].c_str(), out);
}

static UnicodeString currency(const Fields &f, UErrorCode &e) {
  Locale l = locale(f[1], e);
  UnicodeString code = text(f[2]);
  int32_t length = 0;
  const char16_t *name;
  if (f[3] == "symbol" || f[3] == "narrow" || f[3] == "name") {
    UCurrNameStyle style = f[3] == "symbol"   ? UCURR_SYMBOL_NAME
                           : f[3] == "narrow" ? UCURR_NARROW_SYMBOL_NAME
                                              : UCURR_LONG_NAME;
    name = ucurr_getName(code.getTerminatedBuffer(), l.getName(), style, nullptr, &length, &e);
  } else {
    name = ucurr_getPluralName(code.getTerminatedBuffer(), l.getName(), nullptr, f[3].c_str(),
                               &length, &e);
  }
  return U_FAILURE(e) ? UnicodeString() : UnicodeString(name, length);
}

static UnicodeString week(const Fields &f, UErrorCode &e) {
  std::unique_ptr<Calendar> c(Calendar::createInstance(locale(f[1], e), e));
  if (U_FAILURE(e)) return UnicodeString();
  std::stringstream out;
  out << c->getFirstDayOfWeek(e) << "|" << (int)c->getMinimalDaysInFirstWeek() << "|";
  for (int day = UCAL_SUNDAY; day <= UCAL_SATURDAY; day++) {
    UCalendarWeekdayType type = c->getDayOfWeekType((UCalendarDaysOfWeek)day, e);
    out << (type == UCAL_WEEKDAY ? "0" : "1");
  }
  return text(out.str());
}

static UnicodeString region(const Fields &f, UErrorCode &e) {
  const Region *r = Region::getInstance(f[1].c_str(), e);
  if (U_FAILURE(e)) return UnicodeString();
  std::stringstream out;
  std::unique_ptr<StringEnumeration> held(r->getContainedRegions(e));
  for (const char *code; held && (code = held->next(nullptr, e));) out << code << " ";
  out << "|" << r->getNumericCode() << "|" << Locale("und", f[1].c_str()).getISO3Country();
  return text(out.str());
}

static UnicodeString delimit(const Fields &f, UErrorCode &e) {
  ULocaleData *data = ulocdata_open(locale(f[1], e).getName(), &e);
  UnicodeString out;
  for (int type = 0; type < ULOCDATA_DELIMITER_COUNT && U_SUCCESS(e); type++) {
    char16_t mark[32];
    int32_t length = ulocdata_getDelimiter(data, (ULocaleDataDelimiterType)type, mark, 32, &e);
    if (type > 0) out.append(u'|');
    out.append(mark, length);
  }
  ulocdata_close(data);
  return out;
}

static UnicodeString measure(const Fields &f, UErrorCode &e) {
  Locale l = locale(f[1], e);
  int32_t height = 0, width = 0;
  ulocdata_getPaperSize(l.getName(), &height, &width, &e);
  UMeasurementSystem system = ulocdata_getMeasurementSystem(l.getName(), &e);
  std::stringstream out;
  out << (system == UMS_SI ? "metric" : system == UMS_US ? "us" : "uk") << "|";
  out << (height == 297 ? "a4" : "us_letter") << "|" << (l.isRightToLeft() ? "rtl" : "ltr");
  return text(out.str());
}

static UnicodeString collation(const Fields &f, UErrorCode &e) {
  std::unique_ptr<Collator> c(Collator::createInstance(locale(f[1], e), e));
  if (U_FAILURE(e)) return UnicodeString();
  return text(c->getLocale(ULOC_ACTUAL_LOCALE, e).getName());
}

static UnicodeString collate(const Fields &f, UErrorCode &e) {
  static std::string last;
  static std::unique_ptr<Collator> kept;
  if (f[1] != last || !kept) {
    kept.reset(Collator::createInstance(locale(f[1], e), e));
    last = f[1];
    if (U_FAILURE(e)) return UnicodeString();
  }
  return text(std::to_string((int)kept->compare(text(f[2]), text(f[3]), e)));
}

static UnicodeString ruled(const Fields &f, UErrorCode &e) {
  static std::string last;
  static std::unique_ptr<Collator> kept;
  if (f[1] != last || !kept) {
    std::ifstream file(f[1]);
    std::stringstream rules;
    rules << file.rdbuf();
    kept.reset(new RuleBasedCollator(text(rules.str()), e));
    last = f[1];
    if (U_FAILURE(e)) {
      kept.reset();
      return UnicodeString();
    }
  }
  return text(std::to_string((int)kept->compare(text(f[2]), text(f[3]), e)));
}

static number::LocalizedNumberFormatter unit_names(const Fields &f, UErrorCode &e) {
  MeasureUnit unit = MeasureUnit::forIdentifier(f[2], e);
  return number::NumberFormatter::withLocale(Locale::forLanguageTag(f[1], e))
      .unit(unit)
      .unitWidth(UNUM_UNIT_WIDTH_FULL_NAME);
}

static UnicodeString unit(const Fields &f, UErrorCode &e) {
  return unit_names(f, e)
      .unitDisplayCase(f[3])
      .formatDecimal(f[4], e)
      .toString(e);
}

static UnicodeString gender(const Fields &f, UErrorCode &e) {
  UDisplayOptionsNounClass noun_class =
      unit_names(f, e).formatInt(1, e).getNounClass(e);
  if (U_FAILURE(e) || noun_class == UDISPOPT_NOUN_CLASS_UNDEFINED) {
    return UnicodeString();
  }
  return text(udispopt_getNounClassIdentifier(noun_class));
}

static number::FormattedNumber used(const Fields &f, UErrorCode &e) {
  return unit_names(f, e).usage(f[3]).formatDecimal(f[4], e);
}

static UnicodeString preferred(const Fields &f, UErrorCode &e) {
  number::FormattedNumber formatted = used(f, e);
  return text(formatted.getOutputUnit(e).getIdentifier());
}

static UnicodeString answer(const Fields &f, UErrorCode &e) {
  const std::string &kind = f[0];
  if (kind == "number" && f.size() == 4) return one_number(f, e);
  if (kind == "range" && f.size() == 5) return range(f, e);
  if (kind == "calendar" && f.size() == 5) return calendar(f, e);
  if (kind == "display" && f.size() == 4) return display(f, e);
  if (kind == "currency" && f.size() == 4) return currency(f, e);
  if (kind == "week" && f.size() == 2) return week(f, e);
  if (kind == "region" && f.size() == 2) return region(f, e);
  if (kind == "delimit" && f.size() == 2) return delimit(f, e);
  if (kind == "measure" && f.size() == 2) return measure(f, e);
  if (kind == "collate" && f.size() == 4) return collate(f, e);
  if (kind == "collation" && f.size() == 2) return collation(f, e);
  if (kind == "unit" && f.size() == 5) return unit(f, e);
  if (kind == "gender" && f.size() == 3) return gender(f, e);
  if (kind == "preferred" && f.size() == 5) return preferred(f, e);
  if (kind == "used" && f.size() == 5) return used(f, e).toString(e);
  if (kind == "ruled" && f.size() == 4) return ruled(f, e);
  if (kind == "known" && f.size() == 2) return known(f, e);
  if (kind == "plural" && f.size() == 5) return plural(f, e);
  if (kind == "style" && f.size() == 5) return style(f, e);
  if (kind == "skeleton" && f.size() == 4) return skeleton(f, e);
  if (kind == "pattern" && f.size() == 3) return pattern(f, e);
  if (kind == "formats" && f.size() == 3) return formats(f, e);
  if (kind == "matched" && f.size() == 4) return matched(f, e);
  if (kind == "interval" && f.size() == 5) return interval(f, e);
  if (kind == "list" && f.size() == 5) return list(f, e);
  if (kind == "relative" && f.size() == 6) return relative(f, e);
  e = U_ILLEGAL_ARGUMENT_ERROR;
  return UnicodeString();
}

int main(int count, char **arguments) {
  if (count != 3) {
    std::cout << U_ICU_VERSION << std::endl;
    return 0;
  }
  std::ifstream requests(arguments[1]);
  std::ofstream answers(arguments[2]);
  for (std::string line; std::getline(requests, line);) {
    Fields fields;
    std::stringstream s(line);
    for (std::string field; std::getline(s, field, '\t');) fields.push_back(field);
    UErrorCode e = U_ZERO_ERROR;
    UnicodeString out = answer(fields, e);
    if (U_FAILURE(e)) {
      answers << "!" << u_errorName(e) << "\n";
    } else {
      std::string utf8;
      answers << "=" << out.toUTF8String(utf8) << "\n";
    }
  }
  return 0;
}
