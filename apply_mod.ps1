param(
    [string]$PakPath = "",
    [int]$FontUpem = 1460,
    [switch]$NonInteractive
)

$ErrorActionPreference = "Stop"

$ModVersion = "1.2.0"
$ModDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$PayloadLoc = Join-Path $ModDir "mod_payload\FortuneSeller\Content\Localization\Game\ja\Game.locres"
$BackupDir = Join-Path $ModDir "backup"
$ManifestPath = Join-Path $BackupDir "manifest.json"

if ($FontUpem -lt 1000 -or $FontUpem -gt 2200) {
    Write-Host "[ERROR] FontUpem は 1000〜2200 の範囲で指定してください (指定値: $FontUpem)。" -ForegroundColor Red
    exit 1
}

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "  Fortune Seller 日本語修正MOD 適用ツール v$ModVersion" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

# Check if game is running (skip when running isolated test pak outside game dir)
if (-not $NonInteractive) {
    if (Get-Process -Name "FortuneSeller*" -ErrorAction SilentlyContinue) {
        Write-Host "[ERROR] Fortune Seller が起動中です。ゲームを終了してから再実行してください。" -ForegroundColor Red
        exit 1
    }
}

if (-not (Test-Path $PayloadLoc -PathType Leaf)) {
    Write-Host "[ERROR] mod_payload 内の Game.locres が見つかりません。" -ForegroundColor Red
    exit 1
}

function Load-Manifest {
    if (-not (Test-Path $ManifestPath -PathType Leaf)) { return @{} }
    try {
        $raw = Get-Content -Path $ManifestPath -Raw -Encoding UTF8
        if (-not $raw -or -not $raw.Trim()) { return @{} }
        $obj = $raw | ConvertFrom-Json
        $ht = @{}
        foreach ($prop in $obj.PSObject.Properties) {
            $ht[$prop.Name] = $prop.Value
        }
        return $ht
    } catch {
        Write-Host "[ERROR] backup/manifest.json の読み込みに失敗しました: $_" -ForegroundColor Red
        exit 1
    }
}

function Save-Manifest([hashtable]$manifest) {
    New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
    $tmp = "$ManifestPath.tmp"
    $json = $manifest | ConvertTo-Json -Depth 6
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($tmp, $json, $utf8NoBom)
    if (Test-Path $ManifestPath -PathType Leaf) {
        $bak = "$ManifestPath.old"
        [System.IO.File]::Replace($tmp, $ManifestPath, $bak)
        if (Test-Path $bak -PathType Leaf) { Remove-Item -Force -ErrorAction SilentlyContinue $bak }
    } else {
        Move-Item -Path $tmp -Destination $ManifestPath -Force
    }
}

function Get-FileSha256([string]$path) {
    return (Get-FileHash -Path $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-BytesSha256([byte[]]$bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $h = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($h) -replace "-", "").ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Find-GamePak([hashtable]$manifest) {
    $candidates = @()
    foreach ($k in $manifest.Keys) {
        if ($k -and (Test-Path $k -PathType Leaf)) { $candidates += $k }
    }
    $parent1 = Split-Path -Parent $ModDir
    $parent2 = if ($parent1) { Split-Path -Parent $parent1 } else { $null }
    foreach ($root in @($ModDir, $parent1, $parent2)) {
        if (-not $root) { continue }
        $candidates += (Join-Path $root "FortuneSeller\Content\Paks\pakchunk0-Windows.pak")
        Get-ChildItem -Path $root -Directory -Filter "FortuneSeller*" -ErrorAction SilentlyContinue | ForEach-Object {
            $candidates += (Join-Path $_.FullName "FortuneSeller\Content\Paks\pakchunk0-Windows.pak")
        }
    }
    foreach ($drv in @("C", "D", "E", "F", "G", "H")) {
        $candidates += "${drv}:\Program Files\Epic Games\FortuneSeller\FortuneSeller\Content\Paks\pakchunk0-Windows.pak"
        $candidates += "${drv}:\Program Files (x86)\Steam\steamapps\common\Fortune Seller\FortuneSeller\Content\Paks\pakchunk0-Windows.pak"
        $candidates += "${drv}:\SteamLibrary\steamapps\common\Fortune Seller\FortuneSeller\Content\Paks\pakchunk0-Windows.pak"
    }

    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c -PathType Leaf)) { return (Resolve-Path $c).Path }
    }
    return $null
}

