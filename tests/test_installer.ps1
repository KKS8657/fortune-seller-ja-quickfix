$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("fs_mod_e2e_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))

Write-Host "Running E2E tests under PowerShell $($PSVersionTable.PSVersion) in $TempRoot" -ForegroundColor Cyan

# Helper C# to build a valid synthetic pakchunk0-Windows.pak (with real locres structure + minimal valid TTF ufont)
$builderCs = @"
using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;

public static class SyntheticPakBuilder
{
    private static void WriteBE16(byte[] b, int o, ushort v) { b[o] = (byte)(v >> 8); b[o + 1] = (byte)(v & 0xFF); }
    private static void WriteBE32(byte[] b, int o, uint v) { b[o] = (byte)(v >> 24); b[o + 1] = (byte)((v >> 16) & 0xFF); b[o + 2] = (byte)((v >> 8) & 0xFF); b[o + 3] = (byte)(v & 0xFF); }
    private static uint ReadBE32(byte[] b, int o) { return ((uint)b[o] << 24) | ((uint)b[o + 1] << 16) | ((uint)b[o + 2] << 8) | b[o + 3]; }

    private static uint CalcChecksum(byte[] buf, int offset, int length)
    {
        uint sum = 0;
        for (int i = 0; i < length; i += 4)
        {
            uint val = 0;
            for (int k = 0; k < 4 && (i + k) < length; k++)
                val |= ((uint)buf[offset + i + k]) << (24 - k * 8);
            sum = unchecked(sum + val);
        }
        return sum;
    }

    public static byte[] BuildMinimalJapaneseUFont(ushort upem)
    {
        // Minimal valid TrueType font with 2 tables: 'head' (54B -> 56B padded) and 'hhea' (36B)
        int headOff = 44;
        int headLen = 54;
        int hheaOff = 100;
        int hheaLen = 36;
        int ttfLen = 136;

        byte[] ttf = new byte[ttfLen];
        WriteBE32(ttf, 0, 0x00010000);
        WriteBE16(ttf, 4, 2);

        // Table dir 0: head
        ttf[12] = (byte)'h'; ttf[13] = (byte)'e'; ttf[14] = (byte)'a'; ttf[15] = (byte)'d';
        WriteBE32(ttf, 20, (uint)headOff);
        WriteBE32(ttf, 24, (uint)headLen);

        // Table dir 1: hhea
        ttf[28] = (byte)'h'; ttf[29] = (byte)'h'; ttf[30] = (byte)'e'; ttf[31] = (byte)'a';
        WriteBE32(ttf, 36, (uint)hheaOff);
        WriteBE32(ttf, 40, (uint)hheaLen);

        // head content
        WriteBE32(ttf, headOff + 0, 0x00010000);
        WriteBE32(ttf, headOff + 12, 0x5F0F3CF5); // magicNumber
        WriteBE16(ttf, headOff + 18, upem);

        // hhea content: ascender=1151, descender=-286
        WriteBE32(ttf, hheaOff + 0, 0x00010000);
        WriteBE16(ttf, hheaOff + 4, (ushort)1151);
        WriteBE16(ttf, hheaOff + 6, unchecked((ushort)(short)-286));

        WriteBE32(ttf, 16, CalcChecksum(ttf, headOff, headLen));
        WriteBE32(ttf, 32, CalcChecksum(ttf, hheaOff, hheaLen));

        uint whole = CalcChecksum(ttf, 0, ttfLen);
        WriteBE32(ttf, headOff + 8, unchecked(0xB1B0AFBAu - whole));

        byte[] ufont = new byte[4 + ttfLen + 4];
        Array.Copy(BitConverter.GetBytes(ttfLen), 0, ufont, 0, 4);
        Array.Copy(ttf, 0, ufont, 4, ttfLen);
        return ufont;
    }

    private static byte[] MakePakEntry(byte[] data)
    {
        byte[] entry = new byte[53 + data.Length];
        Array.Copy(BitConverter.GetBytes((ulong)0), 0, entry, 0, 8);
        Array.Copy(BitConverter.GetBytes((ulong)data.Length), 0, entry, 8, 8);
        Array.Copy(BitConverter.GetBytes((ulong)data.Length), 0, entry, 16, 8);
        Array.Copy(BitConverter.GetBytes((uint)0), 0, entry, 24, 4);
        using (SHA1 sha1 = SHA1.Create())
        {
            byte[] h = sha1.ComputeHash(data);
            Array.Copy(h, 0, entry, 28, 20);
        }
        Array.Copy(data, 0, entry, 53, data.Length);
        return entry;
    }

    public static void BuildSyntheticPak(string modLocresPath, string outPakPath, bool corruptFirstSourceHash)
    {
        byte[] modLoc = File.ReadAllBytes(modLocresPath);
        // Pad to 80613 and append UTF-16LE "ください" inside trailing padding? No, put inside real slot size.
        // Note: modLoc already contains "タロット". We add a trailing zero-padded slot of 80613 bytes
        // and include "ください" in the locres only if missing; if missing, we append it after string table (still inside slot bytes).
        byte[] locSlot = new byte[80613];
        Array.Copy(modLoc, 0, locSlot, 0, modLoc.Length);
        byte[] marker2 = Encoding.Unicode.GetBytes("ください");
        if (modLoc.Length + marker2.Length <= locSlot.Length)
        {
            Array.Copy(marker2, 0, locSlot, locSlot.Length - marker2.Length, marker2.Length);
        }

        if (corruptFirstSourceHash)
        {
            // Flip 1 bit in the first entry's source_hash
            int off = 16 + 1 + 8 + 4 + 4; // after entriesCount & nsCount
            off += 4; // ns_hash
            int nsLen = BitConverter.ToInt32(locSlot, off); off += 4 + (nsLen < 0 ? (-nsLen) * 2 : nsLen);
            off += 4; // keyCount
            off += 4; // key_hash
            int kLen = BitConverter.ToInt32(locSlot, off); off += 4 + (kLen < 0 ? (-kLen) * 2 : kLen);
            locSlot[off] ^= 0x01; // corrupt source_hash!
        }

        byte[] ufont = BuildMinimalJapaneseUFont(1000);
        byte[] e1 = MakePakEntry(ufont);
        byte[] e2 = MakePakEntry(locSlot);

        using (FileStream fs = File.Create(outPakPath))
        {
            byte[] prefix = new byte[128];
            fs.Write(prefix, 0, prefix.Length);
            fs.Write(e1, 0, e1.Length);
            fs.Write(e2, 0, e2.Length);
            byte[] suffix = new byte[256];
            fs.Write(suffix, 0, suffix.Length);
        }
    }

    public static ushort ReadUFontUpemFromPak(string pakPath)
    {
        byte[] pak = File.ReadAllBytes(pakPath);
        int fontOff = 128 + 53; // exact offset of e1 data
        int ttfStart = fontOff + 4;
        int headOff = ttfStart + 44;
        return (ushort)((pak[headOff + 18] << 8) | pak[headOff + 19]);
    }
}
"@
Add-Type -TypeDefinition $builderCs -Language CSharp

try {
    $workMod = Join-Path $TempRoot "mod"
    $workGame = Join-Path $TempRoot "game\FortuneSeller\Content\Paks"
    New-Item -ItemType Directory -Force -Path $workMod, $workGame | Out-Null

    Copy-Item (Join-Path $RepoRoot "apply_mod.ps1") $workMod
    Copy-Item (Join-Path $RepoRoot "restore_original.ps1") $workMod
    Copy-Item -Recurse (Join-Path $RepoRoot "mod_payload") (Join-Path $workMod "mod_payload")

    $modLocres = Join-Path $workMod "mod_payload\FortuneSeller\Content\Localization\Game\ja\Game.locres"
    $testPak = Join-Path $workGame "pakchunk0-Windows.pak"
    [SyntheticPakBuilder]::BuildSyntheticPak($modLocres, $testPak, $false)
    $origHash = (Get-FileHash $testPak -Algorithm SHA256).Hash.ToLowerInvariant()

    $applyScript = Join-Path $workMod "apply_mod.ps1"
    $restoreScript = Join-Path $workMod "restore_original.ps1"
    $psExe = if (Get-Command powershell.exe -ErrorAction SilentlyContinue) { "powershell.exe" } else { "pwsh" }

    # --- Test 1: Initial apply under Windows PowerShell 5.1 ---
    Write-Host "`n[Test 1] Initial apply via $psExe..." -ForegroundColor Yellow
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $applyScript -PakPath $testPak -NonInteractive
    if ($LASTEXITCODE -ne 0) { throw "Test 1 failed: apply_mod exited with $LASTEXITCODE" }
    $upem1 = [SyntheticPakBuilder]::ReadUFontUpemFromPak($testPak)
    if ($upem1 -ne 1460) { throw "Test 1 failed: expected upem=1460, got $upem1" }
    $patchedHash1 = (Get-FileHash $testPak -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($patchedHash1 -eq $origHash) { throw "Test 1 failed: pak hash did not change" }
    Write-Host "  PASS (upem=$upem1)" -ForegroundColor Green

    # --- Test 2: Re-apply with custom -FontUpem 1300 ---
    Write-Host "`n[Test 2] Re-apply with -FontUpem 1300..." -ForegroundColor Yellow
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $applyScript -PakPath $testPak -FontUpem 1300 -NonInteractive
    if ($LASTEXITCODE -ne 0) { throw "Test 2 failed: re-apply exited with $LASTEXITCODE" }
    $upem2 = [SyntheticPakBuilder]::ReadUFontUpemFromPak($testPak)
    if ($upem2 -ne 1300) { throw "Test 2 failed: expected upem=1300, got $upem2" }
    Write-Host "  PASS (upem=$upem2)" -ForegroundColor Green

    # --- Test 3: Crash recovery from status=pending + clean restore ---
    Write-Host "`n[Test 3] Pending crash recovery & clean restore..." -ForegroundColor Yellow
    $manifestPath = Join-Path $workMod "backup\manifest.json"
    $mRaw = (Get-Content $manifestPath -Raw -Encoding UTF8) -replace '"applied"', '"pending"'
    [System.IO.File]::WriteAllText($manifestPath, $mRaw, (New-Object System.Text.UTF8Encoding($false)))
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $restoreScript -PakPath $testPak -NonInteractive
    if ($LASTEXITCODE -ne 0) { throw "Test 3 failed: restore from pending exited with $LASTEXITCODE" }
    $restoredHash = (Get-FileHash $testPak -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($restoredHash -ne $origHash) { throw "Test 3 failed: restored hash does not match original!" }
    Write-Host "  PASS (restored SHA-256 matches original)" -ForegroundColor Green

    # --- Test 4: source_hash mismatch must abort safely without modifying pak ---
    Write-Host "`n[Test 4] source_hash mismatch compatibility gate..." -ForegroundColor Yellow
    $badPak = Join-Path $TempRoot "game_updated\pakchunk0-Windows.pak"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $badPak) | Out-Null
    [SyntheticPakBuilder]::BuildSyntheticPak($modLocres, $badPak, $true)
    $badOrigHash = (Get-FileHash $badPak -Algorithm SHA256).Hash.ToLowerInvariant()
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $applyScript -PakPath $badPak -NonInteractive
    if ($LASTEXITCODE -eq 0) { throw "Test 4 failed: expected non-zero exit on source_hash mismatch!" }
    if ((Get-FileHash $badPak -Algorithm SHA256).Hash.ToLowerInvariant() -ne $badOrigHash) {
        throw "Test 4 failed: badPak was modified despite mismatch!"
    }
    Write-Host "  PASS (aborted safely on source_hash mismatch)" -ForegroundColor Green

    # --- Test 5: Prevent rollback after simulated game update ---
    Write-Host "`n[Test 5] Prevent restore rollback after simulated game update..." -ForegroundColor Yellow
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $applyScript -PakPath $testPak -NonInteractive
    if ($LASTEXITCODE -ne 0) { throw "Test 5 setup failed" }
    $bytes = [System.IO.File]::ReadAllBytes($testPak)
    $bytes[0] = $bytes[0] -bxor 0xFF
    [System.IO.File]::WriteAllBytes($testPak, $bytes)
    $updatedHash = (Get-FileHash $testPak -Algorithm SHA256).Hash.ToLowerInvariant()
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $restoreScript -PakPath $testPak -NonInteractive
    if ($LASTEXITCODE -eq 0) { throw "Test 5 failed: restore should have refused to overwrite updated pak!" }
    if ((Get-FileHash $testPak -Algorithm SHA256).Hash.ToLowerInvariant() -ne $updatedHash) {
        throw "Test 5 failed: updated pak was overwritten!"
    }
    Write-Host "  PASS (refused to roll back updated pak)" -ForegroundColor Green

    # --- Test 6: Reject unrelated filename ---
    Write-Host "`n[Test 6] Reject unrelated filename..." -ForegroundColor Yellow
    $wrongName = Join-Path $TempRoot "unrelated.pak"
    Copy-Item $testPak $wrongName
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $applyScript -PakPath $wrongName -NonInteractive
    if ($LASTEXITCODE -eq 0) { throw "Test 6 failed: unrelated filename was accepted!" }
    Write-Host "  PASS (rejected unrelated filename)" -ForegroundColor Green

    Write-Host "`nALL 6 E2E INSTALLER TESTS PASSED!" -ForegroundColor Green
} finally {
    if (Test-Path $TempRoot) { Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $TempRoot }
}
