#Requires -Version 5.1
<#
.SYNOPSIS
从 GitHub Release 安装 myloveou-infra 的某个功能。

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\install-infra.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\install-infra.ps1 -Feature platforms -Version v0.5.0
powershell -ExecutionPolicy Bypass -File .\scripts\install-infra.ps1 -Feature all -NoPrompt
#>
[CmdletBinding()]
param(
    [ValidateSet('core', 'platforms', 'service', 'media', 'metadata', 'catalog', 'watermark', 'audio', 'system', 'novels', 'release', 'tools', 'schedule', 'all')]
    [string]$Feature = '',

    [string]$Version = 'latest',
    [string]$Repo = 'MyLoveou/infra-bundle',
    [string]$Python = 'python',
    [string]$InstallDir = '',
    [string]$LocalWheels = '',

    [switch]$Force,
    [switch]$NoPrompt
)

$ErrorActionPreference = 'Stop'
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch {
    # Older .NET runtimes may not expose the enum; Invoke-WebRequest still uses the OS default.
}
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
} catch {
    # 旧版控制台可能不支持，保持默认编码
}

$features = @(
    @{ Key = 'core'; Label = '核心（配置 / 日志 / 错误 / 网络）' },
    @{ Key = 'platforms'; Label = '平台适配（番茄 / 起点 / 刺猬猫 / Pixiv / 抖音）' },
    @{ Key = 'service'; Label = '完整服务（资源池 + Redis + FastAPI）' },
    @{ Key = 'media'; Label = '图片处理 CLI' },
    @{ Key = 'metadata'; Label = '图片 / 视频元数据' },
    @{ Key = 'catalog'; Label = '能力目录' },
    @{ Key = 'watermark'; Label = '图片去水印' },
    @{ Key = 'audio'; Label = '音频文案提取' },
    @{ Key = 'system'; Label = '系统 / GPU 信息' },
    @{ Key = 'novels'; Label = '小说工作流' },
    @{ Key = 'release'; Label = '发布工具' },
    @{ Key = 'tools'; Label = '外部工具清单' },
    @{ Key = 'schedule'; Label = '定时任务' },
    @{ Key = 'all'; Label = '全部' }
)

$packageNames = @{
    core      = 'myloveou-infra-core'
    platforms = 'myloveou-infra-platforms'
    service   = 'myloveou-infra-service'
    media     = 'myloveou-infra-media'
    metadata  = 'myloveou-infra-metadata'
    catalog   = 'myloveou-infra-catalog'
    watermark = 'myloveou-infra-watermark'
    audio     = 'myloveou-infra-audio'
    system    = 'myloveou-infra-system'
    novels    = 'myloveou-infra-novels'
    release   = 'myloveou-infra-release'
    tools     = 'myloveou-infra-tools'
    schedule  = 'myloveou-infra-schedule'
    all       = 'myloveou-infra[all]'
}

function Select-Feature {
    Write-Host ''
    Write-Host '请选择要安装的功能：'
    for ($i = 0; $i -lt $features.Count; $i++) {
        Write-Host ("  {0}) {1,-10} {2}" -f ($i + 1), $features[$i].Key, $features[$i].Label)
    }
    $choice = Read-Host '输入序号 [2]'
    if ([string]::IsNullOrWhiteSpace($choice)) { $choice = '2' }
    $index = [int]$choice - 1
    if ($index -lt 0 -or $index -ge $features.Count) {
        throw '无效的选择'
    }
    return $features[$index].Key
}

function Get-ReleaseTag {
    if ($Version -ne 'latest') {
        return $(if ($Version.StartsWith('v')) { $Version } else { "v$Version" })
    }

    $gh = Get-Command gh -ErrorAction SilentlyContinue
    if ($gh) {
        $tag = & gh release view --repo $Repo --json tagName --jq .tagName 2>$null
        if ($LASTEXITCODE -eq 0 -and $tag) { return $tag.Trim() }
    }

    $headers = @{ 'User-Agent' = 'infra-install' }
    if ($env:GITHUB_TOKEN) {
        $headers['Authorization'] = "Bearer $($env:GITHUB_TOKEN)"
    }
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers
    return $release.tag_name
}

