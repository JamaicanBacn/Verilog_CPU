# Explicit, volatile SRAM programming only. Run separately from the build.
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Programmer = 'C:\Gowin\Gowin_V1.9.12.03_x64\Programmer\bin\programmer_cli.exe'
)
$ErrorActionPreference = 'Stop'
$image = Join-Path $PSScriptRoot 'build\impl\pnr\md32.fs'
if (!(Test-Path -LiteralPath $image)) { throw 'Build the board image with make fpga first.' }
if (!(Test-Path -LiteralPath $Programmer)) { throw 'Specify the path to programmer_cli.exe with -Programmer.' }
if ($PSCmdlet.ShouldProcess('GW2AR-18', "Program and verify SRAM from $image")) {
    & $Programmer --device GW2AR-18 --operation_index 4 --fsFile $image
    if ($LASTEXITCODE -ne 0) { throw "Gowin Programmer failed with code $LASTEXITCODE" }
}
