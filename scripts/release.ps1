# Create a version tag and push it so GitHub Actions builds a release.
#
# Usage:
#   npm run release -- -Version 0.2.0
#   npm run release -- -Version 0.2.0 -DryRun
#   npm run release -- -Version 1.0.0-beta.1
#
# Works with Windows PowerShell 5.1 and PowerShell 7. Keep this file in plain ASCII
# and do not redirect the error output of git: 5.1 stops at both.
#
# What it does:
#   1. Validates the version string
#   2. Updates the version in all files, lock files included (set-version.js)
#   3. Commits the version bump (unless -SkipCommit)
#   4. Creates annotated tag vX.Y.Z
#   5. Pushes commit + tag, which starts .github/workflows/release.yml
#
# Requirements: git, node, clean working tree (or -AllowDirty), push access.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $Version,

    [switch] $DryRun,
    [switch] $SkipCommit,
    [switch] $AllowDirty,
    [switch] $ForceTag
)

$ErrorActionPreference = "Stop"

# PowerShell goes on when a program fails, so ask for its exit code.
function Assert-Success([string] $what) {
    if ($LASTEXITCODE -ne 0) { throw "$what failed (exit code $LASTEXITCODE)." }
}

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# Strip optional leading v
$Version = $Version.Trim().TrimStart("v", "V")
if ($Version -notmatch '^\d+\.\d+\.\d+([.-].*)?$') {
    throw "Invalid version '$Version'. Expected semver like 0.2.0 or 1.0.0-beta.1"
}

$tag = "v$Version"
Write-Host "=== 6809Emu release $tag ===" -ForegroundColor Cyan

# Working tree check
$status = git status --porcelain
if ($status -and -not $AllowDirty) {
    Write-Host $status
    throw "Working tree is dirty. Commit/stash changes or pass -AllowDirty."
}

$branch = (git rev-parse --abbrev-ref HEAD).Trim()
if ($branch -ne "master" -and $branch -ne "main") {
    Write-Warning "Current branch is '$branch' (expected master/main)."
}

# Refuse to overwrite an existing tag unless forced
$tagExists = [bool](git tag --list $tag)
if ($tagExists -and -not $ForceTag) {
    throw "Tag $tag already exists. Use -ForceTag to move it (dangerous) or pick a new version."
}

$versionFiles = "package.json", "package-lock.json", "src-tauri/tauri.conf.json", "Cargo.toml", "Cargo.lock"

Write-Host "Bumping version files..."
if ($DryRun) {
    Write-Host "  [dry-run] would set version $Version in $($versionFiles -join ', ')"
} else {
    node scripts/set-version.js $Version
    Assert-Success "Setting the version"
}

if (-not $SkipCommit -and -not $DryRun) {
    git add $versionFiles
    Assert-Success "git add"
    $pending = git diff --cached --name-only
    if ($pending) {
        git commit -m "chore: release $tag"
        Assert-Success "git commit"
        Write-Host "Committed version bump."
    } else {
        Write-Host "No version file changes to commit."
    }
}

if ($DryRun) {
    Write-Host "[dry-run] would create tag $tag and push branch + tag"
    Write-Host "Done (dry-run)."
    exit 0
}

if ($tagExists -and $ForceTag) {
    git tag -d $tag
    if (git ls-remote --tags origin $tag) {
        git push origin ":refs/tags/$tag"
        Assert-Success "Deleting the old tag on origin"
    }
}

git tag -a $tag -m "Release $tag"
Assert-Success "git tag"
Write-Host "Created tag $tag"

Write-Host "Pushing $branch and $tag..."
git push origin $branch
Assert-Success "git push of $branch"
git push origin $tag
Assert-Success "git push of $tag"

$remote = (git remote get-url origin).Trim()
$repoWeb = $remote -replace '\.git$', '' -replace 'git@github\.com:', 'https://github.com/' -replace 'https://github.com/', 'https://github.com/'
if ($remote -match 'github\.com[:/](.+?)(?:\.git)?$') {
    $slug = $Matches[1]
    Write-Host ""
    Write-Host "Release workflow started:" -ForegroundColor Green
    Write-Host "  https://github.com/$slug/actions"
    Write-Host "  https://github.com/$slug/releases"
} else {
    Write-Host "Pushed. Check GitHub Actions for the release build."
}
