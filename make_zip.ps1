# Builds submission.zip for the SportWSB lab (Terraform + Kubernetes).
# Usage (from the repository root):  powershell -ExecutionPolicy Bypass -File .\make_zip.ps1
# Secrets are NEVER included: no terraform.tfvars, no .terraform/, no *.tfstate*, no .env*, no _reference_*, no .git.

$ErrorActionPreference = "Stop"
$root    = $PSScriptRoot
$zipPath = Join-Path $root "submission.zip"
$stage   = Join-Path ([System.IO.Path]::GetTempPath()) ("sportwsb_submission_" + [guid]::NewGuid())

# What goes into the zip (relative to the repo root)
$items = @(
    "app.py",
    "requirements.txt",
    "Dockerfile",
    ".dockerignore",
    "templates",
    ".github",
    "k8s",
    "terraform",
    "docs"
)

# Files/folders that must never be in the zip
$excludeNames = @("terraform.tfvars", ".terraform", "tfplan", "*.tfplan", "*.tfstate", "*.tfstate.*", ".env*", "__pycache__", "*.pyc")

New-Item -ItemType Directory -Path $stage | Out-Null
try {
    foreach ($item in $items) {
        $src = Join-Path $root $item
        if (-not (Test-Path $src)) { Write-Warning "Missing: $item"; continue }
        $dst = Join-Path $stage $item
        if ((Get-Item $src -Force).PSIsContainer) {
            New-Item -ItemType Directory -Path $dst -Force | Out-Null
            Copy-Item -Path (Join-Path $src "*") -Destination $dst -Recurse -Force
        } else {
            Copy-Item -Path $src -Destination $dst -Force
        }
    }
    # Hidden files like .terraform.lock.hcl / .dockerignore are copied above; now remove forbidden ones
    foreach ($pattern in $excludeNames) {
        Get-ChildItem -Path $stage -Recurse -Force -Filter $pattern -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force
    }

    # Safety check: refuse to build if anything secret-looking slipped through
    $bad = Get-ChildItem -Path $stage -Recurse -Force | Where-Object {
        $_.Name -eq "terraform.tfvars" -or $_.Name -like "*.tfstate*" -or $_.Name -like ".env*" -or
        $_.Name -eq ".terraform" -or $_.Name -eq ".git" -or $_.Name -like "_reference_*"
    }
    if ($bad) { throw "Forbidden files found: $($bad.FullName -join ', ')" }

    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
    # .NET ZipFile (instead of Compress-Archive) so hidden files like .dockerignore and .github are included
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
} finally {
    Remove-Item -Path $stage -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "Created $zipPath" -ForegroundColor Green
Write-Host "Contents:"
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try { $zip.Entries | ForEach-Object { "  " + $_.FullName } | Sort-Object } finally { $zip.Dispose() }
