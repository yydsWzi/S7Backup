using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("S7 Backup 简体中文版启动器")]
[assembly: AssemblyDescription("S7 Backup 经典版和 S7-1500 版选择窗口")]
[assembly: AssemblyProduct("S7 Backup 简体中文版")]

internal static class Launcher
{
    internal const string ClassicExecutable = "S7 Backup.exe";
    internal const string S71500Executable = "S7Backup1500.exe";

    [STAThread]
    private static int Main(string[] args)
    {
#if PORTABLE && !WEBPORTABLE
        if (args.Length == 1 && args[0] == "--extract-only")
        {
            try
            {
                PortablePayload.GetApplicationDirectory();
                return 0;
            }
            catch (Exception failure)
            {
                Console.Error.WriteLine(failure.Message);
                return 1;
            }
        }
#endif

        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);

        try
        {
            if (args.Length == 1 && args[0] == "--classic")
                return StartEdition(false) ? 0 : 1;
            if (args.Length == 1 && args[0] == "--s71500")
                return StartEdition(true) ? 0 : 1;
            if (args.Length != 0)
            {
#if PORTABLE && !WEBPORTABLE
                throw new ArgumentException("支持的参数为 --classic、--s71500 和 --extract-only。");
#else
                throw new ArgumentException("支持的参数为 --classic 和 --s71500。");
#endif
            }

            using (var picker = new EditionPicker())
            {
                while (picker.ShowDialog() == DialogResult.OK)
                {
                    if (StartEdition(picker.UseS71500))
                        break;
                }
            }
            return 0;
        }
        catch (Exception failure)
        {
            MessageBox.Show(failure.Message, "S7 Backup 启动失败",
                MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static bool StartEdition(bool useS71500)
    {
        if (useS71500 && !Environment.Is64BitOperatingSystem)
        {
            MessageBox.Show("S7 Backup 1500 版需要 64 位 Windows（x64）。",
                "无法启动 S7 Backup 1500", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return false;
        }

        var launcherDirectory = AppDomain.CurrentDomain.BaseDirectory;
#if PORTABLE
        var applicationDirectory = PortablePayload.GetApplicationDirectory();
        if (applicationDirectory == null)
            return false;
#else
        var applicationDirectory = launcherDirectory;
#endif
        var executable = Path.Combine(applicationDirectory, useS71500 ? S71500Executable : ClassicExecutable);
        if (!File.Exists(executable))
            throw new FileNotFoundException("找不到所选版本的程序文件。\r\n" + executable);
        var runtimeLocation = useS71500
            ? DesktopRuntime.GetRuntimeLocation(applicationDirectory, launcherDirectory)
            : null;
        if (useS71500 && runtimeLocation == null)
            return false;

        var startInfo = new ProcessStartInfo
        {
            FileName = executable,
            WorkingDirectory = applicationDirectory,
            UseShellExecute = false
        };
        if (runtimeLocation != null)
        {
            startInfo.EnvironmentVariables["DOTNET_ROOT_X64"] = runtimeLocation;
            startInfo.EnvironmentVariables["DOTNET_ROOT"] = runtimeLocation;
            startInfo.EnvironmentVariables["DOTNET_ROLL_FORWARD"] = "Major";
        }
        using (var application = Process.Start(startInfo))
        {
            if (application == null)
                throw new InvalidOperationException("Windows 未能启动所选版本。");
        }
        return true;
    }
}

internal sealed class EditionPicker : Form
{
    internal bool UseS71500 { get; private set; }

    internal EditionPicker()
    {
        Text = "S7 Backup";
        Font = SystemFonts.MessageBoxFont;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        StartPosition = FormStartPosition.CenterScreen;
        MaximizeBox = false;
        MinimizeBox = false;
        Icon = System.Drawing.Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        ShowIcon = Icon != null;
        AutoScaleDimensions = new SizeF(96, 96);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(432, 222);

        var layout = new TableLayoutPanel
        {
            ColumnCount = 1,
            RowCount = 4,
            Dock = DockStyle.Fill,
            Padding = new Padding(18, 14, 18, 14)
        };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 38));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 50));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 50));
        layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 38));
        Controls.Add(layout);

        layout.Controls.Add(new Label
        {
            Text = "选择要启动的版本",
            Dock = DockStyle.Fill,
            TextAlign = ContentAlignment.MiddleLeft
        }, 0, 0);

        var classic = MakeEditionButton("S7 Backup 经典版 (&C)\r\n用于 S7-300 / S7-400");
        classic.Click += delegate { SelectEdition(false); };
        classic.TabIndex = 0;
        layout.Controls.Add(classic, 0, 1);

        var s71500 = MakeEditionButton("S7 Backup 1500 版 (&S)\r\n用于 S7-1500");
        s71500.Click += delegate { SelectEdition(true); };
        s71500.TabIndex = 1;
        layout.Controls.Add(s71500, 0, 2);

        var cancel = new Button
        {
            Text = "取消",
            Anchor = AnchorStyles.Right,
            Size = new Size(82, 27),
            DialogResult = DialogResult.Cancel,
            TabIndex = 2
        };
        layout.Controls.Add(cancel, 0, 3);
        CancelButton = cancel;
        AcceptButton = classic;
        ActiveControl = classic;
    }

    private static Button MakeEditionButton(string text)
    {
        return new Button
        {
            Text = text,
            Dock = DockStyle.Fill,
            Margin = new Padding(0, 2, 0, 4),
            Padding = new Padding(9, 0, 6, 0),
            TextAlign = ContentAlignment.MiddleLeft,
            UseVisualStyleBackColor = true
        };
    }

    private void SelectEdition(bool useS71500)
    {
        UseS71500 = useS71500;
        DialogResult = DialogResult.OK;
    }
}
