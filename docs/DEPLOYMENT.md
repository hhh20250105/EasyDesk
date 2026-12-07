# 给另一台电脑 AI 的独立部署说明

本文件可在 GitHub 页面直接阅读，也可以整体复制给 AI。**无需克隆仓库。**以下步骤足以在另一台 Windows 上完成同样的安装。若已经有完整工程，可改用文末脚本入口。

## 1. 目标、角色与前提

用户需要两台 Windows 双向远控，没有自有服务器。EasyTier 负责加密组网，RustDesk 输入对方虚拟 IP 远控，不必部署 RustDesk hbbs/hbbr 服务。

| 参数 | A：原电脑 | B：另一台电脑 |
| --- | --- | --- |
| 根目录 | `D:\tool\yuanchen` | 推荐同左，确认 D 盘存在 |
| EasyTier 虚拟 IP | `10.126.126.1/24` | `10.126.126.2/24` |
| 对方虚拟 IP | `10.126.126.2` | `10.126.126.1` |
| RustDesk 入站端口 | TCP 21118 | TCP 21118 |

这些角色都能控制对方。检查操作系统和 CPU，本说明固定 Windows x64 包，ARM64/x86 需另选官方安装包并更新校验值。需要管理员权限才能安装服务、网卡和防火墙规则；Windows 提权提示由用户处理。

检查两端现有 IP、路由、VPN；`10.126.126.0/24` 如冲突，先在两端统一选其他私有网段，不可单独修改一端。不要停止或覆盖已有的其他远控/VPN 服务。

## 2. 必须从用户取得的材料

B 必须得到 A 本地的 `D:\tool\yuanchen\.local\pairing.json`，或用户私下提供的相同网络名称与密钥。里面只有两端共用的组网凭据，不含 A 的 RustDesk 永久密码。

缺少时，先准备软件、检查环境，再请用户从 A 传递该文件；**不能在 B 重新生成一套密钥**。不要将密钥或远控密码写回 GitHub、对话或日志。用户要从 B 控制 A，还需通过私下渠道得到 A 的 RustDesk 密码；反向控制则用 B 的密码。

## 3. 官方软件和固定版本

在普通 PowerShell 中建立目录并下载；只会准备文件，不注册服务：

```powershell
$root = 'D:\tool\yuanchen'
New-Item -ItemType Directory -Path "$root\.cache","$root\.local" -Force | Out-Null
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/EasyTier/EasyTier/releases/download/v2.6.4/easytier-windows-x86_64-v2.6.4.zip' -OutFile "$root\.cache\easytier.zip"
Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/rustdesk/rustdesk/releases/download/1.5.4/rustdesk-1.5.4-x86_64.msi' -OutFile "$root\.cache\rustdesk.msi"
if ((Get-FileHash "$root\.cache\easytier.zip" -Algorithm SHA256).Hash -ine '27af91e270e554709b048bd32327fefd2dfce5062ae1e8701af7550c6f525f84') { throw 'EasyTier hash mismatch' }
if ((Get-FileHash "$root\.cache\rustdesk.msi" -Algorithm SHA256).Hash -ine 'ed73b724f3e35adadf5c8ec424a03fee88729b37b7553379719a50f2b99c65fd') { throw 'RustDesk hash mismatch' }
if ((Get-AuthenticodeSignature "$root\.cache\rustdesk.msi").Status -ne 'Valid') { throw 'RustDesk signature invalid' }
```

固定版本于 2026-12-07 核对。若链接失效或需要升级，从官方发布页重新选择版本及核对校验值，不跳过验证。

## 4. 保护本地凭据目录并导入配对

为 `.local` 设置 Windows ACL，只允许当前用户、SYSTEM、Administrators 访问；先设置 ACL 再放入密钥。PowerShell 示例：

```powershell
$acl = New-Object Security.AccessControl.DirectorySecurity
$acl.SetAccessRuleProtection($true, $false)
$sids = @([Security.Principal.WindowsIdentity]::GetCurrent().User,
    (New-Object Security.Principal.SecurityIdentifier('S-1-5-18')),
    (New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')))
foreach ($sid in $sids) {
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
}
Set-Acl -LiteralPath "$root\.local" -AclObject $acl
# 将用户提供的原配对文件复制到下面位置；替换 E:\pairing.json。
Copy-Item -LiteralPath 'E:\pairing.json' -Destination "$root\.local\pairing.json"
```

如由另一个管理员账户安装，应同时保留实际使用电脑的用户 SID 权限。配对文件、配置和密码仅保存在本地。

## 5. EasyTier 文件和配置

