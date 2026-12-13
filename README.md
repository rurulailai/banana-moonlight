# BananaOS 上的 Moonlight 移植骨架

目标设备：Anbernic RG DS / RG DS Plus（RK3568，4×Cortex-A55，Mali-G52，Mesa panfrost）
目标系统：BananaOS（BananaLinux，Buildroot 2026 外部树，squashfs+LZ4 只读根，BusyBox init，无 X11/Wayland）

上游：[moonlight-qt v6.2.0](https://github.com/moonlight-stream/moonlight-qt/releases/tag/v6.2.0)，源码包 `MoonlightSrc-6.2.0.tar.gz`
（sha256 `217afac54e4f8734f3d97b32cb8c8b46b677e87f25b77c945343dd06f359e189`，取自 GitHub Release API 的 digest 字段）

---

## 状态

| 里程碑 | 状态 | 证据 |
|---|---|---|
| **M0 构建通过** | ✅ 2026-12-13 | CI 运行 #13 / #14 全绿；`make moonlight-rgds` 产出 `target/usr/bin/moonlight`，`file` 判定 AArch64 |
| M1 真机能起界面 | ⏳ 待真机 | 步骤见 [docs/DEVICE-TEST.md](docs/DEVICE-TEST.md) |
| M2 软解串流 480p60 | ⏳ 待 M1 | 判定线：`ffmpeg -f null -` 的 speed ≥ 1.6× |
| M3 体验收尾 | ⏳ | 手柄映射、休眠唤醒、日志落盘 |

M0 期间踩到的构建坑（`BR2_PACKAGE_QT5` 门控、符号名、无顶层目录的 tarball、`libswscale` 默认关闭）都记在第八节，别再踩第二次。

---

## 一、已核实的事实（不是推测）

从上游 `app/app.pro`、`app/wm.cpp`、`scripts/build-appimage.sh` 与 BananaOS 的 `buildroot/configs/banana_rgds_defconfig` 读出：

| 项目 | 结论 | 影响 |
|---|---|---|
| 界面技术 | `QT += core quick network quickcontrols2 svg`，QML 在 `app/gui` | 必须带 Qt Quick + QuickControls2 + SVG，Qt5 需 `qt5declarative`、`qt5quickcontrols2`、`qt5svg` |
| 窗口/显示 | `app/wm.cpp` 里有 `EMBEDDED_BUILD`、`HAS_DESKTOP_ENVIRONMENT`、`GL_IS_SLOW` 覆盖，以及 `getDrmCardOverride()` | 上游本来就支持“没有桌面环境”的嵌入式跑法，不需要自己发明轮子 |
| 视频渲染 | `ffmpeg-renderers/` 下有 `drm.cpp`（`HAVE_DRM`）、`eglvid.cpp`（`HAVE_EGL`）、`sdlvid.cpp`；6.2.0 重写了 KMSDRM（atomic modesetting、软解、无桌面 Vulkan） | RK3568 上走 `libdrm` + EGL/GLES，正好是 BananaOS 已有的栈 |
| 硬解 | Linux 侧只有 VAAPI / VDPAU / MMAL / CUDA / Vulkan，**没有 V4L2 或 rkmpp** | RK3568 的 rkvdec 用不上，首版只能软解 H.264；硬解要另写 FFmpeg 解码路径（见风险 R2） |
| SDL 版本 | `app/SDL_compat.h` 只是给旧 SDL 补 `SDL_FRect` 和缺失的 hint 宏 | Buildroot 的 SDL2（2.30+）够用，不必上 sdl2-compat / SDL3 |
| 构建入口 | 根 `.pro` 是 SUBDIRS，`qmake` 后 `make release`；AppImage 用 `qmake6` | 交叉编译用 `$(HOST_DIR)/bin/qmake` 即可，Qt5 需要 ≥5.12 |
| 打包校验 | AppImage 是 x86-64 ELF + type 2（需 FUSE），BananaOS 无 FUSE、无 desktop | 你手上那个 AppImage 在 BananaOS 上**没有**任何运行可能，只能重编 |

BananaOS 侧已具备：SDL2（含 KMSDRM、GLES、TTF）、Mesa panfrost、libdrm、glibc（Bootlin 外部工具链）、FFmpeg（RetroArch 依赖带入）。
BananaOS 侧缺少：Qt5 全套、opus、以及 `package/moonlight` 本身。

---

## 二、方案

一句话：**把 moonlight-qt 当成一个 Buildroot 包编译进 BananaOS 的外部树，用 `CONFIG+=embedded CONFIG+=gpuslow` 走“无桌面环境”路径，视频用 DRM/EGL 直出，从 Ports 菜单以独占方式启动，退出后回菜单。**

三层职责：

1. **UI 层**：Qt5 Quick（eglfs 平台插件，`QT_QPA_PLATFORM=eglfs`，`eglfs_kms` 集成），输出到主屏 640×480。
2. **视频层**：SDL2 `kmsdrm` 视频驱动 + FFmpeg 软解 + EGL/GLES 渲染（`config_EGL`），需要时退回 DRM 直出渲染器。
3. **系统层**：BananaOS 的 banana-ui 在启动游戏时本来就会释放 display/input/audio，Moonlight 作为 Ports 条目启动正好复用它；退出后由启动脚本把控制权交回菜单。

不采用的做法：不动根文件系统只读策略（包进镜像）、不做 AppImage/PortMaster 的“下载后运行”（BananaOS 没有 FUSE，且这套依赖体积太大）。

---

## 三、里程碑（每个都有验收标准）

**M0 构建通得过（在 Linux 构建机上，见第四节）**
- `make rgds BR2_EXTERNAL=...` 走完，产出含 `usr/bin/moonlight` 的镜像
- 验收：`readelf -h` 看 `app/moonlight` 是 AArch64；`ldd` 里没有宿主机路径

**M1 能起界面**
- 真机从 Ports 启动，出现 Moonlight 的配对界面（不需要串流）
- 验收：`journalctl`/串口无 Qt 插件报错；画面无撕裂、无黑屏闪烁；`Ctrl+C` 能退出
- 这一层最容易卡在 eglfs 与 SDL 争 DRM master，见 R1

**M2 能串流（软解）**
- 连上 Sunshine，640×480@60 H.264，跑 10 分钟
- 验收：`moonlight --stats`（或界面统计）掉帧 < 2%/分钟；A55 四核总占用 < 70%；音频不炸
- 若 480p60 掉帧明显，退到 480p30 测，再决定是否必须做硬解

**M3 体验收尾**
- 手柄映射（RG DS 的 ADC joypad → SDL_GameControllerDB）、休眠/唤醒、日志落盘到数据分区
- 验收：断电重启后配置仍在（配置写 `/data/moonlight`，不写只读根）

---

## 四、构建（必须在一台 Linux 机器上）

本机是 Windows 且没有 WSL/Docker，**无法在这里编译**：Buildroot 需要 Linux 内核接口、POSIX 工具链，还要约 30 GB 磁盘。可选：

1. 一台 Linux 机器（x86_64，Ubuntu 22.04+，30 GB 空闲磁盘）；
2. 云主机按小时计费；
3. WSL2（你说没有，但这是最省事的一条）；
4. GitHub Actions 只适合**只编 moonlight 包**，整机镜像大概率超出 hosted runner 的 14 GB 磁盘。

步骤：

```sh
git clone https://github.com/Bananalinux/BananaLinux.git
cd BananaLinux
# 1) 放入本目录的 package/moonlight
cp -r /path/to/banana-moonlight/package/moonlight buildroot/package/
# 2) 在 buildroot/Config.in 的 menu "Banana" 里加一行
#    source "$BR2_EXTERNAL_BANANA_PATH/package/moonlight/Config.in"
# 3) 在 defconfig 里追加 defconfig.fragment 的内容（或 make menuconfig 勾选）
make rgds        # 首次 1 小时起，含工具链与 Qt5
```

产物：`output/rgds/images/banana-rgds.img.gz`，用 Raspberry Pi Imager 写卡（BananaOS README 明确说要避开 balenaEtcher）。

> 只能本地验证到“文件正确”这一步：这台机器连 HTTPS 握手都失败（DNS 被污染，`github.com` 解析到 57.155.223.240，所有镜像站同样失败），所以源码包我无法下载、hash 取自 GitHub API。

---

## 五、风险与对策

| 编号 | 风险 | 症状 | 对策 |
|---|---|---|---|
| R1 | **eglfs 与 SDL kmsdrm 争 DRM master** | M1 阶段 `drmSetMaster: Permission denied`，或画面冻结 | 先只起 Qt 界面（不串流）确认；再让 SDL 在串流时接管（上游 `masterhook.c` 专为此存在）。两条候选路径：A) Qt eglfs + SDL kmsdrm，靠 masterhook 切换；B) 全程走 DRM 渲染器，Qt 只负责配对/设置窗口，串流时隐藏 |
| R2 | **软解性能**（无 V4L2/rkmpp 路径） | 480p60 掉帧、音频断续 | 先测 A55 上 `ffmpeg -c:v h264` 的 480p60 单核实测吞吐；不够就把 `ffmpeg.cpp` 的解码器选择扩到 `h264_v4l2m2m`/rkmpp（真实补丁，非配置项） |
| R3 | 640×480 上的 QML 可读性 | 字太小、控件够不着 | 用 `QT_SCALE_FACTOR` 或改 `app/gui` 的尺寸常量；BananaOS 是 640×480（Plus 1024×768），两套都要看 |
| R4 | 手柄映射 | 按键错位、摇杆无死区 | 提供 SDL_GameControllerDB 条目；BananaOS 的 joypad 走 ROCKNIX 驱动，键码可在 `evtest` 确认 |
| R5 | Qt5 vs Qt6 | Qt5 编译报 QML 语法/Qt6-only API | 上游声明最低 Qt 5.12，但官方只测 Qt6；若 Qt5 卡住，改 Buildroot 的 qt6 栈（工作量增加） |
| R6 | 镜像体积 | 只读根分区变大 | Qt5 + FFmpeg 约 +60~90 MB（squashfs 压缩后约 +30 MB）；RG DS 的卡余量要确认 |

