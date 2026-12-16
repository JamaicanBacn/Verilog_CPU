# Explicit, volatile SRAM programming only. Run separately from the build.
[CmdletBinding(SupportsShouldProcess)]
param(
    [switch]$SkipReadback,
    [string]$Programmer = 'C:\Gowin\Gowin_V1.9.12.03_x64\Programmer\bin\programmer_cli.exe'
)
$ErrorActionPreference = 'Stop'
$image = Join-Path $PSScriptRoot 'build\impl\pnr\md32.fs'
if (!(Test-Path -LiteralPath $image)) { throw 'Build the board image with make fpga first.' }
if (!(Test-Path -LiteralPath $Programmer)) { throw 'Specify the path to programmer_cli.exe with -Programmer.' }
# Some USB bridges support programming but fail the SRAM readback pass.
$operation = if ($SkipReadback) { 2 } else { 4 }
$action = if ($SkipReadback) { 'Program SRAM' } else { 'Program and verify SRAM' }
if ($PSCmdlet.ShouldProcess('GW2AR-18C', "$action from $image")) {
    $output = & $Programmer --device GW2AR-18C --operation_index $operation --fsFile $image
    $output | Where-Object { $_ -notmatch '\d+%' }
    if ($LASTEXITCODE -ne 0 -or ($output -match 'Error:|Verify failed')) {
        throw "Gowin Programmer reported an error (exit code $LASTEXITCODE)"
    }
}
