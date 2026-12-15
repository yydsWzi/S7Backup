using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Windows.Forms;

public static partial class S7BackupLocalization
{
    private static readonly Lazy<Dictionary<string, string>> Translations =
        new Lazy<Dictionary<string, string>>(LoadTranslations);

    private static readonly Lazy<Bitmap> ChineseFlag = new Lazy<Bitmap>(LoadChineseFlag);

    private static readonly string PreferencePath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "S7Backup-zh-CN", "language.txt");

    private static Dictionary<string, string> LoadTranslations()
    {
        var translations = new Dictionary<string, string>(StringComparer.Ordinal);
        using (var stream = typeof(S7BackupLocalization).Assembly.GetManifestResourceStream("runtime-translations.tsv"))
        {
            if (stream == null)
                return translations;
            using (var reader = new StreamReader(stream, Encoding.UTF8))
            {
                string row;
                while ((row = reader.ReadLine()) != null)
                {
                    var fields = row.Split('\t');
                    if (fields.Length < 3 || row.StartsWith("#", StringComparison.Ordinal))
                        continue;
                    var original = Encoding.UTF8.GetString(Convert.FromBase64String(fields[1]));
                    var translated = Encoding.UTF8.GetString(Convert.FromBase64String(fields[2]));
                    translations[original] = translated;
                }
            }
        }
        return translations;
    }

    public static string Translate(string original)
    {
        string translated;
        return original != null &&
            CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh" &&
            Translations.Value.TryGetValue(original, out translated) ? translated : original;
    }

    public static string TranslateChoice(string original, string translated)
    {
        return CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh" ? translated : original;
    }

    public static string[] SplitLogFieldsWithSeparators(string record, char[] separators)
    {
        return SplitLogFields(record);
    }

    public static void LoadPreferredCulture()
    {
        string language = Environment.GetEnvironmentVariable("S7BACKUP_UI_CULTURE");
        if (String.IsNullOrWhiteSpace(language))
        {
            try
            {
                if (File.Exists(PreferencePath))
                    language = File.ReadAllText(PreferencePath).Trim();
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        if (String.IsNullOrWhiteSpace(language))
            language = "zh-CN";
        try
        {
            var culture = CultureInfo.GetCultureInfo(language);
            Thread.CurrentThread.CurrentUICulture = culture;
            CultureInfo.DefaultThreadCurrentUICulture = culture;
        }
        catch (CultureNotFoundException) { }
    }

    public static void RememberCulture(CultureInfo culture)
    {
        if (culture == null)
            return;
        CultureInfo.DefaultThreadCurrentUICulture = culture;
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(PreferencePath));
            File.WriteAllText(PreferencePath, culture.Name);
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    public static string LanguageDisplayName(CultureInfo culture)
    {
        return culture.Name == "zh-CN" ? "简体中文" : culture.NativeName;
    }

    private static Bitmap LoadChineseFlag()
    {
        using (var stream = typeof(S7BackupLocalization).Assembly.GetManifestResourceStream("flag-cn.png"))
        using (var source = Image.FromStream(stream))
        {
            var icon = new Bitmap(16, 16);
            using (var graphics = Graphics.FromImage(icon))
            {
                graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
                graphics.DrawImage(source, new Rectangle(0, 2, 16, 11));
            }
            return icon;
        }
    }

    public static void SetLanguageListImage(ListViewItem item, string languageKey)
    {
        if (languageKey == "zh")
        {
            var images = item.ListView.SmallImageList.Images;
            if (!images.ContainsKey(languageKey))
                images.Add(languageKey, ChineseFlag.Value);
        }
        item.ImageKey = languageKey;
    }

    public static string LocalizedReleaseNotes(string fileName)
    {
        const string translated = "S7Backup Release Notes.zh-CN.pdf";
        if (CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh" &&
            File.Exists(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Documentation", translated)))
            return translated;
        return fileName;
    }

    public static void AddLanguageMenu1500(object window)
    {
        var form = window as Form;
        if (form == null || form.MainMenuStrip == null)
            return;
        bool isChinese = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh";
        var menu = new ToolStripMenuItem(isChinese ? "语言" : "Language");
        var chinese = new ToolStripMenuItem("简体中文") { Checked = isChinese };
        var english = new ToolStripMenuItem("English") { Checked = !isChinese };
        chinese.Click += (sender, args) => SelectLanguage1500(form, "zh-CN");
        english.Click += (sender, args) => SelectLanguage1500(form, "en");
        menu.DropDownItems.Add(chinese);
        menu.DropDownItems.Add(english);
        form.MainMenuStrip.Items.Add(menu);
    }

    private static void SelectLanguage1500(Form form, string language)
    {
        if (CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == language.Substring(0, 2))
            return;
        var culture = CultureInfo.GetCultureInfo(language);
        RememberCulture(culture);
        MessageBox.Show(form, language == "zh-CN" ? "请重新启动 S7 Backup 1500，以应用新的界面语言。" :
            "Restart S7 Backup 1500 to apply the new language.",
            language == "zh-CN" ? "更改语言" : "Change Language",
            MessageBoxButtons.OK, MessageBoxIcon.Information);
    }
}
