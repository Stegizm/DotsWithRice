<div align="center">

# DWR Launcher

**DotsWithRice** — terminal tabanlı Hyprland dots kurucusu ve hibrit GPU yardımcısı.

Masaüstü ortamı olmayan **Arch / Arch tabanlı** sistemlerde çalışır.

![durum](https://img.shields.io/badge/durum-alpha-orange)
![platform](https://img.shields.io/badge/platform-Arch%20%7C%20CachyOS%20%7C%20EndeavourOS-blue)
![dil](https://img.shields.io/badge/bash-5.x-4EAA25)
![lisans](https://img.shields.io/badge/lisans-GPLv3-blue)

</div>

---

## İçindekiler

- [Özellikler](#özellikler)
- [Gereksinimler](#gereksinimler)
- [Kurulum](#kurulum)
- [Kullanım](#kullanım)
- [Nasıl çalışır?](#nasıl-çalışır)
- [Dots değiştirme ve sahiplik](#dots-değiştirme-ve-sahiplik)
- [Manifest biçimi](#manifest-biçimi)
- [Hibrit GPU](#hibrit-gpu)
- [Oyun](#oyun)
- [Yedek ve geri alma](#yedek-ve-geri-alma)
- [Dizin yapısı](#dizin-yapısı)
- [Sorun giderme](#sorun-giderme)
- [Katkı](#katkı)
- [Lisans](#lisans)

---

## Özellikler

- **Saf bash + ANSI arayüz** — `gum`, `whiptail`, `fzf` gibi ek bağımlılık yok.
- **Dots kur / değiştir / kaldır** — tek menüden tam yaşam döngüsü.
- **Sahiplik (ownership) takibi** — yalnızca launcher'ın yerleştirdiği dosyalar kaldırılır; kullanıcı dosyaları korunur.
- **Hibrit GPU desteği** — masaüstü iGPU'da, oyunlar NVIDIA dGPU'da (PRIME render offload) veya tam GPU modu (envycontrol).
- **NVIDIA RTD3 güç yönetimi** — `nvidia-powerd`, suspend servisleri, güvenli varsayılanlar.
- **Güç profili** — `power-profiles-daemon` (TLP/auto-cpufreq çakışma tespiti).
- **Yedek + rollback** — her kurulum/kaldırma öncesi otomatik yedek.
- **Idempotent** — tekrar çalıştırılabilir; `--dry-run` ile önizleme.

> Proje erken aşamada (alpha). Curated dots'lar kendi installer'larıyla çalışır; manifest tabanlı kurulum genişletilebilir.

---

## Gereksinimler

| Gereksinim | Not |
|------------|-----|
| Arch veya `ID_LIKE=arch` | CachyOS, EndeavourOS, Arco vb. |
| `x86_64` | 32-bit test edilmedi |
| `sudo`, `git`, `curl` | Kurulum sırasında kullanılır |
| AUR helper | `paru`/`yay` yoksa `paru-bin` otomatik derlenir (onay istenir) |

`Manjaro` kapsam dışıdır (farklı repo/AUR davranışı).

---

## Kurulum

```bash
git clone https://github.com/Stegizm/DotsWithRice.git dots-launcher
cd dots-launcher
chmod +x launcher.sh
./launcher.sh
```

İlk açılışta ön kontrol yapılır, ardından dots seçimi ve manifest önizlemesi gelir.

CLI araçlarını sisteme kurmak (önerilir):

```bash
./launcher.sh --install-tools
```

Bu komut `/usr/local/bin` altına `dwr`, `game-run`, `gpu-doctor` ve `gpu-mode` bırakır.

---

## Kullanım

### Etkileşimli

```bash
./launcher.sh
```

Ana menü:

```
Dots kur
Dots değiştir (yeni dots'a geç)
Dots kaldır
GPU / güç ayarları
Durum ve tanılama
Ayarlar
```

### Komut satırı

| Komut | Açıklama |
|-------|----------|
| `./launcher.sh --list` | Kayıtlı dots'ları listeler |
| `./launcher.sh --install <id\|ref>` | Dots kur (id, manifest yolu veya URL) |
| `./launcher.sh --switch` | Eski dots'u kaldırıp yenisini kur |
| `./launcher.sh --uninstall` | Kurulu dots'u kaldır |
| `./launcher.sh --gpu offload` | Masaüstü iGPU + oyun offload (önerilen) |
| `./launcher.sh --gpu nvidia` | Tam NVIDIA modu (envycontrol, reboot) |
| `./launcher.sh --gpu integrated` | Yalnızca iGPU |
| `./launcher.sh --gpu-doctor` | GPU tanılama |
| `./launcher.sh --settings` | Ayarlar menüsü |
| `./launcher.sh --install-tools` | CLI araçlarını kur |
| `./launcher.sh --rollback[=DIR]` | Yedeği geri yükle |
| `./launcher.sh --self-test` | Manifest/lib sağlık kontrolü |

Genel bayraklar: `--dry-run`, `-y/--yes`, `-h/--help`, `-V/--version`.

```bash
# Örnek
./launcher.sh --install end4 --dry-run
./launcher.sh --switch
./launcher.sh --gpu offload
```

---

## Nasıl çalışır?

```text
launcher.sh
│
├─ lib/detect.sh   → dağıtım, çekirdek, GPU, AUR, bootloader, DM tespiti
├─ lib/dots.sh     → registry, manifest, kur/değiştir/kaldır
├─ lib/gpu.sh      → NVIDIA sürücü, RTD3, env katmanı, envycontrol
├─ lib/power.sh    → power-profiles-daemon
├─ lib/state.sh    → sahiplik ve durum
├─ lib/backup.sh   → yedek / rollback
└─ lib/pkg.sh      → pacman / AUR
```

Kurulum akışı:

1. Ön kontrol (root değil, Arch türevi, internet, disk).
2. Dots seçimi ve manifest önizlemesi.
3. Opsiyonel temel masaüstü yığını / oyun paketleri / SDDM.
4. Paket kurulumu (`pacman` + gerekirse AUR).
5. Dots dosyalarının sahiplik takipli kopyalanması.
6. GPU/güç katmanının uygulanması.
7. Özet ve `gpu-doctor` önerisi.

---

## Dots değiştirme ve sahiplik

Kullanıcı mevcut dots'u beğenmediğinde `Dots değiştir` seçilir:

1. Eski dots'un paketleri için **sakla / kaldır** sorulur (varsayılan: sakla).
2. Yalnızca `owned.paths` içindeki dosyalar yedeklenip silinir.
3. `owned.paths` dışındaki hiçbir dosyaya dokunulmaz → **kullanıcı dosyaları korunur**.
4. GPU/güç katmanı yeniden uygulanır (dots değişse de korunur).
5. Yeni dots seçilip kurulur.

Sahiplik her kopyalanan dosya için tek tek tutulur. Bu sayede `~/.config/hypr` içine kullanıcının sonradan eklediği dosyalar silinmez.

> `install_mode=installer` kullanan dots'lar kendi script'lerini çalıştırdığı için sahiplik **best-effort**'tur: kurulum öncesi/sonrası `~/.config`, `~/.local/share` ve `~/.local/bin` farkı alınır. Yine de `--rollback` ile geri dönülebilir.

---

## Manifest biçimi

Manifest dosyaları `source` edilmez; satır satır `key=value` olarak güvenli biçimde okunur.

```ini
id=example
name=Örnek dots
description=Kısa açıklama
repo=https://github.com/user/dots
branch=main
install_mode=manifest          # manifest | installer
packages=hyprland waybar kitty
aur=some-aur-package
multilib=yes
copy=.config/hypr:hypr .config/waybar:waybar
post=scripts/post.sh
gpu_mode=offload                # offload | nvidia
```

| Alan | Açıklama |
|------|----------|
| `id` | Benzersiz kimlik |
| `name` | Görünen ad |
| `repo` | Git URL'si veya yerel yol |
| `branch` | Klonlanacak dal (boş = varsayılan) |
| `install_mode` | `manifest` veya `installer` |
| `packages` | Resmî depo paketleri |
| `aur` | AUR paketleri |
| `multilib` | `yes` ise 32-bit paketler için multilib |
| `copy` | `repo_yolu:hedef` çiftleri (boşlukla ayrılır) |
| `post` | Kurulum sonrası script |
| `gpu_mode` | Dots için önerilen GPU modu |

`copy` hedefleri `$HOME`'a göre görecelidir; `/` ile başlarsa mutlak yol kullanılır.

Registry dosyası `dots/index.conf`:

```
id|ad|manifest_yolu_veya_URL
```

Özel bir dots denemek için:

```bash
./launcher.sh --install https://raw.githubusercontent.com/user/repo/main/custom.manifest
# veya repo URL'si (installer modu)
./launcher.sh --install https://github.com/user/custom-dots
```

---

## Hibrit GPU

### Offload modu (varsayılan)

Günlük kullanımda masaüstü **iGPU** üzerinde render edilir; NVIDIA yalnızca gerektiğinde uyanır.

- `AQ_DRM_DEVICES=/dev/dri/<iGPU-card>`
- `LIBVA_DRIVER_NAME=iHD` (Intel) / `radeonsi` (AMD)
- Vulkan/EGL iGPU'ya sabitlenir (dGPU'nun boşuna uyanmasını önler)
- Oyunlar `game-run` ile dGPU'ya offload edilir

Env katmanı `~/.config/environment.d/90-dwr-gpu.conf` içindedir. Dots'ların `~/.config/hypr` dosyalarından bağımsız olduğu için dots değişiminde **ezilmez**.

### RTD3 / güç yönetimi

- `80-nvidia-pm.rules` ile PCI runtime PM
- Ada/Ampere+ için `NVreg_DynamicPowerManagement=0x03`
- `NVreg_PreserveVideoMemoryAllocations=1` + `nvidia-suspend/resume/hibernate`
- `nvidia-persistenced` kapatılır (RTD3'ü engeller)
- `nvidia-powerd` açılır (Dynamic Boost)
- `power-profiles-daemon` ile `balanced` varsayılan

### Tam GPU modu

```bash
./launcher.sh --gpu nvidia       # yalnızca NVIDIA
./launcher.sh --gpu integrated   # yalnızca iGPU
./launcher.sh --gpu hybrid       # hibrit
```

`envycontrol` (AUR) kullanılır ve **yeniden başlatma** gerekir. Wayland'da `optimus-manager` önerilmez.

### Doğrulama

```bash
gpu-doctor
cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status   # boşta: suspended
```

> `nvidia-smi` GPU'yu uyandırır; boşta güç ölçümünde kullanılmamalıdır.

---

## Oyun

```bash
game-run %command%          # Steam → oyun özellikleri → başlatma seçenekleri
game-run wine game.exe
```

`game-run`:

- `__NV_PRIME_RENDER_OFFLOAD=1`, `__GLX_VENDOR_LIBRARY_NAME=nvidia`, `__VK_LAYER_NV_optimus=NVIDIA_only`
- Oyun süresince PPD profilini `performance` yapar, çıkışta eski profile döner

İsteğe bağlı (kurulumda sorulur): `gamemode`, `mangohud`, `gamescope` ve 32-bit sürümleri.

---

## Yedek ve geri alma

Yedekler:

```
~/.local/state/dwr/backups/<zaman>-<etiket>/
├── home/...
└── root/...
```

```bash
./launcher.sh --rollback              # en son yedek
./launcher.sh --rollback=/path/yedek  # belirli yedek
```

---

## Dizin yapısı

| Yol | İçerik |
|-----|--------|
| `~/.config/dwr/settings.conf` | Ayarlar |
| `~/.local/state/dwr/state.conf` | Aktif dots, GPU modu |
| `~/.local/state/dwr/owned.paths` | Sahipli dosyalar |
| `~/.local/state/dwr/owned.pkgs` | Kurulan paketler |
| `~/.local/state/dwr/created.dirs` | Launcher'ın oluşturduğu dizinler |
| `~/.local/state/dwr/logs/` | Kurulum logları |
| `~/.local/state/dwr/backups/` | Yedekler |
| `~/.local/share/dwr/repos/` | Klonlanan dots repoları |
| `~/.config/environment.d/90-dwr-gpu.conf` | GPU ortam değişkenleri |

Proje ağacı:

```
dots-launcher/
├── launcher.sh
├── lib/{common,ui,detect,pkg,backup,dots,state,gpu,power}.sh
├── dots/{index.conf,manifests/*.manifest}
├── bin/{game-run,gpu-mode,gpu-doctor}
├── assets/
└── tests/smoke.sh
```

---

## Sorun giderme

| Belirti | Çözüm |
|--------|-------|
| `dwr: command not found` | `./launcher.sh --install-tools` |
| GPU boşta uyumuyor | `gpu-doctor`; `lsof +c0 /dev/nvidia*`; `nvidia-persistenced` kapalı mı? |
| Oyun iGPU'da açılıyor | Steam başlatma seçeneği: `game-run %command%` |
| Hyprland siyah ekran | `AQ_DRM_DEVICES` doğru mu? `--gpu integrated` deneyin |
| AUR hatası | `paru -Syu` / anahtar halkası: `sudo pacman -Sy archlinux-keyring` |
| Paket çakışması | `./launcher.sh --rollback`; log: `~/.local/state/dwr/logs/` |

Tanılama:

```bash
./launcher.sh --self-test
./launcher.sh --gpu-doctor
./launcher.sh --dry-run --install example
```

---

## Katkı

- Yeni dots manifest'leri `dots/manifests/` altına eklenebilir.
- Registry'ye `id|ad|manifest` satırı ekleyin.
- Değişiklikten önce `./tests/smoke.sh` çalıştırın.
- `install_mode=installer` yerine mümkünse doğrulanmış manifest tercih edilir.

---

## Lisans

Bu proje **GNU General Public License v3.0** (GPL-3.0-or-later) altında lisanslanmıştır.

Copyright (C) 2026 Stegizm

Tam lisans metni için: [LICENSE](LICENSE)