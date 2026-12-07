# 给接手此工程的 AI

## 目标和授权边界

用户需要两台 Windows 使用 RustDesk + EasyTier 双向远程办公；当前电脑 A，另一台 B；软件放在 `D:\tool\yuanchen` 下。用户计划自行上传 GitHub。不要自行创建远端仓库、推送、发送凭据或重启电脑。

先读 `README.md`、`docs/HANDOFF.md`、`docs/DEPLOYMENT.md`。用户可能只提供 GitHub 页面或文档全文；不要求克隆仓库。文档包含独立执行方法。

## 必须遵守

- A=`10.126.126.1`，B=`10.126.126.2`，均 `/24`。部署前查网段冲突；需要改变时统一更新两端、防火墙和文档。
- B 必须导入 A 的网络名称和网络密钥。缺少配对文件时，先完成下载/环境检查，再向用户索取配对文件或同一组凭据；不能另建网络后声称配对成功。
- 不输出 `.local/pairing.json`、`easytier.toml`、`rustdesk-password.txt` 的内容到对话、公开日志、Git、Issue。不要读取完整进程命令行或 RustDesk 配置来生成公开报告。
- EasyTier `--check-config` 可能输出完整密钥配置，必须把输出重定向至 `.local`，不可直接展示。
- 本地 `.local` 目录使用 Windows ACL，仅允许当前用户、SYSTEM 和管理员。用户通过安全方式传递配对文件，GitHub 不承担密钥传输。
- RustDesk 使用虚拟 IP 直连，启用独立永久密码和仅对端虚拟 IP 白名单。保持 Windows 防火墙开启，不映射公网 21118，不为远控关闭杀毒软件。
- EasyTier 管理 RPC 仅监听 `127.0.0.1:15888`；不启用出口节点、子网代理、魔法 DNS，也不让本机为其他网络提供中继。
- 不覆盖其他路径已有的 RustDesk/EasyTier 服务或不相关的防火墙规则。已有部署冲突时先调查。
- `--password` 是官方设置接口，密码短暂出现在进程参数中。不要开 transcript、打印参数或把参数放进错误报告。
- 下载使用官方发布并校验 SHA256，RustDesk MSI 还要验证数字签名。更新版本要同步核对实际 CLI/MSI 行为，不能只换版本号。
- Windows PowerShell 5.1 的脚本保持 ASCII，或用 UTF-8 BOM 保存；不要因中文编码导致解析失败。

## 完成标准

安装包下载、服务运行、21118 监听、TCP 可连接、RustDesk 登录成功、双向桌面可操作、重启后登录前可连接，是不同阶段，逐项记录。另一台未上线时只能确认本机状态。

运行 `scripts/Test-Node.ps1`，检查 RustDesk 安全设置，并在不同外网执行双端远控。重启验收须用户安排。将已验证事实和待办更新到 `docs/HANDOFF.md`，不要包含凭据、机器公网 IP 或完整原始日志。
