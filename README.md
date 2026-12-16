# S7Backup 简体中文补丁

适用于 MLogics S7 Backup 3.0.0.0。这个独立维护项目提供简体中文界面、语言切换和异常明细补丁，以及 Windows 便携版和安装版的本地构建脚本。经典版、S7-1500 版和命令行程序均来自厂商原版安装包。 [第三方来源与权利说明](THIRD_PARTY.md)

## 原版与参考仓库

- MLogics S7 Backup 原版由 MLogics 提供。本地构建使用官方 `S7 Backup Setup 3.0.0.0.exe`，请先下载到 `vendor/MLogics/`。 [官方产品页](https://docu.mlogics-automation.com/s7-backup/) · [原版安装包与 SHA-256 校验值](vendor/MLogics/README.md)
- DotNetSiemensPLCToolBoxLibrary 由 Jochen Kühner 等贡献者维护。本项目分析参考了 `4.4.18`，软件运行使用厂商安装包实际随附的工具箱 DLL。 [GitHub 原仓库](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary) · [原仓库分析报告](docs/仓库分析报告.md)

## 下载与使用

发行页提供完整的 `Setup.exe` 安装版和 `Portable.exe` 便携版，均可离线使用。便携版双击即可打开。安装版完成安装后从开始菜单打开。在统一启动窗口中选择 **经典版** 或 **S7-1500 版**。 [GitHub Release v3.0.0.4](https://github.com/yydsWzi/S7Backup/releases/tag/v3.0.0.4) · [Gitee Release v3.0.0.4](https://gitee.com/Dreamslu/S7Backup/releases/tag/v3.0.0.4)

经典版适用于 S7-300/400。S7-400H 使用指定一侧 CPU 的普通 S7 连接，型号、固件和读写权限须通过实机验证。 [S7-400H 兼容性报告](docs/S7-400H-兼容性.md)

S7-1500 版使用 x64 .NET Windows Desktop Runtime。已有兼容运行时时直接打开。缺少兼容运行时时，启动器会询问是否使用随包提供的微软 .NET Desktop Runtime 6.0.36 x64 安装程序。6.0 已结束支持，新电脑也可使用受支持的兼容 x64 Desktop Runtime。 [微软的 .NET 支持策略](https://dotnet.microsoft.com/platform/support/policy/dotnet-core) · [.NET Desktop Runtime 下载](https://dotnet.microsoft.com/download/dotnet)

## 本地构建

在 64 位 Windows 上准备 PowerShell 7、Python 3.9 或更新版本、.NET 8 Runtime 和 Windows 自带的 .NET Framework 4.x。将原包放在 `vendor/MLogics/`，也可用 `-InstallerPath` 指向下载位置。在项目根目录依次运行以下命令。

```powershell
pwsh -NoProfile -File .\Build-S7Backup.ps1
pwsh -NoProfile -File .\Build-S7BackupPortable.ps1
pwsh -NoProfile -File .\Build-S7BackupInstaller.ps1
```

成品和对应 SHA-256 写入 `artifacts/releases/`。本地便携 EXE 和安装版使用同一个选择窗口。便携版将文件解包到当前用户的本地应用数据目录，并支持 `--classic` 和 `--s71500`。安装版提供当前用户的开始菜单和卸载入口。可运行 `pwsh -NoProfile -File .\Publish-S7Backup.ps1` 额外生成可手动解压的便携 ZIP。

如需携带离线运行时，将微软原版 `windowsdesktop-runtime-6.0.36-win-x64.exe` 放在项目根目录后再构建，也可传入 `-RuntimeInstallerPath`。构建会校验文件 SHA-256。完整发行版携带该文件，只有选择 S7-1500 且系统缺少兼容运行时才会提示安装。

首次构建会缓存固定版本的工具及引用程序集。缓存齐备后，核心构建可以加 `-Offline`。构建默认运行经典版离线回归测试，输出到 `artifacts/build/S7Backup-<发行版本>/`。

## 维护

发行号记录在 [VERSION](VERSION) 中。`3.0.0.4` 的前三段取自 MLogics 原版 `3.0.0.0`，第四段表示简体中文版第 4 次发行。Git 标签使用 `v` 前缀。

| 路径 | 用途 |
| --- | --- |
| `src/localization/` | 汉化补丁、界面资源、运行时译文和语言图标 |
| `tests/` | 经典版离线回归测试 |
| `launcher/`、`portable/`、`installer/` | 版本选择器、便携版和安装程序源码 |
| `bootstrap/` | 官网取包版的资产构建、原包校验与本地补丁脚本 |
| `docs/distribution/` | 使用说明 |

界面译文维护在 `resources-zh-CN.json`。运行时译文维护在 `runtime-phrases.txt` 和 `runtime-scoped-phrases.txt`。从原版解出的程序集可用 `ilspycmd --ilcode` 导出清单，将每个清单保存为程序集名称加 `.txt`，例如 `S7 Backup.exe.txt`。运行 `python src/localization/runtime-build.py --inventory <清单目录>` 更新构建使用的两份 TSV。

发行页附完整运行版 EXE、SHA-256 和补丁源码。 [简体中文版使用说明](docs/distribution/使用说明.md) · [第三方来源与权利说明](THIRD_PARTY.md)
