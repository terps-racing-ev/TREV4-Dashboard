# Run after flashing. Keep credentials off the build machine's filesystem.
$ErrorActionPreference = 'Stop'
$cards = @(Get-Volume -FileSystemLabel TREVBOOT | Where-Object DriveLetter)
if ($cards.Count -ne 1) { throw 'Connect exactly one flashed TREVBOOT volume.' }
$root = "$($cards[0].DriveLetter):\"
$file = Join-Path $root 'wpa_supplicant.conf'
if (Test-Path -LiteralPath $file) { throw "Already configured at $file. Move it first to replace it." }
$template = Get-Content -Raw -LiteralPath "$PSScriptRoot\board\trev-dash\boot\wpa_supplicant.conf.example"
$id = (Read-Host 'UMD Directory ID').Trim() -replace '@umd\.edu$', ''
if ($id -notmatch '^[a-z0-9._-]+$') { throw 'Expected a UMD Directory ID.' }

# PEAP/MSCHAPv2 accepts an NT hash. Send UTF-16LE on stdin, never as an argument.
$secret = Read-Host 'UMD passphrase' -AsSecureString
if (!$secret.Length) { throw 'Empty passphrase.' }
$process = [Diagnostics.Process]::new()
$process.StartInfo.FileName = 'wsl.exe'
$process.StartInfo.Arguments = '-d Ubuntu -- openssl dgst -provider legacy -md4 -r'
$process.StartInfo.UseShellExecute = $false
$process.StartInfo.RedirectStandardInput = $true
$process.StartInfo.RedirectStandardOutput = $true
$bytes = [byte[]]::new(2 * $secret.Length)
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToGlobalAllocUnicode($secret)
try {
    [Runtime.InteropServices.Marshal]::Copy($ptr, $bytes, 0, $bytes.Length)
    [void]$process.Start()
    $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $process.StandardInput.Close()
    $result = $process.StandardOutput.ReadToEnd().Trim()
    $process.WaitForExit()
    if ($process.ExitCode -ne 0 -or $result -notmatch '^([0-9a-f]{32})\s') {
        throw 'Hashing failed. Check OpenSSL 3 in WSL Ubuntu.'
    }
    $profileText = $template.Replace('DirectoryID@umd.edu', "$id@umd.edu").Replace('"YOUR_PASSPHRASE"', "hash:$($Matches[1])")
    [IO.File]::WriteAllText($file, $profileText, [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $root 'diagnose.once'), '')
    Write-Host "Configured $root for UMD eduroam. Safely eject the card."
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeGlobalAllocUnicode($ptr)
    [Array]::Clear($bytes, 0, $bytes.Length)
    $secret.Dispose()
    $process.Dispose()
}