$manifest = Load-Manifest
$GamePak = $null

if ($PakPath) {
    $p = $PakPath.Trim('"').Trim()
    if (Test-Path $p -PathType Container) {
        $try1 = Join-Path $p "FortuneSeller\Content\Paks\pakchunk0-Windows.pak"
        $try2 = Join-Path $p "Content\Paks\pakchunk0-Windows.pak"
        if (Test-Path $try1 -PathType Leaf) { $GamePak = (Resolve-Path $try1).Path }
        elseif (Test-Path $try2 -PathType Leaf) { $GamePak = (Resolve-Path $try2).Path }
    } elseif (Test-Path $p -PathType Leaf) {
        $GamePak = (Resolve-Path $p).Path
    }
} else {
    $GamePak = Find-GamePak $manifest
    if (-not $GamePak -and -not $NonInteractive) {
        Write-Host "pakchunk0-Windows.pak が自動検出できませんでした。" -ForegroundColor Yellow
        $inputPath = Read-Host "ゲームフォルダ または pakchunk0-Windows.pak のフルパスを入力してください"
        $inputPath = $inputPath.Trim('"').Trim()
        if (Test-Path $inputPath -PathType Container) {
            $try1 = Join-Path $inputPath "FortuneSeller\Content\Paks\pakchunk0-Windows.pak"
            $try2 = Join-Path $inputPath "Content\Paks\pakchunk0-Windows.pak"
            if (Test-Path $try1 -PathType Leaf) { $GamePak = (Resolve-Path $try1).Path }
            elseif (Test-Path $try2 -PathType Leaf) { $GamePak = (Resolve-Path $try2).Path }
        } elseif (Test-Path $inputPath -PathType Leaf) {
            $GamePak = (Resolve-Path $inputPath).Path
        }
    }
}

if (-not $GamePak -or -not (Test-Path $GamePak -PathType Leaf)) {
    Write-Host "[ERROR] pakchunk0-Windows.pak が見つかりませんでした。" -ForegroundColor Red
    exit 1
}

if ([System.IO.Path]::GetFileName($GamePak) -ine "pakchunk0-Windows.pak") {
    Write-Host "[ERROR] 対象ファイル名が pakchunk0-Windows.pak ではありません: $GamePak" -ForegroundColor Red
    exit 1
}

$GamePak = (Resolve-Path $GamePak).Path
$targetKey = $GamePak.ToLowerInvariant()
Write-Host "対象ファイル: $GamePak" -ForegroundColor Green

# C# 5 compatible helper (works on both Windows PowerShell 5.1 and PowerShell 7+)
$csCode = @"
using System;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Text;

public class PakEntryLoc
{
    public int Offset;
    public int Size;
    public string Sha1Hex;
    public byte LocresVersion;
    public uint LocresEntries;
}

public class LocresCompatResult
{
    public bool Compatible;
    public int GameCount;
    public int ModCount;
    public int MissingInGame;
    public int ExtraInGame;
    public int HashMismatches;
    public string Summary;
}

public static class PakPatchHelperV12
{
    private static readonly byte[] LOCRES_MAGIC = new byte[] {
        0x0E, 0x14, 0x74, 0x75, 0x67, 0x4A, 0x03, 0xFC,
        0x4A, 0x15, 0x90, 0x9D, 0xC3, 0x37, 0x7F, 0x1B
    };
    private static readonly byte[] JA_MARKER_1 = Encoding.Unicode.GetBytes("タロット");
    private static readonly byte[] JA_MARKER_2 = Encoding.Unicode.GetBytes("ください");
    private static readonly byte[] ORIG_FONT_SHA1 = new byte[] {
        0x7d, 0x76, 0xc0, 0x64, 0x0c, 0x34, 0xc7, 0xbe, 0x7c, 0x7b,
        0xbf, 0xf0, 0xd2, 0x7f, 0x07, 0x6a, 0x8b, 0x8e, 0xfe, 0x76
    };

