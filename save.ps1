[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Message
)

$ErrorActionPreference = 'Stop'

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$GitArgs
    )

    & git -C $PSScriptRoot @GitArgs
    if ($LASTEXITCODE -ne 0) {
        throw "git $($GitArgs -join ' ') failed with exit code $LASTEXITCODE."
    }
}

$branch = & git -C $PSScriptRoot branch --show-current
if ($LASTEXITCODE -ne 0) {
    throw 'Unable to determine the current Git branch.'
}
if ($branch.Trim() -ne 'main') {
    throw "Refusing to save from '$($branch.Trim())'; switch to main first."
}

$null = & git -C $PSScriptRoot remote get-url origin
if ($LASTEXITCODE -ne 0) {
    throw "Git remote 'origin' is not configured."
}

$status = & git -C $PSScriptRoot status --porcelain --untracked-files=all
if ($LASTEXITCODE -ne 0) {
    throw 'Unable to read Git status.'
}

if ($status) {
    Invoke-Git -GitArgs @('add', '--all')

    $changedFiles = @(& git -C $PSScriptRoot diff --cached --name-only --diff-filter=ACDMRTUXB)
    if ($LASTEXITCODE -ne 0) {
        throw 'Unable to determine which files changed.'
    }

    if ([string]::IsNullOrWhiteSpace($Message)) {
        $lessonFiles = @($changedFiles | Where-Object { $_ -match '\.(SLDPRT|SLDASM|SLDDRW)$' })
        if ($lessonFiles.Count -gt 0) {
            $messageFiles = $lessonFiles
        } else {
            $messageFiles = $changedFiles
        }

        $addedFiles = @(& git -C $PSScriptRoot diff --cached --diff-filter=A --name-only)
        if ($LASTEXITCODE -ne 0) {
            throw 'Unable to determine which files are new.'
        }
        $existingFiles = @($messageFiles | Where-Object { $_ -notin $addedFiles })
        if ($messageFiles.Count -gt 0 -and $existingFiles.Count -eq 0) {
            $action = 'create'
        } else {
            $action = 'update'
        }

        $fileNames = @(
            $messageFiles |
                ForEach-Object {
                    [System.IO.Path]::GetFileNameWithoutExtension($_).ToLowerInvariant() -replace '[^a-z0-9]+', '-'
                } |
                Where-Object { $_ } |
                Select-Object -Unique
        )
        if ($fileNames.Count -gt 0) {
            $fileLabel = $fileNames -join '-and-'
        } else {
            $fileLabel = 'project-files'
        }

        $lessonHistory = @(& git -C $PSScriptRoot log --reverse --format=%cI -- ':(glob)**/*.SLDPRT' ':(glob)**/*.SLDASM' ':(glob)**/*.SLDDRW')
        if ($LASTEXITCODE -ne 0) {
            throw 'Unable to determine the first SolidWorks lesson commit.'
        }

        $now = Get-Date
        if ($lessonHistory.Count -gt 0) {
            $firstLessonDate = [DateTimeOffset]::Parse($lessonHistory[0]).ToLocalTime().Date
            $dayNumber = [Math]::Max(1, [int](($now.Date - $firstLessonDate).TotalDays) + 1)
        } else {
            $dayNumber = 1
        }

        $timestamp = $now.ToString('HH:mm:ss-dd.MM.yyyy')
        $Message = "day$dayNumber-$action-$fileLabel-$timestamp"
    }

    Write-Host "Commit message: $Message"
    Invoke-Git -GitArgs @('commit', '-m', $Message)
} else {
    Write-Host 'No changes to commit; pushing any existing local commits.'
}

Invoke-Git -GitArgs @('push', 'origin', 'main')
