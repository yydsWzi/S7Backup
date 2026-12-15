using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Resources;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

[assembly: NeutralResourcesLanguage("en")]

internal static class TestClassic
{
    private static int checks;

    private static void Require(bool condition, string test)
    {
        if (!condition)
            throw new Exception(test);
        checks++;
        Console.WriteLine("PASS " + test);
    }

    private static IEnumerable<Control> Children(Control root)
    {
        yield return root;
        foreach (Control child in root.Controls)
            foreach (Control descendant in Children(child))
                yield return descendant;
    }

    private static bool ContainsLabel(Control control, string label)
    {
        foreach (Control child in Children(control))
        {
            if (child.Text.Contains(label))
                return true;
            var menu = child as ToolStrip;
            if (menu != null)
                foreach (ToolStripItem item in menu.Items)
                    if (item.Text.Contains(label))
                        return true;
        }
        return false;
    }

    private static Assembly Load(string name)
    {
        return Assembly.LoadFrom(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, name));
    }

    private static object Property(object obj, string name)
    {
        return obj.GetType().GetProperty(name, BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic)
            .GetValue(obj, null);
    }

    [STAThread]
    private static void Main()
    {
        Thread.CurrentThread.CurrentUICulture = CultureInfo.GetCultureInfo("zh-CN");
        Thread.CurrentThread.CurrentCulture = CultureInfo.GetCultureInfo("zh-CN");
        Application.EnableVisualStyles();
        Assembly gui = Load("S7 Backup.exe");
        Assembly forms = Load("MLogics.Forms.dll");
        Assembly commons = Load("MLogics.Commons.dll");
        using (var main = (Form)Activator.CreateInstance(gui.GetType("S7_Backup.Main")))
        {
            Require(ContainsLabel(main, "文件"), "Classic main menu is Chinese");
            Require(ContainsLabel(main, "程序块") || ContainsLabel(main, "块"), "Classic block menu is Chinese");
        }
        using (var db = (Form)Activator.CreateInstance(gui.GetType("S7_Backup.DataBlockDownloadTypeDialog")))
        {
            Require(ContainsLabel(db, "实际值"), "DB restore options use proper terminology");
            Require(ContainsLabel(db, "取消"), "DB restore Cancel is localized");
        }
        var cultures = (List<CultureInfo>)forms.GetType("MLogics.Localization.CultureDetector")
            .GetMethod("GetAvailableCultures").Invoke(null, null);
        Require(cultures.Exists(value => value.Name == "zh-CN"), "Language picker detects zh-CN");
        using (var dialog = (Form)Activator.CreateInstance(forms.GetType("MLogics.Forms.CultureSelectionDialog")))
        {
            var languageList = (ListView)Property(dialog, "ListViewCultures");
            var chinese = languageList.FindItemWithText("简体中文");
            Require(chinese != null && chinese.ImageKey == "zh" &&
                languageList.SmallImageList.Images.ContainsKey(chinese.ImageKey),
                "Simplified Chinese has a flag in the real language picker");
            var english = languageList.FindItemWithText("English");
            Require(english != null && english.ImageKey == "en" &&
                languageList.SmallImageList.Images.ContainsKey(english.ImageKey),
                "The existing English flag remains available");
        }
        var logType = commons.GetType("MLogics.Logging.LogMessage");
        object log = Activator.CreateInstance(logType,
            new object[] { "PLC\t29-12-2026 21:04:03\tError\t15\t2\tGetState\tfailure\tinner stack" });
        Require((DateTime)Property(log, "Time") == new DateTime(2026, 12, 29, 21, 4, 3),
            "Log timestamp parses under Chinese Windows culture");
        Require((string)Property(log, "Message") == "failure\tinner stack", "Full exception log survives tabs");
        var exception = new AggregateException(new InvalidOperationException("TEST_INNER_1"),
            new ArgumentException("TEST_INNER_2"));
        using (var control = (Control)Activator.CreateInstance(gui.GetType("S7_Backup.PLCControl")))
        {
            var method = control.GetType().GetMethod("RefreshStatus", BindingFlags.Instance | BindingFlags.NonPublic);
            method.Invoke(control, new object[] { S7BackupLocalization.DescribeException(exception) });
            Require(ContainsLabel(control, "TEST_INNER_1") && ContainsLabel(control, "TEST_INNER_2"),
                "PLC status displays both inner exceptions");
        }
        using (var errorDialog = (Form)Activator.CreateInstance(forms.GetType("MLogics.Forms.ExceptionDialog"),
            new object[] { exception }))
        {
            Require(ContainsLabel(errorDialog, "TEST_INNER_1") && ContainsLabel(errorDialog, "TEST_INNER_2"),
                "Shared exception dialog preserves inner details");
        }
        const string originalNotes = "S7Backup Release Notes.pdf";
        const string translatedNotes = "S7Backup Release Notes.zh-CN.pdf";
        var translatedNotesPath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory,
            "Documentation", translatedNotes);
        var expectedNotes = File.Exists(translatedNotesPath) ? translatedNotes : originalNotes;
        Require(S7BackupLocalization.LocalizedReleaseNotes(originalNotes) == expectedNotes,
            "Release notes resolve to the installed language file when available");
        Thread.CurrentThread.CurrentUICulture = CultureInfo.GetCultureInfo("en");
        using (var db = (Form)Activator.CreateInstance(gui.GetType("S7_Backup.DataBlockDownloadTypeDialog")))
        {
            Require(ContainsLabel(db, "Download current"), "English remains available");
        }
        Console.WriteLine("Total checks: " + checks);
    }
}
