# 第三方来源与权利说明

## MLogics S7 Backup

原版应用由 MLogics 提供。原版组件的文件属性标注 © MLogics 2016、© MLogics 2022 或 MLogics Chile Limitada 2025，原版命令行文档标注 © MLogics Chile Ltda.。本发行版是非官方的简体中文维护版本，包含统一启动器、汉化和异常详情修改。PLC 通信、DB 备份和写入沿用厂商程序。 [MLogics 官方产品页](https://docu.mlogics-automation.com/s7-backup/) · [3.0.0.0 官方安装包](https://www.mlogics-automation.com/MLogics/Install%20Center/S7%20Backup%20Setup%203.0.0.0.exe)

完整发行版基于 MLogics 官方的 `S7 Backup Setup 3.0.0.0.exe` 构建。原包 SHA-256 为 `216F5F31B8CCF94F9072D2886CCDCEA7EA53F0D43913ED89F0AEF502DBEE5AEB`。厂商程序及随附文档的权利归各权利人。

## DotNetSiemensPLCToolBoxLibrary

MLogics 官方产品页将这套 PLC 工具箱归功于 Jochen Kühner。维护过程中参考了 dotnetprojects 的 `4.4.18` 标签，提交 `2511d44807667981334698036994bce2a7aed248`。该快照根目录提供 GNU LGPL 2.1 文本。工具箱及各随附组件按其各自的许可和版权声明处理。 [原仓库](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary) · [4.4.18 标签](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/releases/tag/4.4.18) · [该标签的根许可证](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/blob/4.4.18/LICENSE)

原厂 3.0.0.0 安装包中实际随附的 `DotNetSiemensPLCToolBoxLibrary.dll` 显示版本 `4.0.405`，其程序集信息包含提交 `2027ff42988cb17483bb0ed93a22f17f7914f2f0`。该 DLL 通过本项目的 `src/localization/Patch.cs` 添加了诊断文本的汉化，修改代码与构建方式随仓库提供。对应 NuGet 包元数据注明 MIT，源码提交的根目录含 LGPL 2.1，库的 Documentation 目录另附 LGPL 3.0。两份上游许可原文随包提供。 [上游提交](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/commit/2027ff42988cb17483bb0ed93a22f17f7914f2f0) · [4.0.405 NuGet 包](https://www.nuget.org/packages/DotNetProjects.DotNetSiemensPLCToolBoxLibrary/4.0.405) · [对应源码归档](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/archive/2027ff42988cb17483bb0ed93a22f17f7914f2f0.zip)

S7-1500 版原包装配的 `Siemens.Simatic.S7.Webserver.API.dll` 与 Siemens 发布的 3.2.2 NuGet 包对应文件一致。该组件使用 MIT 许可，版权归 Siemens Aktiengesellschaft（2023）。 [NuGet 包](https://www.nuget.org/packages/Siemens.Simatic.S7.Webserver.API/3.2.2) · [许可证全文](https://github.com/siemens/simatic-s7-webserver-api/blob/401f7189ae2d0fc5c4759eee5859140253c5d366/LICENSE.md)

完整包中随附原包提供的 libnodave JFkMod x86/x64 通信库、SharpSerializer 2.20.0、Newtonsoft.Json 13.0.3、MimeMapping 3.1.0，以及 .NET 9.0.2 相关依赖。已核验的许可证原文存放于 `Documentation/第三方许可证/`。 [libnodave](https://libnodave.sourceforge.io/) · [SharpSerializer](https://www.nuget.org/packages/SharpSerializer/2.20.0) · [Newtonsoft.Json](https://www.nuget.org/packages/Newtonsoft.Json/13.0.3) · [MimeMapping](https://www.nuget.org/packages/MimeMapping/3.1.0) · [.NET 运行库对应提交](https://github.com/dotnet/runtime/tree/80aa709f5d919c6814726788dc6dabe23e79e672)

原包中的 libnodave JFkMod 二进制沿用 MLogics 随包文件，已公开的对应仓库提交包含 JFkMod 源码。该源码的编译结果尚未与随包二进制逐字节对应。SharpSerializer 2.20.0 的 NuGet 元数据引用已停止服务的 CodePlex 许可页，随包保存的是现行上游许可文档。 [JFkMod 源码目录](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/tree/2027ff42988cb17483bb0ed93a22f17f7914f2f0/externalDlls/libnodave) · [SharpSerializer 上游许可](https://github.com/polenter/SharpSerializer/blob/master/LICENSE.txt)

## 界面图标、运行时与构建工具

统一启动器、便携 EXE 和安装程序使用 MLogics 原版安装包中的 `Resources/S7 Backup.ico`。原图标的权利归原权利人。

中文语言项使用 Flagcdn 提供的中国国旗 PNG。Flagpedia 将其旗帜图像标为公有领域。 [图像原址](https://flagcdn.com/w40/cn.png) · [来源与许可](https://flagpedia.net/about#license)

构建工具及框架引用从各自的官方分发源获取，具体版本和校验值见构建脚本。 [7-Zip](https://www.7-zip.org/) · [Mono.Cecil](https://github.com/jbevain/cecil) · [.NET](https://dotnet.microsoft.com/) · [Inno Setup](https://jrsoftware.org/isinfo.php)

Inno Setup 安装器由 Jordan Russell 和 Martijn Laan 等维护。安装程序的简体中文消息文件来自 Zhenghan Yang 维护的翻译并经 Inno Setup 项目提供。 [Inno Setup 许可](https://jrsoftware.org/files/is/license.txt) · [简体中文消息来源](https://github.com/kira-96/Inno-Setup-Chinese-Simplified-Translation)

官网取包版使用 Igor Pavlov 的 7-Zip 25.01 来解包已核验的原版安装程序，并使用 Mono.Cecil 0.11.6 应用补丁。两个官网取包版均随附 7-Zip 和 Mono.Cecil 的许可，可在生成的程序目录中打开 `Documentation/第三方许可证/` 查阅。 [7-Zip 25.01 对应源码](https://github.com/ip7z/7zip/tree/25.01) · [7-Zip 25.01 源码压缩包](https://7-zip.org/a/7z2501-src.7z) · [Mono.Cecil 0.11.6 源码与许可](https://github.com/jbevain/cecil/tree/0.11.6)

完整发行版随附微软原始签名的 Windows Desktop Runtime 6.0.36 x64 安装程序。运行时仅在 S7-1500 缺少兼容 Windows Desktop Runtime 且用户同意时安装。 [Microsoft .NET Library 条款](https://dotnet.microsoft.com/en-us/dotnet_library_license.htm) [微软官方 6.0.36 x64 安装包](https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/6.0.36/windowsdesktop-runtime-6.0.36-win-x64.exe) · [.NET 6 官方发布元数据](https://builds.dotnet.microsoft.com/dotnet/release-metadata/6.0/releases.json)
