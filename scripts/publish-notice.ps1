$ErrorActionPreference = 'Stop'
$meta = Get-Content release.json -Raw -Encoding UTF8 | ConvertFrom-Json
$site = 'https://elite-financeiro-mobile.humorouseave4.chatgpt.site'
if ($meta.website -ne $site) { throw 'Canal mobile inesperado.' }
$mobile = Invoke-RestMethod -Uri ($site + '/version.json?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) -TimeoutSec 30 -Headers @{'Cache-Control'='no-cache'}
if ($mobile.version -ne $meta.version) { throw ('Publicacao bloqueada: mobile ' + $mobile.version + ' nao acompanha Windows ' + $meta.version) }
Write-Output ('Paridade do mobile confirmada: ' + $mobile.version)
$repo = $env:CHANNEL_REPOSITORY
if (!$repo -or $repo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Repositorio invalido.' }
$audience = if ($meta.audience) { $meta.audience } else { 'all' }
if ($audience -notin @('all','master')) { throw 'Publico de atualizacao invalido.' }
$publicNotes = Get-Content release-notes.md -Raw -Encoding UTF8
if (!$publicNotes.Trim()) { throw 'Notas publicas obrigatorias.' }
$releaseText = gh api ("repos/$repo/releases/tags/v" + $meta.version)
if ($LASTEXITCODE) { throw 'A Release ainda nao esta publicada.' }
$release = $releaseText | ConvertFrom-Json
if ($release.draft -or $release.prerelease) { throw 'O aviso exige uma versao estavel publicada.' }
$asset = @($release.assets | Where-Object { $_.name -eq $meta.asset })
if ($asset.Count -ne 1) { throw 'Executavel oficial nao encontrado.' }
if ($asset[0].digest -and $asset[0].digest -ne ('sha256:' + $meta.sha256)) { throw 'Integridade da Release divergente.' }
$published = @{
    version = $meta.version
    audience = $audience
    publicNotes = $publicNotes
    notes = $publicNotes
    downloadUrl = $asset[0].browser_download_url
    sha256 = $meta.sha256
    publishedAt = $release.published_at
}
$publishedJson = $published | ConvertTo-Json -Depth 6
$body = @{
    message = 'Atualizar aviso publico para ' + $meta.version
    content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($publishedJson))
    branch = 'main'
}
$existingText = gh api ("repos/$repo/contents/published.json") 2>$null
if ($LASTEXITCODE -eq 0) { $body.sha = ($existingText | ConvertFrom-Json).sha }
$requestFile = Join-Path $env:RUNNER_TEMP 'elite-published-notice.json'
[IO.File]::WriteAllText($requestFile, ($body | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
gh api ("repos/$repo/contents/published.json") --method PUT --input $requestFile --silent
if ($LASTEXITCODE) { throw 'Nao foi possivel publicar o aviso.' }
Write-Output ('Aviso atualizado para ' + $meta.version)
