# 真机验证 M1：Moonlight 能不能在 RG DS 上起界面

前置：`mode=image` 已经产出一张能启动的 `banana-rgds.img.gz`，并且写到了卡上（**用 Raspberry Pi Imager，别用 balenaEtcher**，BananaOS 文档说后者会把卡写坏）。

M1 只验证一件事：Qt eglfs 能在真机上把 Moonlight 的配对界面画到主屏。**不涉及串流**，所以不需要 Sunshine、不需要网络。

---

## 1. 拿到一个 shell

BananaOS 的默认镜像里带 dropbear（SSH）和 SMB/SFTP 文件共享，README 里写的是共享账号 `banana` / 密码 `linux`。

```sh
ssh banana@<手持机IP>          # 密码 linux；若被拒，试 root@
```

拿不到 shell 时的备选：

- 把命令写成 `banana/` 卡上的一个脚本，从文件共享拷进去，再在菜单的 Ports 里执行；
- 或者在卡上直接改 `system/rootfs` 里的启动脚本（改镜像，麻烦）。

## 2. 先让菜单把显示让出来

banana-ui 是直驱 KMS 的，它占着 DRM master 时，eglfs 起不来。启动游戏时菜单会主动释放 display/input/audio，但我们是手动跑，所以先停掉它：

```sh
ls /etc/init.d/                 # 找到 banana-ui / banana 相关的启动脚本名
/etc/init.d/S??banana-ui stop   # 名字按上一步结果替换
# 或者简单粗暴：
killall banana-ui 2>/dev/null
```

确认 DRM 节点和屏在位：

```sh
ls -l /dev/dri/
cat /sys/class/drm/*/status     # 应该是 connected
```

## 3. 跑起来

```sh
MOONLIGHT_DEBUG=1 /usr/bin/moonlight-run
```

`moonlight-run` 会自己设好这些环境：

| 变量 | 值 | 作用 |
|---|---|---|
| `QT_QPA_PLATFORM` | `eglfs` | Qt 用 DRM/KMS 全屏，不需要 X11/Wayland |
| `QT_QPA_EGLFS_INTEGRATION` | `eglfs_kms` | eglfs 走 GBM/DRM |
| `SDL_VIDEODRIVER` | `kmsdrm` | 视频输出走 KMS |
| `SDL_KMSDRM_REQUIRE_DRM_MASTER` | `1` | 串流时必须拿 master |
| `HAS_DESKTOP_ENVIRONMENT` | `0` | 让 Moonlight 按嵌入式模式跑 |
| `GL_IS_SLOW` | `1` | 走廉价渲染路径（Mali-G52） |
| `XDG_*` | `/data/moonlight/*` | 配置/缓存写到可写分区（根是只读 squashfs） |

**期望结果**：主屏出现 Moonlight 的配对界面（深色背景 + 一个"添加主机"的提示），能用方向键和 A/B 操作。

## 4. M1 失败的常见形态

| 屏幕/输出 | 原因 | 下一步 |
|---|---|---|
| `eglfs: Failed to open /dev/dri/card0` | 菜单没停干净，或权限不对 | `ps \| grep banana`，确认没有占着 DRM 的进程 |
| `EGL not available` / `Could not create EGL surface` | Mesa/panfrost 没给 eglfs 提供 config | `cat /proc/fb`、`modetest -c`（若有）；把 `moonshine` 换成 `eglfs_kms` 的调试输出一起发我 |
| `module "QtQuick.Controls" is not installed` | QML 模块没进 target | 我改 `qt5quickcontrols2` 的安装，重新出镜像 |
| 黑屏但进程活着 | QML 加载失败或窗口尺寸不对 | `QT_LOGGING_RULES="qt.qpa.*=true" MOONLIGHT_DEBUG=1 moonlight-run` |
| 界面太小的字 | 640×480 上的 QML 缩放问题（风险 R3） | 先记录现象，M3 再改缩放 |

## 5. 失败时给我这些东西

```sh
# 1. 程序输出（最重要）
MOONLIGHT_DEBUG=1 /usr/bin/moonlight-run 2>&1 | tee /data/moonlight/m1.log

# 2. 环境
ls -l /dev/dri/
cat /sys/class/drm/*/status
cat /proc/fb 2>/dev/null
dmesg | grep -i -E 'panfrost|drm|dsi' | tail -40

# 3. 已装的 Qt 平台插件
ls /usr/lib/qt/plugins/platforms/ 2>/dev/null
```

把 `m1.log` 和上面几段一起发我，我改完再出一版镜像。

## 6. 恢复

```sh
reboot
```

菜单会自己回来；`/data/moonlight/` 里的配置和日志在重启后仍然保留。