    private static ushort ReadBE16(byte[] b, int o)
    {
        return (ushort)((b[o] << 8) | b[o + 1]);
    }

    private static uint ReadBE32(byte[] b, int o)
    {
        return ((uint)b[o] << 24) | ((uint)b[o + 1] << 16) | ((uint)b[o + 2] << 8) | b[o + 3];
    }

    private static void WriteBE16(byte[] b, int o, ushort v)
    {
        b[o] = (byte)(v >> 8);
        b[o + 1] = (byte)(v & 0xFF);
    }

    private static void WriteBE32(byte[] b, int o, uint v)
    {
        b[o] = (byte)(v >> 24);
        b[o + 1] = (byte)((v >> 16) & 0xFF);
        b[o + 2] = (byte)((v >> 8) & 0xFF);
        b[o + 3] = (byte)(v & 0xFF);
    }

    private static bool MatchBytes(byte[] buf, int off, byte[] pat)
    {
        if (off < 0 || off + pat.Length > buf.Length) return false;
        for (int i = 0; i < pat.Length; i++)
        {
            if (buf[off + i] != pat[i]) return false;
        }
        return true;
    }

    private static bool ContainsBytes(byte[] buf, int start, int length, byte[] pat)
    {
        int end = start + length - pat.Length;
        byte first = pat[0];
        for (int i = start; i <= end; i++)
        {
            if (buf[i] == first && MatchBytes(buf, i, pat)) return true;
        }
        return false;
    }

    private static string ToHex(byte[] b)
    {
        StringBuilder sb = new StringBuilder(b.Length * 2);
        for (int i = 0; i < b.Length; i++)
        {
            sb.Append(b[i].ToString("x2"));
        }
        return sb.ToString();
    }

    private static string ReadFString(byte[] data, ref int offset)
    {
        int length = BitConverter.ToInt32(data, offset);
        offset += 4;
        if (length == 0) return "";
        if (length > 0)
        {
            int strLen = length;
            if (strLen > 0 && data[offset + strLen - 1] == 0) strLen--;
            string s = Encoding.UTF8.GetString(data, offset, strLen);
            offset += length;
            return s;
        }
        else
        {
            int charCount = -length;
            int byteLen = charCount * 2;
            int strByteLen = byteLen;
            if (strByteLen >= 2 && data[offset + strByteLen - 2] == 0 && data[offset + strByteLen - 1] == 0)
            {
                strByteLen -= 2;
            }
            string s = Encoding.Unicode.GetString(data, offset, strByteLen);
            offset += byteLen;
            return s;
        }
    }

    public static Dictionary<string, uint> ParseLocresSourceHashes(byte[] data, int baseOffset, int size, out byte version)
    {
        if (size < 29 || !MatchBytes(data, baseOffset, LOCRES_MAGIC))
        {
            throw new Exception("Invalid .locres magic header.");
        }
        int off = baseOffset + 16;
        version = data[off];
        off += 1;
        if (version < 2)
        {
            throw new Exception("Unsupported .locres version: " + version);
        }
        off += 8; // skip strArrayOffset
        uint entriesCount = BitConverter.ToUInt32(data, off);
        off += 4;
        uint nsCount = BitConverter.ToUInt32(data, off);
        off += 4;

        Dictionary<string, uint> map = new Dictionary<string, uint>((int)entriesCount);
        for (uint ni = 0; ni < nsCount; ni++)
        {
            off += 4; // ns_hash
            string nsName = ReadFString(data, ref off);
            uint keyCount = BitConverter.ToUInt32(data, off);
            off += 4;
            for (uint ki = 0; ki < keyCount; ki++)
            {
                off += 4; // key_hash
                string keyName = ReadFString(data, ref off);
                uint sourceHash = BitConverter.ToUInt32(data, off);
                off += 4;
                off += 4; // str_idx
                map[nsName + "\0" + keyName] = sourceHash;
            }
        }
        return map;
    }

