# Credo configuration for Localize.
#
# Policy decisions (July 2026):
#
# * `Design.AliasUsage` is disabled. Localize deliberately fully
#   qualifies many calls because module names such as `Localize.List`,
#   `Localize.Date`, `Localize.Time`, `Localize.DateTime`,
#   `Localize.String` and `Localize.Calendar` shadow the standard
#   library when aliased. The preferred style is to alias Localize
#   submodules opportunistically when the trailing segment does NOT
#   clash with the stdlib, and never as a bulk conversion.
#
# * `Refactor.Nesting` stays at the default maximum depth of 2:
#   multi-clause helper functions with pattern matching are preferred
#   over nested case/cond/if.
#
# * `Refactor.CyclomaticComplexity` stays at the default of 9;
#   naturally-branchy functions (format token dispatch, options
#   resolution) carry inline `credo:disable` annotations with a
#   one-line justification instead of a raised global limit.
#
# * `Refactor.Apply` stays enabled; legitimate dynamic dispatch from
#   token/handler tables is annotated inline.
#
# Policy decision (October 2026):
#
# * `Localize.Credo.ErrorTuple` (`credo/checks/error_tuple.ex`) reports
#   every error tuple built with an atom or a string by a public function
#   of `lib/`: an error is `{:error, exception}`. A site whose atom a
#   contract outside Localize requires, such as Elixir's `Calendar` parse
#   callbacks, carries an inline `credo:disable-for-next-line` with the
#   reason; `Localize.Calendar.ISO` answers the Calendrical behaviour
#   throughout and is exempt for the whole file.
#
#   It reads neither `defp` nor `data/`. An atom built in a private
#   function is a private sum type naming which rule or lookup failed,
#   and one boundary turns it into the exception the caller sees:
#   `Localize.Number.Grammar.read_with/7` answers the fifteen rules of
#   the number grammar with one `Localize.InvalidValueError`, and
#   `Localize.DateTime.Formatter`'s day-period lookups are each a reason
#   to fall back to AM/PM. `data/` is the locale generation pipeline,
#   which `mix.exs` does not ship, so its errors are read by a
#   maintainer at a terminal and have no locale to be said in.
#
# Policy decision (November 2026):
#
# * `Localize.Credo.ExistingAtom` (`credo/checks/existing_atom.ex`) reports
#   every `Helpers.existing_atom/1`, `String.to_existing_atom/1`,
#   `:erlang.binary_to_existing_atom/2` and their list forms in a public
#   function of `lib/`. A public function matches the value it is given
#   against data it has read, or validates it; asking the VM whether the
#   atom exists answers differently before and after some other call has
#   loaded that data, which is how `"en-US"` took the world's hour cycle,
#   `"ussystem"` was an unknown measurement system and `"TA"` had no
#   currency (#70). A private helper probing a map it already holds is not
#   read; a public function that must probe the VM says why with an inline
#   `credo:disable-for-next-line`.
#
# Policy decision (September 2026):
#
# * `Localize.Credo.NoTryRescue` (`credo/checks/no_try_rescue.ex`)
#   reports every `try` and every function-level `rescue`, `catch`,
#   `else` or `after`. The agreed exceptions are a `rescue` of
#   `ArgumentError` around a lone `String.to_existing_atom/1` call,
#   and the `try`/`after` of the functions listed below, whose cleanup
#   is documented behaviour. Extending the list needs its own reason.
#
# Policy decision (November 2026):
#
# * `Localize.Credo.StructLiteral` (`credo/checks/struct_literal.ex`)
#   reports a struct literal outside a pattern, in every included tree: a
#   struct is built with `struct/2`, `struct!/2` or its module's
#   constructor, and `%Module{}` appears only where a pattern does (rule
#   15 of the system `CLAUDE.md`).
#
# Policy decision (November 30th, 2026):
#
# * `Localize.Credo.CldrCalendarType` (`credo/checks/cldr_calendar_type.ex`)
#   reports an atom or string literal in a calendar slot of `lib/` (a
#   `calendar:` option or field, a `calendar` default, the calendar argument
#   of a function below, and the same in `iex>` examples): a calendar is a
#   module, never a CLDR calendar type (rule 10 of the system `CLAUDE.md`).
#   Tests are not read, since they pass CLDR types to show them refused.
#
# Policy decision (December 25th, 2026):
#
# * `Localize.Credo.LocaleIdPassedOn` (`credo/checks/locale_id_passed_on.ex`)
#   reports a matched locale id passed on as a locale argument in `lib/`. A
#   locale is validated once at the public API and the `%Localize.LanguageTag{}`
#   is the argument of every function below it; the id is matched out only
#   where it is a key.
%{
  configs: [
    %{
      name: "default",
      strict: true,
      files: %{
        included: ["lib/", "test/", "laws/", "data/", "credo/"],
        excluded: ["test/support/data/"]
      },
      plugins: [{ExSlop, []}],
      requires: [
        "credo/checks/no_try_rescue.ex",
        "credo/checks/error_tuple.ex",
        "credo/checks/existing_atom.ex",
        "credo/checks/locale_as_text.ex",
        "credo/checks/locale_id_passed_on.ex",
        "credo/checks/struct_literal.ex",
        "credo/checks/cldr_calendar_type.ex"
      ],
      checks: %{
        disabled: [
          {Credo.Check.Design.AliasUsage, []}
        ],
        extra:
          [
            {Localize.Credo.NoTryRescue, allowed_try_after: [{Localize, :with_locale, 2}]},
            {Localize.Credo.ErrorTuple, files: %{included: ["lib/"]}},
            {Localize.Credo.ExistingAtom, files: %{included: ["lib/"]}},
            {Localize.Credo.LocaleAsText, files: %{included: ["lib/"]}},
            {Localize.Credo.LocaleIdPassedOn, files: %{included: ["lib/"]}},
            {Localize.Credo.StructLiteral, []},
            {Localize.Credo.CldrCalendarType,
             files: %{included: ["lib/"]},
             calendar_functions:
               for(
                 name <- [
                   :eras,
                   :quarters,
                   :months,
                   :days,
                   :day_periods,
                   :cyclic_years,
                   :month_patterns
                 ],
                 do: {"Localize.Calendar", name, 1}
               ) ++
                 [
                   {"Localize.DateTime", :numeric_separators, 1},
                   {"Localize.Calendar", :validate_calendar, 0}
                 ]}
          ] ++ Enum.map(ExSlop.recommended_checks(), &{&1, []})
      }
    }
  ]
}
