# ssk — SSH 密钥安装工具

自动生成 SSH 密钥对（如不存在）并将其安装到远程主机，实现免密码登录。

支持 **Windows**（PowerShell + 批处理脚本）和 **Linux/macOS**（Bash）。

---

## 文件说明

| 文件 | 平台 | 说明 |
|------|------|------|
| `save-ssh-key.ps1` | Windows | PowerShell 脚本 — 选择/生成密钥，通过 SSH 安装并连接 |
| `ssk.cmd` | Windows | 批处理脚本 — 交互式主机管理与命令分发 |
| `ssk.sh` | Linux / macOS | Bash 脚本 — 交互式主机管理、密钥安装与连接 |

---

## 使用方法

### 交互模式

不带参数运行 `ssk`（或 `ssk.cmd` / `./ssk.sh`）即可进入交互式主机选择界面。会列出所有已保存的主机，输入序号、连接字符串或别名即可连接。连接结束后自动返回提示符，无需退出脚本。

```cmd
:: Windows
ssk
```

```bash
# Linux / macOS
./ssk.sh
```

#### 交互命令

| 命令 | 说明 |
|------|------|
| `/ls` `/list` | 显示主机列表 |
| `/del` `/rm` `<序号>` | 删除指定序号的连接 |
| `/rename <序号> <新别名>` | 重命名指定序号的主机别名 |
| `/add <[用户名@]主机[:端口]>` | 保存新连接到 SSH config（默认用户 `root`，端口 `22`） |
| `/filter` `/fi` `<关键词>` | 按关键词过滤列表（不区分大小写） |
| `/clear` | 清屏 |
| `/help` `/h` `/` | 显示帮助 |
| `/q` `/quit` `/exit` | 退出交互模式 |
| `<序号>` | 按序号连接 |
| `<连接字符串>` | 按 user@host:port 或别名连接 |

### 直接连接主机

```cmd
:: Windows
ssk root@192.168.1.1
ssk root@192.168.1.1:2222
ssk 192.168.1.1
ssk 192.168.1.1:2222
ssk myserver
```

```bash
# Linux / macOS
./ssk.sh root@192.168.1.1
./ssk.sh root@192.168.1.1:2222
./ssk.sh 192.168.1.1
./ssk.sh 192.168.1.1:2222
./ssk.sh myserver
```

也可以直接调用 PowerShell 脚本（该脚本没有交互式主机列表；不带参数时会提示输入远程主机）：

```powershell
.\save-ssh-key.ps1
.\save-ssh-key.ps1 root@192.168.1.1
.\save-ssh-key.ps1 -Debug root@192.168.1.1
```

### 查看已保存的主机

连接成功后，ssk 会自动将主机信息保存到 `~/.ssh/config`：

```cmd
:: Windows
ssk list
```

```bash
# Linux / macOS
./ssk.sh list
```

输出示例：

```
1  root@192.168.1.1:22  [root@192.168.1.1]
2  admin@10.0.0.5:2222  [admin@10.0.0.5:2222]
```

### 通过序号连接

使用 `ssk list` 显示的序号直接连接：

```cmd
:: Windows
ssk --id 2
```

```bash
# Linux / macOS
./ssk.sh --id 2
```

### 重命名主机别名

给主机起一个好记的名字，之后用 `ssh 别名` 即可快速连接：

```cmd
:: Windows
ssk list rename root@192.168.1.1 myserver
```

```bash
# Linux / macOS
./ssk.sh list rename root@192.168.1.1 myserver
```

重命名后，用 `ssh myserver` 代替完整地址连接。你也可以直接编辑 `~/.ssh/config` 添加注释 — ssk 不会覆盖已有条目。保存的主机别名默认为 `user@host`（端口 22）或 `user@host:port`（非默认端口）。

### 调试模式

添加 `--debug` 查看详细输出：

```cmd
ssk --debug root@192.168.1.1
```

```bash
./ssk.sh --debug root@192.168.1.1
```

直接调用 PowerShell 脚本时改用 `-Debug`：

```powershell
.\save-ssh-key.ps1 -Debug root@192.168.1.1
```

---

## 参数格式

```
[用户名@]主机地址[:端口]
```

| 示例 | 用户名 | 主机地址 | 端口 |
|------|--------|----------|------|
| `root@192.168.1.1:2222` | root | 192.168.1.1 | 2222 |
| `root@192.168.1.1` | root | 192.168.1.1 | 22 |
| `192.168.1.1:2222` | root *(默认)* | 192.168.1.1 | 2222 |
| `192.168.1.1` | root *(默认)* | 192.168.1.1 | 22 |
| `myserver` | *(从 config 读取)* | *(从 config 读取)* | *(从 config 读取)* |
| *(不传参数)* | — | 交互式主机选择 | — |