    public static LocresCompatResult CheckLocresCompatibility(byte[] pak, int gameOff, int gameSize, byte[] modLocres)
    {
        byte gameVer;
        byte modVer;
        Dictionary<string, uint> gameMap = ParseLocresSourceHashes(pak, gameOff, gameSize, out gameVer);
        Dictionary<string, uint> modMap = ParseLocresSourceHashes(modLocres, 0, modLocres.Length, out modVer);

        LocresCompatResult res = new LocresCompatResult();
        res.GameCount = gameMap.Count;
        res.ModCount = modMap.Count;

        if (gameVer != modVer)
        {
            res.Compatible = false;
            res.Summary = "locres version mismatch: game=" + gameVer + ", mod=" + modVer;
            return res;
        }

        List<string> samples = new List<string>();
        foreach (KeyValuePair<string, uint> kv in modMap)
        {
            uint gHash;
            if (!gameMap.TryGetValue(kv.Key, out gHash))
            {
                res.MissingInGame++;
                if (samples.Count < 5) samples.Add("missing:" + kv.Key.Replace("\0", "."));
            }
            else if (gHash != kv.Value)
            {
                res.HashMismatches++;
                if (samples.Count < 5) samples.Add("changed:" + kv.Key.Replace("\0", "."));
            }
        }
        foreach (KeyValuePair<string, uint> kv in gameMap)
        {
            if (!modMap.ContainsKey(kv.Key))
            {
                res.ExtraInGame++;
                if (samples.Count < 5) samples.Add("added:" + kv.Key.Replace("\0", "."));
            }
        }

        res.Compatible = (res.MissingInGame == 0 && res.ExtraInGame == 0 && res.HashMismatches == 0);
        if (res.Compatible)
        {
            res.Summary = "All " + res.GameCount + " entries matched (namespace, key, source_hash).";
        }
        else
        {
            res.Summary = "added=" + res.ExtraInGame + ", missing=" + res.MissingInGame + ", source_hash_changed=" + res.HashMismatches + " (" + string.Join(", ", samples.ToArray()) + ")";
        }
        return res;
    }

    public static PakEntryLoc VerifyUncompressedEntry(byte[] pak, int dataOffset, int minSize, int maxSize)
    {
        if (dataOffset < 53 || dataOffset >= pak.Length) return null;
        int hdr = dataOffset - 53;
        ulong pos = BitConverter.ToUInt64(pak, hdr);
        ulong sz = BitConverter.ToUInt64(pak, hdr + 8);
        ulong uncomp = BitConverter.ToUInt64(pak, hdr + 16);
        uint comp = BitConverter.ToUInt32(pak, hdr + 24);
        if (pos != 0 || sz != uncomp || comp != 0) return null;
        if (sz < (ulong)minSize || sz > (ulong)maxSize) return null;
        if ((ulong)dataOffset + sz > (ulong)pak.Length) return null;

        using (SHA1 sha1 = SHA1.Create())
        {
            byte[] actual = sha1.ComputeHash(pak, dataOffset, (int)sz);
            for (int i = 0; i < 20; i++)
            {
                if (actual[i] != pak[hdr + 28 + i]) return null;
            }
            PakEntryLoc loc = new PakEntryLoc();
            loc.Offset = dataOffset;
            loc.Size = (int)sz;
            loc.Sha1Hex = ToHex(actual);
            return loc;
        }
    }

    private static void ReadLocresHeader(byte[] pak, PakEntryLoc e)
    {
        e.LocresVersion = pak[e.Offset + 16];
        if (e.LocresVersion >= 2)
        {
            e.LocresEntries = BitConverter.ToUInt32(pak, e.Offset + 25);
        }
    }

