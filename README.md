# SSH Brute-Force & Fail2ban Defense Lab

A home lab demonstrating the full lifecycle of an SSH credential attack: **attack** (Kali + Hydra), **detection** (Ubuntu auth logs), and an attempted **automated defense** (Fail2ban) — including a real-world failure and root-cause analysis when the defense tool itself broke.

> ⚠️ **Disclaimer:** Performed entirely on an isolated, private virtual network against a VM I own and control. Never run these tools against systems you do not own or have explicit written authorization to test.

---

## Environment

| Role | OS | IP |
|---|---|---|
| Attacker | Kali Linux | `10.0.2.4` |
| Victim | Ubuntu Server 24.04 | `10.0.2.3` |

Target account: `testuser` with a deliberately weak password (`password123`), created so Hydra's dictionary attack would succeed quickly and the detection/defense phases could be demonstrated.

---

## Attack Principle

SSH brute-forcing works because SSH itself has no built-in rate limiting — it will accept as many authentication attempts as a client sends. Hydra automates sending thousands of password guesses per minute from a wordlist (`rockyou.txt`) against a single username, and eventually succeeds if the real password exists anywhere in that list.

See [`attack/hydra_command.sh`](attack/hydra_command.sh) for the exact command used.

**Evidence:** [`evidence/2_hydra_success.png`](evidence/2_hydra_success.png) — Hydra finds the valid credential pair `testuser:password123` in minutes.

---

## Detection

Every failed SSH login is recorded by `sshd` in `/var/log/auth.log`. A brute-force attack produces a distinctive signature: dozens of `Failed password` entries for the same username, from the same source IP, in a very tight time window — something a normal human typing a wrong password a couple of times would never generate.

```bash
sudo grep "Failed password" /var/log/auth.log | tail -20
```

**Evidence:** [`evidence/1_auth_log_before.png`](evidence/1_auth_log_before.png) — the log flooded with failures from `10.0.2.4` before any defense was in place.

---

## Defense Principle

Fail2ban works by tailing log files (like `auth.log`), matching failure patterns against regex filters, and automatically firewalling (banning) any source IP that crosses a configured failure threshold within a time window.

Configuration used: [`defense/jail.local`](defense/jail.local)

```ini
[sshd]
enabled  = true
maxretry = 3     # ban after 3 failed attempts
bantime  = 600   # ban lasts 10 minutes
findtime = 600   # within a rolling 10-minute window
```

`jail.local` is used instead of editing `jail.conf` directly, since `jail.conf` is owned by the package and gets overwritten on system updates — `jail.local` is the supported override file.

---

## Root Cause Analysis — Defense Failure

The defense **did not work as intended**. After installing Fail2ban and restarting the service, it crashed instead of starting:

```
Active: failed (Result: exit-code)
ERROR  No module named 'asynchat'
```

**Root cause:** `asynchat` was removed from Python's standard library in **Python 3.12**, which ships by default on **Ubuntu 24.04**. The version of Fail2ban in Ubuntu's repositories at the time still depended on `asynchat` internally, so the service died on startup before it ever processed a single log line — meaning it never banned the attacker's IP, regardless of how the jail was configured.

**Evidence:** [`evidence/3_fail2ban_status_CRASH.png`](evidence/3_fail2ban_status_CRASH.png) — `systemctl status fail2ban` showing the exit-code failure and the `asynchat` traceback.

**Resolution applied:** Since the distro-packaged version was broken and unsupported, it was purged entirely to leave the system in a clean, known state:
```bash
sudo apt purge fail2ban -y
sudo apt autoremove -y
sudo rm -rf /etc/fail2ban
```

### Known Issues / Evidence Gap

Because the service crashed before ever reaching a working state, **two pieces of evidence could not be captured**, and are intentionally not faked:

- ❌ A `fail2ban-client status sshd` output showing the attacker's IP under "Banned IP list" — never happened, because the service never ran successfully.
- ❌ A follow-up Hydra run being blocked/refused after a ban — there was no active ban to test against.

**What a successful run would look like, for reference:** after a working jail bans the IP, `sudo fail2ban-client status sshd` would list the attacker's IP under `Banned IP list:`, and a subsequent `hydra` attempt from that IP would hang or be refused at the TCP level rather than reaching the SSH login prompt.

### How to actually fix this (next steps, not yet verified in this lab)
- Install Fail2ban via `pip`/a newer upstream release that has dropped the `asynchat` dependency, rather than the distro package.
- Or pin Python 3.11 for Fail2ban's venv.
- Or use `nftables`/`ufw` rate-limiting rules as an interim mitigation instead of Fail2ban.

---

## Key Takeaways

- A weak password + an open SSH port is fully compromised by free tools in minutes.
- Brute-force attacks are trivially visible in `auth.log` once you know the signature to look for.
- "The defense tool is installed" ≠ "the defense tool is working" — always verify with `systemctl status` and a live test, not just a clean install.
- Distro-packaged security software can lag behind language runtime changes (here, Python 3.12 breaking Fail2ban). Documenting *why* a tool failed is a legitimate and valuable part of a security portfolio.

---

## Repo Structure
```
ssh-bruteforce-fail2ban-lab/
├── README.md
├── attack/
│   └── hydra_command.sh
├── defense/
│   └── jail.local
└── evidence/
    ├── 1_auth_log_before.png
    ├── 2_hydra_success.png
    ├── 3_fail2ban_status_CRASH.png   # crash output, not a "banned" status — see Root Cause Analysis
    ├── 4_port_scan.png               # pre-attack confirmation that port 22 is open
    └── 5_jail_local_config.png       # jail.local sshd section as edited in nano
```

### Tools Used
- [Kali Linux](https://www.kali.org/)
- [Hydra](https://github.com/vanhauser-thc/thc-hydra)
- `rockyou.txt` wordlist
- Ubuntu Server 24.04
- [Fail2ban](https://github.com/fail2ban/fail2ban)