---

## 六、真机测量清单（M1/M2 用）

```sh
# 显示与 DRM
ls /dev/dri/; cat /sys/class/drm/*/status
modetest -c 2>/dev/null || echo "no libdrm-tests"
# GL 能力（panfrost）
QT_QPA_PLATFORM=eglfs /usr/bin/moonlight --version
# 软解吞吐（用一段 480p60 H.264 样片）
time ffmpeg -benchmark -i sample-480p60.h264 -f null -
# 串流时的占用
top -H -p $(pidof moonlight)
```

M2 的判定线：`-f null -` 的 `speed` ≥ 1.6×，才有余量留给渲染与网络抖动。

---

## 七、文件清单

- `package/moonlight/Config.in` — 菜单项与依赖
- `package/moonlight/moonlight.mk` — 交叉编译配方
- `package/moonlight/moonlight.hash` — 源码包校验（取自上游 API digest）
- `package/moonlight/moonlight-run.sh` — 启动器（eglfs + kmsdrm + embedded 环境变量）
- `defconfig.fragment` — 追加到 `banana_rgds_defconfig` 的选项
- `scripts/apply-port.sh` — 把上面这些打进一个 BananaLinux 检出（幂等）
- `scripts/check-config.sh` — 编译前校验 `.config` 真的启用了 Moonlight 及其依赖
- `.github/workflows/build.yml` — 云端构建