解压完整安装包，把 `easytier-core.exe` 所在目录内的所有随包文件复制到 `$root\EasyTier`，包括 `wintun.dll`、`Packet.dll` 和驱动文件。不要只复制 EXE。

在 B 上读取配对文件并生成 TOML，不能把生成后的 TOML 展示到对话中：

```powershell
Expand-Archive -LiteralPath "$root\.cache\easytier.zip" -DestinationPath "$root\.cache\extracted" -Force
$source = (Get-ChildItem "$root\.cache\extracted" -Recurse -Filter easytier-core.exe | Select-Object -First 1).DirectoryName
New-Item -ItemType Directory -Path "$root\EasyTier" -Force | Out-Null
Get-ChildItem -LiteralPath $source | Copy-Item -Destination "$root\EasyTier" -Force
$pair = Get-Content -LiteralPath "$root\.local\pairing.json" -Raw | ConvertFrom-Json
if ($pair.networkName -notmatch '^yuanchen-[a-f0-9]{24}$' -or $pair.networkSecret -notmatch '^[a-f0-9]{64}$') { throw 'Invalid pairing file' }
$instance = [guid]::NewGuid().ToString()
$config = @"
instance_name = "yuanchen-B"
instance_id = "$instance"
hostname = "yuanchen-B"
ipv4 = "10.126.126.2/24"
dhcp = false
listeners = ["tcp://0.0.0.0:11010", "udp://0.0.0.0:11010"]
[network_identity]
network_name = "$($pair.networkName)"
network_secret = "$($pair.networkSecret)"
[[peer]]
uri = "udp://38.147.105.194:11010"
[[peer]]
uri = "wss://et.xn--6kr850c.com"
[flags]
private_mode = true
disable_encryption = false
disable_upnp = true
relay_network_whitelist = ""
accept_dns = false
enable_exit_node = false
"@
[IO.File]::WriteAllText("$root\.local\easytier.toml", $config, (New-Object Text.UTF8Encoding($false)))
# check-config 可能打印完整密钥，必须重定向到私有文件。
& "$root\EasyTier\easytier-core.exe" -c "$root\.local\easytier.toml" --disable-env-parsing --check-config *> "$root\.local\config-check.txt"
if ($LASTEXITCODE -ne 0) { throw 'Configuration invalid; inspect private output locally' }
```

A 端使用 `yuanchen-A` 和 `10.126.126.1/24`，共用同一组网络凭据、公共节点。已经运行的机器不要重新生成 instance ID。公共节点仅提供发现/按需中继，TCP 能连上不代表组网成功。

