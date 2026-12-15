using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("S7 Backup 简体中文版便携启动器")]
[assembly: AssemblyDescription("S7Backup 中文维护项目的便携启动器")]
[assembly: AssemblyProduct("S7 Backup 简体中文版")]
[assembly: AssemblyFileVersion("3.0.0.0")]
[assembly: AssemblyVersion("3.0.0.0")]

internal static class PortableLauncher
{
    private const string PayloadPrefix = "S7Backup-3.0.0.0-zh-CN/";
    private const string CacheFolderName = "S7Backup-ZhCN-Portable";
    private const string ClassicExecutable = "S7 Backup.exe";
    private const string S71500Executable = "S7Backup1500.exe";

    [STAThread]
    private static int Main(string[] args)
    {
        var extractOnly = args.Length == 1 && args[0] == "--extract-only";
        var launchS71500 = args.Length == 1 && args[0] == "--s71500";
        try
        {
            if (args.Length != 0 && !extractOnly && !launchS71500)
                throw new ArgumentException("支持的参数为 --s71500 和 --extract-only。");

            using (var payload = Assembly.GetExecutingAssembly().GetManifestResourceStream("AppPayload.zip"))
            {
                if (payload == null)
                    throw new InvalidDataException("程序中没有可解包的应用文件。");

                string fingerprint;
                using (var sha256 = SHA256.Create())
                    fingerprint = BitConverter.ToString(sha256.ComputeHash(payload)).Replace("-", "").ToLowerInvariant();
                payload.Position = 0;

                using (var archive = new ZipArchive(payload, ZipArchiveMode.Read, true))
                {
                    var applicationDirectory = PrepareCache(archive, fingerprint);
                    if (!extractOnly)
                    {
                        var executable = launchS71500 ? S71500Executable : ClassicExecutable;
                        using (Process.Start(new ProcessStartInfo
                        {
                            FileName = Path.Combine(applicationDirectory, executable),
                            WorkingDirectory = applicationDirectory,
                            UseShellExecute = false
                        }))
                        {
                        }
                    }
                }
            }
            return 0;
        }
        catch (Exception failure)
        {
            if (extractOnly)
                Console.Error.WriteLine(failure.Message);
            else
                MessageBox.Show(failure.Message, "S7 Backup 便携版启动失败",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static string PrepareCache(ZipArchive archive, string fingerprint)
    {
        var localApplicationData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        if (String.IsNullOrEmpty(localApplicationData))
            throw new IOException("无法定位当前用户的本地应用数据目录。");

        var cacheRoot = Path.Combine(localApplicationData, CacheFolderName);
        Directory.CreateDirectory(cacheRoot);
        VerifyOrdinaryDirectory(cacheRoot);
        var cacheDirectory = Path.Combine(cacheRoot, fingerprint);
        var lockPath = Path.Combine(cacheRoot, fingerprint + ".lock");

        using (OpenCacheLock(lockPath))
        {
            if (!Directory.Exists(cacheDirectory))
            {
                var stagingDirectory = Path.Combine(cacheRoot, ".extract-" + Guid.NewGuid().ToString("N"));
                Directory.CreateDirectory(stagingDirectory);
                try
                {
                    ExtractArchive(archive, stagingDirectory);
                    Directory.Move(stagingDirectory, cacheDirectory);
                }
                finally
                {
                    if (Directory.Exists(stagingDirectory))
                        Directory.Delete(stagingDirectory, true);
                }
            }
            VerifyCache(archive, cacheDirectory);
        }
        return cacheDirectory;
    }

    private static FileStream OpenCacheLock(string lockPath)
    {
        for (int attempt = 0; ; attempt++)
        {
            try
            {
                if (File.Exists(lockPath) &&
                    (File.GetAttributes(lockPath) & FileAttributes.ReparsePoint) != 0)
                    throw new InvalidDataException("应用缓存锁指向外部文件，已停止启动。");

                return new FileStream(lockPath, FileMode.OpenOrCreate, FileAccess.Write, FileShare.None);
            }
            catch (IOException failure)
            {
                var error = failure.HResult & 0xFFFF;
                if ((error != 32 && error != 33) || attempt >= 100)
                    throw;
                Thread.Sleep(100);
            }
        }
    }

    private static void ExtractArchive(ZipArchive archive, string destination)
    {
        GetRequiredEntry(archive, ClassicExecutable);
        GetRequiredEntry(archive, S71500Executable);
        foreach (var entry in archive.Entries)
        {
            var targetPath = GetEntryPath(destination, entry);
            if (entry.Name.Length == 0)
            {
                Directory.CreateDirectory(targetPath);
                continue;
            }

            Directory.CreateDirectory(Path.GetDirectoryName(targetPath));
            using (var source = entry.Open())
            using (var target = new FileStream(targetPath, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                source.CopyTo(target);
        }
    }

    private static ZipArchiveEntry GetRequiredEntry(ZipArchive archive, string fileName)
    {
        var entry = archive.GetEntry(PayloadPrefix + fileName);
        if (entry == null || entry.Length == 0)
            throw new InvalidDataException("应用包缺少 " + fileName + "。");
        return entry;
    }

    private static string GetEntryPath(string destination, ZipArchiveEntry entry)
    {
        if (!entry.FullName.StartsWith(PayloadPrefix, StringComparison.Ordinal))
            throw new InvalidDataException("应用包中包含无效的文件路径。");

        var relativePath = entry.FullName.Substring(PayloadPrefix.Length);
        if (relativePath.Length == 0)
            return destination;

        var segments = relativePath.TrimEnd('/').Split('/');
        foreach (var segment in segments)
        {
            if (segment.Length == 0 || segment.EndsWith(".") || segment.EndsWith(" ") ||
                segment.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0)
                throw new InvalidDataException("应用包中包含无效的文件路径。");
            var deviceName = segment.Split('.')[0].ToUpperInvariant();
            if (deviceName == "CON" || deviceName == "PRN" || deviceName == "AUX" ||
                deviceName == "NUL" || deviceName == "CONIN$" || deviceName == "CONOUT$" ||
                (deviceName.Length == 4 &&
                    (deviceName.StartsWith("COM") || deviceName.StartsWith("LPT")) &&
                    "0123456789¹²³".IndexOf(deviceName[3]) >= 0))
                throw new InvalidDataException("应用包中包含保留的 Windows 设备名称。");
        }
        var targetPath = Path.GetFullPath(Path.Combine(destination, String.Join("\\", segments)));
        if (!targetPath.StartsWith(destination + "\\", StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("应用包中包含缓存目录以外的文件路径。");
        return targetPath;
    }

    private static void VerifyOrdinaryDirectory(string directory)
    {
        var attributes = File.GetAttributes(directory);
        if ((attributes & FileAttributes.Directory) == 0 || (attributes & FileAttributes.ReparsePoint) != 0)
            throw new InvalidDataException("应用缓存路径指向外部目录，已停止启动。");
    }

    private static void VerifyCache(ZipArchive archive, string directory)
    {
        VerifyOrdinaryDirectory(directory);
        using (var sha256 = SHA256.Create())
        {
            foreach (var entry in archive.Entries)
            {
                var path = GetEntryPath(directory, entry);
                if (entry.Name.Length == 0)
                {
                    VerifyOrdinaryDirectory(path);
                    continue;
                }

                for (var parent = Path.GetDirectoryName(path); parent != directory; parent = Path.GetDirectoryName(parent))
                    VerifyOrdinaryDirectory(parent);

                if (IsCachedFileValid(path, entry, sha256))
                    continue;
                throw new IOException("应用缓存中的文件已缺失或更改。请移走下列文件夹后再次启动。\r\n" + directory);
            }
        }
    }

    private static bool IsCachedFileValid(string path, ZipArchiveEntry entry, SHA256 sha256)
    {
        var info = new FileInfo(path);
        if (!info.Exists || (info.Attributes & FileAttributes.ReparsePoint) != 0 || info.Length != entry.Length)
            return false;

        using (var cached = File.OpenRead(path))
        using (var original = entry.Open())
        {
            var cachedHash = sha256.ComputeHash(cached);
            var originalHash = sha256.ComputeHash(original);
            for (int index = 0; index < cachedHash.Length; index++)
                if (cachedHash[index] != originalHash[index])
                    return false;
        }
        return true;
    }
}