---

## 八、用 GitHub Actions 构建（没有 Linux 机器时的主路径）

BananaOS 的 Makefile 给了两个现成的抓手，CI 就是照它写的：

- 固定 Buildroot **2026.02.3**，克隆到 `.buildroot/`；
- 每个板子都有通用目标 `make <target>-rgds`，所以 **`make moonlight-rgds` 只编工具链 + Qt5 + 依赖 + Moonlight**，不出整机镜像，迭代快得多。

另外，Buildroot 2026.02.3 里 Qt5 和 Qt6 都在，但 **`package/qt6` 没有 quickcontrols2**，所以 Qt5 是唯一可行选择（这也是 `Config.in` 依赖 `qt5quickcontrols2` 的原因）。

⚠️ **第一次 CI 就栽在这上面，记下来避免复发：** 2026.02 起 Qt5 被收进单个 `menuconfig BR2_PACKAGE_QT5`，所有 `qt5*` 符号只在 `if BR2_PACKAGE_QT5` 内定义。defconfig 里如果只写 `BR2_PACKAGE_QT5BASE=y` 而不先写 `BR2_PACKAGE_QT5=y`，kconfig 会**静默丢弃**全部 Qt5 选项，`BR2_PACKAGE_MOONLIGHT` 因为依赖不成立也跟着消失。另外两个易错名：EGL 的 API 选择符号是 `BR2_PACKAGE_QT5BASE_OPENGL_ES2`（不存在 `_OPENGLES`），eglfs 需要 `BR2_PACKAGE_HAS_LIBEGL`（由 BananaOS 的 `mesa3d-panfrost` 提供）。

### 用法

1. 把这个目录推到一个 GitHub 仓库（在本机先用代理配好 git）：

   ```powershell
   git config --global http.proxy  http://<代理地址>:<端口>
   git config --global https.proxy http://<代理地址>:<端口>
   cd D:\移植\banana-moonlight
   git init; git add -A; git commit -m "moonlight port for BananaOS"
   git remote add origin git@github.com:<你>/banana-moonlight.git
   git push -u origin main
   ```

