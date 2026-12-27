# PenguinOps · 快速入门

[English](en-US.md) · [Português do Brasil](pt-BR.md) · [Español](es.md) · [Deutsch](de.md) · [Français](fr.md) · [Italiano](it.md) · [简体中文](zh-CN.md)

[安装](../install/README.md) DEB 或 RPM 软件包后，使用普通账户即可在任何目录中运行 `penguinops --lang zh-CN`，也可通过 SSH 使用。请在 `/usr/share/penguinops`、便携版解压目录或项目根目录中执行以下命令，并保留完整的目录结构。

```bash
export PO_LANG=zh-CN
bash checks/selfcheck.sh
./penguinops
```

选择标有 `[不可用]` 的操作即可查看缺少的工具。在交互式菜单中确认安装后，系统会重新检查依赖项并继续原操作。即使使用 `--no-confirms`，按回车键也会拒绝安装。直接运行命令或重定向菜单的输入或输出时，系统只会提示如何安装缺少的依赖项。

菜单已重新编号。按 `1` 打开服务器诊断，`2` 管理安全与访问，`3` 管理备份，`4` 管理容器，`5` 管理证书与密钥，`6` 设置 Shell 环境。请检查已保存的按键序列。`5 → 7` 和 `2 → 7` 都会打开同一个 SSH 密钥生成工具。

使用 `↑` 和 `↓` 在菜单选项和底部快捷操作之间移动，按 `Enter` 选择高亮项。也可以输入编号或快捷键后按 `Enter`。返回菜单时会保留原来的页码和选中项。

查看结果后，按 `Enter` 返回菜单。批量执行命令时，只在最后暂停一次。直接运行命令或重定向输入或输出时不会暂停。查询日志时，错误和警告标记会高亮显示。设置 `NO_COLOR=1` 可关闭颜色。

按 `G` 查看系统概览，`A` 进行引导式安全检查，`J` 检查安装，`/` 搜索，`Y` 切换语言，`?` 查看帮助，`0` 返回。在表单中输入 `/0` 取消。列表分为多页时，按 `S` 返回上一页，按 `X` 进入下一页。搜索 `Certbot` 时，每项操作只显示一次。

在服务器诊断菜单中按 `M` 查看完整命令目录。在分组中输入 `1,3` 查看两条命令，或输入 `C 1` 收藏第一条命令。输入 `Q` 或 `全部` 可选择筛选后的整个列表。

以下示例显示本地指标、列出只读检查并模拟 Docker 更新。模拟时不会拉取镜像。为服务器模块添加 `--run` 即可执行只读检查。

```bash
./penguinops --overview
bash bin/po-server.sh --module logs --privilege user --effect read
bash tools/docker/upgrade_container_image.sh --all --dry-run
```

创建备份、密钥和证书无需额外确认。日常操作使用是非提示，默认为“否”。删除备份、清理系统日志或更改访问权限需要输入 `CONFIRM`。运行 `./penguinops --no-confirms` 可在本次会话中免去输入该单词，仍需回答是非问题。请用 `是` 或 `否` 回答。

更改 SSH 或防火墙之前，请保留当前会话，在另一个会话中登录并测试 `sudo -v`。更改后请重新验证访问权限。请在五分钟内输入 `CONFIRM`，使用 `--no-confirms` 时回答“是”，以保留更改。否则工具会尝试恢复原配置。如需手动恢复，请查看该操作目录中的 `RESTORE.txt`。

备份流程默认保留已有文件。--dry-run-clean 会创建所选备份并模拟清理，--clean 请求删除。恢复容器无法撤销对数据卷的写入。

[详细指南](README.md) · [SSH / sudo / firewall](hardening.md) · [Backup](../tools/backup/README.md) · [Docker](../tools/docker/README.md) · [GPL-3.0-or-later](../LICENSE)
