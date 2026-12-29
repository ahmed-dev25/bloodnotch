#Requires -Version 5.1
<#
.SYNOPSIS
    Embeds the Bloodnotch icon and version info into the built exe (post-build resource patch).
.DESCRIPTION
    Blood's package link flags cannot take a .res file, so this script injects the icon group
    (RT_ICON + RT_GROUP_ICON) and a VS_VERSIONINFO block (RT_VERSION) into the PE with
    BeginUpdateResourceW / UpdateResourceW / EndUpdateResourceW. The signature stays valid for
    unsigned builds. build.ps1 and package.ps1 run this after every `blood build`.
.EXAMPLE
    pwsh -File scripts/embed_resources.ps1 -Exe dist\bloodnotch.exe -Version 0.2.0
#>
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Icon = (Join-Path (Split-Path -Parent $PSScriptRoot) "assets\bloodnotch.ico"),
    [string]$Version = "0.2.0",
    [string]$Description = "Bloodnotch - a macOS-style notch for Windows"
)

$ErrorActionPreference = "Stop"
$Exe = (Resolve-Path $Exe).Path
$Icon = (Resolve-Path $Icon).Path

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public static class BnResources
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr BeginUpdateResourceW(string pFileName, bool bDeleteExistingResources);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool UpdateResourceW(IntPtr hUpdate, IntPtr lpType, IntPtr lpName, ushort wLanguage, byte[] lpData, uint cbData);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool EndUpdateResourceW(IntPtr hUpdate, bool fDiscard);

    private static byte[] U16Z(string s)
    {
        var b = Encoding.Unicode.GetBytes(s);
        var r = new byte[b.Length + 2];
        Array.Copy(b, r, b.Length);
        return r;
    }

    private static byte[] Node(string key, ushort valueLength, ushort type, byte[] value, List<byte[]> children)
    {
        using (var ms = new MemoryStream())
        {
            var w = new BinaryWriter(ms);
            w.Write((ushort)0);
            w.Write(valueLength);
            w.Write(type);
            w.Write(U16Z(key));
            while (ms.Length % 4 != 0) w.Write((byte)0);
            if (value != null)
            {
                w.Write(value);
                while (ms.Length % 4 != 0) w.Write((byte)0);
            }
            if (children != null)
            {
                foreach (var c in children) w.Write(c);
                while (ms.Length % 4 != 0) w.Write((byte)0);
            }
            w.Flush();
            var data = ms.ToArray();
            data[0] = (byte)(data.Length & 0xFF);
            data[1] = (byte)((data.Length >> 8) & 0xFF);
            return data;
        }
    }

    private static ushort[] ParseVersion(string version)
    {
        var parts = version.Split('.');
        var v = new ushort[4];
        for (int i = 0; i < 4; i++)
        {
            ushort n = 0;
            if (i < parts.Length) ushort.TryParse(parts[i], out n);
            v[i] = n;
        }
        return v;
    }

    private static byte[] BuildVersion(string version, string description)
    {
        var v = ParseVersion(version);
        using (var ms = new MemoryStream())
        {
            var w = new BinaryWriter(ms);
            w.Write(0xFEEF04BDu);                         // dwSignature
            w.Write(0x00010000u);                         // dwStrucVersion
            w.Write(((uint)v[0] << 16) | v[1]);           // dwFileVersionMS
            w.Write(((uint)v[2] << 16) | v[3]);           // dwFileVersionLS
            w.Write(((uint)v[0] << 16) | v[1]);           // dwProductVersionMS
            w.Write(((uint)v[2] << 16) | v[3]);           // dwProductVersionLS
            w.Write(0x3Fu);                               // dwFileFlagsMask
            w.Write(0u);                                  // dwFileFlags
            w.Write(0x00040004u);                         // dwFileOS = VOS_NT_WINDOWS32
            w.Write(1u);                                  // dwFileType = VFT_APP
            w.Write(0u);                                  // dwFileSubtype
            w.Write(0u);                                  // dwFileDateMS
            w.Write(0u);                                  // dwFileDateLS
            w.Flush();
            byte[] fixedInfo = ms.ToArray();

            var strings = new List<byte[]>();
            Action<string, string> add = (k, val) =>
            {
                var vb = U16Z(val);
                strings.Add(Node(k, (ushort)vb.Length, 1, vb, null));
            };
            add("CompanyName", "Bloodnotch contributors");
            add("FileDescription", description);
            add("FileVersion", version);
            add("InternalName", "bloodnotch");
            add("LegalCopyright", "MIT License");
            add("OriginalFilename", "bloodnotch.exe");
            add("ProductName", "Bloodnotch");
            add("ProductVersion", version);

            byte[] table = Node("040904b0", 0, 1, null, strings);
            byte[] sfi = Node("StringFileInfo", 0, 1, null, new List<byte[]> { table });
            byte[] translation = new byte[4];
            translation[0] = 0x09; translation[1] = 0x04; // 0x0409 en-US
            translation[2] = 0xB0; translation[3] = 0x04; // 1200 Unicode codepage
            byte[] varNode = Node("Translation", 4, 0, translation, null);
            byte[] vfi = Node("VarFileInfo", 0, 1, null, new List<byte[]> { varNode });
            byte[] root = Node("VS_VERSION_INFO", 52, 0, fixedInfo, new List<byte[]> { sfi, vfi });
            return root;
        }
    }

    public static void Embed(string exePath, string iconPath, string version, string description)
    {
        byte[] ico = File.ReadAllBytes(iconPath);
        if (ico.Length < 6) throw new InvalidOperationException("icon file too small");
        int count = BitConverter.ToUInt16(ico, 4);
        IntPtr h = BeginUpdateResourceW(exePath, false);
        if (h == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "BeginUpdateResourceW failed");
        try
        {
            using (var grp = new MemoryStream())
            {
                var gw = new BinaryWriter(grp);
                gw.Write((ushort)0);
                gw.Write((ushort)1); // type icon
                gw.Write((ushort)count);
                for (int i = 0; i < count; i++)
                {
                    int off = 6 + i * 16;
                    byte bw = ico[off];
                    byte bh = ico[off + 1];
                    byte bcc = ico[off + 2];
                    ushort planes = BitConverter.ToUInt16(ico, off + 4);
                    ushort bpp = BitConverter.ToUInt16(ico, off + 6);
                    uint size = BitConverter.ToUInt32(ico, off + 8);
                    uint imgOff = BitConverter.ToUInt32(ico, off + 12);
                    byte[] img = new byte[size];
                    Array.Copy(ico, imgOff, img, 0, (int)size);
                    ushort id = (ushort)(i + 1);
                    if (!UpdateResourceW(h, (IntPtr)3, (IntPtr)id, 0, img, size))
                        throw new Win32Exception(Marshal.GetLastWin32Error(), "UpdateResourceW(RT_ICON) failed");
                    gw.Write(bw);
                    gw.Write(bh);
                    gw.Write(bcc);
                    gw.Write((byte)0);
                    gw.Write(planes);
                    gw.Write(bpp);
                    gw.Write(size);
                    gw.Write(id);
                }
                gw.Flush();
                byte[] grpBytes = grp.ToArray();
                if (!UpdateResourceW(h, (IntPtr)14, (IntPtr)1, 0, grpBytes, (uint)grpBytes.Length))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "UpdateResourceW(RT_GROUP_ICON) failed");
            }
            byte[] ver = BuildVersion(version, description);
            if (!UpdateResourceW(h, (IntPtr)16, (IntPtr)1, 0x0409, ver, (uint)ver.Length))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "UpdateResourceW(RT_VERSION) failed");
            if (!EndUpdateResourceW(h, false))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "EndUpdateResourceW failed");
            h = IntPtr.Zero;
        }
        finally
        {
            if (h != IntPtr.Zero) EndUpdateResourceW(h, true);
        }
    }
}
'@

# UpdateResourceW replaces resources with the same type/name/language, so running this twice on
# one build (build.ps1 then package.ps1) is idempotent.
[BnResources]::Embed($Exe, $Icon, $Version, $Description)
$v = (Get-Item $Exe).VersionInfo
if ($v.ProductName -ne "Bloodnotch") { throw "resource embed failed: ProductName is '$($v.ProductName)'" }
Write-Host ("  embedded icon + version {0} into {1}" -f $v.FileVersion, (Split-Path $Exe -Leaf))
exit 0