2. Actions → **build** → Run workflow，选：
   - `mode=package`：产出 `moonlight` 可执行文件（几 MB），验证编译是否通过；
   - `mode=image`：产出 `banana-rgds.img.gz`，可直接写卡。
   - `handheld` 选 `rgds` / `rgds-plus`。

3. 看两个检查点：
   - **Check the configuration**：`scripts/check-config.sh` 在编译前就跑，Kconfig 符号名写错会立刻失败（几秒），不会浪费一小时；
   - **Check the result**：`file` 必须报 `ARM aarch64`，否则说明 qmake 没走交叉工具链。

### 关于磁盘和时间

`ubuntu-24.04` 的 `/` 只有约 14 GB，Buildroot 装不下。workflow 第一步用 `easimon/maximize-build-space` 把 `/` 长到 `/mnt` 的大盘（约 40–60 GB），之后才 clone。时间上：`package` 冷缓存约 40–70 分钟，`image` 另加内核/U-Boot/RetroArch，2–3 小时；`timeout-minutes: 350` 留了余量，`dl` 和 ccache 都做了缓存，第二次跑会快很多。

镜像大小的参照值：BananaOS 官方 v0.7.0 的 `banana-rgds.img.gz` 是 **176,855,818 B ≈ 169 MiB**（GitHub Release API 的 asset size）。加上 Moonlight（二进制 + Qt5 运行库 + QML 模块，未压缩约 45–55 MB，压缩后约 15–18 MB），预期落在 **185–200 MiB**。如果产物明显超过这个范围，说明有重复内容（例如 Qt5 的 examples/tests 被装进 target），值得回头收紧 `qt5base` 的选项。

### 第一次跑最可能挂在哪

两次 CI 失败已经有结论，记在这里免得复发：

- **`select` 会造出递归依赖。** kconfig 报 `recursive dependency detected` 时，链条是 `MOONLIGHT depends on QT5BASE_GUI` → `QT5BASE_GUI selected by QT5SVG` → `QT5SVG selected by MOONLIGHT`。规则：本包只对“叶子”包用 `select`（opus、openssl、libdrm、sdl2_ttf、sdl2_kmsdrm），凡是自己还会 `select` 本包所依赖项的（qt5svg、qt5graphicaleffects、ffmpeg），一律改成 `depends on` 并在 defconfig 里显式打开。SDL2 与 FFmpeg 之间本来就互相 `select`，所以 FFmpeg 更不能由本包 `select`。
- **qmake 必须显式给 `.pro` 文件。** 只传 `CONFIG+=...` 和 `PREFIX=` 时，Qt 5.15 的 qmake 会打印用法说明并以 1 退出（CI 里表现为 `.stamp_configured Error 1`，日志只有一大段 usage）。`moonlight.mk` 现在会自己找 `.pro`，把目录记进 `.qmake-dir`，build 和 install 都用同一个目录。
- **`MoonlightSrc-*.tar.gz` 没有顶层目录，Buildroot 默认解包会毁掉它。** 这个包的条目是 `moonlight-qt.pro`、`app/app.pro`、`globaldefs.pri` 这种形态；Buildroot 的通用解包固定带 `--strip-components=1`，于是 `app/app.pro` 被拍平成 `app.pro`，而单层的 `moonlight-qt.pro` 直接被删空。症状是 `moonlight-qt.pro not found` + 一个看起来正常的目录列表（根目录有 `app.pro`、`wm.cpp`、`backend/`，就是没有 `moonlight-qt.pro`）。`moonlight.mk` 因此自定义了 `MOONLIGHT_EXTRACT_CMDS`，原样解包。
- **`libswscale` 默认不编。** `app/app.pro` 无条件 `PKGCONFIG += libavcodec libavutil libswscale`，而 Buildroot 的 `BR2_PACKAGE_FFMPEG_SWSCALE` 没有 `default y`，不 `select` 就会在 app 的 qmake 阶段停下：`Project ERROR: libswscale development package not found`。`Config.in` 已 `select` 它。
- **整机镜像的另一道坎：GCC 14 把五类"马虎 C"诊断变成错误。** `mode=image` 第一次跑到 2h24 时挂在 `libretro-tic80`：`vendor/zip/src/zip.c:211: passing argument 2 of 'lstat' from incompatible pointer type`。这不是 Moonlight 的问题，是 BananaOS 的核心集早于 GCC 14。`moonlight.mk` 顶部对整机加了 `-Wno-error=incompatible-pointer-types / int-conversion / implicit-function-declaration / implicit-int / return-mismatch`，只把五类诊断降回警告，核心全部保留。BananaOS 日后升级核心或工具链后可以删掉这一段。

