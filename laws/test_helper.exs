# The Lynx laws of plans/formal-verification.md. Run them with
#
#     MIX_ENV=laws mix test --only laws
#
# which needs Elan with `lake` on the path; the root `lean-toolchain`
# file names the Lean version Lynx is built with.
Application.put_env(:localize, :default_locale, :en)

# Each `laws` group is one test, and Lean proves the groups in parallel.
# A group that takes Lean under a minute on its own can take longer while
# others run beside it (the decimal rounding group passed ExUnit's default
# 60 seconds on a four-core CI runner), and the plural rule sets take
# about a minute alone, so every group gets ten.
ExUnit.start(timeout: :timer.minutes(10))
