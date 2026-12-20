Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

Push-Location $repoRoot
try {
    $dirty = @(git status --porcelain)
    if ($LASTEXITCODE -ne 0) {
        throw 'git status failed'
    }
    if ($dirty.Count -gt 0) {
        throw 'Working tree is not clean. Commit or stash changes before bumping the patch version.'
    }

    $cargoTomlPath = Join-Path $repoRoot 'Cargo.toml'
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $content = [System.IO.File]::ReadAllText($cargoTomlPath, $utf8NoBom)

    $pattern = '(?ms)(\A.*?\[package\]\r?\n(?:(?!^\[).*\r?\n)*?version\s*=\s*")(\d+)\.(\d+)\.(\d+)(")'
    $match = [System.Text.RegularExpressions.Regex]::Match($content, $pattern)
    if (-not $match.Success) {
        throw "Could not locate [package] version in $cargoTomlPath"
    }

    $major = [int]$match.Groups[2].Value
    $minor = [int]$match.Groups[3].Value
    $patch = [int]$match.Groups[4].Value
    $oldVersion = "$major.$minor.$patch"
    $newVersion = "$major.$minor.$($patch + 1)"
    $tag = "v$newVersion"

    & git rev-parse --verify --quiet "refs/tags/$tag" | Out-Null
    if ($LASTEXITCODE -eq 0) {
        throw "Tag $tag already exists."
    }

    $updated = [System.Text.RegularExpressions.Regex]::Replace(
        $content,
        $pattern,
        ('${1}' + $newVersion + '${5}'),
        1
    )
    [System.IO.File]::WriteAllText($cargoTomlPath, $updated, $utf8NoBom)

    & cargo update --workspace --offline
    if ($LASTEXITCODE -ne 0) {
        throw 'cargo update --workspace --offline failed'
    }

    $changed = @(git diff --name-only)
    if ($LASTEXITCODE -ne 0) {
        throw 'git diff --name-only failed'
    }
    foreach ($file in $changed) {
        if ($file -ne 'Cargo.toml' -and $file -ne 'Cargo.lock') {
            throw "Unexpected modified file: $file"
        }
    }

    & git add Cargo.toml Cargo.lock
    if ($LASTEXITCODE -ne 0) {
        throw 'git add failed'
    }

    & git commit -m "release: $tag"
    if ($LASTEXITCODE -ne 0) {
        throw 'git commit failed'
    }

    & git tag $tag
    if ($LASTEXITCODE -ne 0) {
        throw "git tag $tag failed"
    }

    $sha = (& git rev-parse --short HEAD).Trim()
    Write-Host "Bumped windows-deck $oldVersion -> $newVersion (commit $sha, tag $tag)"
    Write-Host "Next: git push origin main $tag"
}
finally {
    Pop-Location
}
