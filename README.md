# EasyDesk：RustDesk + EasyTier 双 Windows 远程办公

GitHub 仓库：[hhh20250105/EasyDesk](https://github.com/hhh20250105/EasyDesk)。

两台 Windows 通过 EasyTier 建立加密虚拟网络，再用 RustDesk 连接对方的虚拟 IP。两端都可以控制对方；没有自有服务器，使用公共共享节点发现对端和按需中继。

这是一个部署工程和 AI 交接说明。**另一台电脑不必克隆仓库**：让那里的 AI 阅读 [独立部署说明](docs/DEPLOYMENT.md)，也可以把该文档全文复制给它。脚本只是执行相同步骤的便利工具。

## 约定

| 项目 | 当前电脑 A | 另一台电脑 B |
| --- | --- | --- |
| 系统 | Windows 11 专业版 x64 | Windows x64，部署前确认 |
| 工程及软件根目录 | `D:\tool\yuanchen` | 推荐同一路径，可自行调整 |
| EasyTier 虚拟 IP | `10.126.126.1/24` | `10.126.126.2/24` |
| 连接对方时输入 | `10.126.126.2` | `10.126.126.1` |
| RustDesk 直连端口 | TCP 21118 | TCP 21118 |

IP 网段如与任何一端已有局域网或 VPN 冲突，应在部署前统一修改。A/B 只是固定设备编号，不区分主控端和被控端。

## 阅读顺序

1. [当前部署状态和下一步](docs/HANDOFF.md)：区分准备完成、软件安装完成和双端验收完成。
2. [独立部署说明](docs/DEPLOYMENT.md)：另一台 AI 仅凭此文档就能执行。
3. [AGENTS.md](AGENTS.md)：给在本工程内工作的 AI 的约束。

直接交接时，可复制 [给另一台 AI 的提示词](docs/SECOND-PC-PROMPT.md)，其中已填入本仓库链接。

## 本地文件布局

```text
D:\tool\yuanchen\
  README.md / AGENTS.md / versions.json / docs\ / scripts\   # 上传 GitHub
  RustDesk\       # 实际程序，不上传
  EasyTier\       # 实际程序及随包 DLL/驱动，不上传
  .cache\         # 官方安装包和解压缓存，不上传
  .local\         # 配对密钥、远控密码、机器状态，不上传
  logs\           # 运行日志，不上传
```

RustDesk 仍会在 Windows 用户/服务账户的系统配置目录、注册表、服务管理器中保存运行配置；安装在 D 盘不代表它是完全便携软件。

## 有工程文件时的快捷操作

普通 PowerShell，准备 A 端：

```powershell
Set-Location D:\tool\yuanchen
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Get-Software.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Setup-Node.ps1 -Node A -PrepareOnly
```

然后在**管理员 PowerShell**安装：

```powershell
Set-Location D:\tool\yuanchen
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Setup-Node.ps1 -Node A
```

B 端导入用户私下传递的 A 端 `.local\pairing.json`；不要在 B 端生成另一组密钥：

```powershell
# 管理员 PowerShell；路径替换为实际收到的文件。
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Setup-Node.ps1 -Node B -PairingFile 'E:\pairing.json'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Test-Node.ps1
```

密码保存在本机 `.local\rustdesk-password.txt`。脚本会调用官方 CLI 设置密码和直接 IP 选项，但仍必须按部署文档检查设置及实际连接，不能只凭进程退出码宣布成功。

## 上传 GitHub

远端地址为 `https://github.com/hhh20250105/EasyDesk.git`。本地提交准备好后，在工程目录执行 `git push -u origin main` 即可上传；需要该仓库的 GitHub 写入权限。

只上传文档、脚本、`versions.json` 和 `.gitignore`。使用 Git 正常添加时，程序、安装包、配对文件和日志会被忽略。**不要把整个目录打包后上传，也不要使用 `git add -f` 绕过忽略规则。**

另一台 AI 需要的是仓库页面里的部署说明；加入同一网络所需的密钥必须由用户另外提供。即使仓库是私有的，也不把密钥写入文档、Issue 或提交记录。

## 官方参考

- [EasyTier 发布](https://github.com/EasyTier/EasyTier/releases)、[组网](https://easytier.cn/guide/network/quick-networking.html)、[注册服务](https://easytier.cn/guide/network/oneclick-install-as-service.html)
- [RustDesk 发布](https://github.com/rustdesk/rustdesk/releases)、[直接 IP 和白名单](https://rustdesk.com/docs/en/self-host/client-configuration/advanced-settings/)

固定版本与 SHA256 见 `versions.json`。公共节点可能变更或不可用，不能把它当作有稳定性保证的服务器。