    public static PakEntryLoc FindJapaneseLocres(byte[] pak, int hintOffset)
    {
        if (hintOffset >= 53 && MatchBytes(pak, hintOffset, LOCRES_MAGIC))
        {
            PakEntryLoc e = VerifyUncompressedEntry(pak, hintOffset, 1000, 500000);
            if (e != null && ContainsBytes(pak, e.Offset, e.Size, JA_MARKER_1) && ContainsBytes(pak, e.Offset, e.Size, JA_MARKER_2))
            {
                ReadLocresHeader(pak, e);
                return e;
            }
        }

        List<PakEntryLoc> matches = new List<PakEntryLoc>();
        byte first = LOCRES_MAGIC[0];
        int limit = pak.Length - LOCRES_MAGIC.Length;
        for (int i = 53; i <= limit; i++)
        {
            if (pak[i] == first && MatchBytes(pak, i, LOCRES_MAGIC))
            {
                PakEntryLoc e = VerifyUncompressedEntry(pak, i, 1000, 500000);
                if (e != null && ContainsBytes(pak, e.Offset, e.Size, JA_MARKER_1) && ContainsBytes(pak, e.Offset, e.Size, JA_MARKER_2))
                {
                    ReadLocresHeader(pak, e);
                    matches.Add(e);
                }
            }
        }
        if (matches.Count == 1) return matches[0];
        throw new Exception("ja/Game.locres の一意な特定に失敗しました (候補数: " + matches.Count + ")。");
    }

    public static PakEntryLoc FindJapaneseUFont(byte[] pak, int hintOffset)
    {
        if (hintOffset >= 53)
        {
            PakEntryLoc e = VerifyUncompressedEntry(pak, hintOffset, 256, 12000000);
            if (e != null && MatchBytes(pak, hintOffset - 53 + 28, ORIG_FONT_SHA1))
            {
                return e;
            }
        }

        List<PakEntryLoc> shaMatches = new List<PakEntryLoc>();
        byte first = ORIG_FONT_SHA1[0];
        int limit = pak.Length - 25;
        for (int i = 28; i <= limit; i++)
        {
            if (pak[i] == first && MatchBytes(pak, i, ORIG_FONT_SHA1))
            {
                int dataOff = i - 28 + 53;
                PakEntryLoc e = VerifyUncompressedEntry(pak, dataOff, 256, 12000000);
                if (e != null) shaMatches.Add(e);
            }
        }
        if (shaMatches.Count == 1) return shaMatches[0];

        List<PakEntryLoc> ttfMatches = new List<PakEntryLoc>();
        int ttfLimit = pak.Length - 16;
        for (int i = 53; i <= ttfLimit; i++)
        {
            if (pak[i + 4] == 0x00 && pak[i + 5] == 0x01 && pak[i + 6] == 0x00 && pak[i + 7] == 0x00)
            {
                int ttfLen = BitConverter.ToInt32(pak, i);
                if (ttfLen >= 128 && ttfLen <= 9500000)
                {
                    PakEntryLoc e = VerifyUncompressedEntry(pak, i, ttfLen + 8, ttfLen + 8);
                    if (e != null && IsJapaneseFontMetrics(pak, i + 4))
                    {
                        ttfMatches.Add(e);
                    }
                }
            }
        }
        if (ttfMatches.Count == 1) return ttfMatches[0];
        throw new Exception("FF_GeneralJapanese.ufont の一意な特定に失敗しました (SHA1候補: " + shaMatches.Count + ", メトリクス候補: " + ttfMatches.Count + ")。");
    }

    private static bool IsJapaneseFontMetrics(byte[] pak, int ttfStart)
    {
        ushort numTables = ReadBE16(pak, ttfStart + 4);
        if (numTables < 2 || numTables > 64) return false;
        for (int i = 0; i < numTables; i++)
        {
            int entryOff = ttfStart + 12 + i * 16;
            if (pak[entryOff] == 'h' && pak[entryOff + 1] == 'h' && pak[entryOff + 2] == 'e' && pak[entryOff + 3] == 'a')
            {
                int hheaOff = ttfStart + (int)ReadBE32(pak, entryOff + 8);
                short asc = (short)ReadBE16(pak, hheaOff + 4);
                short desc = (short)ReadBE16(pak, hheaOff + 6);
                return asc == 1151 && desc == -286;
            }
        }
        return false;
    }

    private static uint CalcChecksum(byte[] buf, int offset, int length)
    {
        uint sum = 0;
        int i = 0;
        for (; i + 4 <= length; i += 4)
        {
            sum = unchecked(sum + ReadBE32(buf, offset + i));
        }
        if (i < length)
        {
            uint rem = 0;
            int shift = 24;
            for (; i < length; i++)
            {
                rem |= ((uint)buf[offset + i]) << shift;
                shift -= 8;
            }
            sum = unchecked(sum + rem);
        }
        return sum;
    }

