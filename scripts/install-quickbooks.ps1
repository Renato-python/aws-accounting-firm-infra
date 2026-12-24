$ErrorActionPreference = "Stop"

$WorkDir = "C:\Installers\QB"
$ExtractDir = "$WorkDir\Extracted"
New-Item -ItemType Directory -Force -Path $WorkDir, $ExtractDir | Out-Null

$ExePath = "$WorkDir\QuickBooksEnterprise24Trial.exe"
Read-S3Object -BucketName "cloudingress-qb-installers-pelle" -Key "QuickBooksEnterprise24Trial.exe" -File $ExePath

winget install --id 7zip.7zip -e --silent --accept-package-agreements --accept-source-agreements
& "C:\Program Files\7-Zip\7z.exe" x $ExePath -o"$ExtractDir" -y | Out-Null

$SetupExe = Get-ChildItem -Path $ExtractDir -Recurse -Filter "setup.exe" | Select-Object -First 1

$InstallArgs = '/s /v"/qn /norestart QB_LICENSENUM=6954-8386-6138-881 QB_PRODUCTNUM=954-232 INSTALLDIR=\"C:\Program Files\Intuit\QuickBooks\""'
$Process = Start-Process -FilePath $SetupExe.FullName -ArgumentList $InstallArgs -Wait -PassThru

Write-Host "Instalação finalizada com código: $($Process.ExitCode)"
