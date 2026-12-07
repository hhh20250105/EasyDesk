# 复制给另一台电脑 AI 的提示词

将下面这段文字连同仓库链接发给另一台 Windows 上的 AI；也可以附上 `DEPLOYMENT.md` 全文，不用克隆仓库。

---

请帮我把当前这台电脑作为 **B 端**，部署 RustDesk + EasyTier，与我已经准备的 A 端互相远控。

工程仓库：https://github.com/hhh20250105/EasyDesk

独立部署说明：https://github.com/hhh20250105/EasyDesk/blob/main/docs/DEPLOYMENT.md

部署状态：https://github.com/hhh20250105/EasyDesk/blob/main/docs/HANDOFF.md

如果我附上了 DEPLOYMENT.md 全文，也可以直接依照全文操作。

请先读 `docs/HANDOFF.md` 和 `docs/DEPLOYMENT.md`。你可以只阅读文档并执行其中步骤，无需克隆仓库。若你无法访问链接，请让我提供文档内容，不要凭空猜测 A 端配置。

- 推荐安装在 `D:\tool\yuanchen\RustDesk` 和 `D:\tool\yuanchen\EasyTier`。
- A 的虚拟 IP 是 `10.126.126.1/24`；本机 B 使用 `10.126.126.2/24`。先检查网段冲突。
- 先检查本机已有安装和服务，再下载官方软件并校验文件。
- 加入网络需要 A 的 `.local\pairing.json`，我会私下提供。缺少时先进行软件准备，再向我索取；不要生成另一组密钥，也不要让我把它上传 GitHub。
- 本机设置独立 RustDesk 永久密码、直接 IP 访问及仅允许 A 虚拟 IP 的白名单/防火墙规则。
- 安装本机服务和开机自启后，和 A 做真实远控验收。另行安排重启验收，未经安排不要重启。
- 只报告已实际验证的结果。不要把密钥、密码、完整配置或原始日志发到 GitHub/对话中。

如果需要管理员权限，请触发 Windows 正常的 UAC 授权流程，我会处理系统提示。

---
