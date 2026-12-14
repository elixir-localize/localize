# The Lynx laws of plans/formal-verification.md. Run them with
#
#     MIX_ENV=laws mix test --only laws
#
# which needs Elan with `lake` on the path; the root `lean-toolchain`
# file names the Lean version Lynx is built with.
Application.put_env(:localize, :default_locale, :en)

ExUnit.start()
