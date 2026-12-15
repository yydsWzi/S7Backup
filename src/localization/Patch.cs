using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using Mono.Cecil;
using Mono.Cecil.Cil;
using Mono.Cecil.Rocks;

internal static class Patch
{
    private static readonly string[] Assemblies = {
        "S7 Backup.exe", "S7BackupCmd.exe", "S7Backup1500.dll", "S7Backup1500Cmd.dll",
        "MLogics.S7Backup.dll", "MLogics.S7Backup1500.dll", "MLogics.Commons.dll",
        "MLogics.Forms.dll", "DotNetSiemensPLCToolBoxLibrary.dll"
    };

    private static Dictionary<string, HashSet<string>> ReadLiterals(string path)
    {
        var literals = new Dictionary<string, HashSet<string>>(StringComparer.OrdinalIgnoreCase);
        if (!File.Exists(path))
            return literals;
        foreach (var line in File.ReadLines(path))
        {
            if (String.IsNullOrWhiteSpace(line) || line.StartsWith("#", StringComparison.Ordinal))
                continue;
            var cells = line.Split('\t');
            var phrase = Encoding.UTF8.GetString(Convert.FromBase64String(cells[1]));
            HashSet<string> phrases;
            if (!literals.TryGetValue(cells[0], out phrases))
                literals[cells[0]] = phrases = new HashSet<string>(StringComparer.Ordinal);
            phrases.Add(phrase);
        }
        return literals;
    }

    private static IEnumerable<TypeDefinition> Types(IEnumerable<TypeDefinition> types)
    {
        foreach (var type in types)
        {
            yield return type;
            foreach (var child in Types(type.NestedTypes))
                yield return child;
        }
    }

    private sealed class ScopedTranslation
    {
        public string Assembly;
        public string Type;
        public string Method;
        public string Original;
        public string Translation;
        public int Occurrence;
    }

    private static List<ScopedTranslation> ReadScopedLiterals(string path)
    {
        if (!File.Exists(path))
            return new List<ScopedTranslation>();
        return File.ReadLines(path).Where(line => !String.IsNullOrWhiteSpace(line) &&
                !line.StartsWith("#", StringComparison.Ordinal))
            .Select(line => line.Split('\t'))
            .Select(fields => new ScopedTranslation {
                Assembly = fields[0],
                Type = fields[1],
                Method = fields[2],
                Original = Encoding.UTF8.GetString(Convert.FromBase64String(fields[3])),
                Translation = Encoding.UTF8.GetString(Convert.FromBase64String(fields[4])),
                Occurrence = fields.Length < 6 || String.IsNullOrWhiteSpace(fields[5]) ||
                    fields[5] == "*" ? -1 : Int32.Parse(fields[5])
            }).ToList();
    }

    private static bool IsExceptionMessage(MethodReference called)
    {
        return called.Name == "get_Message" &&
            (called.DeclaringType.FullName == "System.Exception" ||
             called.DeclaringType.FullName == "System.AggregateException");
    }

    private static bool CanTranslateLiteral(string file, MethodDefinition method, Instruction site)
    {
        var called = site.Next == null ? null : site.Next.Operand as MethodReference;
        if (called == null)
            return true;
        return called.Name != "GetString" && called.Name != "GetObject" &&
            called.Name != "ApplyResources" && called.Name != "GetManifestResourceStream" &&
            called.Name != "OnPropertyChanged" && called.Name != "GetProperty" &&
            called.Name != "set_Name";
    }

    private static int Main(string[] args)
    {
        if (args.Length != 5)
            throw new ArgumentException("Use: Patch <original> <output> <helper.dll> <runtime-translations.tsv> <runtime-scoped.tsv>");
        var allLiterals = ReadLiterals(args[3]);
        var scopedLiterals = ReadScopedLiterals(args[4]).ToLookup(entry => entry.Assembly);
        using (var helper = ModuleDefinition.ReadModule(args[2]))
        {
            var helpers = helper.GetType("S7BackupLocalization").Methods.ToLookup(m => m.Name);
            foreach (var file in Assemblies)
                PatchFile(file, args[0], args[1], allLiterals, scopedLiterals[file], helpers);
        }
        return 0;
    }

