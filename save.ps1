[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateNotNullOrEmpty()]
    [string]$Message
)

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$GitArgs
    )

    & git @GitArgs
    if ($LASTEXITCODE -ne 0) {
        throw "git $($GitArgs -join ' ') failed with exit code $LASTEXITCODE."
    }
}

$branch = & git branch --show-current
if ($LASTEXITCODE -ne 0) {
    throw 'Unable to determine the current Git branch.'
}
if ($branch.Trim() -ne 'main') {
    throw "Refusing to save from '$($branch.Trim())'; switch to main first."
}

$null = & git remote get-url origin
if ($LASTEXITCODE -ne 0) {
    throw "Git remote 'origin' is not configured."
}

$status = & git status --porcelain --untracked-files=all
if ($LASTEXITCODE -ne 0) {
    throw 'Unable to read Git status.'
}

if ($status) {
    Invoke-Git -GitArgs @('add', '--all')
    Invoke-Git -GitArgs @('commit', '-m', $Message)
} else {
    Write-Host 'No changes to commit; pushing any existing local commits.'
}

Invoke-Git -GitArgs @('push', 'origin', 'main')
