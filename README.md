# Course Progress Runner

**适用课程：信号与系统。**

Windows 课程进度工具，使用 PowerShell 和 Windows Forms，提供预习、课后练习及组合模式，目标进度支持 95%–100%。当前版本为 **1.0.0.8**。

## 运行

下载或克隆仓库后运行 `dist/CourseProgressRunner.exe`，并将同目录的 `CourseProgressRunner.exe.config` 一起保留。账号密码在窗口中输入。

也可以在 Windows PowerShell 5.1 中运行源码：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Sta -File .\outputs\preview_runner.ps1
```

当前服务地址和课程编号沿用项目原配置，在 `outputs/preview_runner.ps1` 中分别由 `$baseUrl`、`$courseId` 指定。程序依赖该课程服务提供登录和练习接口。

首次运行没有答案缓存时，程序会使用空缓存；后续缓存和运行状态在本地生成。仓库不包含个人账号、密码、历史答案缓存、运行日志、课程快照或旧的调查材料。

## 窗口修复

本版本为窗体补充了以 96 DPI 为基准的自动缩放，使用可随窗口伸缩的表格布局，并启用 EXE 的 Windows Forms DPI 配置。已在 200% 显示缩放环境中检查窗口、输入框、按钮、进度表、日志和底部状态栏的显示。

## 验证范围

2026-10-29 的本地验证结果为 **38 项通过，0 项失败**：33 项核心逻辑检查和 5 项使用模拟接口的运行流程检查。服务器页面访问、保存账号的登录及课程数据读取也已通过只读检查。

真实答题提交、真实运行中的暂停恢复，以及窗口最大化后还原的交互尚未完成验证。现有“已完成”状态表示本次运行结束，不能单独证明指定数量的节点均已达标；没有候选节点时，也可能显示“已完成”。

可分享的验证摘要保存在 `verification/2026-10-29.json`。

## 运行测试

测试使用 Pester 3.4.0 的断言语法。在带有该版本 Pester 的 Windows PowerShell 5.1 中执行：

```powershell
Import-Module Pester -RequiredVersion 3.4.0
$result = Invoke-Pester -Script .\work\tests\preview_runner.tests.ps1, .\work\tests\preview_runner.workflow.tests.ps1 -PassThru
if ($result.FailedCount -gt 0) { exit 1 }
```

流程测试使用模拟账号和模拟接口，不向真实课程服务提交答案。

## 重新打包

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\build\build_preview_runner.ps1
```

构建脚本从上游 [PS2EXE](https://github.com/MScholtes/PS2EXE) 的固定提交下载编译脚本并校验 SHA-256，生成 EXE 和配套的 `.config` 文件。打包脚本、源文件和测试均随仓库提供；生成的中间脚本和本地运行数据不会提交。
