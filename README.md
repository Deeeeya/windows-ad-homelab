# Windows Server Active Directory Help Desk Lab

A home lab that simulates a small company network, built to practice real IT help desk work. I set up a Windows Server 2025 domain controller (Active Directory, DNS, DHCP) and a domain-joined Windows 11 laptop in VirtualBox, resolved common help desk tickets, troubleshot real problems that came up during the build, and automated user onboarding with PowerShell.

**Tools:** VirtualBox · Windows Server 2025 · Windows 11 Enterprise · Active Directory · DNS · DHCP · Group Policy · PowerShell

---

## 📌 Overview

**Goals**

- Build a working Active Directory domain from scratch, on an isolated network
- Practice the tickets a help desk handles every day: password resets, account lockouts, folder access, Group Policy and offboarding
- Document every step and every problem the way I would in a real ticketing system
- Automate a repetitive task (new-user onboarding) with PowerShell

**Highlights**

- ✅ Built the `deeyalabs.internal` domain with AD DS, DNS and DHCP
- ✅ Resolved **5 help desk tickets** end to end, including identity verification, investigation and documentation
- ✅ Troubleshot **7 real problems** that came up during the build, from a BIOS setting to a multi-homed DNS issue and a host memory crash
- ✅ Wrote a PowerShell script that bulk-creates users from a CSV file, with a `-WhatIf` dry run, duplicate checks and error handling

---

## 🖥️ Lab Environment

### Network diagram

```mermaid
flowchart TB
    subgraph HOST["Host PC: Windows 11 + VirtualBox 7.2"]
        subgraph LAN["corp-lan: Internal Network, 192.168.10.0/24"]
            DC01["DC01<br/>Windows Server 2025<br/>AD DS, DNS, DHCP<br/>192.168.10.10 (static)"]
            CLIENT01["CLIENT01<br/>Windows 11 Enterprise<br/>192.168.10.100 (DHCP)"]
        end
    end
    CLIENT01 <-->|"Logons, DNS, DHCP, Group Policy"| DC01
    DC01 -->|"NAT adapter: activation and updates only"| NET((Internet))
```

The lab network (`corp-lan`) is a VirtualBox **Internal Network**, so it's completely isolated from my home network. I deliberately avoided a Bridged adapter, because a DHCP server on my home network could hand out addresses to other people's devices.

### Virtual machines

|                | DC01 (Domain Controller)                                     | CLIENT01 (Employee Laptop)                      |
| -------------- | ------------------------------------------------------------ | ----------------------------------------------- |
| **OS**         | Windows Server 2025 Standard Evaluation (Desktop Experience) | Windows 11 Enterprise Evaluation                |
| **RAM / CPU**  | 4 GB / 2 vCPU                                                | 4 GB / 2 vCPU                                   |
| **Disk**       | 50 GB (dynamically allocated)                                | 64 GB (dynamically allocated)                   |
| **Firmware**   | BIOS                                                         | UEFI + Secure Boot + TPM 2.0                    |
| **Network**    | NAT (internet) + Internal Network `corp-lan`                 | Internal Network `corp-lan` only                |
| **IP address** | 192.168.10.10 (static), DNS → 127.0.0.1                      | 192.168.10.100 (from DHCP), DNS → 192.168.10.10 |

**Host:** Windows 11, AMD Ryzen 5 3600 (6 cores / 12 threads), 16 GB RAM, VirtualBox 7.2.22

### Domain design

| Component                  | Configuration                                                                                                             |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| **Domain**                 | `deeyalabs.internal` (NetBIOS: `DEEYALABS`). I used the `.internal` suffix, which is reserved for private networks.       |
| **DHCP scope**             | 192.168.10.100–200, DNS option 192.168.10.10 only, 8-day lease                                                            |
| **Organizational Units**   | `DeeyaLabs` → `Employees` (Finance, HR, IT), `Workstations`, `Security Groups`, `Disabled Users`                          |
| **Security groups**        | `SG-Finance`, `SG-HR`, `SG-IT` (Global, Security)                                                                         |
| **Shared folder**          | `\\DC01\Finance`. Share permission: Authenticated Users (Change). NTFS: `SG-Finance` (Modify), with inheritance disabled. |
| **Account lockout policy** | 5 invalid attempts, 10-minute lockout duration, 10-minute counter reset                                                   |
| **Naming convention**      | First initial + last name (for example, `jsmith`)                                                                         |

![Virtualization before and after](screenshots/01-setup-virtualization-before-after.png)

---

## 🏗️ Build Highlights

