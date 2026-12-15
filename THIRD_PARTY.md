# 第三方来源与权利说明

## MLogics S7 Backup

原版应用由 MLogics 提供。经典版文件属性标注 © MLogics 2016，厂商的命令行文档标注 © MLogics Chile Ltda.。本项目是独立维护的简体中文补丁与 Windows 构建工具。PLC 通信、DB 备份和写入使用原版应用逻辑。产品名用于标识补丁的适用对象。 [MLogics 官方产品页](https://docu.mlogics-automation.com/s7-backup/) · [3.0.0.0 官方安装包](https://www.mlogics-automation.com/MLogics/Install%20Center/S7%20Backup%20Setup%203.0.0.0.exe)

官方页面提供原版下载安装。本仓库发布汉化补丁源码、译文映射、测试、构建脚本，以及从 MLogics 官网取得原包的 Windows 安装版和便携版。两者也可读取用户已下载的官方原包，并在用户电脑上应用补丁。MLogics 原版、补丁后的厂商二进制文件和厂商文档译本属于本地生成内容。涉及修改版二进制再分发，应以权利人的明确许可及各随附组件的许可为准。

## DotNetSiemensPLCToolBoxLibrary

MLogics 官方产品页将这套 PLC 工具箱归功于 Jochen Kühner。维护过程中参考了 dotnetprojects 的 `4.4.18` 标签，提交 `2511d44807667981334698036994bce2a7aed248`。该快照根目录提供 GNU LGPL 2.1 文本。工具箱及各随附组件按其各自的许可和版权声明处理。 [原仓库](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary) · [4.4.18 标签](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/releases/tag/4.4.18) · [该标签的根许可证](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/blob/4.4.18/LICENSE)

原厂 3.0.0.0 安装包中实际随附的 `DotNetSiemensPLCToolBoxLibrary.dll` 显示版本 `4.0.405`，其程序集信息包含提交 `2027ff42988cb17483bb0ed93a22f17f7914f2f0`。本地构建沿用该 DLL。对应 NuGet 包元数据注明 MIT，源码提交中的根许可证文件为 LGPL 2.1。 [上游提交](https://github.com/dotnetprojects/DotNetSiemensPLCToolBoxLibrary/commit/2027ff42988cb17483bb0ed93a22f17f7914f2f0) · [4.0.405 NuGet 包](https://www.nuget.org/packages/DotNetProjects.DotNetSiemensPLCToolBoxLibrary/4.0.405)

S7-1500 版原包装配的 `Siemens.Simatic.S7.Webserver.API.dll` 与 Siemens 发布的 3.2.2 NuGet 包对应文件一致。该组件使用 MIT 许可，版权归 Siemens Aktiengesellschaft（2023）。 [NuGet 包](https://www.nuget.org/packages/Siemens.Simatic.S7.Webserver.API/3.2.2) · [许可证全文](https://github.com/siemens/simatic-s7-webserver-api/blob/401f7189ae2d0fc5c4759eee5859140253c5d366/LICENSE.md)

## 界面图标、运行时与构建工具

中文语言项使用 Flagcdn 提供的中国国旗 PNG。Flagpedia 将其旗帜图像标为公有领域。 [图像原址](https://flagcdn.com/w40/cn.png) · [来源与许可](https://flagpedia.net/about#license)

构建工具及框架引用从各自的官方分发源获取，具体版本和校验值见构建脚本。 [7-Zip](https://www.7-zip.org/) · [Mono.Cecil](https://github.com/jbevain/cecil) · [.NET](https://dotnet.microsoft.com/) · [Inno Setup](https://jrsoftware.org/isinfo.php)

Inno Setup 安装器由 Jordan Russell 和 Martijn Laan 等维护。安装程序的简体中文消息文件来自 Zhenghan Yang 维护的翻译并经 Inno Setup 项目提供。 [Inno Setup 许可](https://jrsoftware.org/files/is/license.txt) · [简体中文消息来源](https://github.com/kira-96/Inno-Setup-Chinese-Simplified-Translation)

官网取包版使用 Igor Pavlov 的 7-Zip 25.01 来解包已核验的原版安装程序，并使用 Mono.Cecil 0.11.6 应用补丁。两个官网取包版均随附 7-Zip 和 Mono.Cecil 的许可，可在生成的程序目录中打开 `Documentation/第三方许可证/` 查阅。 [7-Zip 25.01 对应源码](https://github.com/ip7z/7zip/tree/25.01) · [7-Zip 25.01 源码压缩包](https://7-zip.org/a/7z2501-src.7z) · [Mono.Cecil 0.11.6 源码与许可](https://github.com/jbevain/cecil/tree/0.11.6)

本地构建可使用用户提供的 Microsoft Windows Desktop Runtime 6.0.36 x64 原始签名安装程序。官网取包版使用可用的兼容运行时，或将用户引导到微软下载页。 [微软官方 6.0.36 x64 安装包](https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/6.0.36/windowsdesktop-runtime-6.0.36-win-x64.exe) · [.NET 6 官方发布元数据](https://builds.dotnet.microsoft.com/dotnet/release-metadata/6.0/releases.json)
