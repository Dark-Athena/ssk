# ssk — SSH Key Installer

[中文文档](README_zh.md)

Automatically generates an SSH key pair (if needed) and installs it on a remote host for passwordless login.

Supports **Windows** (PowerShell + batch wrapper) and **Linux/macOS** (Bash).

---

## Files

| File | Platform | Description |
|------|----------|-------------|
| `save-ssh-key.ps1` | Windows | PowerShell script — selects/generates a key, installs it via SSH, then connects |
| `ssk.cmd` | Windows | Batch wrapper — interactive host manager and command dispatcher |
| `ssk.sh` | Linux / macOS | Bash script — interactive host manager, key installation and connection |

---

## Usage

### Interactive mode

Run `ssk` (or `ssk.cmd` / `./ssk.sh`) without arguments to enter the interactive host selection interface. It lists all saved hosts and lets you type a number, connection string, or alias to connect. After the session ends, you return to the prompt for the next connection.

```cmd
:: Windows
ssk
```

```bash
# Linux / macOS
./ssk.sh
```

#### Interactive commands

| Command | Description |
|---------|-------------|
| `/ls` `/list` | Show host list |
| `/del` `/rm` `<number>` | Delete host by list number |
| `/rename <n> <name>` | Rename host alias by list number |
| `/add <[user@]host[:port]>` | Save a new host to SSH config (default user `root`, port `22`) |
| `/filter` `/fi` `<keyword>` | Filter list by keyword (case-insensitive) |
| `/clear` | Clear screen |
| `/help` `/h` `/` | Show help |
| `/q` `/quit` `/exit` | Quit interactive mode |
| `<number>` | Connect to host by list number |
| `<string>` | Connect by user@host:port or host alias |

### Connect to a host directly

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

You can also call the PowerShell script directly (it does not have an interactive host list; without arguments it prompts for the remote host):

```powershell
.\save-ssh-key.ps1
.\save-ssh-key.ps1 root@192.168.1.1
.\save-ssh-key.ps1 -Debug root@192.168.1.1
```

### List saved hosts

After connecting, ssk automatically saves the host to `~/.ssh/config`:

```cmd
:: Windows
ssk list
```

```bash
# Linux / macOS
./ssk.sh list
```

Example output:

```
1  root@192.168.1.1:22  [root@192.168.1.1]
2  admin@10.0.0.5:2222  [admin@10.0.0.5:2222]
```

### Connect by index

Use the number from `ssk list` to connect directly:

```cmd
:: Windows
ssk --id 2
```

```bash
# Linux / macOS
./ssk.sh --id 2
```

### Rename host aliases

Give a host a friendly name for easier `ssh` access:

```cmd
:: Windows
ssk list rename root@192.168.1.1 myserver
```

```bash
# Linux / macOS
./ssk.sh list rename root@192.168.1.1 myserver
```

After renaming, connect with `ssh myserver` instead of the full address. You can also edit `~/.ssh/config` directly to add comments — ssk will not overwrite existing entries. Saved host aliases default to `user@host` (port 22) or `user@host:port` (non-default port).

### Debug mode

Add `--debug` for verbose output:

```cmd
ssk --debug root@192.168.1.1
```

```bash
./ssk.sh --debug root@192.168.1.1
```

When calling the PowerShell script directly, use `-Debug` instead:

```powershell
.\save-ssh-key.ps1 -Debug root@192.168.1.1
```

---

## Argument format

```
[user@]host[:port]
```

| Example | User | Host | Port |
|---------|------|------|------|
| `root@192.168.1.1:2222` | root | 192.168.1.1 | 2222 |
| `root@192.168.1.1` | root | 192.168.1.1 | 22 |
| `192.168.1.1:2222` | root *(default)* | 192.168.1.1 | 2222 |
| `192.168.1.1` | root *(default)* | 192.168.1.1 | 22 |
| `myserver` | *(from config)* | *(from config)* | *(from config)* |
| *(no argument)* | — | interactive host selection | — |

