# S7Backup 简体中文补丁

适用于 MLogics S7 Backup 3.0.0.0。这个独立维护项目提供简体中文界面、语言切换和异常明细补丁，以及 Windows 便携版和安装版的本地构建脚本。经典版、S7-1500 版和命令行程序均来自厂商原版安装包。 [第三方来源与权利说明](THIRD_PARTY.md)

## 原版与参考仓库

- MLogics S7 Backup 原版由 MLogics 提供。本地构建使用官方 `S7 Backup Setup 3.0.0.0.exe`，请先下载到 `vendor/MLogics/`。 [官方产品页](https://docu.mlogics-automation.com/s7-backup/) · [原版安装包与 SHA-256 校验值](vendor/MLogics/README.md)
- DotNetSiemensPLCToolBoxLibrary 由 Jochen Kühner 等贡献者维护。本项目分析参考了 `4.4.18`，软件运行使用厂商安装包实际随附的工具箱 DLL。 [GitHub 原仓库](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary) · [原仓库分析报告](docs/仓库分析报告.md)

## 在本地构建两个版本

在 64 位 Windows 上准备 PowerShell 7、Python 3.9 或更新版本、.NET 8 Runtime 和 Windows 自带的 .NET Framework 4.x。将原包放在 `vendor/MLogics/`，也可用 `-InstallerPath` 指向下载位置。在项目根目录依次运行以下命令。

```powershell
pwsh -NoProfile -File .\Build-S7Backup.ps1
pwsh -NoProfile -File .\Build-S7BackupPortable.ps1
pwsh -NoProfile -File .\Build-S7BackupInstaller.ps1
```

两种 EXE 与各自的 SHA-256 文件位于 `artifacts/releases/`。便携版双击启动经典版，传入 `--s71500` 可启动 S7-1500 版。所需文件解包到当前用户的本地应用数据目录。S7-1500 版需要系统安装适用的 .NET Windows Desktop Runtime。安装版为当前用户安装，并提供开始菜单入口及卸载功能。可运行 `pwsh -NoProfile -File .\Publish-S7Backup.ps1` 额外生成可手动解压的便携 ZIP。

首次构建会缓存固定版本的工具及引用程序集。缓存齐备后，核心构建可以加 `-Offline`。构建默认运行经典版离线回归测试，输出到 `artifacts/build/S7Backup-3.0.0.0-zh-CN/`。

## 维护

| 路径 | 用途 |
| --- | --- |
| `src/localization/` | 汉化补丁、界面资源、运行时译文和语言图标 |
| `tests/` | 经典版离线回归测试 |
| `portable/`、`installer/` | 两种 EXE 的构建源文件 |
| `docs/distribution/` | 使用说明 |

界面译文维护在 `resources-zh-CN.json`。运行时译文维护在 `runtime-phrases.txt` 和 `runtime-scoped-phrases.txt`。从原版解出的程序集可用 `ilspycmd --ilcode` 导出清单，将每个清单保存为程序集名称加 `.txt`，例如 `S7 Backup.exe.txt`。运行 `python src/localization/runtime-build.py --inventory <清单目录>` 更新构建使用的两份 TSV。

面向公开仓库的发布记录附带源码和本地构建说明。分发含厂商组件的成品需核对权利人的再分发许可。 [简体中文版使用说明](docs/distribution/使用说明.md)
