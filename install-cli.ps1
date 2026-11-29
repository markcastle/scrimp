# Installs or updates just the Scrimp command line, scrimp.exe on your PATH,
# with no Explorer menu:
#
#   irm https://raw.githubusercontent.com/markcastle/scrimp/main/install-cli.ps1 | iex
#
# For the whole app, use install.ps1 instead. This only tells install.ps1
# which to do, so both always install the same way.

$env:SCRIMP_COMMAND_LINE_ONLY = '1'
try {
    Invoke-Expression (Invoke-RestMethod 'https://raw.githubusercontent.com/markcastle/scrimp/main/install.ps1')
} finally {
    Remove-Item Env:SCRIMP_COMMAND_LINE_ONLY -ErrorAction SilentlyContinue
}