- **默认用户名**：`root`
- **默认端口**：`22`
- **SSH config 别名**：如果主机名匹配 `~/.ssh/config` 中的 `Host` 别名（或 `Host a b c` 一行中的任意别名），ssk 会自动解析出真实的 HostName、User 和 Port。参数中显式指定的 `用户名@` 或 `:端口` 优先级高于 config。
- 如果主机部分为空（例如不带参数直接调用 `save-ssh-key.ps1`），ssk 会提示输入远程主机。

---

## 环境要求

### Windows
- Windows 10 / 11，已启用 **OpenSSH 客户端**
  *(设置 → 应用 → 可选功能 → OpenSSH 客户端)*
  或已安装 **Git for Windows**（包含 `ssh`、`ssh-keygen`）
- PowerShell 5.1 或更高版本（Windows 10+ 内置）；`ssk.cmd` 调用 `powershell.exe`
- Windows 上**不需要** `ssh-copy-id` — 脚本直接通过 `ssh` 写入 `authorized_keys`

### Linux / macOS
- `ssh`、`ssh-keygen`（大多数发行版已内置）
- `ssh-copy-id` — `ssk.sh` 启动时会检查并要求存在；用于非 Dropbear 服务器

---

## 工作原理

1. 解析目标地址，并在 `~/.ssh/config` 中按别名解析真实的 HostName / User / Port。默认用户 `root`，默认端口 `22`。
2. 确保 `~/.ssh` 存在；若缺少 `~/.ssh/id_ed25519`，则自动生成一对新的 **Ed25519** 密钥对，密码短语为空。
3. 使用非交互 SSH 连接（`BatchMode=yes`、`ConnectTimeout=5`、`StrictHostKeyChecking=accept-new`、`UpdateHostKeys=no`）探测远程服务器，从 banner 识别 SSH 实现（Dropbear / OpenSSH）及主机密钥算法。
   - 若服务器主机密钥已变更，会自动用 `ssh-keygen -R` 删除 `known_hosts` 中的旧条目并重试探测。
   - Linux/macOS 上仅在服务器提示 `no matching host key type` 时才追加旧版 RSA 算法（`ssh-rsa`）；PowerShell 脚本则始终以追加方式传入。
4. 优先尝试已有密钥 — 若某把密钥已能认证，则无需输入密码：
   1. `~/.ssh/config` 中为当前目标配置的 `IdentityFile`
   2. `~/.ssh/id_ed25519`
   3. 已存在的 `~/.ssh/id_rsa`
5. 若已有密钥均不可用，则安装公钥，此时只需输入远程主机密码**一次**：
   - 默认先尝试 Ed25519；对于旧版 Dropbear 服务器（版本 < 2017.75，不支持 Ed25519），会生成/优先尝试 RSA-4096（`~/.ssh/id_rsa`）。
   - **Dropbear** 服务器：若 `/etc/dropbear` 存在则写入 `/etc/dropbear/authorized_keys`，否则写入 `~/.ssh/authorized_keys`（设置 `700`/`600` 权限，并跳过重复行）。
   - **Linux/macOS 上**，标准 OpenSSH 服务器使用 `ssh-copy-id` 安装。
   - **Windows 上**，脚本始终直接通过 `ssh` 按上述相同路径逻辑写入 `authorized_keys`。
   - 安装后会通过非交互探测验证密钥；失败则回退尝试另一种密钥类型，最终仍失败时给出“可能需要输入密码”的警告。
6. 将连接信息保存到 `~/.ssh/config`（若来自已有别名解析，或已存在相同 HostName + User + Port 的条目则跳过）。若最终选用 RSA 密钥，条目中会附加 `IdentityFile ~/.ssh/id_rsa` 和 `IdentitiesOnly yes`。
7. 安装完成后立即连接远程主机，无需额外操作。

---

## 安全说明

- 生成的私钥（Ed25519 以及必要时生成的 RSA-4096）**不设置密码短语**，方便使用。
  如需保护私钥，请手动运行 `ssh-keygen` 并设置密码短语。
- 请确保 `~/.ssh/` 和 `~/.ssh/authorized_keys` 拥有正确的权限
  （分别为 `700` 和 `600`）— `ssk.sh` 会自动设置；Windows 路径的远程写入命令同样会执行 `chmod 700/600`。
- 旧版 RSA 主机密钥算法以追加方式启用（`+ssh-rsa`）：现代服务器支持更强算法时不会选中它，因此只影响老旧服务器。
- 首次连接时自动接受并记录未知主机密钥（`StrictHostKeyChecking=accept-new`）。若先前记录的主机密钥发生变化，会自动删除 `known_hosts` 中的旧条目并在下次探测时接受新密钥 — 如非预期，请自行核实服务器身份。