    private static void PatchFile(string file, string input, string output,
        Dictionary<string, HashSet<string>> allLiterals,
        IEnumerable<ScopedTranslation> scopedTranslations, ILookup<string, MethodDefinition> helpers)
    {
        using (var module = ModuleDefinition.ReadModule(Path.Combine(input, file)))
        {
            MethodReference H(string name, int count) =>
                module.ImportReference(helpers[name].Single(m => m.Parameters.Count == count));

            HashSet<string> literals;
            allLiterals.TryGetValue(file, out literals);
            var scopedByMethod = scopedTranslations.ToLookup(translation => Tuple.Create(translation.Type, translation.Method));
            int translations = 0, changes = 0;
            foreach (var method in Types(module.Types).SelectMany(t => t.Methods).Where(m => m.HasBody))
            {
                var type = method.DeclaringType.FullName;
                var name = method.Name;
                var il = method.Body.GetILProcessor();
                var instructions = method.Body.Instructions.ToArray();
                var scoped = scopedByMethod[Tuple.Create(type, name)].ToLookup(item => item.Original);
                var occurrences = new Dictionary<string, int>(StringComparer.Ordinal);
                bool changed = false;
                void Mark() { changed = true; }
                void ReplaceCall(Instruction site, string helperName, int count)
                {
                    site.OpCode = OpCodes.Call;
                    site.Operand = H(helperName, count);
                    Mark();
                }
                void Before(Instruction instruction, params Instruction[] added)
                {
                    foreach (var item in added)
                        il.InsertBefore(instruction, item);
                    foreach (var original in instructions)
                    {
                        if (original.Operand == instruction)
                            original.Operand = added[0];
                        var targets = original.Operand as Instruction[];
                        if (targets != null)
                            for (int i = 0; i < targets.Length; i++)
                                if (targets[i] == instruction)
                                    targets[i] = added[0];
                    }
                    Mark();
                }

                if (method == module.EntryPoint)
                    Before(instructions[0], il.Create(OpCodes.Call, H("LoadPreferredCulture", 0)));

                if (type == "S7Backup1500.Main" && method.IsConstructor && !method.IsStatic)
                    foreach (var instruction in instructions.Where(i => i.OpCode == OpCodes.Ret))
                        Before(instruction, il.Create(OpCodes.Ldarg_0),
                            il.Create(OpCodes.Call, H("AddLanguageMenu1500", 1)));

                if (type == "MLogics.Localization.UICultureChanger" && name == "ChangeCulture" &&
                    method.Parameters.Count == 1 && method.Parameters[0].ParameterType.FullName ==
                    "System.Globalization.CultureInfo")
                    Before(instructions[0], il.Create(OpCodes.Ldarg_0),
                        il.Create(OpCodes.Call, H("RememberCulture", 1)));

                foreach (var instruction in instructions)
                {
                    var literal = instruction.OpCode == OpCodes.Ldstr ? instruction.Operand as string : null;
                    ScopedTranslation selected = null;
                    if (literal != null && scoped.Contains(literal))
                    {
                        int ordinal;
                        occurrences.TryGetValue(literal, out ordinal);
                        occurrences[literal] = ordinal + 1;
                        selected = scoped[literal].FirstOrDefault(item => item.Occurrence < 0 || item.Occurrence == ordinal);
                    }
                    if (type == "MLogics.Forms.CultureSelectionDialog" &&
                        name == "ButtonChangeCulture_Click" && literal == "TwoLetterISOLanguageName")
                    {
                        instruction.Operand = "Name";
                        Mark();
                    }
                    else if (selected != null)
                    {
                        var translatedValue = il.Create(OpCodes.Ldstr, selected.Translation);
                        il.InsertAfter(instruction, translatedValue);
                        il.InsertAfter(translatedValue, il.Create(OpCodes.Call, H("TranslateChoice", 2)));
                        translations++;
                        Mark();
                    }
                    else if (type == "S7_Backup.Main" && literal == "S7Backup Release Notes.pdf")
                    {
                        il.InsertAfter(instruction, il.Create(OpCodes.Call, H("LocalizedReleaseNotes", 1)));
                        Mark();
                    }
                    else if (literal != null && literals != null && literals.Contains(literal) &&
                        CanTranslateLiteral(file, method, instruction))
                    {
                        il.InsertAfter(instruction, il.Create(OpCodes.Call, H("Translate", 1)));
                        translations++;
                        Mark();
                    }

                    var called = instruction.Operand as MethodReference;
                    if (called == null)
                        continue;
                    if (type == "DotNetSiemensPLCToolBoxLibrary.Communication.LibNoDave.libnodave" &&
                        name == "daveStrerror" && called.Name == "PtrToStringAnsi")
                    {
                        il.InsertAfter(instruction, il.Create(OpCodes.Call, H("Translate", 1)));
                        Mark();
                    }
                    if (type == "S7_Backup.PLCControl" && name == "RefreshStatus" && called.Name == "set_Text")
                        Before(instruction, il.Create(OpCodes.Call, H("Translate", 1)));
                    if (type == "S7_Backup.TaskStateView" && name == "RefreshTaskListState" &&
                        called.Name == "ToString" && called.ReturnType.FullName == "System.String")
                    {
                        il.InsertAfter(instruction, il.Create(OpCodes.Call, H("Translate", 1)));
                        Mark();
                    }
                    if ((type == "MLogics.Forms.CultureSelectionDialog" && name == "FillCultureList" ||
                         type == "MLogics.Forms.ToolStripCultureSelectionButton" &&
                         name == "ToolStripCultureSelectionButton_DropDownOpening") &&
                        called.Name == "get_NativeName")
                        ReplaceCall(instruction, "LanguageDisplayName", 1);
                    if (type == "MLogics.Forms.CultureSelectionDialog" && name == "FillCultureList" &&
                        called.Name == "set_ImageKey" && called.DeclaringType.FullName == "System.Windows.Forms.ListViewItem")
                        ReplaceCall(instruction, "SetLanguageListImage", 2);

                    if (type == "MLogics.Logging.LogMessage" && name == "Parse")
                    {
                        if (called.DeclaringType.FullName == "System.String" && called.Name == "Split" &&
                            called.Parameters.Count == 1)
                            ReplaceCall(instruction, "SplitLogFieldsWithSeparators", 2);
                        else if (called.DeclaringType.FullName == "System.DateTime" &&
                            called.Name == "TryParse" && called.Parameters.Count == 2)
                            ReplaceCall(instruction, "TryParseLogTimestamp", 2);
                    }
                    if (IsExceptionMessage(called) && IsVisibleError(type, name))
                        ReplaceCall(instruction, "DescribeException", 1);
                }
                if (!changed)
                    continue;
                method.Body.SimplifyMacros();
                method.Body.OptimizeMacros();
                changes++;
            }
            Console.WriteLine(file + ": localized loads = " + translations + ", updated methods = " + changes);
            if (changes != 0)
                module.Write(Path.Combine(output, file));
        }
    }

    private static bool IsVisibleError(string type, string method)
    {
        return (type == "MLogics.Logging.Logger" && method == "Write") ||
            (type == "MLogics.Forms.MessageLogViewError" && method == ".ctor") ||
            (type == "MLogics.Forms.ExceptionDialog" && method == ".ctor") ||
            (type == "S7_Backup.PLCControl" && method.StartsWith("TimerRefreshStatus", StringComparison.Ordinal)) ||
            type == "S7_Backup.TaskStateView" || type == "S7Backup1500.Main";
    }
}