    public static byte[] ScaleUFontInPlace(byte[] pakBytes, int fontOffset, int fontLength, ushort newUpem)
    {
        int ttfLen = BitConverter.ToInt32(pakBytes, fontOffset);
        if (fontLength != 4 + ttfLen + 4)
            throw new Exception("Unexpected ufont layout: len=" + fontLength + ", ttfLen=" + ttfLen);

        int ttfStart = fontOffset + 4;
        if (ReadBE32(pakBytes, ttfStart) != 0x00010000)
            throw new Exception("Unexpected sfnt signature in ufont.");

        ushort numTables = ReadBE16(pakBytes, ttfStart + 4);
        int headEntryOff = -1, headOff = -1, headLen = -1;
        for (int i = 0; i < numTables; i++)
        {
            int entryOff = ttfStart + 12 + i * 16;
            if (pakBytes[entryOff] == 'h' && pakBytes[entryOff + 1] == 'e' && pakBytes[entryOff + 2] == 'a' && pakBytes[entryOff + 3] == 'd')
            {
                headEntryOff = entryOff;
                headOff = ttfStart + (int)ReadBE32(pakBytes, entryOff + 8);
                headLen = (int)ReadBE32(pakBytes, entryOff + 12);
                break;
            }
        }
        if (headOff < 0) throw new Exception("head table not found in ufont.");

        WriteBE16(pakBytes, headOff + 18, newUpem);
        WriteBE32(pakBytes, headOff + 8, 0);

        uint headCsum = CalcChecksum(pakBytes, headOff, headLen);
        WriteBE32(pakBytes, headEntryOff + 4, headCsum);

        uint wholeCsum = CalcChecksum(pakBytes, ttfStart, ttfLen);
        uint adj = unchecked(0xB1B0AFBAu - wholeCsum);
        WriteBE32(pakBytes, headOff + 8, adj);

        if (CalcChecksum(pakBytes, ttfStart, ttfLen) != 0xB1B0AFBAu)
            throw new Exception("Font checksum verification failed.");

        using (SHA1 sha1 = SHA1.Create())
        {
            return sha1.ComputeHash(pakBytes, fontOffset, fontLength);
        }
    }
}
"@
if (-not ("PakPatchHelperV12" -as [type])) {
    Add-Type -TypeDefinition $csCode -Language CSharp
}

function Get-Sha1Bytes([byte[]]$bytes) {
    $sha1 = [System.Security.Cryptography.SHA1]::Create()
    try { return $sha1.ComputeHash($bytes) }
    finally { $sha1.Dispose() }
}

function Bytes-ToHex([byte[]]$bytes) {
    return ([System.BitConverter]::ToString($bytes) -replace "-", "").ToLowerInvariant()
}

# --- Safe Backup, Pending Recovery & Version State Check ---
Write-Host "現在の pakchunk0-Windows.pak の整合性を確認中..."
$currentSha256 = Get-FileSha256 $GamePak
$existingRec = if ($manifest.ContainsKey($targetKey)) { $manifest[$targetKey] } else { $null }

$sourcePakPath = $null
$origSha256 = $null
$backupFileName = $null

