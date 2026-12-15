import argparse
from collections import defaultdict
from importlib.util import module_from_spec, spec_from_file_location
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


HOMEDIR = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
MODULE_SPEC = spec_from_file_location("resources_inventory", HOMEDIR / "resources-inventory.py")
inventory = module_from_spec(MODULE_SPEC)
MODULE_SPEC.loader.exec_module(inventory)

ASSEMBLIES = {
    "S7 Backup.exe": ("S7 Backup", "2.7.0.0"),
    "MLogics.Forms.dll": ("MLogics.Forms", "2.6.2.0"),
    "DotNetSiemensPLCToolBoxLibrary.dll": ("DotNetSiemensPLCToolBoxLibrary", "4.0.405.0"),
}


def quoted(value):
    return json.dumps(value, ensure_ascii=False).replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")


def make_source(resource_groups):
    lines = [
        "using System.IO;",
        "using System.Resources;",
        "public static class WriteLocalizedResources {",
        "  public static void Main(string[] args) {",
    ]
    for index, (basename, entries) in enumerate(resource_groups.items()):
        variable = f"resources{index}"
        lines.append(f"    using (var {variable} = new ResourceWriter(Path.Combine(args[0], {quoted(basename)}))) {{")
        for key, value in entries:
            lines.append(f"      {variable}.AddResource({quoted(key)}, {quoted(value)});")
        lines.append("    }")
    lines += ["  }", "}"]
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description="Build zh-CN .NET Framework resource satellites.")
    parser.add_argument("payload", type=Path)
    parser.add_argument("output", type=Path, help="Folder containing the application executable")
    args = parser.parse_args()
    windows = Path(os.environ["WINDIR"])
    compiler = windows / "Microsoft.NET" / "Framework64" / "v4.0.30319" / "csc.exe"
    powershell = windows / "System32" / "WindowsPowerShell" / "v1.0" / "powershell.exe"
    translations = json.loads((HOMEDIR / "resources-zh-CN.json").read_text(encoding="utf-8"))
    diagnostic_translations = HOMEDIR / "resources-s7-diagnostics-zh-CN.json"
    if diagnostic_translations.exists():
        translations.update(json.loads(diagnostic_translations.read_text(encoding="utf-8")))
    output = args.output.resolve() / "zh-CN"
    output.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(prefix="s7backup-zh-resources-") as temp:
        temp = Path(temp)
        raw = temp / "neutral"
        subprocess.run([
            str(powershell), "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
            str(HOMEDIR / "resources-extract.ps1"), str(args.payload.resolve()), str(raw),
        ], check=True)
        assembly_resources = defaultdict(dict)
        for assembly in ASSEMBLIES:
            for resource_file in sorted((raw / assembly).glob("*.resources")):
                entries = []
                for key, kind, value in sorted(inventory.Resources(resource_file.read_bytes()).entries()):
                    if kind != "String" or key.startswith(">>") or value not in translations:
                        continue
                    entries.append((key, translations[value]))
                if entries:
                    name = resource_file.name.removesuffix(".resources") + ".zh-CN.resources"
                    assembly_resources[assembly][name] = entries

        all_resources = {name: entries for group in assembly_resources.values() for name, entries in group.items()}
        writer = temp / "RecordWriter.cs"
        writer.write_text(make_source(all_resources), encoding="utf-8-sig")
        writer_exe = temp / "RecordWriter.exe"
        subprocess.run([str(compiler), "/nologo", f"/out:{writer_exe}", str(writer)], check=True)
        subprocess.run([str(writer_exe), str(temp)], check=True)

        satellite_source = temp / "Satellite.cs"
        for assembly, group in assembly_resources.items():
            name, version = ASSEMBLIES[assembly]
            satellite_source.write_text(
                "using System.Reflection;\n"
                '[assembly: AssemblyCulture("zh-CN")]\n'
                f'[assembly: AssemblyVersion("{version}")]\n',
                encoding="utf-8-sig",
            )
            satellite_name = name + ".resources.dll"
            args = [str(compiler), "/nologo", "/target:library", f"/out:{output / satellite_name}", str(satellite_source)]
            args += [f"/resource:{temp / resource},{resource}" for resource in group]
            subprocess.run(args, check=True)
            print(f"{satellite_name}: {len(group)} resource sets, {sum(len(entries) for entries in group.values())} translated values")


if __name__ == "__main__":
    main()
