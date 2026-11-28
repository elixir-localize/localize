defmodule Localize.Gettext.MigrationSupportedLocalesTest do
  @moduledoc """
  A catalogue's plural categories are its own language's, whatever locales
  the application supports. Converting French catalogues in an application
  configured for `en` alone took English rules, so `0` was `other` where
  CLDR's French rule makes it `one`.

  """

  # `put_supported_locales/1` changes the supported locales for the VM.
  use ExUnit.Case, async: false

  alias Localize.Gettext.Migration

  @catalog """
  msgid ""
  msgstr ""
  "Language: fr\\n"
  "Plural-Forms: nplurals=2; plural=(n > 1);\\n"

  msgid "%{count} day ago"
  msgid_plural "%{count} days ago"
  msgstr[0] "il y a %{count} jour"
  msgstr[1] "il y a %{count} jours"
  """

  setup do
    original = Localize.supported_locales()
    on_exit(fn -> Localize.put_supported_locales(original) end)
  end

  defp converted_msgstr do
    {:ok, converted, _renames} =
      @catalog
      |> Expo.PO.parse_string!()
      |> Migration.convert(plurals: true)

    [message] = converted.messages
    IO.iodata_to_binary(message.msgstr)
  end

  test "a catalogue converts the same whether or not its language is supported" do
    all_supported = converted_msgstr()

    :ok = Localize.put_supported_locales([:en])
    assert converted_msgstr() == all_supported
  end
end
