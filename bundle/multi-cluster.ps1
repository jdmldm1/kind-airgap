param(
    [Parameter(Mandatory = $true)][ValidateSet("up", "down", "test")][string]$Action,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)
. (Join-Path $PSScriptRoot "scripts\common.ps1")

$script = Join-Path $PSScriptRoot "scripts\multi-cluster-$Action.ps1"
$params = @{}
$positional = @()
for ($i = 0; $i -lt $Rest.Count; $i++) {
    if ($Rest[$i] -match '^-(\w+)$') {
        $name = $Matches[1]
        if ($i + 1 -lt $Rest.Count -and $Rest[$i + 1] -notmatch '^-\w+$') {
            $params[$name] = $Rest[++$i]
        } else {
            $params[$name] = $true
        }
    } else {
        $positional += $Rest[$i]
    }
}
& $script @params @positional
