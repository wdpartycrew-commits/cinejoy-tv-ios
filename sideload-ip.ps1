<#
  Cinejoy TV iOS -> bouw een IPA in de cloud (zonder Mac) en zet klaar voor Sideloadly.
  Gebruik: PowerShell openen in deze map en draaien:  .\sideload-ip.ps1
  Je hebt alleen een gratis GitHub-account en je Apple ID nodig.
#>
$gh = 'C:\Program Files\GitHub CLI\gh.exe'
$git = 'C:\Program Files\Git\cmd\git.exe'
$repoName = 'cinejoy-tv-ios'
$ipa = Join-Path $PSScriptRoot 'CinejoyTV-unsigned.ipa'

if (!(Test-Path $gh)) { throw 'GitHub CLI ontbreekt: winget install GitHub.cli' }

# 1. GitHub login (alleen de eerste keer).
& $gh auth status 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Log eerst in op GitHub (kies GitHub.com -> HTTPS -> browser):' -ForegroundColor Cyan
    & $gh auth login --web --git-protocol https
    if ($LASTEXITCODE -ne 0) { throw 'GitHub-inloggen mislukt' }
}

# 2. Zet de lokale git-repo op en push naar GitHub.
if (!(Test-Path (Join-Path $PSScriptRoot '.git'))) {
    & $git init
    & $git config user.name 'Cinejoy Builder'
    & $git config user.email 'cinejoy@localhost'
    & $git add -A
    & $git commit -m 'Cinejoy TV iOS WKWebView port'
}
& $gh repo view $repoName 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Maak GitHub-repo $repoName en push..." -ForegroundColor Cyan
    & $gh repo create $repoName --public --source $PSScriptRoot --remote origin --push
    if ($LASTEXITCODE -ne 0) { throw 'Aanmaken/pushen van de repo mislukt' }
} else {
    $owner = & $gh api user --jq .login
    & $git remote add origin "https://github.com/$owner/$repoName" 2>$null
    & $git push -u origin HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Pushen naar de repo mislukt' }
}

# 3. Start de macOS-workflow en wacht op het resultaat.
$owner = & $gh api user --jq .login
$wfCount = & $gh api "repos/$owner/$repoName/actions/workflows" --jq '.total_count' 2>$null
if (!$wfCount -or $wfCount -eq '0') {
    Write-Host "`nGitHub Actions is nog niet actief op dit (nieuwe) account: de workflow wordt niet geregistreerd." -ForegroundColor Yellow
    Write-Host '  1) Verifieer je e-mailadres op https://github.com/settings/emails en open https://github.com/' -ForegroundColor Yellow
    Write-Host     "     $owner/$repoName/actions (soms duurt het even op een gloednieuw account)" -ForegroundColor Yellow
    Write-Host '  2) Draai dit script opnieuw.' -ForegroundColor Yellow
    Write-Host '  Of gebruik de meegeleverde Codemagic-backup: https://codemagic.io (codemagic.yaml staat al in de repo).' -ForegroundColor Yellow
    exit 1
}
Write-Host 'Start cloud-build op GitHub Actions (macOS)...' -ForegroundColor Cyan
& $gh workflow run 'build-ios.yml'
if ($LASTEXITCODE -ne 0) { throw 'Workflow kon niet worden gestart' }
Start-Sleep -Seconds 5
$runId = & $gh run list --workflow 'build-ios.yml' --limit 1 --json databaseId --jq '.[0].databaseId'
if (!$runId) { throw 'Geen workflow-run gevonden' }
& $gh run watch $runId --exit-status
if ($LASTEXITCODE -ne 0) { throw 'Cloud-build mislukt; bekijk de log met: gh run view' }

# 4. Download de IPA.
& $gh run download $runId --name 'CinejoyTV-unsigned-ipa' --dir $PSScriptRoot
if (!(Test-Path $ipa)) {
    $candidate = Get-ChildItem $PSScriptRoot -Recurse -Filter 'CinejoyTV-unsigned.ipa' | Select-Object -First 1
    if ($candidate) { Copy-Item $candidate.FullName $ipa -Force }
}
if (!(Test-Path $ipa)) { throw 'IPA niet gevonden in artifact' }

Write-Host "`nKLAAR: $ipa" -ForegroundColor Green
Write-Host 'Sleep dit bestand in Sideloadly (iPad staat al @USB klaar) en log in met je Apple ID.' -ForegroundColor Green
Invoke-Item $PSScriptRoot
