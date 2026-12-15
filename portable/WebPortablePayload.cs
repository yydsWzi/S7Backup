using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Windows.Forms;

internal static partial class PortablePayload
{
    private const string BootstrapManifest = ".s7backup-payload.sha256";
    private const string BootstrapScript = "Prepare-OfficialPayload.ps1";

    private static string PrepareBootstrapCache(ZipArchive archive, string fingerprint)
    {
        var localData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        if (String.IsNullOrEmpty(localData))
            throw new IOException("无法定位当前用户的本地应用数据目录。");

        var cacheRoot = Path.Combine(localData, "S7Backup-ZhCN-WebPortable");
        Directory.CreateDirectory(cacheRoot);
        VerifyOrdinaryDirectory(cacheRoot);
        var application = Path.Combine(cacheRoot, fingerprint);
        using (OpenCacheLock(Path.Combine(cacheRoot, fingerprint + ".lock")))
        {
            if (Directory.Exists(application))
            {
                VerifyBootstrapCache(application);
                return application;
            }

            bool download;
            var installer = ChooseOriginalInstaller(out download);
            if (!download && installer == null)
                return null;

            var work = Path.Combine(cacheRoot, ".prepare-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(work);
            try
            {
                var assets = Path.Combine(work, "bootstrap");
                Directory.CreateDirectory(assets);
                ExtractArchive(archive, assets, false);
                var prepared = Path.Combine(work, "application");
                RunBootstrap(assets, prepared, installer);
                EnsureBootstrapPayload(prepared);
                File.WriteAllText(Path.Combine(prepared, BootstrapManifest), BuildBootstrapManifest(prepared));
                Directory.Move(prepared, application);
                return application;
            }
            finally
            {
                if (Directory.Exists(work))
                {
                    VerifyOrdinaryDirectory(work);
                    Directory.Delete(work, true);
                }
            }
        }
    }

    private static string ChooseOriginalInstaller(out bool download)
    {
        var answer = MessageBox.Show(
            "首次启动需要 MLogics S7 Backup 3.0.0.0 原版安装包。\r\n\r\n" +
            "是：从 MLogics 官网下载。\r\n否：选择已经下载的原版安装包。\r\n取消：返回版本选择。",
            "获取 MLogics 原版安装包", MessageBoxButtons.YesNoCancel, MessageBoxIcon.Question);
        download = answer == DialogResult.Yes;
        if (answer != DialogResult.No)
            return null;

        using (var dialog = new OpenFileDialog
        {
            Title = "选择 MLogics S7 Backup 3.0.0.0 原版安装包",
            Filter = "Windows 安装程序 (*.exe)|*.exe",
            FileName = "S7 Backup Setup 3.0.0.0.exe",
            CheckFileExists = true,
            RestoreDirectory = true
        })
        {
            return dialog.ShowDialog() == DialogResult.OK ? dialog.FileName : null;
        }
    }

    private static void RunBootstrap(string assets, string output, string installer)
    {
        var systemDirectory = Environment.GetFolderPath(Environment.SpecialFolder.System);
        var powerShell = Path.Combine(systemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        if (!Environment.Is64BitProcess || !File.Exists(powerShell))
            throw new IOException("生成中文版需要 64 位 Windows PowerShell 5.1。");

        var script = Path.Combine(assets, BootstrapScript);
        var arguments = "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File " +
            QuotePath(script) + " -OutputDirectory " + QuotePath(output);
        if (installer != null)
            arguments += " -OriginalInstaller " + QuotePath(installer);

        using (var process = Process.Start(new ProcessStartInfo
        {
            FileName = powerShell,
            Arguments = arguments,
            WorkingDirectory = assets,
            UseShellExecute = false,
            CreateNoWindow = true
        }))
        {
            if (process == null)
                throw new IOException("无法启动 Windows PowerShell。");
            process.WaitForExit();
            if (process.ExitCode == 0)
                return;

            var report = Path.Combine(assets, "s7backup-bootstrap-error.txt");
            if (File.Exists(report))
                throw new IOException(File.ReadAllText(report).Trim());
            throw new IOException("生成中文版失败。PowerShell 退出码 " + process.ExitCode + "。");
        }
    }

    private static string QuotePath(string path)
    {
        // The arguments are Windows file paths. Double quotes and trailing separators are invalid here.
        if (path.IndexOf('"') >= 0 || path.EndsWith("\\") || path.EndsWith("/"))
            throw new IOException("文件路径无效。");
        return "\"" + path + "\"";
    }

    private static void EnsureBootstrapPayload(string directory)
    {
        VerifyOrdinaryDirectory(directory);
        foreach (var name in new[] { Launcher.ClassicExecutable, Launcher.S71500Executable, "S7Backup Launcher.exe" })
        {
            var info = new FileInfo(Path.Combine(directory, name));
            if (!info.Exists || info.Length == 0 || (info.Attributes & FileAttributes.ReparsePoint) != 0)
                throw new IOException("生成的中文版缺少 " + name + "。");
        }
    }

    private static void VerifyBootstrapCache(string directory)
    {
        EnsureBootstrapPayload(directory);
        var manifest = new FileInfo(Path.Combine(directory, BootstrapManifest));
        if (!manifest.Exists || (manifest.Attributes & FileAttributes.ReparsePoint) != 0 ||
            File.ReadAllText(manifest.FullName) != BuildBootstrapManifest(directory))
            throw new IOException("缓存中的程序文件已缺失或更改。请移走下列文件夹后重新启动。\r\n" + directory);
    }

    private static string BuildBootstrapManifest(string directory)
    {
        using (var sha256 = SHA256.Create())
        {
            var manifest = new StringBuilder();
            AppendBootstrapHashes(directory, directory, sha256, manifest);
            return manifest.ToString();
        }
    }

    private static void AppendBootstrapHashes(string root, string directory, SHA256 sha256, StringBuilder manifest)
    {
        VerifyOrdinaryDirectory(directory);
        var entries = Directory.GetFileSystemEntries(directory);
        Array.Sort(entries, StringComparer.Ordinal);
        foreach (var path in entries)
        {
            var attributes = File.GetAttributes(path);
            if ((attributes & FileAttributes.ReparsePoint) != 0)
                throw new IOException("缓存中的程序文件指向外部路径。");
            if ((attributes & FileAttributes.Directory) != 0)
            {
                AppendBootstrapHashes(root, path, sha256, manifest);
            }
            else if (path != Path.Combine(root, BootstrapManifest))
            {
                using (var file = File.OpenRead(path))
                {
                    manifest.Append(BitConverter.ToString(sha256.ComputeHash(file))).Append(' ');
                    manifest.AppendLine(path.Substring(root.Length + 1));
                }
            }
        }
    }
}