if ($existingRec) {
    $recBackupPath = Join-Path $BackupDir $existingRec.backup_file
    if ($existingRec.status -eq "pending") {
        Write-Host "[INFO] 前回の適用が途中で中断された記録 (pending) を検出しました。実ファイルのハッシュから状態を判定します..." -ForegroundColor Yellow
    }

    if ($currentSha256 -eq $existingRec.original_sha256) {
        Write-Host "状態: 未適用の元ファイルと一致しました。" -ForegroundColor Gray
        $sourcePakPath = $GamePak
        $origSha256 = $currentSha256
        $backupFileName = $existingRec.backup_file
    } elseif ($currentSha256 -eq $existingRec.patched_sha256) {
        Write-Host "状態: 本MOD適用済みファイルと一致しました。対応バックアップの整合性を検証して再適用します。" -ForegroundColor Gray
        if (-not (Test-Path $recBackupPath -PathType Leaf)) {
            Write-Host "[ERROR] 対応するバックアップファイル ($recBackupPath) が見つかりません。安全のため処理を中止します。" -ForegroundColor Red
            exit 1
        }
        $bakSha = Get-FileSha256 $recBackupPath
        if ($bakSha -ne $existingRec.original_sha256) {
            Write-Host "[ERROR] バックアップファイルの SHA-256 が一致しません (破損の可能性)。安全のため処理を中止します。" -ForegroundColor Red
            exit 1
        }
        $sourcePakPath = $recBackupPath
        $origSha256 = $existingRec.original_sha256
        $backupFileName = $existingRec.backup_file
    } else {
        Write-Host "[WARNING] 現在の pakchunk0-Windows.pak が前回の記録と一致しません。" -ForegroundColor Yellow
        Write-Host "  ゲームのアップデート、または他MODの適用が行われた可能性があります。" -ForegroundColor Yellow
        Write-Host "  旧バージョンへの巻き戻しを防ぐため、既存のバックアップは使用せず、" -ForegroundColor Yellow
        Write-Host "  現在のファイルを新しいベースとして検証・新規バックアップします。" -ForegroundColor Yellow
        $sourcePakPath = $GamePak
        $origSha256 = $currentSha256
        $backupFileName = "pakchunk0-Windows.$($origSha256.Substring(0, 12)).orig"
    }
} else {
    $sourcePakPath = $GamePak
    $origSha256 = $currentSha256
    $backupFileName = "pakchunk0-Windows.$($origSha256.Substring(0, 12)).orig"
}

Write-Host "データを読み込み中..."
[byte[]]$pakBytes = [System.IO.File]::ReadAllBytes($sourcePakPath)
[byte[]]$newLocRaw = [System.IO.File]::ReadAllBytes($PayloadLoc)

Write-Host "pakchunk0-Windows.pak 内の対象エントリを検出・全件互換性検証中..."
$locEntry = [PakPatchHelperV12]::FindJapaneseLocres($pakBytes, 126959669)
Write-Host "  [検出] ja/Game.locres @ $($locEntry.Offset) (size=$($locEntry.Size), ver=$($locEntry.LocresVersion), entries=$($locEntry.LocresEntries))" -ForegroundColor Gray

# Strict full-entry compatibility gate: verify every (namespace, key, source_hash)
$compat = [PakPatchHelperV12]::CheckLocresCompatibility($pakBytes, $locEntry.Offset, $locEntry.Size, $newLocRaw)
if (-not $compat.Compatible) {
    Write-Host "[ERROR] ゲーム側とMOD側の ja/Game.locres の翻訳キーまたは原文ハッシュが一致しません。" -ForegroundColor Red
    Write-Host "  詳細: $($compat.Summary)" -ForegroundColor Yellow
    Write-Host "  ゲームのアップデートにより原文や翻訳項目が変更された可能性があるため、安全のため適用を中止しました。" -ForegroundColor Yellow
    exit 1
}
Write-Host "  [互換性OK] $($compat.Summary)" -ForegroundColor Green

if ($newLocRaw.Length -gt $locEntry.Size) {
    Write-Host "[ERROR] 新 Game.locres のサイズ ($($newLocRaw.Length)) が元のスロット上限 ($($locEntry.Size)) を超えています。" -ForegroundColor Red
    exit 1
}

$fontEntry = [PakPatchHelperV12]::FindJapaneseUFont($pakBytes, 104071221)
Write-Host "  [検出] FF_GeneralJapanese.ufont @ $($fontEntry.Offset) (size=$($fontEntry.Size), orig_sha1=$($fontEntry.Sha1Hex))" -ForegroundColor Gray

