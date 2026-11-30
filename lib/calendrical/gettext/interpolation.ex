defmodule Calendrical.Gettext.Interpolation do
  @moduledoc false

  # The interpolation of Calendrical's messages: its exception messages,
  # which are developer-facing English text, as Localize's own are. It
  # formats MF2 as `Localize.Gettext.Interpolation` does but with
  # `bidi: :none`, so a message carries no bidi isolates around the values
  # it names.

  use Localize.Gettext.Interpolation, bidi: :none
end
