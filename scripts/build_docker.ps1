param([string]$Tag = 'vclear-aligners:0.1.6')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
# Docker compiles Flutter itself; a local Flutter installation is not required.
docker build --tag $Tag $root
if ($LASTEXITCODE -ne 0) { throw 'Docker image build failed.' }
