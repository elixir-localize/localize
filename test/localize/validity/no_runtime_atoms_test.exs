defmodule Localize.Validity.NoRuntimeAtomsTest do
  # Atom counts are global, so nothing else may run alongside.
  use ExUnit.Case, async: false

  alias Localize.Validity

  # Each module with the validity data it checks codes against.
  @validity_types [
    {Validity.Language, :languages},
    {Validity.Script, :scripts},
    {Validity.Territory, :territories},
    {Validity.Subdivision, :subdivisions},
    {Validity.Unit, :units}
  ]

  # A valid code was made an atom by `String.to_atom/1` the first time it
  # was validated (rule 1), so validating every code the data holds, about
  # 15,000, made one atom for each code not yet an atom (441 on 2026-12-01,
  # in a fresh test VM). The atom
  # of a valid code is now a literal of its validity module. The count is
  # global, and another process may make an atom meanwhile, hence the slack.
  test "validating every code the validity data holds makes no atom" do
    codes =
      for {module, type} <- @validity_types,
          code <- Validity.all_valid(type) do
        {module, code}
      end

    # Load each module, and the atoms its literals hold, first: loading a
    # module adds its atoms.
    for {module, _type} <- @validity_types do
      Code.ensure_loaded!(module)
    end

    before = :erlang.system_info(:atom_count)

    for {module, code} <- codes do
      assert {:ok, atom, _status} = module.validate(code), inspect({module, code})
      assert is_atom(atom)
    end

    assert Enum.count_until(codes, 15_001) > 15_000
    assert :erlang.system_info(:atom_count) - before < 10
  end

  test "a valid language is the validity data's own atom" do
    assert Validity.Language.validate("QQQ") == {:ok, :qqq, :private_use}
    assert Validity.Language.validate(:en) == {:ok, :en, :regular}
  end

  # Every value and alias the `-u-` validity data holds for a key that
  # decodes to an atom still decodes, to an atom: a value the compiled atoms
  # missed would now be an error rather than a new atom.
  test "every -u- value in the validity data decodes to an atom" do
    validity = Localize.SupplementalData.validity(:u)

    failures =
      for {key, values} <- validity,
          key in ~w(ca co cf em fw hc ka kb kc kf kk kn ks lb lw ms mu nu ss va cu),
          {type, type_alias} <- values,
          text <- [type | type_alias |> List.wrap() |> Enum.filter(&is_binary/1)],
          not String.contains?(text, ["_", " "]) or key == "ca",
          result = Validity.U.decode(key, text),
          not decoded_to_atom?(result) do
        {key, text, result}
      end

    assert failures == []
  end

  defp decoded_to_atom?({:ok, {_key, value}}) do
    is_atom(value)
  end

  defp decoded_to_atom?(_other) do
    false
  end
end
