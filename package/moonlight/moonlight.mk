################################################################################
#
# moonlight - game streaming client (Moonlight / Sunshine protocol)
#
# Part of the BananaOS external tree: drop this directory in
# buildroot/package/moonlight and source its Config.in from buildroot/Config.in
# (buildroot/external.mk picks up package/*/*.mk automatically).
#
# ---------------------------------------------------------------------------
# GCC 14 workaround for the rest of the image
#
# GCC 14 turned five "sloppy C" diagnostics into hard errors by default:
#   incompatible-pointer-types, int-conversion, implicit-function-declaration,
#   implicit-int, return-mismatch
# BananaOS's RetroArch core set predates that and does not compile as-is; the
# first casualty when building the full image was libretro-tic80:
#   vendor/zip/src/zip.c:211: error: passing argument 2 of 'lstat' from
#   incompatible pointer type [-Wincompatible-pointer-types]
# Disabling cores one by one would be whack-a-mole, and each round of the full
# image build costs ~2.5 hours. Downgrade only those five diagnostics back to
# warnings, image-wide, so every core keeps building exactly as it did with the
# GCC 13 toolchain BananaOS was developed against.
#
# This block is scoped to BR2_PACKAGE_MOONLIGHT=y on purpose: remove it once
# BananaOS itself updates its cores (or its toolchain) and the image builds
# without it.
# ---------------------------------------------------------------------------
ifeq ($(BR2_PACKAGE_MOONLIGHT),y)
TARGET_CFLAGS += \
	-Wno-error=incompatible-pointer-types \
	-Wno-error=int-conversion \
	-Wno-error=implicit-function-declaration \
	-Wno-error=implicit-int \
	-Wno-error=return-mismatch
endif

# Build notes:
#  - Upstream supports "no desktop environment" through qmake CONFIG flags only:
#      embedded  -> EMBEDDED_BUILD      (app/wm.cpp: no WM / DE assumptions)
#      gpuslow   -> GL_IS_SLOW          (cheap render path by default)
#      config_EGL-> HAVE_EGL            (EGL/GLES video renderer, needs EGL+GLES)
#  - Software H.264/HEVC decoding: upstream Linux builds only know VAAPI, VDPAU,
#    MMAL, CUDA and Vulkan. There is no V4L2/rkmpp path, so the RK3568's rkvdec
#    stays unused in this recipe (see the port README, risk R2).
#  - libdrm is selected so the DRM renderer (ffmpeg-renderers/drm.cpp) and the
#    DRM-master hooks are compiled in; they are what lets video take the display
#    from Qt's eglfs during a stream.
#
################################################################################

MOONLIGHT_VERSION = 6.2.0
MOONLIGHT_SITE = https://github.com/moonlight-stream/moonlight-qt/releases/download/v$(MOONLIGHT_VERSION)
MOONLIGHT_SOURCE = MoonlightSrc-$(MOONLIGHT_VERSION).tar.gz
MOONLIGHT_LICENSE = GPL-3.0+
MOONLIGHT_LICENSE_FILES = LICENSE

# This release tarball has NO top-level directory: its entries are
# "moonlight-qt.pro", "app/app.pro", "globaldefs.pri", ".github/...". Buildroot's
# default extraction strips one path component, which flattens app/ into the
# build directory and deletes moonlight-qt.pro outright (a single component
# leaves nothing), so qmake can never find the project - the symptom was
# ".stamp_configured Error 1" after "moonlight-qt.pro not found". Extract the
# archive exactly as it is instead.
define MOONLIGHT_EXTRACT_CMDS
	gzip -d -c $(MOONLIGHT_DL_DIR)/$(MOONLIGHT_SOURCE) | \
		$(TAR) --no-same-owner -xf - -C $(@D)
endef

MOONLIGHT_DEPENDENCIES = \
	host-pkgconf \
	qt5base \
	qt5declarative \
	qt5quickcontrols2 \
	qt5svg \
	sdl2 \
	sdl2_ttf \
	ffmpeg \
	openssl \
	opus \
	libdrm

# The image has no X11, no Wayland, no VA-API/VDPAU and no Vulkan, so every
# optional renderer probe is disabled explicitly instead of being left to
# pkg-config: a stray .pc file in staging would otherwise pull in a renderer
# that cannot work here. libdrm stays enabled - that is the DRM renderer and the
# DRM-master hooks a KMS-only system needs.
MOONLIGHT_QMAKE_OPTS = \
	CONFIG+=release \
	CONFIG+=disable-prebuilts \
	CONFIG+=embedded \
	CONFIG+=gpuslow \
	CONFIG+=config_EGL \
	CONFIG+=disable-x11 \
	CONFIG+=disable-wayland \
	CONFIG+=disable-libva \
	CONFIG+=disable-libvdpau \
	CONFIG+=disable-mmal \
	CONFIG+=disable-libplacebo \
	PREFIX=/usr

# qmake must be pointed at the project file explicitly: with only
# CONFIG+=/PREFIX= arguments and no file, qmake (Qt 5.15) prints its usage text
# and exits 1.
#
# The project file is looked up by exact name. An earlier version globbed
# "*.pro" and let `ls` sort the result, so AntiHooking.pro (a Windows-only
# helper that sits next to moonlight-qt.pro) won and qmake configured the wrong
# project - which then failed as "No rule to make target 'release'".
define MOONLIGHT_CONFIGURE_CMDS
	pro="$$(find $(@D) -maxdepth 3 -name moonlight-qt.pro -print | head -n1)"; \
	if [ -z "$$pro" ]; then \
		echo "moonlight: moonlight-qt.pro not found under $(@D)"; \
		ls -la $(@D); \
		exit 1; \
	fi; \
	dir="$$(dirname "$$pro")"; \
	echo "moonlight: qmake on $$pro"; \
	echo "$$dir" > $(@D)/.qmake-dir; \
	cd "$$dir" && $(TARGET_MAKE_ENV) $(HOST_DIR)/bin/qmake "$$(basename "$$pro")" $(MOONLIGHT_QMAKE_OPTS)
endef

# Upstream's root .pro is a SUBDIRS project with debug_and_release; their own
# build scripts run the release target. A plain `make` is the fallback for the
# case where the generated Makefile has no release target.
define MOONLIGHT_BUILD_CMDS
	dir="$$(cat $(@D)/.qmake-dir)"; \
	if grep -qE '^[[:space:]]*release:' "$$dir/Makefile"; then \
		$(TARGET_MAKE_ENV) $(MAKE) -C "$$dir" release; \
	else \
		echo "moonlight: no release target in $$dir/Makefile, using the default one"; \
		$(TARGET_MAKE_ENV) $(MAKE) -C "$$dir"; \
	fi
endef

# Use upstream's install rules instead of copying a guessed binary path: with
# debug_and_release + SUBDIRS the output can end up in app/release/, and the
# rules also place the .desktop, icon and appdata files.
define MOONLIGHT_INSTALL_TARGET_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C "$$(cat $(@D)/.qmake-dir)" install INSTALL_ROOT=$(TARGET_DIR)
	$(INSTALL) -D -m 0755 $(MOONLIGHT_PKGDIR)/moonlight-run.sh \
		$(TARGET_DIR)/usr/bin/moonlight-run
endef

$(eval $(generic-package))