- **Default user**: `root`
- **Default port**: `22`
- **SSH config aliases**: if the host matches a `Host` alias (or any name on a multi-alias `Host a b c` line) in `~/.ssh/config`, ssk resolves the real HostName, User, and Port from it. Explicit `user@` or `:port` in the argument override config values.
- If the host part is empty (e.g. `save-ssh-key.ps1` called without arguments), ssk prompts for the remote host.

---

## Requirements

### Windows
- Windows 10 / 11 with **OpenSSH Client** enabled
  *(Settings → Apps → Optional features → OpenSSH Client)*
  or **Git for Windows** (includes `ssh`, `ssh-keygen`)
- PowerShell 5.1 or later (built-in on Windows 10+); `ssk.cmd` invokes `powershell.exe`
- `ssh-copy-id` is **not** needed on Windows — the script writes `authorized_keys` over `ssh`

### Linux / macOS
- `ssh`, `ssh-keygen` (standard on most distributions)
- `ssh-copy-id` — required by `ssk.sh` (checked at startup); used for non-Dropbear servers

---

## How it works

1. Parses the target and resolves it against `~/.ssh/config` aliases (HostName / User / Port). Defaults: user `root`, port `22`.
2. Ensures `~/.ssh` exists and generates a new **Ed25519** key pair (`~/.ssh/id_ed25519`) with an empty passphrase if it is missing.
3. Probes the remote server with a non-interactive SSH connection (`BatchMode=yes`, `ConnectTimeout=5`, `StrictHostKeyChecking=accept-new`, `UpdateHostKeys=no`) to detect its SSH banner (Dropbear / OpenSSH) and host key algorithms.
   - If the server's host key has changed, the stale `known_hosts` entry is removed (`ssh-keygen -R`) and the probe is retried.
   - On Linux/macOS, legacy RSA algorithms (`ssh-rsa`) are added only when the server reports `no matching host key type`; the PowerShell script always passes them additively.
4. Tries existing keys first — no password is needed if one already authenticates:
   1. `IdentityFile` configured for this target in `~/.ssh/config`
   2. `~/.ssh/id_ed25519`
   3. existing `~/.ssh/id_rsa` (if present)
5. If no existing key works, installs a public key. You enter the remote host's password **once**:
   - Ed25519 is tried first; RSA-4096 (`~/.ssh/id_rsa`) is generated/tried first for old Dropbear servers (version < 2017.75, which do not support Ed25519).
   - **Dropbear** servers: writes to `/etc/dropbear/authorized_keys` when `/etc/dropbear` exists, otherwise `~/.ssh/authorized_keys` (sets `700`/`600`, skips duplicate lines).
   - **On Linux/macOS**, standard OpenSSH servers are handled with `ssh-copy-id`.
   - **On Windows**, the script always writes `authorized_keys` directly over `ssh` using the same path logic as above.
   - After installing, the key is verified with a non-interactive probe; if verification fails it falls back to the other key type, and finally warns that a password may be requested.
6. Saves the connection info to `~/.ssh/config` (skipped when resolved from an existing alias, or when an entry with the same HostName + User + Port already exists). If the RSA key was chosen, the entry includes `IdentityFile ~/.ssh/id_rsa` and `IdentitiesOnly yes`.
7. Connects to the remote host immediately — no extra step needed.

---

## Security notes

- The generated private keys (Ed25519 and, when needed, RSA-4096) have **no passphrase** for convenience.
  If you need a passphrase-protected key, run `ssh-keygen` manually.
- Make sure `~/.ssh/` and `~/.ssh/authorized_keys` have correct permissions
  (`700` and `600` respectively) — `ssk.sh` sets these automatically, and the remote write path used on Windows also applies `chmod 700/600`.
- Legacy RSA host key algorithms are additive (`+ssh-rsa`): on modern servers that support stronger algorithms they are not selected, so only old servers are affected.
- Unknown host keys are accepted and recorded automatically on first connection (`StrictHostKeyChecking=accept-new`). If a previously recorded host key has changed, the stale `known_hosts` entry is removed and the new key is accepted on the next probe — verify the server identity yourself if this happens unexpectedly.
