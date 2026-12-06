[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('application', 'installer')]
    [string]$Artifact,
    [Parameter(Mandatory)]
    [string]$SourceRoot,
    [Parameter(Mandatory)]
    [string]$DestinationRoot,
    [switch]$VerifySignature
)

$ErrorActionPreference = 'Stop'
$configPath = Join-Path (Split-Path -Parent $PSScriptRoot) ".github/signpath/$Artifact.xml"
[xml]$config = Get-Content -LiteralPath $configPath -Raw -Encoding utf8
$peFiles = @($config.SelectNodes("//*[local-name()='pe-file']"))
if ($peFiles.Count -eq 0) {
    throw "The SignPath configuration has no PE files: $Artifact"
}

$files = foreach ($peFile in $peFiles) {
    $relative = $peFile.GetAttribute('path')
    if ($relative -notmatch '^(?:[\p{L}\p{N}_.-]+/)*[\p{L}\p{N}_.-]+\.(?:exe|dll)$' -or
        $relative.Split('/') -contains '..' -or $relative.Split('/') -contains '.') {
        throw "Invalid SignPath artifact path: $relative"
    }
    $source = Join-Path $SourceRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Missing SignPath artifact file: $relative"
    }
    if ($VerifySignature -and
        (Get-AuthenticodeSignature -LiteralPath $source).Status -ne [System.Management.Automation.SignatureStatus]::Valid) {
        throw "Windows signature is invalid: $relative"
    }
    [pscustomobject]@{
        Source = $source
        Destination = Join-Path $DestinationRoot $relative
    }
}

# Validate the entire return set before replacing any file used by packaging.
foreach ($file in $files) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $file.Destination) -Force | Out-Null
    Copy-Item -LiteralPath $file.Source -Destination $file.Destination -Force
}
