# Shellfish

[![Build](https://github.com/NoobforAl/shellfish/actions/workflows/build.yml/badge.svg)](https://github.com/NoobforAl/shellfish/actions/workflows/build.yml)

A command-line OpenBSD distribution: stock OpenBSD plus secure default
settings, useful terminal tools and a hardware check. There is no GUI.
It comes in two editions:

| Edition | File | What it is |
|---|---|---|
| **Installer ISO** | `out/shellfish-1.0-install-amd64.iso` | One ISO file: boots into the easy installer (VirtualBox, DVD, or USB via Rufus) |
| **Installer USB** | `out/shellfish-1.0-install-amd64.img` | The same installer as a raw USB-stick image |
| **Live USB** | `out/shellfish-1.0-live-amd64.img` | A complete system on the USB stick: boots on any PC and keeps your changes |

Based on **OpenBSD 8.0**. OpenBSD has no long-term-support releases:
each release gets security fixes for about a year (until two newer
releases exist). To move to the next release, change `OBSD_VERSION` in
`config.sh` and rebuild. Installed machines upgrade with `doas sysupgrade`.

> "Shellfish" is a placeholder name. Change it in `config.sh`.
> Say "based on OpenBSD", but don't call the distro "OpenBSD" or use the Puffy logo.

## What you get

**Security defaults (both editions)**
- Firewall (`pf`) blocks all incoming traffic except SSH. SSH has
  brute-force protection that bans hosts connecting too fast.
- SSH does not allow root login and gives up after 3 tries. If you
  give an SSH key during install, password login is turned off.
- Root has no usable password. You run admin commands with `doas` (wheel group).
- Security patches (`syspatch`) are installed on the first boot, then
  checked after every boot and every night. A note at login says when a
  restart is needed. Packages are updated weekly.
- Home directories are private (`700`). Sound is off. The kernel
  reboots on a panic instead of opening its debugger.
- Optional full-disk encryption (installer menu, option 2).
- OpenBSD's own protections stay in place: W^X, ASLR, pledge/unveil,
  kernel relinking at every boot, and more.

**Tools** (`packages.txt`, edit freely):
- Editors and shells: vim, neovim, nano, bash (with completion), zsh.
- System and hardware: htop, btop, ncdu, smartmontools, dmidecode, pv,
  usbutils, pciutils, memtester.
- Files: tree, ripgrep, fd, fzf, bat, mc, nnn, rsync, zip/unzip/7z.
- Rescue: testdisk, ddrescue, ntfs_3g, exfat-fuse, e2fsprogs.
- Backup and audit: restic, lynis.
- Network: curl, wget, mosh, mtr, nmap, lynx, iftop, iperf3, fping, socat.
- Development: git, tig, delta, shellcheck, jq, python3.

OpenBSD already includes tmux, ksh, vi, mg, ssh, pf and top.

**Helpers**
- `hwcheck`: checks CPU architecture, RAM, disks, free space and network.
- `distro-update`: installs every available update (syspatch, packages, firmware).
- Preconfigured `.kshrc` (prompt, history, aliases), `.tmux.conf` and `.vimrc`.

## Hardware check

| | Minimum (refuses below) | Recommended (warns below) |
|---|---|---|
| Installer RAM | 128 MB | 512 MB |
| Installer disk | 4 GB | 16 GB |
| Live USB RAM | 256 MB | 1 GB |
| CPU | amd64 (64-bit x86) | |

- The installer runs the check before showing its menu. If the machine
  fails, the easy install is disabled. "Advanced" still lets experts try.
- The live USB runs it on every boot and shows any warnings at login.
- The installed system runs it on first boot. Type `hwcheck` any time to run it again.

**About the "10 MB RAM" case:** the check can only run after the OpenBSD
kernel has started. On a machine with far too little RAM, the kernel
itself stops first. No software can show a nice message before that.

## Building

### On GitHub (no OpenBSD machine needed)

GitHub Actions builds all three images in OpenBSD VMs on every push to
`main` (`.github/workflows/build.yml`). Open the run under **Actions** and
download the images from **Artifacts** (kept for 14 days; needs a GitHub
login). Pushing a tag such as `v1.0` also publishes them as a release.

> **The live image built by GitHub has a public password:** user `live`,
> password `shellfish`. Change it right after the first boot with `passwd`.
> SSH is off on the live image; if you turn it on, it accepts SSH keys only.

The live image is compressed (`.img.gz`). Rufus and balenaEtcher can write
it as it is; for `dd`, unpack it first with `gunzip`.

### On your own OpenBSD VM

The images can only be built **on OpenBSD**. An OpenBSD VM is fine
(VirtualBox, QEMU, Hyper-V or VMware). Windows can't do it, because the
build needs OpenBSD's `vnconfig`, `rdsetroot`, `disklabel` and `installboot`.

1. Install OpenBSD in a VM. For the live USB, use **the same release as
   `OBSD_VERSION`** in `config.sh`. Give the VM about 10 GB of disk and internet access.
2. Copy this folder into the VM, for example with `scp -r` or `git clone`.
3. Build:
   ```sh
   doas ksh installer/build-iso.sh         # -> out/*-install-amd64.iso  (single ISO)
   doas ksh installer/build-installer.sh   # -> out/*-install-amd64.img  (USB image)
   doas ksh live/build-live.sh             # -> out/*-live-amd64.img     (asks for the live user's password)
   ```
4. Write an image to a USB stick:
   - From OpenBSD: `dd if=out/<file>.img of=/dev/rsd1c bs=1m` (check the device first!)
   - From Windows: use **Rufus** in "DD image" mode, or balenaEtcher.

If you edit files on Windows, keep Unix line endings (`.gitattributes`
handles this for git). The build stops if it finds CRLF line endings.

## Testing in VirtualBox (do this before using real hardware)

**Installer ISO:** create a VM (type *OpenBSD (64-bit)*, 1 GB RAM, 20 GB
disk, network *NAT* with adapter *Intel PRO/1000 MT Desktop*) and attach
the `.iso` as its optical drive. Pick **1) Easy install**, enter a user
and password, check the review screen, press `I`, then type `YES`.
After the reboot, eject the ISO (or put *Hard Disk* first in the boot
order). The first boot downloads the tools.

**Live USB image** in VirtualBox: convert it to a virtual disk first:

```
VBoxManage convertfromraw shellfish-1.0-live-amd64.img shellfish-live.vdi --format VDI
```

Then attach `shellfish-live.vdi` as the VM's hard disk and boot.

Set the VM's RAM to 100 MB to see the hardware check refuse a machine
that is too small.

## How it works

```
config.sh                     name, OpenBSD version, sizes
packages.txt                  tools to install
common/
  lib.sh                      build helpers (download + signify check, overlay)
  rootfs/                     files laid over the system (/etc, dotfiles, tools)
  scripts/harden.sh           security defaults, run inside the target system
  scripts/install-packages.sh installs packages.txt, skips any that fail
  scripts/firstboot.sh        first boot of an installed system
  scripts/apply-patches.sh    installs all missing security patches
installer/
  build-iso.sh                official installXX.iso + siteXX.tgz + patched ramdisk -> one ISO
  build-installer.sh          the same for the USB image (installXX.img)
  install.site                runs at the end of the install (OpenBSD siteXX feature)
  ramdisk/easy-install        the installer menu (runs in bsd.rd)
live/
  build-live.sh               installs OpenBSD + overlay + packages into a USB image
  rootfs/etc/rc.local         live: auto network on any machine, hardware check
```

**Installer:**
1. The official, signature-checked `installXX.iso`/`.img` boots its ramdisk.
2. The ramdisk's `.profile` starts `easy-install`. It runs the hardware
   check and finds the install media (CD or USB stick), which it hides from the disk list. It
   asks only for a **user name and password**. Everything else has a
   default. Then it shows a **review screen** where you can change any
   setting by its number:
   ```
    1) Computer name : shellfish
    2) User name     : alex   (becomes admin with 'doas')
    3) Password      : ********
    4) Keyboard      : us
    5) Time zone     : UTC
    6) Install on    : sd0  238 GB  Samsung SSD 860
    7) SSH server    : on   (log in from other computers)
    8) SSH key       : none
    I) Install now          C) Cancel
   ```
   You must type `YES` before anything is erased.
3. It writes `/auto_install.conf` and exits. The ramdisk's own
   `.profile` sees that file and starts OpenBSD's standard non-interactive
   install, which does the actual work.
4. The `siteXX.tgz` set carries the configs. `install.site` runs
   `harden.sh`. Security patches and packages are installed on first boot
   because that needs internet.

**Live:** a normal OpenBSD install made straight into a disk image. It
mounts with `noatime` and keeps `/tmp` in RAM to reduce USB wear. Wired
network cards are configured automatically at boot, and sshd is off.

## Test status and known limits

**Tested in VirtualBox 7.2 with OpenBSD 8.0 (BIOS boot):**
- Installer ISO: menu, hardware check, review screen editing, automatic
  install, `site80.tgz` settings, first-boot package install (all
  packages), login, `doas`, firewall, SSH hardening.
- Live image: boots, network comes up by itself, internet works, tools,
  `noatime` root, `/tmp` in RAM, `doas`, SSH off.

**Not tested yet:**
- **Changes made after the images of 2026-11-15:** patching at boot
  (`apply-patches.sh`), kernel relinking on the live USB, the ISO text of
  the encrypted install guide, and the newly added packages. The images in
  `out/` do not contain these changes until they are rebuilt.
- **UEFI boot** (VirtualBox: *Settings > System > Enable EFI*), and real
  hardware.
- **The USB installer image (`.img`) on a real stick.** It is the same
  installer as the ISO, but it finds its sets on a disk, not a CD.
- **Encrypted install** (menu option 2): this is the standard OpenBSD
  installer with a cheat sheet.

**Limits:**
- **Autoinstall answer keys** in `easy-install` are matched against the
  installer's question text. A future OpenBSD release can reword a
  question. If the install stops at one, add that question as a key.
  Menu option 5 always gives the standard installer.
- **Package names change between releases** (in 8.0, `vim--no_x11`
  became plain `vim--`). A package that can't be found is reported as
  FAIL and skipped. Look up the new name with `pkg_info -Q name`.
- **Wi-Fi** needs manual setup (`man hostname.if`). Firmware is fetched
  with `fw_update`.
- **The live image is 3.7 GB.** On a bigger stick the extra space is left
  unused. Raise `LIVE_IMG_MB` to use more.
- **amd64 only.**

## License

The scripts and configuration in this repository are under the [MIT license](LICENSE).
The built images also contain OpenBSD and third-party packages, which keep
their own licenses.
