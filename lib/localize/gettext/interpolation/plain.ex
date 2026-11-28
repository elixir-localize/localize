defmodule Localize.Gettext.Interpolation.Plain do
  @moduledoc false

  # The Gettext interpolation for Localize's own messages: its exception
  # messages and Mix task output, which are developer-facing English text.
  # It formats as `Localize.Gettext.Interpolation` does but with
  # `bidi: :none`, so they carry no bidi isolates; applications' messages
  # keep TR35's Default Bidi Strategy.

  use Localize.Gettext.Interpolation, bidi: :none
end
