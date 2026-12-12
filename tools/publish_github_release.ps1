# Run in the user's authenticated PowerShell terminal.
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$repo = 'MingJien/study-chat-app-'
$branch = 'integration/tv3-ui-redesign'
$tag = 'v1.0.0'
$apk = Join-Path $repoRoot 'build\app\outputs\flutter-apk\app-release.apk'
$previousGitPager = $env:GIT_PAGER
$env:GIT_PAGER = 'cat'
Push-Location $repoRoot
try {
    function Assert-Success([string]$step) {
        if ($LASTEXITCODE -ne 0) { throw "$step failed (exit $LASTEXITCODE)." }
    }

    gh auth status
    Assert-Success 'GitHub CLI authentication'

    $actualBranch = (git branch --show-current).Trim()
    Assert-Success 'Read branch'
    if ($actualBranch -ne $branch) { throw "Expected branch '$branch', found '$actualBranch'. No changes made." }
    $actualRemote = (git remote get-url origin).Trim()
    Assert-Success 'Read origin'
    if ($actualRemote -notin @("https://github.com/$repo.git", "https://github.com/$repo", "git@github.com:$repo.git")) {
        throw "Unexpected origin: $actualRemote"
    }
    if (-not (Test-Path $apk)) { throw "Missing APK: $apk" }
    $pubspec = Get-Content (Join-Path $repoRoot 'pubspec.yaml')
    if (-not ($pubspec -match '^version:\s*1\.0\.0\+1\s*$')) {
        throw 'pubspec.yaml must still declare version 1.0.0+1 for this APK.'
    }
    $builtAt = (Get-Item $apk).LastWriteTime
    $runtimeRoots = @('lib', 'assets', 'android\app\src\main')
    $newer = @($runtimeRoots | ForEach-Object {
        Get-ChildItem (Join-Path $repoRoot $_) -Recurse -File |
            Where-Object { $_.LastWriteTime -gt $builtAt }
    })
    if ($newer.Count -gt 0) { throw 'Application sources/assets changed after APK build. Rebuild before publishing.' }

    $sensitive = '(?i)(^|/)(key\.properties|google-services\.json|firebase\.android\.json|[^/]*\.jks|[^/]*\.keystore|[^/]*\.pem|[^/]*\.p12|\.env(?!\.example$)[^/]*|service-account[^/]*\.json|[^/]*firebase-adminsdk[^/]*\.json)$'
    $tracked = @(git ls-files)
    Assert-Success 'Check tracked files'
    $trackedBad = @($tracked | Where-Object { $_ -match $sensitive })
    if ($trackedBad.Count -gt 0) { throw "Sensitive tracked paths detected: $($trackedBad -join ', '). Stop and review." }
    $staged = @(git diff --cached --name-only)
    Assert-Success 'Check staging area'
    $forbiddenPattern = '(^|/)(build|\.dart_tool|node_modules)/|\.(log|db|sqlite)$'
    $stagedBad = @($staged | Where-Object { $_ -match $sensitive -or $_ -match '^lib/features/auth_contacts/evidence/' -or $_ -match $forbiddenPattern })
    if ($stagedBad.Count -gt 0) { throw "Unsafe staged paths detected: $($stagedBad -join ', '). Review manually before publishing." }
    if ($staged.Count -gt 0) { Write-Host "Resuming $($staged.Count) source files already staged by the previous run." -ForegroundColor Cyan }
    git diff --check
    Assert-Success 'Whitespace check'

    # Check remote state and tag before staging or committing.
    $remoteBranch = (git ls-remote --heads origin "refs/heads/$branch")
    Assert-Success 'Check remote branch'
    if ($remoteBranch) {
        git fetch origin $branch --no-tags
        Assert-Success 'Fetch source branch'
        $remoteSha = ($remoteBranch -split '\s+')[0]
        git merge-base --is-ancestor $remoteSha HEAD
        if ($LASTEXITCODE -ne 0) { throw 'Remote branch contains commits not in local history. Do not force-push; review/merge first.' }
    } else {
        Write-Host "Remote branch '$branch' does not exist yet; it will be created by the first push." -ForegroundColor Cyan
    }
    $remoteTag = (git ls-remote --tags origin "refs/tags/$tag")
    Assert-Success 'Check release tag'
    if ($remoteTag) { throw "Tag $tag already exists on origin; refusing to overwrite." }
    $releases = gh release list --repo $repo --limit 100 --json tagName | ConvertFrom-Json
    Assert-Success 'Check existing releases'
    if (@($releases | Where-Object { $_.tagName -eq $tag }).Count -gt 0) {
        throw "Release $tag already exists; refusing to overwrite."
    }

    # List only modified/deleted tracked files and non-ignored new files. Never pass
    # ignored private paths to git add, even as exclusion pathspecs.
    $candidates = @(git -c core.quotePath=false ls-files --modified --deleted --others --exclude-standard | Sort-Object -Unique)
    Assert-Success 'List publishable candidates'
    $safeCandidates = @($candidates | Where-Object {
        $_ -notmatch $sensitive -and
        $_ -notmatch '^lib/features/auth_contacts/evidence/' -and
        $_ -notmatch $forbiddenPattern
    })
    for ($offset = 0; $offset -lt $safeCandidates.Count; $offset += 40) {
        $last = [Math]::Min($offset + 39, $safeCandidates.Count - 1)
        $batch = @($safeCandidates[$offset..$last])
        git add -A -- @batch
        Assert-Success 'Stage source files'
    }
    $staged = @(git diff --cached --name-only)
    Assert-Success 'Review staged paths'
    $forbidden = @($staged | Where-Object { $_ -match $sensitive -or $_ -match '^lib/features/auth_contacts/evidence/' -or $_ -match $forbiddenPattern })
    if ($forbidden.Count -gt 0) {
        throw "Unsafe files were staged: $($forbidden -join ', '). Review manually; nothing has been published."
    }
    git diff --cached --check
    Assert-Success 'Staged whitespace check'
    git diff --cached --stat
    Assert-Success 'Show staged summary'
    Write-Host "Staged $($staged.Count) publishable source files. Signing keys, local config and evidence are excluded." -ForegroundColor Cyan
    $confirmation = Read-Host "Commit and push branch '$branch', then publish APK as $tag? Type PUBLISH to continue"
    if ($confirmation -cne 'PUBLISH') {
        Write-Host 'Cancelled; staged files remain for review, and no remote changes were made.'
        return
    }
    if ($staged.Count -gt 0) {
        git commit -m 'feat: integrate study chat features and Android release updater'
        Assert-Success 'Commit source'
    }
    $sha = (git rev-parse HEAD).Trim()
    Assert-Success 'Read commit'
    git push -u origin $branch
    Assert-Success 'Push source branch'
    $remoteSha = ((git ls-remote --heads origin "refs/heads/$branch") -split '\s+')[0]
    Assert-Success 'Verify source branch'
    if ($remoteSha -ne $sha) { throw 'Remote branch commit differs from local commit. Release not created.' }

    $notes = @'
Bản Android đầu tiên của Study Chat (1.0.0+1). APK đã ký release, có thể cài trực tiếp trên Android.
Ứng dụng tự kiểm tra GitHub Releases khi khởi động và cho phép kiểm tra thủ công trong Cài đặt.
Android yêu cầu người dùng chấp thuận bước cài đặt/cập nhật; chưa kiểm thử cài đặt/cập nhật trực tiếp trên thiết bị.
'@
    gh release create $tag $apk --repo $repo --target $sha --title 'Study Chat v1.0.0' --notes $notes --latest
    Assert-Success 'Create GitHub Release'
    $release = gh release view $tag --repo $repo --json url,assets | ConvertFrom-Json
    Assert-Success 'Verify GitHub Release'
    $asset = @($release.assets | Where-Object { $_.name -eq 'app-release.apk' }) | Select-Object -First 1
    if (-not $asset) { throw 'Release exists but app-release.apk asset is missing.' }
    Write-Host "Source: https://github.com/$repo/tree/$branch"
    Write-Host "Release: $($release.url)"
    Write-Host "APK: $($asset.url)"
    Write-Host "Commit: $sha"
}
finally {
    Pop-Location
    if ($null -eq $previousGitPager) {
        Remove-Item Env:GIT_PAGER -ErrorAction SilentlyContinue
    } else {
        $env:GIT_PAGER = $previousGitPager
    }
}