1. **Prepared the host:** confirmed hardware resources and enabled AMD-V (SVM Mode) in the BIOS (see Troubleshooting #001).
2. **Created both VMs** in VirtualBox with unattended installation turned off, so I could make each install choice myself.
3. **Prepared DC01:** set the time zone, renamed it to `DC01`, renamed its network adapters (`corp-lan`, `NAT-Internet`) and gave `corp-lan` a static IP.
4. **Installed AD DS and promoted DC01** to the first domain controller in a new forest, `deeyalabs.internal`, with integrated DNS.
5. **Built the OU structure**, created users following the naming convention and created department security groups.
6. **Created the Finance shared folder** using the "share wide, NTFS narrow" model, following least privilege.
7. **Installed and authorized DHCP**, then created a scope that hands out only DC01 as the DNS server.
8. **Joined CLIENT01 to the domain**, moved it to the `Workstations` OU, and confirmed a domain user could sign in.

![Domain login](screenshots/08-setup-domain-login.png)
![OU structure](screenshots/09-setup-ou-structure.png)
![CLIENT01 domain join](screenshots/11-setup-client01-domain-join.png)
![First domain user login](screenshots/12-setup-jsmith-first-domain-login.png)

<details>
<summary>📸 More setup screenshots</summary>

![BIOS SVM enabled](screenshots/02-setup-bios-svm-enabled.png)
![DC01 VM settings](screenshots/03-setup-dc01-vm-settings.png)
![DC01 corp-lan adapter](screenshots/04-setup-dc01-adapter2-corp-lan.png)
![CLIENT01 TPM and Secure Boot](screenshots/05-setup-client01-tpm-secureboot.png)
![DC01 static IP before and after](screenshots/06-setup-dc01-static-ip-before-after.png)
![New forest](screenshots/07-setup-new-forest-deeyalabs.png)
![DHCP DNS option](screenshots/10-setup-dhcp-dns-option.png)

</details>

---

## 🎫 Help Desk Tickets

Each ticket follows the same workflow I used in ServiceNow: **verify → investigate → fix → test → document.**

### INC0010001: Password reset

> _"I came back from vacation and can't remember my password."_ (Priya Patel, HR)

- **Verified the caller's identity** before making any change, to guard against social engineering.
- Reset the password in ADUC with **"User must change password at next logon"** enabled, so only the user knows the final password.
- **Tested** by signing in as the user on CLIENT01, where the forced password change appeared as expected.

![Password reset](screenshots/13-ticket1-password-reset.png)

### INC0010002: Account lockout

> _"It says my account is locked."_ (Marcus Lee, Finance)

- Configured an **account lockout policy** in the Default Domain Policy (5 attempts, 10 minutes) to protect against brute-force attacks.
- Reproduced the lockout, then **investigated with Event ID 4740** on DC01, which identified **CLIENT01** as the source of the failed attempts.
- Unlocked the account in ADUC and confirmed a successful sign-in.
- **Tip for repeat lockouts:** check for devices or apps still using an old password.

![Event 4740](screenshots/16-ticket2-event-4740.png)

<details>
<summary>📸 More screenshots</summary>

![Lockout policy](screenshots/14-ticket2-lockout-policy.png)
![Account locked out](screenshots/15-ticket2-account-locked-out.png)
![Unlock account](screenshots/17-ticket2-unlock-account.png)

</details>

### INC0010003: Shared folder access denied

> _"I can't open the Finance folder, but Jane can."_ (Marcus Lee, Finance)

- Reproduced the **"access denied"** error on `\\DC01\Finance`.
- **Compared a working user with a broken one:** Jane was in `SG-Finance` and Marcus wasn't. Confirmed it with the **Effective Access** tool.
- After manager approval, added Marcus to `SG-Finance`.
- **Two Kerberos lessons:**
  - The user had to **sign out and back in**, because group membership is stored in the Kerberos ticket issued at logon.
  - The Effective Access tool _still_ showed no access because DC01 had cached an old ticket. I eliminated the other causes one at a time (folder permissions ✅, group membership ✅), then cleared the cache with `klist -li 0x3e7 purge`.
- Verified by having Marcus create a test file on the share.

![Effective access before and after](screenshots/19-ticket3-effective-access-before-after.png)

<details>
<summary>📸 More screenshots</summary>

![Access denied](screenshots/18-ticket3-access-denied.png)
![Access granted](screenshots/20-ticket3-access-granted.png)

</details>

### RITM0010004: Block Control Panel for regular users

> _"Please block Control Panel and Settings for Finance and HR. IT still needs access."_ (Security team)

- Created the GPO **`USR - Block Control Panel`** and enabled _Prohibit access to Control Panel and PC settings_ under **User Configuration**.
- Linked it to the **Finance and HR OUs only**, so the IT OU isn't affected.
- Tested with `gpupdate /force` and confirmed which policy applied with **`gpresult /r`**.

![Control Panel blocked](screenshots/22-ticket4-control-panel-blocked.png)
![gpresult](screenshots/23-ticket4-gpresult.png)

<details>
<summary>📸 More screenshots</summary>

![GPO setting](screenshots/21-ticket4-gpo-block-control-panel.png)

</details>

### RITM0010005: Offboard a departing employee

> _"Tom Baker's last day was today. Please remove his access."_ (HR)

- Verified that the request came from HR, then **recorded his group memberships** for audit purposes.
- **Disabled the account** instead of deleting it, which keeps the account's identity for file ownership and audit logs.
- Removed his group memberships, reset the password to a random value, added a description referencing the request, and moved the account to the `Disabled Users` OU.
- Confirmed that sign-in was blocked on CLIENT01.

![Tom Baker disabled](screenshots/25-ticket5-tbaker-disabled.png)

<details>
<summary>📸 More screenshots</summary>

![Groups before offboarding](screenshots/24-ticket5-tbaker-groups-before.png)
![Login blocked](screenshots/26-ticket5-login-blocked.png)

</details>

---

## 🕵️ Troubleshooting

Real problems that came up while building the lab, documented as **symptom → root cause → fix.**

| #       | Symptom                                                                      | Root cause                                                                                             | Fix                                                                                                                                                                                                                                                                                         |
| ------- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **001** | Task Manager showed "Virtualization: Disabled"                               | AMD SVM Mode was off in the BIOS                                                                       | Identified the motherboard with `msinfo32`, enabled SVM Mode (MSI: OC → Advanced CPU Configuration), and verified in Task Manager                                                                                                                                                           |
| **002** | VirtualBox offered only NAT and Bridged adapters                             | VirtualBox was in Basic Mode, which hides Internal Network                                             | Switched to Expert Mode. Avoided Bridged to keep the lab isolated.                                                                                                                                                                                                                          |
| **003** | NTFS permissions were being applied to the wrong folder                      | I was editing the parent `Shares` folder instead of `Finance`                                          | Caught it from the window title before saving, undid the changes to `Shares`, and re-applied them on `Finance`. This prevented a permission leak into future subfolders.                                                                                                                    |
| **004** | CLIENT01 showed "Windows License is expired"                                 | The Windows 11 evaluation needs internet to activate, and CLIENT01 was on the isolated network         | Temporarily switched its adapter to NAT, activated with `slmgr /ato`, restored `corp-lan`, then `ipconfig /release` and `/renew`                                                                                                                                                            |
| **005** | `nslookup deeyalabs.internal` returned 3 addresses, including DC01's NAT IPs | A **multi-homed** DC was registering its unreachable NAT IPv4 and IPv6 addresses in DNS                | Disabled DNS registration and IPv6 on the NAT adapter, limited the DNS server to listen on 192.168.10.10, ran `ipconfig /registerdns` and restarted Netlogon. Verified from CLIENT01.                                                                                                       |
| **006** | CLIENT01's clock was 3 hours behind                                          | The time zone was Pacific. The underlying clock was correct and synced to DC01, and Kerberos uses UTC. | Set the time zone with `tzutil`. Confirmed with `w32tm /query /source` that time comes from DC01.                                                                                                                                                                                           |
| **007** | DC01 froze and shut down unexpectedly                                        | **Host RAM exhaustion** (94%) from background apps plus two VMs                                        | Closed and disabled background apps (exiting Steam's parent process stopped its helpers from respawning). The graceful ACPI shutdown failed, so I powered off, documented the reason in the Shutdown Event Tracker, and verified that the AD, DNS, DHCP and Netlogon services were running. |

**What #007 taught me about impact:** my script's `-WhatIf` dry run later revealed that the **most recent AD change before the crash (a newly created user) had been lost**. I checked how far the damage went by listing all users and group memberships, confirmed that older changes were intact, and then took VM snapshots as save points. Lesson: verify after an unclean shutdown, and keep backups or snapshots before risky changes.

![DNS before and after](screenshots/30-trouble5-dns-before-after.png)
![Host memory before and after](screenshots/32-trouble7-host-memory-before-after.png)

<details>
<summary>📸 More troubleshooting screenshots</summary>

![Wrong folder caught](screenshots/27-trouble3-wrong-folder-caught.png)
![License before and after](screenshots/28-trouble4-license-before-after.png)
![slmgr activated](screenshots/29-trouble4-slmgr-activated.png)
![Time zone fixed](screenshots/31-trouble6-timezone-fixed.png)
![Shutdown Event Tracker](screenshots/33-trouble7-shutdown-tracker.png)
![Services healthy](screenshots/34-trouble7-services-healthy.png)

</details>

---

## ⚡ PowerShell Automation: Bulk User Onboarding

[`scripts/New-BulkUsers.ps1`](scripts/New-BulkUsers.ps1) reads new hires from a CSV file ([`scripts/new-hires.csv`](scripts/new-hires.csv)) and onboards each one automatically.

**What it does**

- Builds each username from the naming convention (first initial + last name, lowercase)
- Creates the user in their department OU and adds them to the matching `SG-<Department>` group
- Sets the Department attribute and requires a password change at first logon

**Safety and quality features**

- 🔐 **No secrets in the file:** the temporary password is entered at runtime with `Read-Host -AsSecureString`
- 🧪 **`-WhatIf` dry run** using `SupportsShouldProcess`, to preview changes before making them
- 🟡 **Idempotent:** skips users who already exist, so it's safe to re-run
- 🔴 **Error handling:** `try`/`catch` with `-ErrorAction Stop` reports failures and keeps going
- 🩵 **Summary report** of created, skipped and failed accounts
- 📘 Comment-based help: `Get-Help .\New-BulkUsers.ps1`

**Usage** (on the domain controller, with the ActiveDirectory module)

```powershell
.\New-BulkUsers.ps1 -WhatIf                         # preview only
.\New-BulkUsers.ps1                                 # create the users
.\New-BulkUsers.ps1 -CsvPath .\january-hires.csv    # use a different file
```

**CSV format**

```csv
FirstName,LastName,Department
Sofia,Garcia,Finance
```

![Real run](screenshots/36-script-real-run.png)
![Error handling](screenshots/38-script-error-handling.png)

<details>
<summary>📸 More script screenshots</summary>

![WhatIf dry run](screenshots/35-script-whatif-dry-run.png)
![Safe re-run](screenshots/37-script-safe-rerun.png)
![Departments complete](screenshots/39-script-departments-complete.png)

</details>

I also used the pipeline to fill in the Department attribute for users I had created manually in ADUC. Each change was scoped to one OU and previewed with `-WhatIf` first:

```powershell
Get-ADUser -Filter * -SearchBase "OU=Finance,OU=Employees,OU=DeeyaLabs,DC=deeyalabs,DC=internal" |
    Set-ADUser -Department Finance -WhatIf
```

---

## 🧠 Skills Demonstrated

- **Active Directory:** users, groups, OUs, password resets, account unlocks, disabling accounts, domain join
- **Group Policy:** GPO creation and linking, User vs. Computer Configuration, `gpupdate`, `gpresult`
- **Networking:** static IP vs. DHCP, DNS resolution, APIPA, multi-homed hosts, NAT vs. Internal vs. Bridged networking
- **Security:** least privilege, share vs. NTFS permissions, account lockout policy, identity verification, secure offboarding, Event ID 4740
- **Troubleshooting:** root-cause analysis, comparing working and broken cases, Event Viewer, `nslookup`, `ipconfig`, `klist`, `w32tm`, `slmgr`
- **PowerShell:** AD module, pipeline, splatting, `try`/`catch`, `SupportsShouldProcess` / `-WhatIf`, CSV input
- **Virtualization:** VirtualBox, BIOS virtualization settings, Guest Additions, snapshots, host resource planning
- **Documentation:** ITIL-style tickets (INC/RITM), resolution notes, evidence screenshots

---

## 📚 What I Learned

- **Investigate before changing anything.** Testing DNS _before_ the domain join uncovered a problem that would have caused random, hard-to-trace failures later.
- **Kerberos explains a lot of "my fix didn't work" moments.** Group changes need a fresh ticket, and accurate time matters.
- **Always undo temporary workarounds.** I switched CLIENT01 to NAT only long enough to activate it, then restored the isolated network.
- **Dry runs and verification catch surprises.** The `-WhatIf` preview revealed data lost in a crash before I made any real changes.
- **Scripts are more consistent than people.** Users created by the script had their Department filled in; users created by hand didn't.

## 🔭 Next Steps

- Add a second domain controller and learn how AD replication works
- Enable the AD Recycle Bin and practice restoring a deleted user
- Deploy Windows LAPS to manage local administrator passwords
- Forward Windows Security logs to a SIEM and build alerts for lockouts (Event ID 4740)

---

## 📁 Repository Structure

```
windows-ad-homelab/
├── README.md
├── scripts/
│   ├── New-BulkUsers.ps1
│   └── new-hires.csv
└── screenshots/
```

---

**Author:** Dheya · [LinkedIn](https://www.linkedin.com/in/dabyan) · Fordham University, B.S. Computer Science
