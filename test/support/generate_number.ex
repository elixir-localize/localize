defmodule GenerateNumber do
  @moduledoc false
  require ExUnitProperties

  # A float is its sign, its 53 significant bits and its power of two, half of
  # them near one and half from anywhere a normal float can be, and one in 50
  # is zero. `StreamData.float/0` works a power of two out by a multiplication
  # for each of its bits, for every bit of every float: a thousand of them took
  # six seconds, and over the minute a test is given on a busy CI runner.
  def decimal do
    ExUnitProperties.gen all(
                           sign <- StreamData.member_of([1, -1]),
                           significand <- significand(),
                           exponent <- exponent()
                         ) do
      Decimal.from_float(sign * significand * :math.pow(2, exponent))
    end
  end

  # A float of 41 whole bits at most, to 1.1 trillion.
  def float do
    ExUnitProperties.gen all(
                           sign <- StreamData.member_of([1, -1]),
                           significand <- significand(),
                           exponent <- StreamData.integer(-112..-13)
                         ) do
      sign * significand * :math.pow(2, exponent)
    end
  end

  def integer do
    ExUnitProperties.gen all(integer <- StreamData.integer()) do
      integer
    end
  end

  defp significand do
    StreamData.frequency([
      {49, StreamData.integer(0x10_0000_0000_0000..0x1F_FFFF_FFFF_FFFF)},
      {1, StreamData.constant(0)}
    ])
  end

  # Of the significand's last bit, so a float near one has -52.
  defp exponent do
    StreamData.one_of([StreamData.integer(-112..60), StreamData.integer(-1_022..971)])
  end
end