按可能性排序，仍然可能遇到的是：

1. moonlight 自身用 Qt6-only API（官方只测 Qt6），报 `error:` 的是它，需要 `patches/0001-qt5-compat.patch`；
2. moonlight 的 qmake 没识别到 `libavcodec` 或 `libdrm`（`.mk` 里靠 `pkg-config` 自动探测），表现为链接期缺 `-lavcodec`；
3. QML 运行时模块缺失：`QtQuick.Controls 2` 或 `QtGraphicalEffects`（Qt5 是 1.15，Qt6 是 `Qt5Compat.GraphicalEffects`）没装进 target，表现为运行时 `module "QtQuick.Controls" is not installed`；
4. `make install INSTALL_ROOT=$(TARGET_DIR)` 把文件装到了预期之外的位置（上游的 INSTALLS 里有 `.desktop` 和 appdata）。

这四条都能从 `out/build.log` 和 `out/applied-config` 直接定位。

---

## 九、不重刷固件的做法：port bundle（mode=port）

如果机器上已经跑着官方的 BananaOS，最省事的目标不是"出一张新镜像"，而是**一个自带依赖的文件夹**，放进卡里就能用，系统的只读根分区一个字节都不动。

`mode=port` 产出 `moonlight-port.zip`，解开是：

```
moonlight/
├─ moonlight.sh    启动器：设 LD_LIBRARY_PATH / QT_PLUGIN_PATH / QML2_IMPORT_PATH 和环境变量
├─ bin/moonlight   交叉编译的 AArch64 二进制
├─ lib/            Qt5 运行库 + libopus（按 SONAME 命名成真实文件，因为卡是 exFAT，没有符号链接）
├─ plugins/        Qt 平台插件（eglfs 在这里）+ imageformats/iconengines
└─ qml/            QtQuick / QtQuick.Controls 2 的 QML 模块
```

**它不带什么**：FFmpeg、SDL2、SDL2_ttf、Mesa（libEGL/libGLESv2/libgbm）、libdrm、OpenSSL——这些 BananaOS 本来就有（RetroArch 在用），从固件里取。

**代价**：依赖固件的库版本。二进制是用 Buildroot 2026.02.3 + GCC 14.3 的 sysroot 编的，所以设备上跑 0.7.0（同一 Buildroot）最稳；更老的固件可能要重新编。

安装：

```sh
# 把 moonlight/ 整个文件夹放到卡上 ports 目录（以卡上 banana/README.txt 的列表为准）
# 然后
sh ports/moonlight/moonlight.sh
# 或者带调试输出
MOONLIGHT_DEBUG=1 sh ports/moonlight/moonlight.sh
```

日志和配置写在 `/data/moonlight/`（可用 `MOONLIGHT_DATA=/somewhere` 改）。

> 注意：这份产物看起来比 AppImage 大（约 40–50 MB 解压后），因为 Qt5 只有 Moonlight 一个用户，没法像系统镜像那样"摊薄"。它换来的是：不进固件、可整包替换、坏了删掉文件夹就恢复。

---

## 十、分工：只有两件事必须由人来做

TLS 握手在这个会话的 shell 里必然失败（沙箱受限令牌拿不到 Windows 凭据存储，报错 `No credentials are available in the security package`），所以**任何联网、推仓库、下载产物的动作都得你在普通终端或浏览器里做**。其余全部由我处理。

你需要做的：

1. **装 Git for Windows**（<https://git-scm.com/download/win>，默认选项即可；或用 GitHub Desktop）。
2. **在 github.com 建一个空仓库**，例如 `banana-moonlight`，不要勾 README / .gitignore / license。
3. **新开一个 PowerShell 窗口**（不是 Harness 里的），执行：

   ```powershell
   cd D:\移植\banana-moonlight
   .\scripts\push-to-github.ps1 -Repo https://github.com/<你>/banana-moonlight.git
   ```

   脚本会配置代理（`http://127.0.0.1:7897`，你可改）、提交、推送，并打印 Actions 页面地址。首次推送会弹浏览器登录 GitHub。
4. **在 Actions 里 Run workflow**，`mode=package`、`handheld=rgds`，等约 40–70 分钟，下载 artifact。
5. **如果失败**，把 artifact 里的 `build.log`（和 `applied-config`）发给我，我来改配方。

`mode=image` 成功后再写卡：用 Raspberry Pi Imager（BananaOS 文档明确说要避开 balenaEtcher），选 `banana-rgds.img.gz`。


