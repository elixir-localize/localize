defmodule Localize.Data.ScriptMetadata do
  @moduledoc """
  Generates the Unicode script-to-subtag mapping ETF file from
  `Script_Metadata.csv`.

  Parses the CSV to build a map from Unicode script names, as
  `Unicode.script/1` names them (e.g. `:hiragana`,
  `:khitan_small_script`), to BCP 47 script subtag atoms (e.g.
  `:Hira`).

  """

  @doc """
  Generates the unicode_script_to_subtag_mapping from the CLDR
  repository's `Script_Metadata.csv`.

  ### Returns

  * A map of `%{script_name_atom => script_code_atom}`.

  """
  def generate_unicode_script_to_subtag_mapping do
    Localize.Data.script_metadata_path()
    |> File.read!()
    |> mapping_from_csv()
  end

  @doc """
  Builds the mapping from the text of `Script_Metadata.csv`.

  ### Arguments

  * `csv` is the text of `Script_Metadata.csv`.

  ### Returns

  * A map of `%{script_name_atom => script_code_atom}`.

  """
  def mapping_from_csv(csv) do
    csv
    |> String.split("\n")
    |> Enum.drop(2)
    |> Enum.map(&script_row/1)
    |> Enum.reject(&is_nil/1)
    |> Map.new()
  end

  defp script_row(line) do
    case String.split(line, ",") do
      [_number, name, code | _rest] ->
        {unicode_script_name(name), String.to_atom(code)}

      _other ->
        nil
    end
  end

  # The name `Unicode.script/1` gives a script: the UCD's long name, whose
  # words are joined by `_`, in lower case. The CSV writes the long name
  # with spaces and hyphens ("Khitan small script", "Tulu-Tigalari") and
  # its own capitals ("SignWriting"), so each space or hyphen becomes `_`
  # and the case is folded; splitting at capitals made `:sign_writing` and
  # `:"tulu-_tigalari"`, which no Unicode script is called.
  defp unicode_script_name(name) do
    name
    |> String.trim()
    |> String.replace([" ", "-"], "_")
    |> String.downcase()
    |> String.to_atom()
  end
end
