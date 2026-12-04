# Build the standalone Windows executable and the release zip.
#
# Usage (from the repository root):
#   powershell -ExecutionPolicy Bypass -File tools\build_release.ps1
#
# Requirements:
#   - Python 3.8+ on PATH
#   - pip install pyinstaller
#
# Output:
#   release\wifi6tool.exe
#   release\nokia-wifi6-guide.zip

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    Write-Host "== cleaning =="
    Remove-Item -Recurse -Force "build", "dist", "release" -ErrorAction SilentlyContinue

    Write-Host "== building wifi6tool.exe =="
    python -m PyInstaller --noconfirm --clean --onefile `
        --name wifi6tool `
        --paths tools `
        --distpath dist `
        --workpath build `
        tools\wifi6tool.py

    Write-Host "== staging release =="
    $pkg = Join-Path $root "release\nokia-wifi6-guide"
    New-Item -ItemType Directory -Force -Path $pkg | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $pkg "tools") | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $pkg "examples") | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $pkg "docs") | Out-Null

    Copy-Item "README.md", "LICENSE" -Destination $pkg
    Copy-Item "tools\fake_acs.py", "tools\build_cfg_tar.py", "tools\wifi6tool.py" `
        -Destination (Join-Path $pkg "tools")
    Copy-Item "examples\*" -Destination (Join-Path $pkg "examples")
    Copy-Item "docs\*" -Destination (Join-Path $pkg "docs") -Recurse -Force
    Copy-Item "dist\wifi6tool.exe" -Destination $pkg
    Copy-Item "dist\wifi6tool.exe" -Destination (Join-Path $root "release")

    Write-Host "== zipping =="
    Compress-Archive -Path $pkg -DestinationPath `
        (Join-Path $root "release\nokia-wifi6-guide.zip") -Force

    Write-Host "== done =="
    Get-ChildItem (Join-Path $root "release") |
        Select-Object Name, Length |
        Format-Table -AutoSize
}
finally {
    Pop-Location
}