function Download-Wheels {
    param(
        [string]$Tag,
        [string]$TargetDir
    )

    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    $existing = @(Get-ChildItem -LiteralPath $TargetDir -Filter '*.whl' -File -ErrorAction SilentlyContinue)
    if ($existing.Count -gt 0 -and -not $Force) {
        Write-Host "[install-infra] 使用已缓存 wheels：$TargetDir"
        return
    }

    Get-ChildItem -LiteralPath $TargetDir -Filter '*.whl' -File -ErrorAction SilentlyContinue |
        Remove-Item -Force

    $gh = Get-Command gh -ErrorAction SilentlyContinue
    if ($gh) {
        Write-Host "[install-infra] 下载 release $Tag wheels（gh）..."
        & gh release download $Tag --repo $Repo --pattern '*.whl' --dir $TargetDir --clobber
        if ($LASTEXITCODE -ne 0) { throw 'gh release download 失败' }
        return
    }

    $token = $env:GITHUB_TOKEN
    if (-not $token) {
        throw '未找到 gh，且未设置 GITHUB_TOKEN。请先 gh auth login，或设置 GITHUB_TOKEN（需要 repo 读权限）'
    }

    $headers = @{
        'Authorization' = "Bearer $token"
        'Accept'        = 'application/octet-stream'
        'User-Agent'    = 'infra-install'
    }
    Write-Host "[install-infra] 下载 release $Tag wheels（GitHub API）..."
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/tags/$Tag" -Headers @{
        'Authorization' = "Bearer $token"
        'User-Agent'    = 'infra-install'
    }
    $assets = @($release.assets | Where-Object { $_.name -like '*.whl' })
    if ($assets.Count -eq 0) { throw "release $Tag 没有 wheel 资产" }

    foreach ($asset in $assets) {
        $out = Join-Path $TargetDir $asset.name
        Write-Host "  - $($asset.name)"
        Invoke-WebRequest -UseBasicParsing -Uri "https://api.github.com/repos/$Repo/releases/assets/$($asset.id)" `
            -Headers @{
                'Authorization' = "Bearer $token"
                'Accept'        = 'application/octet-stream'
                'User-Agent'    = 'infra-install'
            } -OutFile $out
    }
}

if (-not $Feature) {
    if ($NoPrompt) {
        $Feature = 'platforms'
    } else {
        $Feature = Select-Feature
    }
}

if (-not $packageNames.ContainsKey($Feature)) {
    throw "不支持的功能：$Feature"
}

if (-not $InstallDir) {
    $InstallDir = Join-Path $env:LOCALAPPDATA 'infra\wheels'
}

if ($LocalWheels) {
    if ($Version -eq 'latest') {
        throw '使用 -LocalWheels 时必须指定 -Version，例如 -Version v0.5.0'
    }
    $tag = if ($Version.StartsWith('v')) { $Version } else { "v$Version" }
    $wheelVersion = $tag -replace '^v', ''
    $targetDir = (Resolve-Path -LiteralPath $LocalWheels).Path
    if (-not (Get-ChildItem -LiteralPath $targetDir -Filter '*.whl' -File -ErrorAction SilentlyContinue)) {
        throw "目录中没有 wheel：$targetDir"
    }
    Write-Host "[install-infra] 使用本地 wheels：$targetDir"
} else {
    $tag = Get-ReleaseTag
    $wheelVersion = $tag -replace '^v', ''
    $targetDir = Join-Path $InstallDir $tag
    Write-Host "[install-infra] repo=$Repo tag=$tag feature=$Feature"
    Download-Wheels -Tag $tag -TargetDir $targetDir
}

$package = $packageNames[$Feature]
$spec = "$package==$wheelVersion"
Write-Host "[install-infra] pip install --find-links $targetDir $spec"
& $Python -m pip install --upgrade --find-links $targetDir --extra-index-url https://pypi.org/simple $spec
if ($LASTEXITCODE -ne 0) {
    throw 'pip install 失败'
}

Write-Host ''
Write-Host "[install-infra] 完成：$spec"
Write-Host "[install-infra] wheels 缓存：$targetDir"
