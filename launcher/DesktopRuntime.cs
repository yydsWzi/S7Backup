using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Windows.Forms;
using Microsoft.Win32;

internal static class DesktopRuntime
{
    internal const string InstallerName = "windowsdesktop-runtime-6.0.36-win-x64.exe";
    internal const string InstallerSha256 = "0D20DEBB26FC8B2BC84F25FBD9D4596A6364AF8517EBF012E8B871127B798941";
    private const string WindowTitle = "S7 Backup 1500 运行时";

    internal static string GetRuntimeLocation(string applicationDirectory, string launcherDirectory)
    {
        var runtimeLocation = FindCompatibleInstallLocation();
        if (runtimeLocation != null)
            return runtimeLocation;

        var installer = FindInstaller(applicationDirectory, launcherDirectory);
        if (installer == null)
        {
            MessageBox.Show(
                "未找到适用的 .NET Windows Desktop Runtime（x64）。\r\n\r\n" +
                "请从微软官网安装受支持的 .NET Desktop Runtime（x64），然后重新选择 1500 版。" +
                "如已下载 6.0.36，可将 " + InstallerName + " 放在启动器旁边。\r\n\r\n" +
                "https://dotnet.microsoft.com/download/dotnet",
                WindowTitle, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return null;
        }

        var answer = MessageBox.Show(
            "未找到适用的 .NET Windows Desktop Runtime（x64）。\r\n\r\n" +
            "是否现在安装随程序提供的微软 .NET Desktop Runtime 6.0.36？安装可能需要管理员权限。",
            WindowTitle, MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2);
        if (answer != DialogResult.Yes)
            return null;

        int exitCode;
        try
        {
            using (var verifiedInstaller = new FileStream(installer, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                if (!VerifyInstaller(verifiedInstaller))
                {
                    MessageBox.Show("微软运行时安装包的 SHA-256 校验失败。请重新从微软官网下载。",
                        WindowTitle, MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return null;
                }

                using (var setup = Process.Start(new ProcessStartInfo
                {
                    FileName = installer,
                    Arguments = "/norestart",
                    WorkingDirectory = Path.GetDirectoryName(installer),
                    UseShellExecute = true
                }))
                {
                    if (setup == null)
                        throw new InvalidOperationException("Windows 未能启动微软运行时安装程序。");
                    setup.WaitForExit();
                    exitCode = setup.ExitCode;
                }
            }
        }
        catch (Win32Exception failure)
        {
            // Windows ERROR_CANCELLED is returned when the user dismisses UAC.
            if (failure.NativeErrorCode == 1223)
                return null;
            throw;
        }

        if (exitCode == 3010 || exitCode == 1641)
        {
            MessageBox.Show("微软运行时已安装。请重启 Windows，再启动 S7 Backup 1500。",
                WindowTitle, MessageBoxButtons.OK, MessageBoxIcon.Information);
            return null;
        }
        runtimeLocation = FindCompatibleInstallLocation();
        if (runtimeLocation != null)
            return runtimeLocation;

        MessageBox.Show(
            "仍未检测到适用的 .NET Windows Desktop Runtime（x64）。\r\n" +
            "微软安装程序退出码为 " + exitCode + "。请完成安装后，再启动 S7 Backup 1500。",
            WindowTitle, MessageBoxButtons.OK, MessageBoxIcon.Warning);
        return null;
    }

    internal static bool VerifyInstaller(Stream installer)
    {
        using (var sha256 = SHA256.Create())
        {
            return String.Equals(BitConverter.ToString(sha256.ComputeHash(installer)).Replace("-", ""),
                InstallerSha256, StringComparison.Ordinal);
        }
    }

    internal static string FindInstaller(string applicationDirectory, string launcherDirectory)
    {
        foreach (var candidate in new[] {
            Path.Combine(applicationDirectory, "Dependencies", InstallerName),
            Path.Combine(launcherDirectory, InstallerName),
            Path.Combine(launcherDirectory, "Dependencies", InstallerName)
        })
        {
            if (File.Exists(candidate))
                return candidate;
        }
        return null;
    }

    internal static string FindCompatibleInstallLocation()
    {
        foreach (var root in GetX64InstallLocations())
        {
            if (HasCompatibleFrameworks(root))
                return Path.GetFullPath(root);
        }
        return null;
    }

    private static IEnumerable<string> GetX64InstallLocations()
    {
        var rootX64 = Environment.GetEnvironmentVariable("DOTNET_ROOT_X64");
        if (!String.IsNullOrEmpty(rootX64))
            yield return rootX64;

        var root = Environment.GetEnvironmentVariable("DOTNET_ROOT");
        if (!String.IsNullOrEmpty(root))
            yield return root;

        using (var localMachine = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
        using (var key = localMachine.OpenSubKey(@"SOFTWARE\dotnet\Setup\InstalledVersions\x64"))
        {
            var registeredPath = key == null ? null : key.GetValue("InstallLocation") as string;
            if (!String.IsNullOrEmpty(registeredPath))
                yield return registeredPath;
        }

        var programFiles = Environment.GetEnvironmentVariable("ProgramW6432");
        if (String.IsNullOrEmpty(programFiles))
            programFiles = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        if (!String.IsNullOrEmpty(programFiles))
            yield return Path.Combine(programFiles, "dotnet");
    }

    internal static bool HasCompatibleFrameworks(string root)
    {
        // The x64 application targets 6.0 and its runtimeconfig uses rollForward Major.
        // The Desktop framework requests the corresponding Core runtime from the same root.
        if (!Path.IsPathRooted(root) || !IsX64Executable(Path.Combine(root, "dotnet.exe")))
            return false;

        var desktop = Path.Combine(root, "shared", "Microsoft.WindowsDesktop.App");
        var core = Path.Combine(root, "shared", "Microsoft.NETCore.App");
        if (!Directory.Exists(desktop) || !Directory.Exists(core))
            return false;

        var coreFrameworks = Directory.GetDirectories(core);
        foreach (var framework in Directory.GetDirectories(desktop))
        {
            Version version;
            if (!Version.TryParse(Path.GetFileName(framework), out version) || version.Major < 6 ||
                !File.Exists(Path.Combine(framework, "Microsoft.WindowsDesktop.App.deps.json")))
                continue;

            foreach (var coreFramework in coreFrameworks)
            {
                Version coreVersion;
                if (Version.TryParse(Path.GetFileName(coreFramework), out coreVersion) &&
                    coreVersion.Major == version.Major && coreVersion.Minor == version.Minor &&
                    coreVersion >= version && File.Exists(Path.Combine(coreFramework, "Microsoft.NETCore.App.deps.json")))
                    return true;
            }
        }
        return false;
    }

    private static bool IsX64Executable(string executable)
    {
        if (!File.Exists(executable))
            return false;

        using (var reader = new BinaryReader(File.OpenRead(executable)))
        {
            if (reader.BaseStream.Length < 64 || reader.ReadUInt16() != 0x5a4d)
                return false;
            reader.BaseStream.Position = 0x3c;
            var headerOffset = reader.ReadInt32();
            if (headerOffset < 64 || headerOffset > reader.BaseStream.Length - 6)
                return false;
            reader.BaseStream.Position = headerOffset;
            return reader.ReadUInt32() == 0x00004550 && reader.ReadUInt16() == 0x8664;
        }
    }
}