# Save or verify backup before any modification
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
$backupPath = Join-Path $BackupDir $backupFileName
if (Test-Path $backupPath -PathType Leaf) {
    $existingBakSha = Get-FileSha256 $backupPath
    if ($existingBakSha -ne $origSha256) {
        Write-Host "[ERROR] 既存のバックアップファイル ($backupPath) の SHA-256 が一致しません。破損しているため処理を中止します。" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "元の pakchunk0-Windows.pak をバックアップ中: $backupFileName"
    $bakTmp = "$backupPath.tmp"
    Copy-Item -Path $sourcePakPath -Destination $bakTmp -Force
    if ((Get-FileSha256 $bakTmp) -ne $origSha256) {
        Remove-Item -Force -ErrorAction SilentlyContinue $bakTmp
        Write-Host "[ERROR] バックアップの書き込み検証に失敗しました。" -ForegroundColor Red
        exit 1
    }
    Move-Item -Path $bakTmp -Destination $backupPath -Force
}

# 1. Patch ja/Game.locres (zero-padded to exact original slot size)
[byte[]]$newLocPadded = New-Object byte[] $locEntry.Size
[System.Array]::Copy($newLocRaw, 0, $newLocPadded, 0, $newLocRaw.Length)
$newLocSha = Get-Sha1Bytes $newLocPadded
[System.Array]::Copy($newLocPadded, 0, $pakBytes, $locEntry.Offset, $locEntry.Size)
[System.Array]::Copy($newLocSha, 0, $pakBytes, ($locEntry.Offset - 53) + 28, 20)
Write-Host "  [OK] ja/Game.locres を差し替えました (new_sha1: $(Bytes-ToHex $newLocSha))" -ForegroundColor Green

# 2. Scale FF_GeneralJapanese.ufont in-place
$newFontSha = [PakPatchHelperV12]::ScaleUFontInPlace($pakBytes, $fontEntry.Offset, $fontEntry.Size, [uint16]$FontUpem)
[System.Array]::Copy($newFontSha, 0, $pakBytes, ($fontEntry.Offset - 53) + 28, 20)
Write-Host "  [OK] FF_GeneralJapanese.ufont をスケーリングしました (unitsPerEm=$FontUpem, new_sha1: $(Bytes-ToHex $newFontSha))" -ForegroundColor Green

# --- Crash-safe journaled atomic replacement ---
$expectedPatchedSha256 = Get-BytesSha256 $pakBytes

# Step A: Record pending state BEFORE replacing the game pak
$manifest[$targetKey] = [ordered]@{
    status          = "pending"
    target_path     = $GamePak
    original_sha256 = $origSha256
    patched_sha256  = $expectedPatchedSha256
    original_size   = $pakBytes.Length
    backup_file     = $backupFileName
    font_upem       = $FontUpem
    mod_version     = $ModVersion
    updated_at      = (Get-Date).ToString("o")
}
Save-Manifest $manifest

# Step B: Write to temp file, verify, and atomically replace
$tempPak = "$GamePak.ja_mod.tmp"
Write-Host "一時ファイルへ書き出し＆検証中..."
try {
    [System.IO.File]::WriteAllBytes($tempPak, $pakBytes)
    if ((Get-FileSha256 $tempPak) -ne $expectedPatchedSha256) {
        throw "一時ファイルの SHA-256 検証に失敗しました。"
    }
    $replaceBak = "$GamePak.ja_mod.old"
    [System.IO.File]::Replace($tempPak, $GamePak, $replaceBak)
    if (Test-Path $replaceBak -PathType Leaf) { Remove-Item -Force -ErrorAction SilentlyContinue $replaceBak }
    if ((Get-FileSha256 $GamePak) -ne $expectedPatchedSha256) {
        throw "置換後の SHA-256 検証に失敗しました。"
    }
} catch {
    if (Test-Path $tempPak -PathType Leaf) { Remove-Item -Force -ErrorAction SilentlyContinue $tempPak }
    Write-Host "[ERROR] パッチファイルの書き込みに失敗しました: $_" -ForegroundColor Red
    exit 1
}

# Step C: Mark manifest as applied
$manifest[$targetKey].status = "applied"
$manifest[$targetKey].updated_at = (Get-Date).ToString("o")
Save-Manifest $manifest

Write-Host ""
Write-Host "適用が完了しました！ゲームを起動してお楽しみください。" -ForegroundColor Cyan
Write-Host "元に戻す場合は restore_original.bat を実行してください。"
