$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot 'AgentMD.Windows\AgentMD.Windows.csproj'
dotnet publish $project -c Release -r win-x64 --self-contained true `
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
  -o (Join-Path $PSScriptRoot '..\outputs\windows')
Write-Host 'Windows build complete: outputs\windows\AgentMD.exe'