上述两个节点来自 [社区公共节点列表](https://github.com/Tangent-90C/easytier-public-peers/blob/main/public-peers.txt)，2026-12-07 在 A 上均已完成 EasyTier 协议连接。UDP 地址是列表中 `225284.xyz` 当时的公网解析结果，使用 IP 避免本机代理的 fake-IP DNS 干扰；地址可能变更。WSS 域名为 `et.南梁.com` 的 ASCII 形式。它们是第三方节点，不是稳定性有保证的自有服务器。旧示例地址 `public.easytier.cn` 在本次测试中公共 DNS 返回不存在，不能继续使用；代理返回 fake IP 后 TCP 建连不代表节点有效。若节点失效，重新核对社区列表、DNS 和实际协议连接，并统一更新两端配置及 `versions.json`。

## 6. 安装 Windows 服务

以下在**管理员 PowerShell**执行，先重新设置 `$root = 'D:\tool\yuanchen'`。检查没有其他路径的 RustDesk/EasyTier 服务；已有本工程服务时检查/启动即可，不重复注册。

```powershell
$root = 'D:\tool\yuanchen'
$msiArguments = '/i "{0}" /qn /norestart INSTALLFOLDER="{1}" /L*v "{2}"' -f "$root\.cache\rustdesk.msi", "$root\RustDesk", "$root\.local\rustdesk-msi.log"
$p = Start-Process msiexec.exe -ArgumentList $msiArguments -Wait -PassThru -WindowStyle Hidden
if ($p.ExitCode -notin @(0,3010)) { throw "MSI failed: $($p.ExitCode)" }
if (-not (Test-Path "$root\RustDesk\rustdesk.exe")) { throw 'Unexpected RustDesk install location' }
Start-Service RustDesk
Set-Service RustDesk -StartupType Automatic
& "$root\EasyTier\easytier-cli.exe" service install --core-path "$root\EasyTier\easytier-core.exe" --service-work-dir "$root\EasyTier" -- --config-file "$root\.local\easytier.toml" --disable-env-parsing --rpc-portal '127.0.0.1:15888' --file-log-dir "$root\logs" --file-log-level warn --file-log-size 10 --file-log-count 3 *> "$root\.local\service-install.txt"
if ($LASTEXITCODE -ne 0) { throw 'EasyTier service install failed' }
& "$root\EasyTier\easytier-cli.exe" service start
if ($LASTEXITCODE -ne 0) { throw 'EasyTier service start failed' }
```

服务依赖 D 盘目录，不能安装后移动文件夹。RustDesk 仍使用系统账户配置、注册表和 Windows 服务，它不是完全便携程序。

## 7. RustDesk 配置和防火墙

打开 `$root\RustDesk\rustdesk.exe`，在“设置 → 安全”解锁设置，在 B 上完成：

- 允许直接 IP 访问，端口 `21118`。
- 设置足够强、与 A 不同的永久密码；使用永久密码验证及密码批准方式，以便无人值守。
- IP 白名单只填 A 的 `10.126.126.1`；A 端白名单则只填 B 的 `10.126.126.2`。
- 只启用用户需要的远控、剪贴板和文件传输权限。

也可在管理员权限下使用官方 `--password`、`--option` CLI；不要把真实密码写进公开脚本或打印命令行。CLI 退出成功后仍需检查设置生效及实际连接。

保持 Windows 防火墙开启。将安装器为该路径 RustDesk 创建的**所有入站允许规则**限制为对端虚拟 IP，避免已有宽泛规则绕过限制；再添加 TCP 21118 对该程序、对端虚拟 IP 的允许规则。EasyTier 需要允许其 `easytier-core.exe` 的 TCP/UDP 入站以便建立 P2P；管理 RPC 只能本机访问。可为对端单独放行 ICMP Echo，方便诊断。不修改其他程序的规则。

无需在路由器上映射 TCP 21118，不要关闭系统防火墙。只添加一条严格规则而保留原有宽泛 RustDesk 规则，并不等于已经限制了访问。

## 8. 逐项验收与交接结果

1. RustDesk 和 EasyTier 服务自动启动且正在运行。
2. 本机出现预期虚拟 IP；`easytier-cli.exe -p 127.0.0.1:15888 route` 能看到对端；检查是否 P2P 或中继。
3. 两端分别用 `Test-NetConnection 对端虚拟IP -Port 21118` 检查端口；必要时查 ICMP/防火墙，不因 ping 失败直接关闭防火墙。
4. RustDesk 中输入对方虚拟 IP（需要时明确写 `IP:21118`），使用**对方**的永久密码，完成双向桌面操作和用户需要的文件传输。
5. 在不同外网重复连接测试，评估延迟、画质、P2P/中继速度。
6. 用户安排重启后，确认未登录 Windows 时仍可连接。不要未经安排直接重启。
7. 无人值守设备应保持通电联网；与用户确认接通电源时的自动睡眠设置。关闭显示器不等于让系统睡眠。此方案不能保证从关机或睡眠唤醒。

分别报告“已安装”“本机可用”“双端已通”“重启验收完成”。另一台还没上线时不能声称部署全部完成。公开报告只保留状态和虚拟 IP，不上传原始配置或凭据。

## 9. 若使用仓库脚本

拿到完整工程文件时，可运行 `scripts/Get-Software.ps1` 下载验证。A 用 `scripts/Setup-Node.ps1 -Node A`；B 用 `scripts/Setup-Node.ps1 -Node B -PairingFile '收到的配对文件路径'`，安装时需管理员 PowerShell。`-PrepareOnly` 只生成本地配置和凭据。`scripts/Test-Node.ps1` 诊断运行状态，不能替代真实远控和重启验收。

程序、`.cache`、`.local`、日志已被工程 `.gitignore` 排除。没有克隆工程时也要遵守相同的凭据保护规则。

## 10. 回退

优先停止本工程的 EasyTier 服务及 RustDesk 服务以暂停远控。完全卸载时，用本工程的 `easytier-cli.exe service stop`、`service uninstall`，确认服务属于本工程再操作；RustDesk 通过 Windows 已安装应用卸载。移除名称为 `Yuanchen-*` 的本工程防火墙规则，检查安装器规则是否已由卸载器清理。不要删除其他 VPN/远控程序。最后按用户要求清理本地配对密钥和密码；若泄露应在两端一起轮换。

官方依据：[EasyTier 发布](https://github.com/EasyTier/EasyTier/releases/tag/v2.6.4)、[注册服务](https://easytier.cn/guide/network/oneclick-install-as-service.html)、[RustDesk 发布](https://github.com/rustdesk/rustdesk/releases/tag/1.5.4)、[安全选项](https://rustdesk.com/docs/en/self-host/client-configuration/advanced-settings/)。
